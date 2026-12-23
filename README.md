# Elevator Redux

A remake of my 1991 Apple IIGS game, in 65816 assembly: run through 8
buildings, past the elevators and whoever (or whatever) is riding in them.

| | |
| --- | --- |
| ![The title: the letters of ELEVATORS going up and down on nine shafts](images/screenshots/title.png) | ![Building 1: wooden walls, with business men in the elevators](images/screenshots/building1.png) |
| The title's letters are elevators too | It starts out normal enough |
| ![The man knocked out beside an elevator, stars circling his head](images/screenshots/knocked_out.png) | ![Building 5: brown brick, with an alien, a frog, a snake and a green strongman](images/screenshots/building5.png) |
| Don't touch the elevators | By building 5, something isn't right |
| ![Building 8: green walls with yellow circles, and strange objects for elevators](images/screenshots/building8.png) | ![The ending: the man cheers on a roof at sunset, under fireworks](images/screenshots/fireworks.png) |
| Building 8 | Made it! |

**[Download the disk](https://github.com/pmwasson/ElevatorRedux/raw/main/disk/elevators.po)**
(800K, for an Apple IIGS or an emulator)

## The game

Hold down the right or left arrow key to run along each floor of a building,
past the elevators; let go to stop. At the end of a floor the man climbs the
ladder to the next by himself. There are 8 buildings, each one faster, and
three men.

The elevators go from floor to floor and park at each one for a while. Their
lights tell you what they will do:

- **Red:** parked. **Green:** about to go, or moving.
- **At the top:** going up next. **At the bottom:** going down.

Don't touch one, even when it is parked. A bell rings each time the next
elevator in front of you stops at a floor.

| | Keyboard | Joystick |
| --- | --- | --- |
| Run | Left and right arrows | Left and right |
| Start, or go on | Any key | Button |
| Sound off or on | S | |
| Quit | Esc | |

The joystick is found by itself, also if you plug it in later.

## History

**1990-91.** I wrote the original in APW assembler on an Apple IIGS, and
released it as shareware in January 1991. It was called "Elavators": yes, I
misspelled it. Its instructions explained that once you start running, you
can't stop, and that "to wait for an elevator to go by you must alternate
running right and left quickly".

**2026.** 35 years later, with the help of Claude Code, the finished program was
disassembled back into source code, for the ca65 assembler, that builds the
1991 file again byte for byte. That was the starting point for this remake.
The commits here go from that source to the game as it is now.

What has changed:

| | 1991 | Now |
| --- | --- | --- |
| Runs on | GS/OS | ProDOS 8, from one file |
| Speed | A delay loop, so it depended on the computer | Synced to the screen, 60 times a second, without flicker |
| The man | Never stops running | Runs while you hold the key (or the joystick) |
| Elevators | A new random speed at the top and bottom, without warning | One speed in a building, stops at the floors, and lights to show what is next |
| Each building | The whole game runs faster | Faster elevators, shorter stops and less warning, but always possible |
| When hit | Squashed, with blood | Knocked out, with stars circling his head |
| Sound | None | Footsteps, bells, tunes and fireworks on the Ensoniq |
| Title | Text | The bouncing letters |
| After building 8 | The program quit | Fireworks |

The buildings, the walls and the passengers are still the ones I drew then, but in a
new order, from normal to crazy. The aerials, chimneys, pictures and vases are from
1991 too: I drew them for decoration, but the game never used them until now.

## Running it

`disk/elevators.po` is an 800K ProDOS 8 boot disk: it starts the game,
`ELEVATOR.SYSTEM`, by itself. To run it from another ProDOS disk, copy
`ELEVATOR.SYSTEM`; it is the whole game. It needs an Apple IIGS, or an emulator
of one; it was tested in Crossrunner.

## Building

Run `src\build.bat` from the `src` folder (on Windows). It runs
`scripts\build.py`, which converts the tiles, makes the sounds, assembles, links,
builds the disk and boots it in Crossrunner (`--no-run` to skip that, `--snap` for
a screenshot). `python scripts\build.py --help` lists the options.

Requires: cc65, AppleCommander (`ac-windows`), Python 3 with Pillow, and
Crossrunner to run it.

## Layout

- `src`: `elevators.asm` (the game), `sound.asm` (the Ensoniq), `iigs.inc`
  (hardware, ROM and ProDOS 8), `link.cfg` and `build.bat`
- `images`: `tiles.png`, the 90 tiles, 16 x 16, indexed color, to edit in
  Aseprite (the tile numbers are in `scripts/tilesgen.py`), and the screenshots
- `scripts`: the build, `tilesgen.py`, and `sfxgen.py`, which synthesizes the
  sounds
- `disk`: the boot disk template and the built disk
- `build`: generated files (not in git)
- `CLAUDE.md`: notes for Claude Code, on how the game works

## License

MIT: see [LICENSE](LICENSE). ProDOS 8, on the disk images, isn't mine, and isn't
covered by it.
