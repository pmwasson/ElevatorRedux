"""Read and write the Apple IIGS OMF files that GS/OS loads (type S16).

The game is one static code segment, written by APW in OMF version 1:

    header   ($2C bytes, then a 10-byte load name and a 10-byte segment name)
    LCONST   ($F2) the code and data
    DS       ($F1) reserved space (zeros, not in the file): a buffer
    LCONST   ($F2) more data
    cRELOC   ($F5) one for each address the System Loader has to fix up
    END      ($00)

padded to a whole number of 512-byte blocks (version 1 counts blocks).

ld65 can't make OMF, so build.py links the program twice, at $000000 and at
$020304, and `relocations` compares the two: every place that differs holds
an address. A 16-bit one changes by $0304, a 24-bit one by $020304 (APW
fixed these up as 4 bytes, so they are written as 4), and a bank byte
(`^label`) by $0002. Anything else is an error, so nothing is missed.

    python3 omf.py dump FILE                    what is in an OMF file
    python3 omf.py unpack FILE OUT.bin OUT.txt  its memory image and fix-ups
    python3 omf.py pack AT0.bin AT1.bin OUT [START:SIZE ...]
                                                make one; START:SIZE (hex) are
                                                the reserved parts, as DS
"""

import struct
import sys

LCONST, DS, CRELOC, RELOC, END = 0xF2, 0xF1, 0xF5, 0xE2, 0x00
PROBE = 0x020304            # where build.py's second link puts the program
BLOCK = 512


def read(path):
    """The segment's memory image and its relocations, as
    (image, [(offset, size, shift, value)], header fields)."""
    data = open(path, "rb").read()
    blocks, _, length, kind, lablen, numlen, version = struct.unpack_from(
        "<IIIBBBB", data, 0)
    if version != 1 or numlen != 4 or lablen != 10:
        raise ValueError(f"{path}: only APW's OMF version 1 is supported")
    disp_name, disp_data = struct.unpack_from("<HH", data, 0x28)
    header = {
        "kind": kind,
        "banksize": struct.unpack_from("<I", data, 0x10)[0],
        "org": struct.unpack_from("<I", data, 0x18)[0],
        "align": struct.unpack_from("<I", data, 0x1C)[0],
        "segnum": struct.unpack_from("<H", data, 0x22)[0],
        "entry": struct.unpack_from("<I", data, 0x24)[0],
        "loadname": data[0x2C:0x36],
        "segname": data[0x36:0x40],
    }
    image = bytearray()
    relocs = []
    pos = disp_data
    while True:
        op = data[pos]
        pos += 1
        if op == END:
            break
        if op == LCONST:
            n = struct.unpack_from("<I", data, pos)[0]
            image += data[pos + 4:pos + 4 + n]
            pos += 4 + n
        elif op == DS:
            n = struct.unpack_from("<I", data, pos)[0]
            header.setdefault("reserved", []).append((len(image), n))
            image += bytes(n)
            pos += 4
        elif op == CRELOC:
            size, shift, offset, value = struct.unpack_from("<BbHH", data, pos)
            relocs.append((offset, size, shift, value))
            pos += 6
        elif op == RELOC:
            size, shift, offset, value = struct.unpack_from("<BbII", data, pos)
            relocs.append((offset, size, shift, value))
            pos += 10
        elif 0x01 <= op <= 0xDF:        # short CONST
            image += data[pos:pos + op]
            pos += op
        else:
            raise ValueError(f"{path}: record ${op:02X} at ${pos - 1:X}")
    if len(image) != length:
        raise ValueError(f"{path}: {len(image)} bytes, header says {length}")
    if blocks * BLOCK != len(data):
        raise ValueError(f"{path}: {len(data)} bytes, header says {blocks} blocks")
    return bytes(image), relocs, header


def relocations(at0, at1):
    """The fix-ups, found by comparing the program linked at 0 and at PROBE."""
    if len(at0) != len(at1):
        raise ValueError("the two links differ in length")
    relocs = []
    i = 0
    while i < len(at0):
        if at0[i] == at1[i]:
            i += 1
            continue

        def delta(n):
            a = int.from_bytes(at0[i:i + n], "little")
            b = int.from_bytes(at1[i:i + n], "little")
            return (b - a) & ((1 << (8 * n)) - 1)

        value = int.from_bytes(at0[i:i + 3], "little")
        if i + 3 <= len(at0) and delta(3) == PROBE:
            relocs.append((i, 4, 0, value))     # a long address, APW style
            i += 3
        elif i + 2 <= len(at0) and delta(2) == PROBE & 0xFFFF:
            relocs.append((i, 2, 0, value & 0xFFFF))
            i += 2
        elif i + 2 <= len(at0) and delta(2) == PROBE >> 16:
            # ^label: the bank of an address in this segment. Which address
            # can't be seen (any gives the loader the same bank), but it
            # nearly always follows the label's own address (lda #<label ..
            # lda #^label), and APW pointed it at that label: so use the
            # address before it, which keeps the old file the same
            last = next((r[3] for r in reversed(relocs) if r[1] == 2
                         and r[2] == 0), 0)
            relocs.append((i, 2, -16, last))
            i += 2
        else:
            raise ValueError(f"${i:04X}: changes by ${delta(2):04X} between "
                             "the two links: not an address")
    return relocs


def write(path, image, reserved, relocs, header):
    """reserved: (start, size) of the parts written as DS."""
    out = bytearray(0x40)
    body = bytearray()
    pos = 0
    for start, size in sorted(reserved) + [(len(image), 0)]:
        if start > pos:
            body += struct.pack("<BI", LCONST, start - pos) + image[pos:start]
        if size:
            if any(image[start:start + size]):
                raise ValueError(f"${start:04X}: reserved space isn't zeros")
            if any(start <= r[0] < start + size for r in relocs):
                raise ValueError(f"${start:04X}: an address in reserved space")
            body += struct.pack("<BI", DS, size)
        pos = start + size
    for offset, size, shift, value in relocs:
        if offset > 0xFFFF or value > 0xFFFF:
            raise ValueError("segment over 64K: needs RELOC records")
        body += struct.pack("<BBbHH", CRELOC, size, shift, offset, value)
    body.append(END)
    total = len(out) + len(body)
    total = -(-total // BLOCK) * BLOCK
    struct.pack_into("<IIIBBBB", out, 0, total // BLOCK, 0, len(image),
                     header["kind"], 10, 4, 1)
    struct.pack_into("<I", out, 0x10, header["banksize"])
    struct.pack_into("<I", out, 0x18, header["org"])
    struct.pack_into("<I", out, 0x1C, header["align"])
    struct.pack_into("<H", out, 0x22, header["segnum"])
    struct.pack_into("<I", out, 0x24, header["entry"])
    struct.pack_into("<HH", out, 0x28, 0x2C, 0x40)
    out[0x2C:0x36] = header["loadname"]
    out[0x36:0x40] = header["segname"]
    out += body
    out += bytes(total - len(out))
    with open(path, "wb") as f:
        f.write(out)


DEFAULT_HEADER = {"kind": 0, "banksize": 0x10000, "org": 0, "align": 0,
                  "segnum": 1, "entry": 0, "loadname": b" " * 10,
                  "segname": b" " * 10}


def pack(at0_path, at1_path, out_path, reserved=()):
    """reserved: (start, size) of the parts to write as DS."""
    at0 = open(at0_path, "rb").read()
    at1 = open(at1_path, "rb").read()
    relocs = relocations(at0, at1)
    write(out_path, at0, reserved, relocs, DEFAULT_HEADER)
    return relocs


def main():
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "dump":
        image, relocs, header = read(args[1])
        print(f"{len(image)} bytes in memory, {len(relocs)} fix-ups")
        for start, size in header.get("reserved", []):
            print(f"  reserved: ${start:04X}-${start + size - 1:04X}")
        for key in ("kind", "org", "align", "segnum", "entry", "banksize"):
            print(f"  {key}: ${header[key]:X}")
        for r in relocs:
            print("  ${:04X} {} bytes >>{} -> ${:04X}".format(
                r[0], r[1], -r[2], r[3]))
    elif len(args) == 4 and args[0] == "unpack":
        image, relocs, header = read(args[1])
        with open(args[2], "wb") as f:
            f.write(image)
        with open(args[3], "w") as f:
            for start, size in header.get("reserved", []):
                f.write(f"reserved {start:04X} {size:04X}\n")
            for r in relocs:
                f.write("{:04X} {} {} {:04X}\n".format(*r))
    elif len(args) >= 4 and args[0] == "pack":
        reserved = [tuple(int(x, 16) for x in a.split(":")) for a in args[4:]]
        pack(args[1], args[2], args[3], reserved)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
