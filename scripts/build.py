"""Build Elevator Redux: assemble, link, make the OMF file and the boot disk, and
start the emulator.

A small make: each step lists its inputs and outputs, and runs only when an
output is missing or an input is newer than the oldest output. Assembler
steps also depend on every file they .include / .incbin (found by scanning).

    python3 build.py [--clean] [--no-run] [--debug] [--speed SPEED]
                     [--snap [SECONDS]] [--keep]

  --clean     delete build/ first (rebuild everything)
  --no-run    don't start Crossrunner
  --debug     start Crossrunner stopped in its debugger
  --speed     Slow, Normal, Fast, VeryFast or Unlimited (Crossrunner -Speed=)
  --snap      screenshot the Crossrunner window to build/snap.png, SECONDS
              after launch (default 60: GS/OS takes a while to boot); with
              --no-run, right away from the Crossrunner already running.
              Then closes the Crossrunner this build started
  --keep      with --snap: leave Crossrunner running

The program is a GS/OS application (S16, OMF). ld65 can't make OMF, so it is
linked twice, at $000000 and at $020304; scripts/omf.py finds the addresses
to fix up by comparing the two, and writes the OMF file (see omf.py).

The disk, disk/elevators.po, is disk/template_800k.po (a GS/OS 6.0.2 system
without the Finder) with the game added. GS/OS starts the first *.SYS16 file
it finds, so the program is ELEVATORS.SYS16 on the disk. ABOUT.ELEVATORS is
src/about.txt, with ProDOS's CR line ends.

Crossrunner is looked for on PATH, then in %CROSSRUNNER%, then in
%USERPROFILE%\\OneDrive\\Documents\\Emulators\\Crossrunner.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
BUILD = os.path.join(ROOT, "build")
DISK = os.path.join(ROOT, "disk")
IMAGES = os.path.join(ROOT, "images")
SCRIPTS = os.path.dirname(os.path.abspath(__file__))
INCLUDE_DIRS = [SRC, BUILD]

sys.path.insert(0, SCRIPTS)
import omf      # noqa: E402

PROGRAM = "elevators"
MODULES = ["elevators"]         # the first is linked first: main at offset 0
PROBE = f"${omf.PROBE:06X}"


class BuildError(Exception):
    pass


# ---------------------------------------------------------------------------
# Dependency checking
# ---------------------------------------------------------------------------

INCLUDE_RE = re.compile(r'^\s*\.(?:include|incbin)\s+"([^"]+)"', re.I | re.M)


def find_include(name):
    for d in INCLUDE_DIRS:
        path = os.path.join(d, name)
        if os.path.exists(path):
            return path
    return os.path.join(BUILD, name)    # generated later: missing = rebuild


def asm_dependencies(path, seen=None):
    """The source file plus everything it includes, recursively."""
    seen = set() if seen is None else seen
    if path in seen:
        return seen
    seen.add(path)
    if path.lower().endswith((".asm", ".s", ".inc")) and os.path.exists(path):
        with open(path, encoding="latin-1") as f:
            for name in INCLUDE_RE.findall(f.read()):
                asm_dependencies(find_include(name), seen)
    return seen


def out_of_date(inputs, outputs):
    if not all(os.path.exists(o) for o in outputs):
        return True
    oldest = min(os.path.getmtime(o) for o in outputs)
    return any(not os.path.exists(i) or os.path.getmtime(i) > oldest
               for i in inputs)


def step(name, inputs, outputs, action):
    if not out_of_date(inputs, outputs):
        return
    print(f"-- {name}")
    try:
        action()
    except BaseException:
        for o in outputs:       # never leave a half-made output looking new
            if os.path.exists(o):
                os.remove(o)
        raise


def short(arg):
    """Tool names without their folder, paths relative to the project."""
    if os.path.isabs(arg):
        if arg.startswith(ROOT):
            return os.path.relpath(arg, ROOT)
        return os.path.basename(arg)
    return arg


def run(cmd, **kwargs):
    print("   " + " ".join(short(a) for a in cmd))
    result = subprocess.run(cmd, cwd=BUILD, **kwargs)
    if result.returncode != 0:
        raise BuildError(f"{os.path.basename(cmd[0])} failed ({result.returncode})")


def tool(name):
    path = shutil.which(name)
    if not path:
        raise BuildError(f"{name} not found on PATH")
    return path


# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

def make_tiles():
    script = os.path.join(SCRIPTS, "tilesgen.py")
    src = os.path.join(IMAGES, "tiles.png")
    out = os.path.join(BUILD, "ELEVATORS.DATA")
    step("tiles", [script, src], [out],
         lambda: run([sys.executable, script, "bin", src, out]))
    return out


def assemble(module):
    source = os.path.join(SRC, module + ".asm")
    obj = os.path.join(BUILD, module + ".o")
    listing = os.path.join(BUILD, module + ".lst")
    cmd = [tool("ca65"), source, "-o", obj, "-l", listing]
    for d in INCLUDE_DIRS:
        cmd += ["-I", d]
    step(f"assemble {module}.asm", asm_dependencies(source), [obj, listing],
         lambda: run(cmd))
    return obj


def link(objects):
    """The program at 0 (with its map and labels), and at PROBE."""
    cfg = os.path.join(SRC, "link.cfg")
    at0 = os.path.join(BUILD, PROGRAM + ".bin")
    at1 = os.path.join(BUILD, PROGRAM + ".probe")
    mapfile = os.path.join(BUILD, PROGRAM + ".map")
    labels = os.path.join(BUILD, PROGRAM + ".lbl")

    def action():
        run([tool("ld65"), "-C", cfg, "-o", at0, "-m", mapfile, "-Ln", labels]
            + objects)
        try:
            run([tool("ld65"), "-C", cfg, "-D", f"ORG={PROBE}", "-o", at1]
                + objects)
        except BuildError:
            raise BuildError(
                f"the link at {PROBE} failed: a .word or an immediate that "
                "holds an address must be written .loword(label)")
    step("link", objects + [cfg], [at0, at1, mapfile, labels], action)
    return at0, at1, labels


def read_labels(path):
    labels = {}
    with open(path) as f:
        for line in f:
            parts = line.split()
            if len(parts) == 3 and parts[0] == "al":
                labels[parts[2].lstrip(".")] = int(parts[1], 16)
    return labels


def make_omf(at0, at1, labels_path):
    out = os.path.join(BUILD, "ELEVATORS")

    def action():
        labels = read_labels(labels_path)
        reserved = []
        if labels.get("__BUFFER_SIZE__"):
            reserved.append((labels["__BUFFER_RUN__"], labels["__BUFFER_SIZE__"]))
        print(f"   omf.py pack ({len(open(at0, 'rb').read())} bytes)")
        relocs = omf.pack(at0, at1, out, reserved)
        print(f"   {len(relocs)} addresses to fix up")
    step("OMF file", [at0, at1, labels_path, os.path.join(SCRIPTS, "omf.py")],
         [out], action)
    return out


def make_about():
    """src/about.txt as a ProDOS text file: CR line ends."""
    src = os.path.join(SRC, "about.txt")
    out = os.path.join(BUILD, "about.txt")

    def action():
        with open(src, encoding="ascii") as f:
            text = f.read()
        with open(out, "wb") as f:
            f.write(text.replace("\n", "\r").encode("ascii"))
    step("about", [src], [out], action)
    return out


def make_disk(files):
    """files: ProDOS name -> (path, type, aux)"""
    template = os.path.join(DISK, "template_800k.po")
    image = os.path.join(BUILD, PROGRAM + ".po")
    final = os.path.join(DISK, PROGRAM + ".po")

    def action():
        shutil.copyfile(template, image)
        for name, (path, kind, aux) in files.items():
            with open(path, "rb") as f:
                run([tool("ac-windows"), "-p", image, name, kind, aux], stdin=f)
        fresh_disk(image, final)
    step("disk", [template] + [p for p, _, _ in files.values()],
         [image, final], action)
    return final


def fresh_disk(image, final):
    try:
        shutil.copyfile(image, final)
    except PermissionError:
        raise BuildError(f"can't write {final}: is the emulator still using it?")


def find_crossrunner():
    found = shutil.which("Crossrunner")
    if found:
        return found
    candidates = []
    if os.environ.get("CROSSRUNNER"):
        candidates.append(os.environ["CROSSRUNNER"])
    candidates.append(os.path.join(os.environ.get("USERPROFILE", ""),
                                   "OneDrive", "Documents", "Emulators",
                                   "Crossrunner", "Crossrunner.exe"))
    for c in candidates:
        if os.path.isdir(c):
            c = os.path.join(c, "Crossrunner.exe")
        if os.path.isfile(c):
            return c
    raise BuildError("Crossrunner not found (set CROSSRUNNER to its .exe)")


def start_emulator(image, debug, speed):
    cmd = [find_crossrunner(), "-ROM01"]
    if speed:
        cmd.append("-Speed=" + speed)
    if debug:
        cmd.append("-Debug")
    cmd.append(image)
    print("-- emulator\n   " + " ".join(cmd))
    return subprocess.Popen(cmd, cwd=os.path.dirname(cmd[0]))


def snap(process_id, wait):
    out = os.path.join(BUILD, "snap.png")
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
           os.path.join(SCRIPTS, "snap.ps1"), "-Out", out, "-Wait", str(wait)]
    if process_id:
        cmd += ["-ProcessId", str(process_id)]
    print(f"-- snap (after {wait} s)")
    if subprocess.run(cmd).returncode != 0:
        raise BuildError("snap failed")


def main():
    parser = argparse.ArgumentParser(description="Build Elevator Redux")
    parser.add_argument("--clean", action="store_true")
    parser.add_argument("--no-run", action="store_true")
    parser.add_argument("--debug", action="store_true")
    parser.add_argument("--speed", choices=["Slow", "Normal", "Fast",
                                            "VeryFast", "Unlimited"])
    parser.add_argument("--snap", type=float, nargs="?", const=-1,
                        metavar="SECONDS")
    parser.add_argument("--keep", action="store_true")
    args = parser.parse_args()

    os.makedirs(BUILD, exist_ok=True)
    if args.clean:              # empty build/ (the folder itself may be in use)
        for name in os.listdir(BUILD):
            path = os.path.join(BUILD, name)
            if os.path.isdir(path):
                shutil.rmtree(path)
            else:
                os.remove(path)

    try:
        tiles = make_tiles()
        objects = [assemble(m) for m in MODULES]
        at0, at1, labels = link(objects)
        program = make_omf(at0, at1, labels)
        about = make_about()
        image = make_disk({
            "ELEVATORS.SYS16": (program, "S16", "0x0100"),
            "ELEVATORS.DATA": (tiles, "BIN", "0x3400"),
            "ABOUT.ELEVATORS": (about, "TXT", "0x0000"),
        })
        emulator = None
        if not args.no_run:
            fresh_disk(os.path.join(BUILD, PROGRAM + ".po"), image)
            emulator = start_emulator(image, args.debug, args.speed)
        if args.snap is not None:
            wait = args.snap if args.snap >= 0 else (0 if args.no_run else 60)
            try:
                snap(emulator.pid if emulator else None, wait)
            finally:
                if emulator and not args.keep:
                    print("-- close emulator")
                    emulator.kill()
    except BuildError as e:
        sys.exit(f"build failed: {e}")


if __name__ == "__main__":
    main()
