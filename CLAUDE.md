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
- "Elevator" is spelled right here (the volume is /ELEVATORS). The 1991 title
  screen and about.txt, with the shareware price and the user's postal address
  and e-mail, are gone: don't put those back, and don't copy the 1991 files or
  Elavators' git history in here, as they have the address.

## Building

- `src\build.bat` runs `scripts/build.py` (a small make, like the user's
  other IIGS projects): tiles PNG -> `build/tiles.bin`, sounds (`sfxgen.py`)
  -> `build/sounds.bin`, ca65 (which includes both), ld65, the disk, Crossrunner (`-ROM01`).
- The program is a ProDOS 8 system file: a flat binary at $2000 in bank 0
  (`link.cfg`), started in emulation mode. `BSS` ($0C00-$1FFF) isn't in the
  file and isn't cleared. Direct page: $80 up.
- It is `ELEVATOR.SYSTEM` on the disk: ProDOS names are 15 characters at
  most, and ELEVATORS.SYSTEM is 16.
- The disk: `disk/template_800k.po` is LittleMoreBrickout's template (boot
  blocks and ProDOS 8 2.4.2; its `scripts/makedisk.py` made it), renamed
  /ELEVATORS. ProDOS starts the first `*.SYSTEM` file. The title is up about
  19 seconds after starting Crossrunner (`--snap` waits 23).
- Tools: cc65 (`ca65`, `ld65`), AppleCommander `ac-windows`, Python 3 with
  Pillow, Crossrunner.

## How the game works

- Title: the letters of ELEVATORS on 9 shafts, bouncing. They start in line in
  the middle, each at a speed (1/2, 1 or 2 lines a refresh) and in a direction
  picked at random by `pickSpeeds`, once: the user doesn't want them to change
  after that. The speeds are multiples of the slowest, so they are all in line
  again every 320 moves, and wait there for a beat (`LETTER_PAUSE`) with a chime,
  a random chord of 2 notes (`titleChord`; the second is SOUND_CHIME2, another
  oscillator on the same sample).
  They are elevators too: entries after the game's 6
  in `elevators` (`LETTERS`), drawn by `drawElevators`. Any key starts; `L`
  turns on the cheat (no deaths) for that game, Esc quits. Every game ends here
  again, after the end screen (`title`).
- The random seed: `stirSeed` (the clock and the beam's place) at the start, and
  the title stirs it while it waits for the key.
- Game over is the only text screen (bank $E0's text page, 40 columns,
  MouseText; `TEXTLINE` in `iigs.inc` writes the lines).
- Play: Super Hi-Res 320 mode, drawn straight to bank $E1 (shadowing off), on
  a screen of 16 x 16 tiles (`drawTile`: column, row).
- `gameLoop` runs once a refresh (60 a second): `moveElevators`, `readKeys`,
  `moveMan`, `checkHit` only change variables, then `waitVBL` and `drawScene`.
- Positions are 8.8 fixed point in a word: the pixel or line is the high byte
  (`xba`). They are unsigned: `bcc` / `bcs`, not `bmi` / `bpl`. Something that
  gets to its place or past it is put exactly there.
- Controls: the man runs while an arrow key is held (bit 7 of `KBDSTRB`, read:
  a key is down), and climbs by himself. Esc quits.
- Joystick: like HalfByteHero, looked at only twice while drawing, for left, middle
  or right (`stickTaps`): `drawElevators` starts its timer, and looks after 1 and 3
  elevators, 10-12 and 29-35 lines later (the middle is about 23, the right 44).
  Changing how elevators are drawn can move these. Timer still running a refresh
  later = no joystick (`stickFound`), checked every time. A new press of a button
  (`checkButton`) is like a key. An arrow key goes before the joystick.
- Elevators: all at one speed in a building (it never changes), from floor to
  floor, parked at each for a random time. The lamps, 2 x 2 pixels in
  both top corners of the tile if it goes up (next), both bottom corners if down
  (so keep the art out of all four; it turns around when it parks), are red while
  parked and green from `greenTime` before it goes until it parks again.
  Touching one kills, parked or not. The player has to be able to trust
  these rules: the 1991 elevators changed speed at random at the top and bottom,
  which the user found unfair, as no skill helped.
- Difficulty: `manSpeeds`, `elevatorSpeeds`, `parkTimes`, `greenTimes`, a value for
  each building. Fair means: greenTime + the time to get to him from the next
  floor is more than he needs to run past, with time to react.
- `drawScene` takes the man off (`spriteBack`), draws the elevators with the
  lines of shaft they leave (`elevatorDrawn`: where each was), then the man on
  top (`saveBack`, then `drawMasked`: ANDed on; or `drawDead`: the
  knocked-out man, where color 1 is see-through). It has to finish before the beam
  gets to line 32, 94 lines after line 200: it takes 78 at worst. The status is
  drawn after that, only when it changes.
- The drawing loops are unrolled, with the direct page on the tile and the data
  bank at $E1: no variables in there without `f:`.
- Sound (`sound.asm`, a cut-down copy of LittleMoreBrickout's driver): the Ensoniq
  directly, no interrupts, and mono only: the user never wants stereo. The game
  notes what to play (`SOUND`, `startTune`) and `updateSound` starts it after
  `drawScene`, as drawing can't wait. An oscillator for each sound; tunes are
  notes on SOUND_CHIME, one tune at a time. Only one
  elevator has a bell, as it stops at a floor: the one he has to pass next
  (`findNext`). Bells for all those nearby were too many to tell apart. S turns the sound
  off or on. The samples are synthesized by `scripts/sfxgen.py`, bigger ones
  first. Claude can't hear them: the user judges how they sound.
- Score: floors climbed, two digits (`scoreTens`:`scoreOnes`), plus a high
  score kept while the program runs. After building 8
  comes `showWin`, then the end screen says "You Won!!" instead of "Game Over" (`won`).
- The win screen (`showWin`): the man hops on the roof under YOU WON! and
  fireworks. The sky is color 1, different in each of the 16 palettes (12 lines
  each; `clearScreen` puts palette 0 back). 3 rockets of 16 stars; each star keeps
  the screen under it, and they come off in the opposite order. Drawing takes up to
  64 lines, and everything about 240 of the 262: no room for more stars.
- The buildings go from normal to crazy (the user's order): business men and
  tiny men in turn (1-4), then monsters and strange objects (5-8), so never the same
  passengers twice in a row; green and yellow walls last. The roof of
  the win screen is red brick, whatever the last building is (the user's choice).
- Decorations: `decorate` puts 3-10 in each building (1 to 4 on the
  roof, at least 2 inside), picked at random when it is
  drawn: pictures and vases (tiles 11, 12) on the floors between the shafts,
  aerials and chimneys (13, 14) on the roof. Never in a shaft: the elevators
  leave plain shaft behind. They cost nothing while playing.
- Unused code left in: `setSeed`. Unused tiles: 10 is blank, 70 is black. 71-78 are the title's letters, 83-87 more of them for YOU WON!, 88-89 the man cheering.
- The man's running tiles (0-3) have a copy a pixel to the right for odd
  positions, made at the start (`shiftMan`): their last column has to stay
  empty. The knocked-out man is drawn on even pixels: 4 frames
  (tiles 79-82) of 3 stars circling his head, picked by `dyingTime`, and flipped
  copies (`makeDeadMan`) for when he ran left: he falls back. The user asked
  for him, as in an old cartoon, to replace a squashed, bloody one: don't bring
  that back.

## Fixed since 1991

Keep to these:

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
- Synced to the vertical blank, no flicker, and the man no longer cuts into the
  elevators.

## Ideas for modernizing (not done yet)

Memory: about 2.3K is left below $BF00. To get more, load the sounds (18K of samples,
only needed until they are in the Ensoniq's RAM) from a file. Not saving the high
score to disk: the user doesn't want it, as scores don't vary much.

## Coding conventions

Follow the user's other ca65 IIGS projects (e.g. `../../LittleMoreBrickout`):
plain comments that say what and why, `.a16` / `.i16` after every width
change, and the build's small-make style. Commit finished, tested work
without asking (the user said so in December 2026); the user writes the remote /
pushes.
