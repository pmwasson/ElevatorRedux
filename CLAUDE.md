# Elevator Redux: notes for Claude

A remake of a game for the Apple IIGS that the user wrote in APW assembler in
1990-91, released as "Elavators" (misspelled). It starts from the 1991
program, disassembled in December 2026 into 65816 source for ca65 / ld65, and
is now a ProDOS 8 program (the original was a GS/OS application).
Built on Windows. The README has the game and the layout.

## Where it came from

- `../Elevators/Elavators` is the untouched disassembly: it builds the 1991
  files byte for byte, and has them in `original/` along with the
  disassembler (`scripts/disasm.py`). Leave it alone; changes go here.
- This copy differs from it in: "elevator" spelled right everywhere (the
  volume is /ELEVATORS), and the 1991 shareware
  price and the user's postal address and e-mail replaced by `*`, on the
  title screen and in `src/about.txt`. Don't put those back, and don't copy
  the 1991 files or Elavators' git history in here: they have the address.

## Building

- `src\build.bat` runs `scripts/build.py` (a small make, like the user's
  other IIGS projects): tiles PNG -> `build/tiles.bin`, ca65 (which includes
  the tiles), ld65, the disk, Crossrunner (`-ROM01`).
- The program is a ProDOS 8 system file: a flat binary at $2000 in bank 0
  (`link.cfg`), started in emulation mode. `BSS` ($0C00-$1FFF) isn't in the
  file and isn't cleared. Direct page: $80 up.
- It is `ELEVATOR.SYSTEM` on the disk: ProDOS names are 15 characters at
  most, and ELEVATORS.SYSTEM is 16.
- The disk: `disk/template_800k.po` is LittleMoreBrickout's template (boot
  blocks and ProDOS 8 2.4.2; its `scripts/makedisk.py` made it), renamed
  /ELEVATORS. ProDOS starts the first `*.SYSTEM` file. The title is up about
  15 seconds after starting Crossrunner (`--snap` waits 20).
- Tools: cc65 (`ca65`, `ld65`), AppleCommander `ac-windows`, Python 3 with
  Pillow, Crossrunner.

## How the game works

- Title: the text screen (bank $E0's text page, 40 columns, MouseText);
  `TEXTLINE` in `iigs.inc` writes those lines. Any key starts; `L` turns on
  the cheat (no deaths), Esc quits. Waiting for the key stirs the random seed.
- Play: Super Hi-Res 320 mode, drawn straight to bank $E1 (shadowing off).
  A screen of 16 x 16 tiles (`drawTile`: column, row, plus `offsetX` bytes
  and `offsetY` lines for things that move between cells). The man is ANDed
  on (`drawSprite`, which saves what was under him for `eraseSprite`).
- Each frame (`gameLoop`): `moveElevators` (6 of them, random speeds 0-3
  lines a frame, rerolled at the top and bottom; a hit is a box test),
  `readKeys` (Esc quits), `moveMan`, then a delay loop of
  `delay` counts. `delay` starts at $2328 and drops $400 a building: the
  speed depends on the CPU speed, there is no VBL sync.
- Score: floors climbed, two digits (`scoreTens`:`scoreOnes`), plus a high
  score kept while the program runs. After building 8 the game quits.
- Unused code left in: `setSeed`. Unused tiles: 11, 12 were
  meant to decorate the inside of the buildings, 13, 14 (aerial, chimney)
  their tops; 70 is black.
- The man runs in whole bytes (2 pixels a frame: `manX` is in bytes, and
  drawSprite copies whole bytes); he climbs and the elevators move by lines.

## Fixed since 1991

Keep to these; screens are the same as the 1991 code's, frame for frame:

- Native mode from the start until `quitProDOS`; `sep` / `rep` for 8-bit work,
  not `xce`. ROM and ProDOS (MLI) calls need emulation mode.
- No toolbox, and no files to load: the tiles are in the program.
- Soft switches are read and written 8 bits wide: 16 bits touches the next
  one too ($C023, $C02A, $C035, $C036).
- The video settings are saved at the start and put back by `quit`: border,
  text colors, NEWVIDEO, SHADOW, 80 columns, MouseText.
- Code that leaves `readKeys`, `moveMan` or `showGameOver` for good (`jmp
  nextMan`, `buildingDone`, Esc) does a `pla` first, to drop the return address.
- `clc` before the `adc`s that relied on carry being clear.

## Known problems in the 1991 code (not fixed yet)

- Elevators are drawn over the man, then his eraseSprite puts back an old
  background, which can cut into an elevator.

## Ideas for modernizing (not done yet)

Sync to the VBL instead of the delay loop; draw without flicker (the
elevators erase and redraw); a way back to the title instead of quitting;
sound (LittleMoreBrickout drives the Ensoniq directly); save the high score;
a win screen after building 8.

## Coding conventions

Follow the user's other ca65 IIGS projects (e.g. `../../LittleMoreBrickout`):
plain comments that say what and why, `.a16` / `.i16` after every width
change, and the build's small-make style. Commit only when asked; the user
writes the remote / pushes.
