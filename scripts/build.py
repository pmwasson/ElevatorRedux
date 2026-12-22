"""Build Elevator Redux: assemble, link, make the boot disk, and start
the emulator.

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
              after launch (default 20: booting takes about 15); with
              --no-run, right away from the Crossrunner already running.
              Then closes the Crossrunner this build started
  --keep      with --snap: leave Crossrunner running

The program is a ProDOS 8 system file, at $2000, with the tiles in it.

The disk, disk/elevators.po, is disk/template_800k.po (boot blocks and ProDOS
8) with the game added. ProDOS starts the first *.SYSTEM file it finds, the
game: ELEVATOR.SYSTEM. ABOUT.ELEVATORS is src/about.txt, with ProDOS's CR line
ends.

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


PROGRAM = "elevators"
MODULES = ["elevators"]         # the first is linked first: main at offset 0
SYSTEM_FILE = "ELEVATOR.SYSTEM"    # 15 characters, ProDOS's limit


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
    out = os.path.join(BUILD, "tiles.bin")
    step("tiles", [script, src], [out],
         lambda: run([sys.executable, script, "bin", src, out]))
    return out


def assemble(module):
    source = os.path.join(SRC, module + ".asm")
    obj = os.path.join(BUILD, module + ".o")
    listing = os.path.join(BUILD, module + ".lst")
    cmd = [tool("ca65"), "-g", source, "-o", obj, "-l", listing]
    for d in INCLUDE_DIRS:
        cmd += ["-I", d]
    step(f"assemble {module}.asm", asm_dependencies(source), [obj, listing],
         lambda: run(cmd))
    return obj


def link(objects):
    """The program, with its map and labels."""
    cfg = os.path.join(SRC, "link.cfg")
    out = os.path.join(BUILD, PROGRAM + ".bin")
    mapfile = os.path.join(BUILD, PROGRAM + ".map")
    labels = os.path.join(BUILD, PROGRAM + ".lbl")
    step("link", objects + [cfg], [out, mapfile, labels],
         lambda: run([tool("ld65"), "-C", cfg, "-o", out, "-m", mapfile,
                      "-Ln", labels] + objects))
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
        make_tiles()            # first: the program includes them
        objects = [assemble(m) for m in MODULES]
        program = link(objects)
        about = make_about()
        image = make_disk({
            SYSTEM_FILE: (program, "SYS", "0x2000"),
            "ABOUT.ELEVATORS": (about, "TXT", "0x0000"),
        })
        emulator = None
        if not args.no_run:
            fresh_disk(os.path.join(BUILD, PROGRAM + ".po"), image)
            emulator = start_emulator(image, args.debug, args.speed)
        if args.snap is not None:
            wait = args.snap if args.snap >= 0 else (0 if args.no_run else 20)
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
