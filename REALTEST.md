# SlopLoad: real hardware tests

Everything here passed in VICE. What VICE can't show is a real
datasette: its motor speeding up and running down, its heads, its
wow and flutter. Nor can it run an Ultimate's turbo. These tests cover
those, roughly in order of how much they matter. Use a tape you don't
mind writing over, wound past its clear leader.

## The files

| file | what |
|---|---|
| `slopload-test.d64` | SlopLoad 64 (`SLOPLOAD64`), the TAP writer (`TAPWRITER`), PETSCII-LM and SID-SLM (`PETSCII-LM`, `SID-SLM`), the demo modules, screens and tunes (`FLAPPY-LOAD.LM`, `CROSSY-LOAD.LM`, `OZGOLD.LM`, `PETSCII.LM`, `DEMO.PET`, `SLOPLOAD.SLM`, `ENIGMA.SLM`, and `SLOPLOAD.SID`, `ENIGMA.SID` for SID-SLM), and three test programs: `TEST6K`, `TEST14K` and `TEST63K` (6, 14 and 63 KB) |
| `slopload-test.d81` | the same, plus `CROSSY14K.TAP` and `SIDE.TAP` for the TAP writer |
| `crossy14k.tap` | TEST14K with Crossy-Load at speed 0, from the PC tool |
| `side.tap` | a tape side from the PC tool: TEST6K, then TEST14K |
| `battleroyale-crossy.tap` | Battle Royale with Crossy-Load and the SlopLoad tune, from the PC tool |
| `battleroyale.d81` | SlopLoad 64, the TAP writer, the demo modules and tunes, the game (`BATTLEROYALE`), that tape (`BATTLEROYALE.TAP`) and its loading picture (`LOADING.KOA`) |

A test program, once loaded and started, checks every byte of itself and
shows **PASS** on a green border, or **FAIL** on a red one. With
Crossy-Load, the status line says when the program is in; SPACE starts it.

## The tests

**1. SlopLoad 64 to a cassette, a block at a time** (the main one: the
motor stops between blocks). A C64 with no REU (on an Ultimate: its REU
off), `slopload-test.d64` in drive 8.

    LOAD"SLOPLOAD64",8
    RUN

SlopLoad 64 shows its menu: press a line's number to set it (and any
key after its questions, for the menu again). First **@** (the disk):
8, then `$`: the disk's directory, as BASIC lists it; `I`: `00, OK,00,00`;
RETURN alone, a key. **1** (program): 8,
`TEST14K`. **4** (module): 8, then the number of
`CROSSY-LOAD.LM` from the list. **5** (music): 8, `SLOPLOAD.SLM`. **9**
(write to): 1 (cassette). Then RETURN, and RECORD and PLAY. It takes a
few minutes: the motor stops while each block is read from the disk.
Then rewind, reset, `LOAD` (or SHIFT+RUN/STOP), play Crossy-Load until it
says the program is in, SPACE: PASS?

**1a. SID-SLM, then the same with its tune:** `slopload-test.d64` in
drive 8.

    LOAD"SID-SLM",8
    RUN

8, `SLOPLOAD.SID`. It tries the tune out, counting to 3,000 (about two
minutes), then says `PLAYS ONCE A FRAME`, `LONGEST PLAY CALL: 2253
CYCLES`, `ZERO PAGE: $70-$7F`, `WORKSPACE: NONE`. The .slm's name: `TUNE`
(it adds `.SLM`). Q, then test 1 again with **5** `TUNE.SLM`: PASS, and
the same music?

**2. The same in one go, in colour** (an Ultimate with its REU on, or a
C64 with a 1750 or bigger): the machine under the title should end with
the REU's size (`512 KB REU`; from 1 MB on in MB: an Ultimate's 16 MB
REU says `16 MB REU`), and after **9** (1, cassette) it asks "in one go": Y, and line
9 says so. Then **0** (colours): 6 (fire), and **2** (name): CLR/HOME
with SHIFT, CTRL+2 (white), then `TEST`. No motor stops this time. Load
it back as in 1: the screen should clear at FOUND, TEST in white, and
the border's lines red, orange and yellow as it loads.

**3. A big program, a block at a time:** as in 1, with `TEST63K` and
**3** (show): 0 (nothing). 16 blocks, some of them under the I/O area at
$D000. Load it back: it starts by itself: PASS?

**4. A .tap file, then the TAP writer:** `slopload-test.d81` in a drive
that can hold it (a 1581, an SD2IEC, the Ultimate's 1581). In SlopLoad
64: **1** `TEST14K`, **4** `FLAPPY-LOAD.LM`, **5** `ENIGMA.SLM`, then
**9**: 2 (.tap file) on that drive. Then, with an REU:

    LOAD"TAPWRITER",8
    RUN

The .tap's drive, its name (`TEST14K.TAP`), RECORD and PLAY. Load the
cassette back: PASS?

**5. The TAP writer with the PC's tape:** as in 4, with `CROSSY14K.TAP`
from the .d81. Load it back: PASS?

**6. A tape side:** the TAP writer with `SIDE.TAP`. Load it: TEST6K starts
by itself (PASS). Reset, `LOAD` again: TEST14K (PASS)?

**7. A real game with Crossy-Load:** `battleroyale.d81`. With the TAP
writer, `BATTLEROYALE.TAP` to a cassette; and with SlopLoad 64 (no REU, a
block at a time): **1** `BATTLEROYALE`, **4** `CROSSY-LOAD.LM`, **5**
`SLOPLOAD.SLM`, **9** cassette. Load each back: Crossy-Load with music while it
loads (148 blocks while the module runs, about two minutes), SPACE once it
says so, and Battle Royale's title picture. While you play: every car,
log and train keeps moving, the hen only dies when she visibly meets a
car, a train or the water, and nothing flickers. (The kit before
2026-10-25 had a Crossy-Load whose middle lanes froze: this one is
fixed, with eight lanes instead of ten.)

**8. A picture and music:** `battleroyale.d81`, SlopLoad 64: **1**
`BATTLEROYALE`, **6** `LOADING.KOA`, **5** `ENIGMA.SLM` (the show
becomes 3, a picture and music), **9** cassette. Load it back: the
Battle Royale picture with the tune while it loads, then the game's
title by itself.

**9. Accelerators, if you have them:** test 1 again on an Ultimate with
Turbo Control set to "U64 Turbo Registers" (the pauses between blocks
should be shorter), and on a C128 in C64 mode. A SuperCPU only makes .tap
files (test 4's first half).

**10. DECK-CHECK** (on the tools disk, `slopload64-tools.d64`, and the .d81):
which speed this deck can take, found on the C64 alone. A cassette you
can write over, wound past its clear leader.

    LOAD"DECK-CHECK",8
    RUN

**1** (write): RECORD and PLAY when asked; a minute and a half, the
screen off. Rewind. **2** (read): PLAY when asked; the border shows the
pulses, and it ends by itself after the last set. It should say **SETS
READ 19 OF 19**, the tape's speed within a few tenths of 100%, wow and
flutter, and two speeds. `1` there lists every set: its margin (in
cycles) should grow down the list. Then master test 1's tape at the
speed it names for a module and load it; and again two speeds faster,
which should be where errors begin. **4** (check) with test 1's
cassette, rewound: every block OK, ITS END READ. **3** (watch) with a
commercially duplicated original, from its start: over its leader the
picture should be one narrow peak a few columns wide, the pulse near
370 cycles; over its data, the commonest pulse with the others counted
apart. (Only look: turning the head's screw is for a deck you mean to
align.)

The speed it names holds for tapes written and loaded on this deck: a
tape written and read on one deck carries that head's tilt both ways,
so the test tape says nothing of the head's alignment. A tape meant for
other people's decks should be written on a deck first aligned to a
commercially duplicated original.

What VICE can't show and this test does: how the numbers move from one
run to the next on the same cassette (read it three times), and whether
the speed it names is the one that loads on this deck. On a C128 in C64 mode and an
Ultimate the same; a SuperCPU is refused.

**11. The alignment section** (`masters/align-demo.tap`, made on the PC
with `-align 30`; write it with the TAP writer). LOAD. After the KERNAL's
part and a short load, **ALIGN** should show four peaks and a MARGIN.
What VICE can't show: what a real deck's margin is (the emulator's is 91
to 92), whether the four peaks stand apart, and what the head's screw
does to them: an eighth of a turn each way and back, watching the bar
and the BEST mark. When the signal ends the C64 should come up as if
switched on, type LOAD by itself, and load the program (Chute-Load on
the way). Stop the deck during the signal: PRESS PLAY ON TAPE.

**12. SlopLoad 64's time count:** as test 1 with a game module, and at
the question of the number by its loading bar, **3**. It reads the
program once more first (a row of dots). Loading the tape, the status
line should count minutes and seconds down to 0:00 as the program
comes in, near enough to a watch.

**13. The TAP reader** (the tools disk, `slopload64-tools.d64`, and the .d81;
an REU, and a drive with room: a 1581 or an SD2IEC). `LOAD"TAPREADER",8`,
RUN, PLAY with test 1's cassette in, STOP on the deck at its end. It
should say about how long the tape was; give it a drive and a name.
The file it writes is the one worth sending back (see below), and the
TAP writer should write it to another cassette that loads.

**14. A game's later files** needs a game that calls the level loader
(`-levels`): there is none among the test files yet. `tests/levelcheck.py`
has a small one in its source.

**15. The screen on while it loads** (`-screenon`: a tape or a .tap
made on the PC with it, a module on it, at speed 0). From the moment the
C64's own loader hands over: a black screen in a black border, the lines
in the border alone; then the module; after it the black screen and the
lines again until the program starts. Worth watching for: a flash of
colour inside the black screen at any moment, the lines crossing it, a
picture cut off part way down. And whether it loads: the first four
seconds (the loader itself) have a little less margin with the screen on
than without, so a deck that only just reads speed 0 would fail here
first, with a red border before the module ever shows.

## What to send back

For each test: PASS or FAIL, any **TAPE ERROR** on the status line (or a
red border with the screen off), anything that looked wrong, and roughly
how long the writing took. For test 10: both of DECK-CHECK's screens
(a photo will do) from each read, and which speeds then loaded.

For test 11: the margin it shows, and whether the screw moved it.

If you can dump a cassette back to a .tap (TAPuino, DC2N, an Ultimate's
tape capture, or test 13's TAP reader), the dump of test 1's cassette is the most useful thing of
all: `python3 tools/seamcheck.py dump.tap` shows how your deck took each
motor stop, and the dumps show how close to the tool's timing the pulses
came back.
