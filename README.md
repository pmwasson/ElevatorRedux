# Elevator Redux

A remake of Elevators, a game for the Apple IIGS that I wrote in APW
assembler in 1990-91 (released as "Elavators", misspelled). It starts from
the 1991 program, disassembled into 65816 source for ca65 / ld65; the
untouched disassembly, which still builds the 1991 file byte for byte, is the
separate Elavators project.

## The game

Hold down the right or left arrow key to run along each floor of a building,
past the elevators; let go to stop. At the end of a floor the man climbs the
ladder to the next by himself. There are 8 buildings, each one faster, and three
men.

The elevators go from floor to floor and park at each one for a while. Its
lights are red while it is parked, and turn green shortly before it moves. They
are at its top if it goes up next, and at its bottom if it goes down. Don't touch one, even when it is parked.

A bell rings each time the next elevator in front of you stops at a floor.

With a joystick, push it left or right to run; a button does what any key does. It
is found by itself, also if you plug it in later, and the keyboard still works.

Any key starts the game from the title screen, where each game ends again; Esc quits at any time, and S turns
the sound off or on.

## Running it

`disk\elevators.po` is an 800K ProDOS 8 boot disk: it starts the game,
`ELEVATOR.SYSTEM`, by itself. To run it from another ProDOS disk, copy
`ELEVATOR.SYSTEM`; it is the whole game. It needs an Apple IIGS.

## Building

Run `src\build.bat` from the `src` folder. It runs `scripts\build.py`, which
converts the tiles, makes the sounds, assembles, links, builds the disk and boots it in Crossrunner (`--no-run` to skip that, `--snap` for a screenshot).
`python scripts\build.py --help` lists the options.

Requires: cc65, AppleCommander (`ac-windows`), Python 3 with Pillow,
Crossrunner.

## Layout

- `src`: `elevators.asm` (the game), `sound.asm` (the Ensoniq), `iigs.inc` (hardware, ROM and
  ProDOS 8), `link.cfg` and `build.bat`
- `images\tiles.png`: the 79 tiles, 16 x 16, indexed color, to edit in
  Aseprite (the tile numbers are in `scripts\tilesgen.py`)
- `scripts`: the build, `tilesgen.py`, and `sfxgen.py`, which synthesizes the
  sounds
- `disk`: the boot disk template and the built disk
- `build`: generated files (not in git)
