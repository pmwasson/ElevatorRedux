# Elevator Redux: notes for Claude

A remake of a game for the Apple IIGS that the user wrote in APW assembler in
1990-91, released as "Elavators" (misspelled). It starts from the 1991
program, disassembled in December 2026 into 65816 source for ca65 / ld65.
Built on Windows. The README has the game and the layout.

## Where it came from

- `../Elevators/Elavators` is the untouched disassembly: it builds the 1991
  files byte for byte, and has them in `original/` along with the
  disassembler (`scripts/disasm.py`). Leave it alone; changes go here.
- This copy differs from it in: "elevator" spelled right everywhere (the
  files are ELEVATORS.*, the volume /ELEVATORS), and the 1991 shareware
  price and the user's postal address and e-mail replaced by `*`, on the
  title screen and in `src/about.txt`. Don't put those back, and don't copy
  the 1991 files or Elavators' git history in here: they have the address.

## Building

- `src\build.bat` runs `scripts/build.py` (a small make, like the user's
  other IIGS projects): tiles PNG -> `ELEVATORS.DATA`, ca65, two ld65 links,
  `omf.py` -> `build/ELEVATORS`, the disk, Crossrunner (`-ROM01`).
- OMF: ld65 can't write it. The program is linked at $000000 and at $020304
  (`-D ORG=...`, `link.cfg`), and `omf.py` compares the two: a 16-bit address
  changes by $0304 (cRELOC, 2 bytes), a long one by $020304 (written as 4
  bytes, as APW did), `^label` by 2 (a bank, shift -16). Anything else stops
  the build. So:
  - A `.word` or an immediate holding an address must be `.loword(label)`,
    or the link at $020304 fails with a range error (instruction operands
    like `lda label` are fine).
  - Segment `BUFFER` (only `.res`) becomes a DS record: space the loader
    zeroes, not stored in the file.
  - The program is one segment, under 64K, loaded anywhere: data bank from
    `phk` / `plb`, hardware with long addresses (`iigs.inc`).
- The disk: `disk/template_800k.po` is the System 6.0.2 system disk
  (from the user's Emulators/Disks) without the Finder, BASIC.SYSTEM, P8 and
  a few extras, volume /ELEVATORS. With no Finder, GS/OS starts the first
  `*.SYS16` in the root, so the program goes on the disk as
  `ELEVATORS.SYS16`. It opens `ELEVATORS.DATA` by a partial path, so the
  two must be in the same folder. Boot takes about 45 seconds in
  Crossrunner (`--snap` waits 60).
- Tools: cc65 (`ca65`, `ld65`), AppleCommander `ac-windows`, Python 3 with
  Pillow, Crossrunner.

## How the game works

- Title: the text screen (bank $E0's text page, 40 columns, MouseText);
  `TEXTLINE` in `iigs.inc` writes those lines. Any key starts; `L` turns on
  the cheat (no deaths). Waiting for the key stirs the random seed.
- Play: Super Hi-Res 320 mode, drawn straight to bank $E1 (shadowing off).
  A screen of 16 x 16 tiles (`drawTile`: column, row, plus `offsetX` bytes
  and `offsetY` lines for things that move between cells). The man is ANDed
  on (`drawSprite`, which saves what was under him for `eraseSprite`).
- Each frame (`gameLoop`): `moveElevators` (6 of them, random speeds 0-3
  lines a frame, rerolled at the top and bottom; a hit is a box test),
  `readKeys`, `moveMan`, the mouse button (quits), then a delay loop of
  `delay` counts. `delay` starts at $2328 and drops $400 a building: the
  speed depends on the CPU speed, there is no VBL sync.
- Score: floors climbed, two digits (`scoreTens`:`scoreOnes`), plus a high
  score kept while the program runs. After building 8 the game quits.
- Unused code left in: `waitClick`, `setSeed`. Unused tiles: 11, 12 were
  meant to decorate the inside of the buildings, 13, 14 (aerial, chimney)
  their tops; 70 is black.
- The man runs in whole bytes (2 pixels a frame: `manX` is in bytes, and
  drawSprite copies whole bytes); he climbs and the elevators move by lines.

## Known problems in the 1991 code (not fixed yet)

- `sec` / `xce` (emulation mode, for a few 8-bit writes) moves the stack to
  page 1, for good: use `sep` / `rep` instead.
- `dyingStep` leaves moveMan with `jmp nextMan` without the `pla` that
  readKeys and buildingDone do: 2 bytes of stack lost per man.
- No error checks on the tool and ProDOS 16 calls (a missing
  ELEVATORS.DATA draws garbage).
- `adc` without `clc` in drawMan, drawStatus and drawBuilding: carry happens
  to be clear.
- 16-bit reads and writes of soft switches also touch the next one ($C035
  with CLOCKCTL, $C023 with TBCOLOR, $C036 with SHADOW); SHADOW is only put
  back by accident, through oldBorder. Quitting leaves linear mode, 80
  columns and MouseText on.
- Elevators are drawn over the man, then his eraseSprite puts back an old
  background, which can cut into an elevator.
- The Sound Tool Set and Integer Math are started but never used.

## Ideas for modernizing (not done yet)

Sync to the VBL instead of the delay loop; draw without flicker (the
elevators erase and redraw); a way back to the title instead of quitting;
sound (the Sound Tool Set is started but never used); save the high score;
a win screen after building 8.

## Coding conventions

Follow the user's other ca65 IIGS projects (e.g. `../../LittleMoreBrickout`):
plain comments that say what and why, `.a16` / `.i16` after every width
change, and the build's small-make style. Commit only when asked; the user
writes the remote / pushes.
