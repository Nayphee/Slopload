# SlopLoad

A C64 tape mastering system: give it a program (`.prg`), get back an
autobooting `.tap` with a fast loader and a game to play while the program
loads. Or a `.wav` or `.mp3` of the same tape, for a CD, an MP3 player or a
PC.

SlopLoad is the loader. Add a game and the tape takes the game's name: with
the Flappy Bird-style game it is **Flappy-Load**, with the Crossy Road-style
one **Crossy-Load**, the way Mastertronic's loader with Space Invaders was
Invade-a-Load. A game is a module: whatever runs while the program loads.
A loading screen is one too, and others can be dropped in.

How it works, what was taken from Invade-a-Load, slushload and Gyrospeed,
and the tape format: [DESIGN.md](DESIGN.md).

No PC? **SlopLoad 64** masters the same tapes on a C64 itself, straight to
a cassette or to a .tap file: see [SlopLoad 64](#slopload-64-mastering-on-a-c64).
Many programs on one cassette: see [Tape sides](#tape-sides-many-programs-on-a-cassette).

## Quick start

From the release candidate (`slopload-1.0-rc30.zip`, unpacked anywhere) everything is
built already: go straight to mastering. You need Python 3.8 or later;
MP3 output also needs GStreamer (`gst-launch-1.0`). The C64 side is on
three 1541 disks, `build/slopload64-tools.d64`, `-docs.d64` and
`-assets.d64`, or all on `build/slopload64.d81`. What's new in each release:
[CHANGES.md](CHANGES.md).

From the sources:

```bash
python3 tools/build.py
```
Builds stage 1, the core and the modules into `build/`
(`python3 tools/c64build.py` then makes SlopLoad 64 and its disks, with
VICE's `c1541`).

```bash
python3 tools/slopload.py mygame.prg mygame.tap -filename "MY GAME"
```
Masters a tape: `LOAD` (or SHIFT+RUN/STOP) loads it, the screen off and
the border striped (the fastest way), and the program runs.

The PC tool replaces an existing tape file only after the new file passes
its checks. With `-tapeside` this applies to each side separately. For
`-calibrate`, choose a filename ending in `.tap`, `.wav` or `.mp3`. A
file that is there keeps its permissions, and a link given as the tape
stays a link: the file it points to gets the tape. A file that is
write-protected is left as it is, and the tool says so: allow writing
to it, or give another name. A pipe or a device given as the name is
written into, not replaced by a file.
The tool follows directory links before resolving `..` and refuses
circular links. A master cannot overwrite its input PRG or other input
files named on the command line. This protection also covers each
module's `.parts.json` and the PRGs listed in it, and SlopLoad's own
files. The release builder and installed tools share the file list in
`tools/releasefiles.py`, so even a missing or incomplete `MANIFEST.txt`
leaves the bundled files protected. In the source tree this also covers
the tools and tests. None of them is written over by any
tool here, whatever it is named as: a tape, a deck's profile, a module,
through a link or not (`would overwrite README.md, a file of SlopLoad's
own`). The build makes them again (`tools/build.py`,
`tools/c64build.py`). A file of yours in SlopLoad's folder is yours: a
tool writes it as asked. Three places are not for your files, because
the list takes them whole: a file put straight into `src/` (an `.asm` or
a `.py`), `c64/` (an `.asm` or a `.bas`) or a bundled module's folder
(`modules/flappy/`) is taken for one of SlopLoad's own once it is there.
A module of your own goes in a folder of its own, `modules/NAME/`.
`slopload.py` has a second rule there, by the
ending, for what the list doesn't hold: a tape or a deck's profile is
not written over a file in SlopLoad's folder that ends as a program, a
module, a tune, a source or a disk does, and a link that leads to a
file there is refused unless that file ends as the name given does (a
tape's name linked to a `.prg` there is; one linked to a `.tap` there
is written).
A multi-side job checks for these conflicts and duplicate destinations
and makes a temporary directory in each output folder before it makes
the first side. The set is put in place together: if a side can't be,
the sides before it are put back as they were (below, [Tape
sides](#tape-sides-many-programs-on-a-cassette)).

The smaller tools (`tools/asm6502.py`, `audio.py`, `bastok.py`,
`c64model.py`, `deckmodel.py`, `petscii.py`, `picturelm.py`, `prglm.py`,
`sidfile.py`, `sidreloc.py`, `sidstrip.py`, `tmpsrc.py`) ask the same of
their files before they
start, and put a file in the place of one that is there only when it is
whole, so a disk that fills costs nothing. None writes over a file it
reads: the file itself is asked, so a
link to it and a second name for it are refused too. That holds for the
files named on the command line, asked before the work, and for every
other file the run reads: a module's own program
(`build/modules/petscii.prg` for `petscii.py`), a source the show module
is assembled from (`src/abi.asm` for `c64model.py` and `picturelm.py`),
a table of the build's, `VERSION`, the tools' own programs. The run is
watched for these, so no list of them has to be kept: the output is
refused when it is opened, before anything is written to it (`would
overwrite src/abi.asm, a file this run reads`). `tools/inlay.py` and
`tools/speedtest.py` also check all their output names together. Give
each output a separate file. Which files a run reads depends on what it is
asked to make, so the same holds for every file of SlopLoad's own
(above), read by the run or not: `c64model.py` reads `src/abi.asm` for a
module with a tune and not for a plain tape, and makes neither tape
there. A file one can't
read or write (a folder that isn't there, a folder named as the file, a
write-protected file) is said in a line. They write into the file
named, as they always did. Give `asm6502.py` separate files for the PRG
(`-o`) and VICE labels (`--vice-labels`). With `c64model.py`, a module
name such as `flappy` protects the corresponding `build/modules/flappy.lm`
from replacement. The `-start` address is hexadecimal, 0000 to FFFF;
`-speed` is -12 to 13, as on SlopLoad 64, and `-then` goes with a module.

A damaged file is said in a line too. A `.slm` cut short, or with a
field no `.slm` holds (no time between its play calls, a byte to move
that lies past its tune), is refused by `slopload.py` and `c64model.py`
when it is read. A `.sid` whose header gives more than 256 songs, or
puts its data inside the header, is not a SID file to any of the tools.
A tune that is no longer code is refused where it has to be run: by
`sidstrip.py`, `sidfile.py` and `sidreloc.py`, and by the master when it
reads or moves a prepared tune (`it doesn't run in the simulator`). One
that runs into a BRK counts as crashed. A `.slm` holds no check of its
bytes. On the PC a damaged one is played (Your own music, below), so it
is refused if it crashes or stores where it mustn't; one that only
sounds wrong is not told. SlopLoad 64 can't play it first: it checks the
fields alone. `-analyse` measures a capture that has pulses of no length
or far too long in it, or says it found no calibration sections.

The tool has no modules or tunes of its own: a module (a game to play
while it loads, a loading screen) is a `.lm` file and a tune a `.sid`
(or a `.slm`, or a music editor's PRG tune), given by their paths, yours or the demos that come with
SlopLoad: the modules in `build/modules/` (`flappy.lm`, `crossy.lm`,
`squeeze.lm`, `rubble.lm`, `bounce.lm`, `chute.lm`, `mix.lm`, `ozgold.lm`, `petscii.lm`, `template.lm`) and the tunes in
`music/build/` (`enigma.sid`, `slopload.sid`, `ozgold.sid`).

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module build/modules/flappy.lm -sid music/build/enigma.sid
```
After the KERNAL finds the file, Enigma Street starts, the screen still
off and the border striped while the game loads; then Flappy-Load
starts with a loading bar under it, the tune playing on. When the
program is in, the tune fades out (about 2.6 seconds, the game playing
on) and the program starts, a game in progress too: nothing waits for
the player unless the tape was mastered with `-wait` or `-waitgame`.
With `-wait` the status line says **LOADED! PRESS SPACE TO START THE
GAME** and the player plays on, game after game: only SPACE starts the
program. With `-waitgame` the end of a game (the bird crashing) starts
it.

Controls: fire on the joystick in port 2 to flap. S turns the music on and
off.

`-module build/modules/crossy.lm` gives **Crossy-Load** instead: hop a white hen up an
endless run of lanes (grass, roads, rivers with logs to ride, railways
with trains). Fire hops one lane forward; left and right on the
joystick walk her sideways (on the ground or mid-hop, two columns short
of each edge), so she can step out of a car's way or along a log. The
screen creeps up by itself,
faster as the score grows, and a hen it catches at the bottom is shoved
forward into whatever is in front of her: traffic, or the river if no log
is there. Carried off the edge on a log, she's swept away. Two rivers
side by side always flow opposite ways, so their logs keep coming into
line. When she dies, everything stops where it is. The same rules
for starting the program: at once when it's in; with `-wait`, on SPACE;
with `-waitgame`, when the hen dies.

`-module build/modules/squeeze.lm` gives **Squeeze-Load**: a rocket at
the foot of a mine shaft, and steel girders falling down it, each with a
gap. Left and right on the joystick in port 2 slip the rocket through
(fire starts a round). A point for every girder passed; every five the
fall speeds up, the gaps narrow and the girders change colour. Touch one
and the round is over, everything stopped where it was; the best score
stays while the tape loads. Once the program is in it starts, a round in
progress too; with `-wait`, on SPACE; with `-waitgame`, when a round
ends. It makes sound effects only, on voice 3: give it a tune with
`-sid` (the demo tunes are in SlopLoad's own player, which leaves voice
3 to the effects; any other tune has all three voices, and then no
effects).
On SlopLoad 64 it is `squeeze-load.lm` on the tool's disk: pick it as
the module.

`-module build/modules/rubble.lm` gives **Rubble-Load**: the old town is
coming down, and you fly the demolition plane. It crosses the screen
over sixteen blocks of flats and offices, back and forth, a row lower at
each turn. Fire on the joystick in port 2 drops a charge from under it
(one at a time), and the block it lands on loses its top storey. Flatten
every block and the plane glides down and lands on the street, for a
bonus and the next town: taller blocks, a faster plane, another sky. Fly
into a block and the game is over (fire starts the next). The best
score stays while the tape loads. Once the program is in it starts, a
game in progress too; with `-wait`, on SPACE; with `-waitgame`, when a
game ends. Like
Squeeze-Load it makes sound effects only, on voice 3, beside a tune
given with `-sid`. On SlopLoad 64 it is `rubble-load.lm` on the tool's
disk.

`-module build/modules/bounce.lm` gives **Bounce-Load**: a wall of
bricks to knock down with a ball, bounced off a bat at the foot of the
field. Left and right on the joystick in port 2 move the bat; fire
serves the ball (or it goes by itself after three seconds). Where the
ball meets the bat sets its angle: the middle sends it up steeply, the
ends off to the side. Some bricks take two hits, cracking at the first.
Clear the wall and the next is built, eight walls in turn, the ball a
little faster each time, and faster still the longer you keep it in
play. Lose the last of three balls and the game is over (fire starts the
next); the best score stays while the tape loads. Once the program is
in it starts, a game in progress too; with `-wait`, on SPACE; with
`-waitgame`, when a game ends. Sound effects only, on voice 3, beside a
tune given with
`-sid`. On SlopLoad 64 it is `bounce-load.lm` on the tool's disk.

`-module build/modules/chute.lm` gives **Chute-Load**: a plane crosses
the top of the sky, and fire on the joystick in port 2 jumps. He falls
free for a moment, then his canopy opens by itself: left and right steer
a little, up slows his fall, down sinks fast. The wind carries him: the arrows on the top
line show which way it blows and how hard (one to three, or a dash for
calm), the windsock and the clouds show it too, and it changes as he
comes down. The strongest wind is more than the steering can hold, so
the jump has to be made upwind. Gulls cross the sky in their own lanes,
and one touch tumbles him. Land on the target: its black mark scores
500, the rest of its middle 200, its outer cells 100; the grass costs a
man, and so does a gull. Three safe landings and the next level comes:
stronger winds that change more often, more and faster gulls, a faster
plane, a narrower pad, another sky. Three men a game (fire starts the
next); the best score stays while the tape loads. Once the program is in
it starts, a jump in progress too; with `-wait`, on SPACE; with
`-waitgame`, when a game ends. Sound effects only, on voice 3, beside a
tune given with `-sid`. On SlopLoad 64 it is `chute-load.lm`, on the
assets disk and the 1581 disk.

`-module build/modules/mix.lm` gives **Mix-Load**, not a game but a
mixing desk for the tune that plays while the tape loads (give one with
`-sid`). Seven faders: voices 1, 2 and 3, each straight out (DRY) or
through the filter (FLT); the filter's kind (OFF, LOW, BND for band,
HI); its cutoff and its resonance; the volume. The stick in port 2
works it: left and right choose a control, up and down turn it (hold
for more), fire puts it back as it was. Send a voice through the filter
and sweep the cutoff; switch the filter OFF and the voices sent to it
fall silent, which is how a voice is muted. Where the tune is in
SlopLoad's own player (the demo tunes are), voice 3 has a third place,
OFF, and the player leaves it out. Nothing changes until the stick is
first moved: until then the tune plays as its author had it. Any tune
can be mixed, since the desk's settings are written to the sound chip
straight after each of the tune's own steps; a tune that works its own
filter loses that to the desk once you take it. When the program is in,
the music fades as always and the desk lets go. It keeps `-wait` and
the counters (`-countdown`, `-timeleft`). On SlopLoad 64 it is
`mix-load.lm`, on the assets disk and the 1581 disk.

`-module build/modules/ozgold.lm` isn't a game: it is **OZ GOLD**, a loading screen in the
style of U.S. Gold's Novaload one, for Australians. The Australian flag
in PETSCII (the C64's own character set), OZ GOLD in U.S. Gold's own
block letters, ALL AUSTRALIAN SOFTWARE on green and gold, and BLOCKS TO
LOAD counting down to 000 as the program comes in. It is a PETSCII
screen (`modules/ozgold/ozgold.pet`) in PETSCII-Load, with the counter
in its box: what `tools/petscii.py` and PETSCII-LM make of that file
with the counter at row 24, column 24. Its medley (Advance Australia
Fair, Waltzing Matilda and Bound for Botany Bay) is a tune like any
other: add `-sid music/build/ozgold.sid` (S turns it off). Once the
program is in, BLOCKS TO LOAD stays at 000 while the music fades out,
about 2.6 seconds, as Novaload's did, and then the program starts (with
`-wait`, not before SPACE). A tape error turns its border red.

**A PETSCII screen of your own** shows the same way: give the file as
the module.

```bash
python3 tools/slopload.py prog.prg prog.tap -module myscreen.petmate
```

It's PETSCII-Load: your screen, music if you give a tune (`-sid FILE`;
S turns it off), and the border red during a tape error (pink, if your
screen's border is red).
Once the program is in, the counter stays at 000 while the music fades
out (about 2.6 seconds; with no music, 000 for 1.3 seconds), and then the
program starts. With `-nomotor` when part of the program loads after the
screen goes, it starts at once instead (the counter at 000 for a frame
first): the tape can't wait. Three things can go on it, as on
U.S. Gold's Novaload screens:

```bash
python3 tools/slopload.py prog.prg prog.tap -module myscreen.petmate \
    -scroll "WELCOME TO MY GAME ... " -scrollrow 24 -counter 22,25
```

- **A scrolling message** (`-scroll TEXT`): smooth, across one row
  (`-scrollrow`, 0-24, default 24), `-scrollspeed` 1-4 pixels a frame
  (default 2). It takes that row's colours from your screen, so a row
  painted in a rainbow in Petmate gives a rainbow scroller. The colours
  stay where they are while the message moves through them (colour
  memory doesn't scroll). `-scrollcolours HEX` sets them instead,
  whatever the screen has there (a row of spaces in Petmate hides its
  colours): a hex digit a column (the C64's colour numbers, 0-f) from
  column 1 on, repeated if shorter than the row's 39 (`7`: all yellow;
  `e3e1`: light blue, cyan, light blue, white by turns). Column 0 is
  always the background's: the message leaves the row there. The rows
  next to it are cleared (spaces) if anything is on them, and the tool
  says so: the scroller splits the screen, and while the loader runs
  the split can land a few lines late, so whatever is on those rows
  would shake. The note lists the rows that need nothing cleared. `{n}`
  in the text is screen code n (`{83}`: a heart).
- **A block counter** (`-counter ROW,COL`): three digits there, in the
  screen's colours, counting the program's disk blocks down to 000 as it
  loads (the ones that load while the screen shows: a program that
  reaches into the screen's memory loads that part after it, with the
  screen off). Draw `BLOCKS TO LOAD` (and a box, as U.S. Gold did) on the
  screen yourself, and leave the three cells for the digits.
- **More pages** (`-pages FILE,FILE...`): a game's instructions to read
  while it loads. The screen is page 1; the player turns to the next
  with the stick in port 2 (right or fire: the next, and from the last
  round to the first; left: the one before), or with `-pagetime N` the
  pages follow by themselves, N seconds each. A page is a whole PETSCII
  screen, so it can be text, a picture or both: each FILE is a screen
  (`.pet`, `.petmate`, `.c`) or a text file, which may be several pages:
  - **`.txt`**, plain text: each line wrapped at 38 columns, `# TITLE`
    a heading in white, a line starting with four spaces kept as it is
    in light blue, a line of three or more dashes a new page. Lower and
    upper case, on black. With more than one page the bottom row says
    which page it is. Rows 0 and 23 stay empty: a counter fits there
    (`-counter 0,36`).
  - **`.seq`**, a C64 text file as an editor on a C64 saves one: a line
    a row, its colour codes obeyed, RVS, a CLR or a 26th line a new
    page. PETSCII-LM on a C64 reads the same files the same way.
  The screen itself may be a text file: `-module instructions.txt` is a
  module of its pages. A new page is drawn from its top row down in five
  or six frames, each row written only while the beam is clear of it, so
  no row is ever shown half old and half new. All pages are in the first
  one's character set, border and background. About 4.5 KB of pages fit,
  packed: nine or so of text, fewer of pictures; the tool says how much
  is used. Not with a scrolling message (put it on a page) or a font of
  their own. `modules/petscii/pages.txt` is one to try:

  ```bash
  python3 tools/slopload.py prog.prg prog.tap -module modules/petscii/pages.txt -counter 0,36 -timeleft
  ```
- **Novaload's screech** (`-screech`): the noise Novaload made as it
  read its data. Its loader set voice 1 to a sawtooth at full volume and
  stored every byte it loaded into the voice's frequency too, so the
  pitch jumps with the data; zeros rumble, code and graphics screech.
  This does the same with the program's bytes as they load while the
  screen shows: the loader keeps a running sum of each block's bytes, and
  the module, checking it many times a byte in its waits for the next
  frame, takes each new byte from it (about 99% of them, measured; the
  odd two at once come out summed, which still screeches). During pilots
  the last pitch holds, as Novaload's did; once the program is in, it
  stops. With the counter, a screen of your own and `-stripes` to taste,
  it makes a Novaload-style tape. The screech has the SID, so a tune
  doesn't play beside it: with a second module (`-then`), the tune
  starts with that one (the tool cues it, as `-musicstart second`; on
  SlopLoad 64, choose 3 on the music line); with none, the tune plays
  only before the screen (the music first's player), and the screech
  cuts it off.

Draw the screen in
[Petmate](https://github.com/nurpax/petmate) (its own `.petmate` file,
the first screen in it, or `-module` with a `.pet` export) or Marq's
PETSCII editor (its `.c` file): 40 x 25 characters in the C64's own
upper case or lower case set, or in a font of your own. `-module
build/modules/petscii.lm` shows the demo screen (`modules/petscii/demo.pet`).
`modules/petscii/serial.pet` is a second one to try: a mock of the
screen a Novaload tape shows once its first program runs and the
screech begins (a black border, a dark grey screen, the tape's name in
white and `NOVALOAD` with a serial number at the bottom), with
`SLOPLOAD A000000` at the bottom and `1234567890123456` where the
name's 16 characters go; with `-screech` it is that start, sound and
all. For SlopLoad 64, make the screen into a
module: `python3 tools/petscii.py myscreen.petmate myscreen.lm` (or
PETSCII-LM on the C64, below); it takes the same `-scroll`,
`-scrollrow`, `-scrollspeed`, `-scrollcolours`, `-counter`, `-font` and
`-screech`.

**A font of your own.** A screen drawn in a font imported into Petmate
(a `.64c` file) brings the font with it in its `.petmate` file. For a
`.pet` export or a `.c` file, give the font as well:

```bash
python3 tools/slopload.py prog.prg prog.tap -module myscreen.pet -font myfont.64c
```

A `.64c` is read as Petmate reads one: a load address, then up to 2,048
bytes, 8 a character (a shorter file leaves the rest blank). The module
keeps only the characters it shows (the screen's, the message's, a
space with a message and the digits 0-9 with a counter), numbered
again from 0, so a font usually costs a few hundred bytes rather than
2 KB: up to 128 characters sit at $B800, just below the screen, and
more at $B000-$B7FF. A program reaching into them loads that part after
the screen goes, as for the screen's own memory. The tool says how many
it kept. The message's letters, its spaces and the counter's digits are
the font's characters at the C64's own places (A at 1, the space at 32,
0 at 48); `{n}` gives any other.

A program can be up to 250 disk blocks: $0801-$FFF9. The report says how
many blocks it is and how many load while the module runs; the rest (the
part that falls in the module's memory) loads after it.

## Options

An option that takes a value needs one: an empty value (`-sid ""`,
mostly a shell variable that isn't set) is refused, in every tool here.
1.0-rc16 and before took it for the option left out, and made the tape
without the tune. An option there isn't (`-sped 5`) is refused too. A name (`-filename`) and a message (`-scroll`) may be
blanks. A number is the digits you type, `$c000` or `0xc000` for a hex
one, with a sign before it where one has a meaning: `5_0`, `1e3` and the
digits of other scripts are refused, which Python would read as 50,
1000 and a number.

| option | default | |
|---|---|---|
| `-filename "NAME"` | the .prg's name | what the KERNAL shows when it finds the file |
| `-show MODE` | from `-module` and `-sid` | `module`, `none` or `music`, and seldom needed: with `-module` the module shows; without, a `-sid` tune plays alone with the screen off; with neither, nothing (below) |
| `-wait` | | once the program is in, it starts only on a key: with a picture, PRESS SPACE OR FIRE across its bottom row, and it starts on one; with a module, SPACE alone: a game plays on, game after game, OZ GOLD and PETSCII screens hold at 000 (below) |
| `-waitgame` | | with a game module: once the program is in, the player plays on to the end of the game, which starts the program (not with `-wait`) |
| `-also FILE,...` | | more files loaded with the program, each a `.prg` at its own load address: a game's code and its data, a BASIC program and the machine code it calls. One program on the tape; it starts as the first file says (below) |
| `-levels FILE,...` | | files the program loads later, itself: a game's levels. Each a `.prg`, after the program on the tape; with `-levelsat` (below) |
| `-levelsat ADDR` | | where the level loader goes: under 400 bytes of code that load with the program, for it to call |
| `-countdown` | | with a game module: its status line shows the blocks still to load, counting down to 000, in place of the percent (below) |
| `-timeleft` | | with a module that counts (a game's status line, a PETSCII screen with a counter): the time still to load in place of the blocks: minutes and seconds on a game's status line ("2:31"), the seconds on a screen's counter ("151"); 4:15 at most (below) |
| `-fade` | | kept for old command lines: every module's music fades out at the end now (below) |
| `-drawin` | | with a picture as the first module: it starts first, its bitmap cleared, and draws in as its colours, screen and bitmap load (about 5-8 seconds more at speed 0; below) |
| `-sprite FILE` | | with a picture: one or two loading sprites over it; `-spritepos X,Y`, `-spritecolours C,C,...`, `-spritespeed N`, `-spritemc A,B`, `-spriteexpand` (below) |
| `-module FILE\|none` | `none` | what shows while it loads, a file: a `.lm` (the demos: `build/modules/flappy.lm`, `crossy.lm`, `squeeze.lm`, `rubble.lm`, `bounce.lm`, `chute.lm`, `mix.lm`, `template.lm`, `ozgold.lm`, `petscii.lm`, `hello.lm`; your own: MODULES.md, LMGUIDE.md), a module's `.prg` with its `.parts.json` beside it, a PETSCII screen (`.petmate`, `.pet`, Marq's `.c`), or a picture (Koala, Art Studio, Doodle or any of PICTURE-LM's 16 formats: below), each made into its module there and then; `none`: no module |
| `-speed N` | 0 | -12 (the most margin) to 13: slushload's speed scale, and below it (below) |
| `-bootspeed N` | as `-speed` | the same for the loader's own parts, loaded with the screen off (itself, the modules, what loads after them). The program loads at `-speed`, with a module or with none |
| `-scroll TEXT` | | with a PETSCII screen: a scrolling message; `-scrollrow N` (default 24), `-scrollspeed N` (1-4, default 2), `-scrollcolours HEX` (its row's colours, a hex digit a column from column 1, repeated; default: the screen's) |
| `-counter ROW,COL` | | with a PETSCII screen: a block counter's three digits there |
| `-pages FILE,...` | | with a PETSCII screen: more pages after it, turned with the stick in port 2 while it loads (right or fire the next, left the one before): screens or text files (`.txt`, `.seq`); `-module` may be a text file itself. `-pagetime N`: each gives way to the next after N seconds (above) |
| `-font FONT.64c` | | with a PETSCII screen: drawn in a font of its own (a `.petmate` screen in an imported font brings it with it) |
| `-screen N` | 0 | with a PETSCII screen from a `.petmate` or `.c` file that holds several: which one (0 the first) |
| `-screech` | | with a PETSCII screen: Novaload's loading noise, each byte of the program as it loads played as the pitch of a sawtooth on voice 1 (below) |
| `-sid FILE` | | the music, a file: a `.sid`, a `.slm` from `tools/sidstrip.py`, or a PRG tune (any other file: a music editor's, such as DMC, EMS or Future Composer, its load address in its first two bytes) (the demos: `music/build/enigma.sid`, `slopload.sid`, `ozgold.sid`); without it, no music. See Your own music |
| `-song N` | the file's start song | which song of the SID file |
| `-init HHHH`, `-inita HH` | its load address, 00 | a PRG tune's init, in hex: `-init 1000 -inita 00` calls it as `LDA #$00 : JSR $1000` |
| `-play HHHH` | three past its load address | a PRG tune's play routine, in hex (`JSR $1003`) |
| `-calls N` | 1 | a PRG tune's play calls a frame, 1-8 (with a module, 1) |
| `-clock pal\|ntsc` | pal | the machine a PRG tune was made for: its tempo is kept on the other |
| `-stripes STYLE` | `rainbow` | the border stripes' colours while the screen is off, or an effect (`classic`, `thin`, `mixed`, `and:N`, `ora:N`, `eor:N`, `line:N`, each with `,B` its starting colour; below) |
| `-then FILE` | | a second module after the first: the first shows while the second's parts load, then the second while the program loads (a PETSCII screen, then a picture: below) |
| `-musicstart WHEN` | before | with a module and `-sid`: when the tune starts. `before`: first of all, before the modules load (SlopLoad's own player plays it, the screen off, while the module's parts load, then hands over: the tune plays through the whole load); `first`: with the first module; `second`: with a chain's second (`-then`; the first silent, its sound effects on). With no module the tune starts as soon as it's in |
| `-showstripes` | | the stripes on through the module (a picture too) or music (below) |
| `-cycle` | | the border's colour one on with every 256 bytes loaded, under an effect or one colour (below); with a module or music it keeps the stripes on through them (`-showstripes`) |
| `-screenon` | | the screen on and black while the loader's own parts load, so the stripes are in the border alone, not all over the picture (below); those parts load slower |
| `-start ADDR` | RUN | start with JMP ADDR instead (needed if the program isn't at $0801). Refused where the C64 would see a ROM or the I/O in the program's place: say `-status` too |
| `-status VAL` | $37 | $01 for `-start` (refused without it: a program started with RUN gets BASIC's own). $36 for a start in $A000-$BFFF, $35 for $E000 on (interrupts off then: the KERNAL is out), $34 for $D000-$DFFF |
| `-nomotor` | off | for players the C64 can't stop (CD, MP3, PC): 15 seconds of leader for the wait at FOUND, and more: see below |
| `-blocksize N` | 4096 | bytes per block; a tape error costs rewinding about one block |
| `-leader N` | 27136 | KERNAL leader pulses (the standard 10 seconds); 2000 to 1000000 |
| `-align SECONDS` | | an alignment section first on the tape, 10 to 600 seconds: a picture of the tape's own pulses as the player's deck reads them, to set the head's screw by (see "Real cassettes") |
| `-precomp FILE` | | pulses written against a measured deck (see below) |
| `-hires` | | exact cycle counts in the .tap |
| `-rate N` | 44100 | sample rate of a .wav or .mp3 |
| `-bitrate N` | 320 | MP3 bitrate (kbit/s, constant) |
| `-invert` | | the sound's polarity swapped |
| `-info FILE` | | decode a SlopLoad .tap, .wav or .mp3 and list each program with its own blocks; a damaged or part dump too, with what is damaged (see "CD, MP3 and PC playback") |
| `-version` | | which SlopLoad this is |

### What shows while loading

| given | the C64 shows | Battle Royale, speed 0 |
|---|---|---|
| nothing | border stripes, screen off: the fastest | 75 s |
| `-sid FILE` | music, screen off (the border lightens as it loads) | 81 s |
| `-module FILE.koa` | a Koala picture | 115 s |
| `-module FILE.koa -sid FILE` | the picture and music | 121 s |
| `-module FILE.koa -drawin` | the picture, drawn in as it loads | 121 s |
| `-module build/modules/flappy.lm -sid ...` | Flappy-Load, with Enigma Street | 115 s |
| `-module build/modules/crossy.lm -sid ...` | Crossy-Load, with the SlopLoad tune | 120 s |

From PLAY to the program running, with the 18-second KERNAL boot. The
screen being on is what costs: the VIC's bad lines delay the loader, so
with a picture or a module each pulse needs more margin. Music alone keeps
the screen off and loads nearly as fast as `none`. With a picture or
music, the program starts by itself once it's in; with the game too, a
game in progress or not (with `-wait`, SPACE starts it instead; with
`-waitgame`, the bird's crash). A tape error shows as a red border,
pink where the border is red already (a PETSCII screen with a red
border, `-stripes 2`), or as TAPE ERROR on a game's status line.

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module loading.koa -sid music/build/slopload.sid
```

For a picture to try, `pictures/slopload.koa` is SLOPLOAD in rainbow
letters (drawn by `pictures/mkslopload.py`); it is on SlopLoad 64's
disks too.

**A picture is a module.** `-module` takes a picture file and makes it
the picture module there and then: the module PICTURE-LM writes on a
C64 (below), with the picture placed in the VIC bank that leaves most of
the program loading while it shows. It takes every format PICTURE-LM
does, told apart by size and load address: Koala and its kind, Advanced
Art Studio and ten more in multicolour; Art Studio, Doodle and two more
in hires. A hires picture has no colours for colour RAM, so it is a
thousand bytes shorter on tape than a Koala picture. (Up to 0.12.0 this
was `-show picture` or `picmusic` with `-picture FILE`; the tool now
refuses those and points here.)

**`-drawin`: the picture drawn in as it loads.** By default a picture
loads whole and then shows. With `-drawin` (or a `.lm` made with
`tools/picturelm.py -drawin`, or PICTURE-LM's line 9: the choice is in its
header, +27 bit 6), as the first module (alone, or before a `-then`), the
picture loads in front of you instead. The module starts first, with
its code, the tune and the sprites, clears the bitmap to 0 and puts the
screen on: only the background shows. Then colour RAM loads, then the
screen RAM (with the bitmap still 0 neither shows anything on a Koala
picture), then the bitmap, which draws itself down the screen a character
row at a time as its bytes arrive; then the program. A hires picture's
screen RAM is cleared too, and its cells' colours show as the screen RAM
loads, before the bitmap draws over them. The tune, if any, plays from the
start, so the music comes before the picture (`-musicstart second`, in
a chain, still keeps it for the second module).
The picture's 9-10 KB load with the screen on, at the program's pace
rather than the faster screen-off one: about 6 seconds more at speed 0
than the picture loaded whole (the table above; with a tune about the
same as the music first's player, which a picture drawn in doesn't
need). The report says `the picture draws in` and lists the
blocks as `picture drawing in`. A picture second in a chain (`-then
picture`) loads while the first module shows, and appears whole when it
takes over.

**The end of the load: the fade, and `-wait`.** Once the program is in,
the music always fades out over about 2.6 seconds (16 volume steps)
before the program starts, whatever is showing: a picture, the tune
alone, a loading screen, or a game, which plays on while it fades. A
tune in SlopLoad's own player fades by its volume, any other SID tune
through the fade's SID path (`src/fadekit.asm`, which every module
made with the kit includes; Hello-Load isn't, and has no fade). With nothing playing (no tune, or S pressed in a game) the
program starts at once (a loading screen holds 000 for 1.3 seconds
first). The fade is 128 play calls, so a tune that isn't played once a
frame takes its own time over it, 0.3 seconds at 400 calls a second and
7.8 at 16; the report says how long. `-fade` is still accepted, for old command
lines. As Tape Master Pro's tapes do, a picture can also hold the
program back: `-wait` puts PRESS SPACE OR FIRE across the picture's
bottom row, the letters from the C64's own character set, twice as
wide, white (black on a white background), and the program starts on
SPACE or fire on joystick port 2, the fade coming after the key. The row
is drawn below the picture, from line 251, in under a frame, so it
changes whole. The wait can't happen when part of the program loads
into the picture's memory (its picture, music or code): that part loads
after it has gone, and the tool says so.

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module loading.koa -sid tune.sid -wait
```

**With a module: `-wait`, `-waitgame` and `-countdown`.** A module never waits for
the player by itself: once the program is in, it ends (a game mid-round
too) and the program starts. As the loader games of TND's Loader Game
Tape Master Kits played on until a key, `-wait` makes it stay: a game
goes on, round after round, with LOADED! PRESS SPACE TO START THE GAME
on the status line, until SPACE (a game over starts a new game);
`-waitgame` waits for the end of the game instead: the player plays on
to game over, and the program starts then (not with `-wait`). A
PETSCII screen (OZ GOLD is one) holds at 000, the music on (put a
prompt of your own in the screen or its scroller), and fades once SPACE
is pressed; a game fades its tune too before the program starts.
`-countdown` makes a game's status line count the blocks still to load
down to 000 ("024", as those kits' games did) where it showed the
percent. A module says in its header whether it keeps each (all the
demo modules but Hello-Load, the guide's small one, keep `-wait`; the games keep `-waitgame` and `-countdown`,
OZ GOLD and PETSCII screens count with their own counter), and the
tool refuses them for one that doesn't. `-wait` and `-waitgame` don't
go with `-nomotor` when part of the program loads into the module's
memory (the module must end the moment the rest is in).

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module build/modules/crossy.lm -sid music/build/slopload.sid -wait -countdown
```

`-timeleft` counts time, not blocks: the minutes and seconds still to
load on a game's status line ("2:31", down to 0:00), or the seconds on a
PETSCII screen's counter ("151": write SECONDS TO LOAD beside it, not
BLOCKS). The tool takes the time from the tape it has just built: the
seconds that the part loading beside the module lasts, to the nearest
one. The module then shows the share of them still to come, going by
how much of the program is in. Blocks differ a little in how fast they
load, so the count runs a second or two ahead of the tape or behind it
in between, and meets it at the end. Stop the tape and the count stops
with it. It shows 4:15 at most, which is longer than any program takes
beside a module. A module made before this release shows the seconds as
three digits; in a chain the first module's count is the second's
loading time. SlopLoad 64 offers it at line 3, once a module that keeps
it is chosen.

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module build/modules/chute.lm -timeleft
```

**Loading sprites: `-sprite FILE`.** One or two sprites over the picture,
as Tape Master Pro's loading sprite: a file of 64 bytes a sprite (3
bytes a row, 21 rows, then a spare byte; 63 will do; a `.prg`'s load
address is skipped). `pictures/cassette.spr` is one to try, a cassette
24 by 15 pixels (on SlopLoad 64's disks too). The second goes beside the
first. `-spritepos X,Y` puts their top left on the picture, the
sprites wholly on it (0-296 and 0-179 for one, 0-272 across for two,
less when expanded; default 8 pixels in from the bottom right corner);
`-spritecolours 1,15,12,11,0`
is their colour, or up to 32 they flash through, `-spritespeed N`
frames each (default 2); `-spritemc A,B` makes them multicolour with A
and B the shared colours; `-spriteexpand` twice as wide and tall. Their
colour changes only while the beam is outside their lines, so it never
changes inside one. PICTURE-LM (below) moves them over the picture with
the joystick.

Sprites cost the loader margin: the VIC takes the CPU for a few cycles
on every line a sprite is on, and the loader's interrupt can come that
much later. Measured with a picture at speed 0 (`tests/jitter.py`, PAL),
the worst timing error is 51 cycles with no sprite, 59 with one, 64
with two side by side, 68 with three and 118 with eight double-height
ones. The tool takes one sprite as 8 cycles of jitter more and two as
16; the loader's pilot window allows 64 in all, so two side by side is
the most. At speed 0 a picture already uses the most margin the core
allows (124), so there the sprites can't make the pulses longer: they
use some of the tape's own margin (±60 left with two, as speed 4 has),
and the report says so. On a deck that needs speed 0's margin, leave
them out; at faster speeds they cost time instead.

### Two modules, one after the other: `-then`

A PETSCII screen first, with its scroller and block counter, while a
loading picture loads; then the picture while the program loads:

```bash
python3 tools/slopload.py prog.prg prog.tap -module title.pet -scroll "LOADING THE PICTURE..." \
    -counter 20,26 -then loading.koa -sid music/build/slopload.sid
```

- **The first module** (`-module`) shows while the second's parts load.
  A PETSCII screen's counter counts the second module's blocks down to
  000 (a picture's are 48), then the second takes over.
- **The second module** (`-then FILE`) shows while the program loads,
  and ends the load as a single module would: `-wait`, `-waitgame` and
  `-countdown` are its own. FILE is a module (a `.lm`, a module's `.prg`, a PETSCII
  screen), or a picture in any of the formats PICTURE-LM takes (below),
  which the tool makes into the picture module there and then: `-wait`,
  `-fade` and `-sprite` (with its options) go to it.
- **The switch** is the loader's own: the second module's last block
  carries a flag, and at the next frame a small piece of code (136 bytes,
  in the tape buffer at $0378) blanks the screen in the vertical blank
  and starts the second module: the first screen, a blank frame or two,
  then the second.
- **The tune** (`-sid`) starts before the first module loads
  (`-musicstart first`: with the first; `second`: with the second, the
  first silent) and plays on through the switch: the second module is
  told it is playing and doesn't start it again, and the kit keeps it
  in time while a game sets itself up. A module built with an older kit starts the tune
  again (its header's byte 27, bit 4, says it won't; the report says
  when it will). Rebuilding it with the kit is enough.
- **Memory:** the second module's parts load while the first runs, so the
  two can't share any. Any module can be first or second: most live in
  VIC bank 3 ($C000-$FFF9), so where the two would overlap the tool moves
  one of them a bank down, to $8000-$BFF9: the first if that clears them,
  else the second (the report says `moved a VIC bank down`). Every module
  carries the list of its own addresses for that ([LMFORMAT.md](LMFORMAT.md),
  "A module that moves"). Two that both keep a screen at $BC00 for the
  C64's own font (OZ GOLD, PETSCII screens) chain as well: the second's
  screen loads aside while the first shows (the report says `load at
  $FB00`) and the switch copies it into place, so the first screen
  stays whole until the second takes over. The program's bytes in the first module's
  memory load once the second has taken over; only those in the second's
  (and the tune's) load after it, with the screen off.
- **The cost:** the second module's parts load with the screen on, at the
  first module's margin and share of the CPU. A picture's 12 KB take
  about 20 seconds at speed 0 under a PETSCII screen with a scroller.

SlopLoad 64 chains two modules too (line 4: [below](#modules-music-and-pictures)),
and moves or stages them the same way.

### Speeds

The speed numbers mean what they mean in slushload: speed N leaves a
margin of ±(19 − N) × 4 cycles for timing errors in playback. Speed 0
(±76) is the default: on a real datasette a little out of alignment it
loaded every time, speed 5 needed a rewind once, and speed 13 didn't load;
and the faster speeds save less than the margin they give away (table
below). The higher speeds are for playback without a tape's wow and
flutter.

**Below 0**, for a deck that speed 0 is too tight for (or a slower load
on purpose), -1 to -12 go on down the same scale: 4 cycles more margin
a step, to ±124 at -12, whose longest pulses are as long as the loader
takes. Their pulses are longer, so they also sit lower in frequency,
which is what a badly aligned head loses first. Through a modelled dull
head (the sound filtered at one pole), speed 0 loads down to 1.9 kHz,
-6 to 1.6 kHz and -12 to 1.1 kHz. They don't help with wow or flutter,
which stretch every pulse by a share of its length. They slow only the
parts loaded with the screen off: with a module or a picture showing,
speed 0 has the most margin the loader takes already (76 plus the module's
jitter), so below 0 is speed 0 there.

| playing from | speed |
|---|---|
| a cassette | 0; faster after measuring the deck (Real cassettes, below) |
| VICE, an Ultimate, a TAPuino | 13 |
| a CD, or an MP3 at 192 kbit/s or more | 13 |
| an MP3 at 128 kbit/s | 5 |

Every speed is at least as fast as the one below it. A running module
costs speed in two ways:

- **Timing:** the VIC stops the CPU for 40-odd cycles on every 8th raster
  line, which delays the loader's interrupt. So while the module runs, the
  tool adds the module's measured jitter (48 cycles for Flappy-Load) to
  the margin: the tape keeps speed N's margin even at the module's worst
  moment.
- **CPU time:** the loader's interrupt runs on every pulse. The module says
  how much of the CPU it can give up (35% for Flappy-Load), and the tool
  keeps every frame's worth of tape within that, so the module never drops
  a frame.

Rates for a 63 KB program, PAL, bytes per second:

| speed | random data, screen off | with Flappy-Load | zeros, screen off | with Flappy-Load |
|---|---|---|---|---|
| -12 | 455 | 449 (as 0) | 948 | 766 (as 0) |
| -6 | 563 | 449 (as 0) | 1175 | 766 (as 0) |
| **0** | **670** | **449** | **1394** | **766** |
| 5 | 793 | 534 | 1408 | 848 |
| 9 | 832 | 535 | 1408 | 866 |
| 13 | 832 | 585 | 1408 | 866 |

Packed programs behave like random data. Invade-a-Load is about 300.
The top of the scale is flat because the loader's interrupt needs a
pulse of at least 168 cycles (208 with a module) whatever the margin.

### Border stripes

While the screen is off (all of `-show none`, and the few seconds before
a module or picture appears) the border flickers with the tape, a colour
for each pulse length (all over the picture: a screen that is off shows
its border everywhere; `-screenon`, below, keeps the lines to the border); `-showstripes` keeps it going while the module,
picture or music shows too (below). `-stripes` picks the colours:

| style | colours |
|---|---|
| `rainbow` (default) | the pulse's own timer value: black, white, red, cyan, purple, green, blue, yellow, orange, brown, light red, dark grey |
| `mono` | black, white |
| `c64` | blue, light blue |
| `blue` | blue, light blue, cyan |
| `red` | red, light red |
| `green` | green, light green |
| `fire` | red, orange, yellow |
| `ice` | blue, light blue, cyan, white |
| `grey` | dark grey, grey, light grey |
| `sunset` | purple, red, orange, yellow |
| `stealth` | black, dark grey |
| `gold` | brown, orange, yellow |
| `candy` | light red, purple, light blue |
| `black` | no stripes: the border black all through |
| `block` | no stripes: the border a colour a block, the next colour with each block (through all 16) |

Or your own: `-stripes 6,14,3` (colours 0-15; up to 12 are taken, but
only the first 6 can show). Each colour covers two neighbouring pulse
lengths of the twelve, so the bands change with the data.
These styles look the colour up in a table, which makes the loader's
interrupt 4 cycles longer: its shortest pulses grow to match, and a
screen-off load is up to about 7% slower. `rainbow`, `black`, `block`
and a single colour of your own (`-stripes 6`: a flat blue border) cost
nothing. A tape error turns such a border red until the loader
recovers; where red is the border's own colour (`-stripes 2`, or a
red block's turn with `block`), it turns pink, so the error still
shows. Two things on a red border still show red: an effect on one
(`thin,2`: its lines stop), and `-stripes 2` with `-cycle` (the border
steps on anyway).

**Effects, as classic loaders did them.** These run the 6502 code the
old loaders ran, once for each pulse off the tape:

| `-stripes` | the code | the border |
|---|---|---|
| `classic` | `LDA $D020 : EOR #$00 : INC $D020` | the next colour with each pulse: multicolour stripes |
| `thin` | `INC $D020 : DEC $D020` | a plain border with a thin line of the next colour each pulse |
| `mixed` | `INC $D020 : EOR #$00 : INC $D020` | a thin line, then two colours on |
| `and:N` | `LDA $0006 : AND #N : STA $D020` | the byte coming in off the tape, its colour bits masked by N (0-15) |
| `ora:N` | `LDA $0006 : ORA #N : STA $D020` | the same, N's bits always set |
| `eor:N` | `LDA $D020 : EOR #N : STA $D020` | two colours by turns: the border's and the border's eor N |
| `line:N,B` | `LDA #N : STA $D020 : LDA #B : STA $D020` | a thin line of colour N on a border of B, each pulse: `line:14,0` light blue lines on black |

`,B` after any of them (`thin,6`, `eor:8,6`) is the colour the border
starts from (0 if not given): the plain colour under `thin`, the pair
`eor` swaps between (`eor:8,6`: blue and light blue), the start of
`classic`'s run, `line`'s border. `$0006` is the loader's byte being put
together from the pulses (classic loaders used a zero-page byte of their
own). An effect lengthens the loader's interrupt more than a style does:
`and`, `ora`, `eor` and `line` by 8 cycles, `classic` by 10, `thin` and
`mixed` by 12, and the shortest pulses grow to match. The effect has 10
bytes in the loader (line's two loads and stores need them all); the
others are 8 and end with a `CMP #$00`, 2 cycles (`thin` also fills its
8 with an `EOR #$00` after the `DEC`). With `-cycle`, `line`'s border
colour goes one on at the end of every good block (its `INC` of the
`LDA #B`'s value, as classic loaders did it), not the border a page.

**On through the show** (`-showstripes`): the loading lines go on in the
border while a module, a picture or music shows, not only before it
starts. The border is then the loader's: the module leaves it alone
(PETSCII-Load's border colour, a game's, the show's black or its border
lightening with the music, all give way) and a tape error turns it red
until the loader recovers, as with the screen off. A module of your own
must say in its header that it leaves the border alone (MODULES.md), or
the tool refuses `-showstripes` with it; the demo ones all do, but for
Hello-Load. It
goes with any style that has lines (not `black`, `block` or one colour).

```bash
python3 tools/slopload.py prog.prg prog.tap -module loading.koa -stripes thin,14 -showstripes
```

**A colour on each page: `-cycle`** (Tape Master Pro's border cycle).
The border's colour goes one on with every 256 bytes loaded: under
`thin`, the plain colour steps on while the thin lines go on; under
`eor`, both colours of the pair; under one colour (`-stripes black`,
`-stripes 6`), a plain border that steps through all 16 colours, page by
page, with no lines. (Under `classic`, `mixed`, `and` and `ora` the
border changes every pulse anyway, so the step hardly shows.) The core
puts the border back to the effect's own colour at the end of every good
block, so it starts again from there; a block of 4,096 bytes is 16
pages, so with whole blocks that is the same as going on. It costs 3
cycles on a page's last byte: the shortest pulses grow by 3. With a
module or a show it keeps the lines on through them, as `-showstripes`
does (the border is theirs otherwise, and the colour would step on
unseen), so the module must leave the border to the loader. It doesn't
go with `rainbow` (so not on its own), the table styles or `block`.

```bash
python3 tools/slopload.py prog.prg prog.tap -stripes black -cycle
```

Every style but `rainbow` also holds the first few seconds (stage 1,
loading the loader) at its first colour (an effect: the colour it starts
from), so a black border is black from the moment the C64's own loader
hands over. Before that, while the C64's own loader reads the tape's
first file, the border is the C64's (light blue unless the program
before changed it): nothing of SlopLoad's runs yet. A tape error turns
the border red in every style, until the loader recovers (pink on a
plain red border: above). In those first seconds the border is one
colour in every style but `rainbow`, so an error there shows pink
wherever that colour is red (`-stripes 2`, `red`, `fire`, an effect
from red).

### The lines in the border alone: `-screenon`

The loader keeps the screen off in its own parts: the first seconds
(loading the loader, then the module), the end (what the module's
memory held) and all of a load with no module. A screen that is off
shows the border's colour all over, so the loading lines run across the
whole picture. With `-screenon` the screen is on and black from the
loader's first instruction: a black screen in a black border, and when
the tape's pulses come, the lines in that border, as most classic
loaders had them. Then the module comes in as it always does, and after
it the black screen and the lines are back until the program starts.

```bash
python3 tools/slopload.py prog.prg prog.tap -module build/modules/flappy.lm -screenon
python3 tools/slopload.py prog.prg prog.tap -sid tune.sid -showstripes -screenon
```

- **What it costs.** A screen that shows holds the CPU for up to 43
  cycles on every eighth line, and a tape edge that comes just then is
  seen that much late. So those parts are written as the parts beside a
  module are, with 48 cycles more to every pulse length's margin (the
  loader itself, 3 pages read by a loop, 52), and are slower: SlopLoad
  64 (29 KB) with Flappy-Load at speed 0 goes from 96.5 to 102.4
  seconds; with no module, where the program loads on that
  screen too, from 64 to 86. `-bootspeed` sets the loader's own parts'
  speed apart from the program's, as before.
- **At speed 0 and below** a pulse can't get longer than the loader's
  window for a pilot allows, so there the 3 pages of the loader itself
  (4 seconds) keep a little less for the deck than the speed says:
  ±72 cycles, speed 1's. The tool says so where it applies.
- **Black is the mode, not the memory.** The VIC shows black whatever
  is in memory when its extended colour and bitmap bits are both set
  (`$D011` = `$7B`), so nothing has to be cleared and the loader's own
  code, which sits in the screen memory at $0400, doesn't show. The tool
  changes two bytes on the tape it makes; the loader's code is the same
  as on every tape. Only black: any other colour would need the screen
  and its colours written.
- **A tape's first module still starts with the screen off**, as it is
  promised. 94 bytes go on the tape before the module, in two small
  blocks at $02A7 and $0334 (`src/scron.asm`): they switch the screen
  off at the bottom of a frame before the module's init, and after its
  stop put 40 columns back, so the black screen is as wide at the end as
  at the start whatever the module did. While the init runs the picture
  is black all over, for a few frames (a module that colours the border
  in its init shows that colour all over instead, as it does on any
  tape). With the lines on through the module (`-showstripes`, `-cycle`)
  they stop for those frames and start again after the module's first
  frame, when its own screen is up: a screen that is off would show them
  all over.
- **With a tune** the tune's own screen is as it is without the option:
  off, the whole picture one colour that lightens as the tape loads.
  With `-showstripes` the screen stays on and black through the tune
  too, the lines in the border all the way: the second line above.
- **`-stripes` picks the lines** as before; `-stripes black` gives a
  black screen in a black border and nothing moving. Before the loader
  runs, while the C64's own loader reads the tape's first file, the
  screen is the C64's: blank, light blue.
- With `-align` SlopLoad ALIGN's own load is the same; on a tape side
  (`-tapeside`) every program's. A game's later files (`-levels`) load
  with the screen off as they always do: that is the game's moment.
- The PC tool only: SlopLoad 64 doesn't have it.

### Your own music: SID tunes

```bash
python3 tools/slopload.py mygame.prg mygame.tap -module loading.koa -sid tune.sid
```

Any PSID file (the HVSC's format) can play alone, beside a picture or
beside a module. The tool runs the tune in a 6502 simulator first,
and:

- **makes it safe beside the loader:** stores the loader can't allow are
  turned into no-ops (many tunes set $01 for a moment, which would stop
  the tape motor; CIA-timed ones set a timer, whose rate as init leaves
  it is kept), then
  it checks the tune still writes exactly the same to the SID;
- **moves it** where it costs least: a tune at $1000 sits on most
  programs, whose bytes there would have to load after the show. If the
  tune can move, it goes to free memory (high memory, clear of the
  picture and the show module), and the moved tune is checked again in
  the simulator against the original;
- **plays it at its rate:** once a frame, or 60 times a second for a
  CIA-timed tune, or faster (16 times a second at least); on PAL and
  NTSC.

All this takes about 20 seconds; the result is kept (in
`~/.cache/slopload`, by the file's contents and the song), so mastering
with the same tune again takes a second.

What can't play, and the tool says why: RSID tunes (they take over the
interrupts, which the loader owns), tunes for two or three SID chips,
tunes that bank I/O out or call the KERNAL or BASIC ROM, tunes that use
the loader's zero page ($02-$0F) or write in memory it is running from
($0200-$0258 with a module, $02F9-$02FF, $0400-$07FF, the vectors at the
top; with a chain its switch too, $0378-$03FF, and with `-screenon`
$02A7-$02C0 and $0334-$0377), and tunes that crash: one whose init or
play runs into a BRK. The loader takes the tape's edges by interrupts,
so a tune must leave them on: the tool takes an `SEI` in it out (it says
so, with its address, and makes sure the tune plays the same without
it, and does nothing it would be refused for), and refuses a tune that
turns them off another way. A read of `$DC0D` is taken out in the same
way: it would take the tape's interrupt before the loader saw it; and one
of `$DD0D`, where the loader finds that the tape was stopped. One that
can't be taken out (by an index or a pointer) is refused. Also
refused, each for what it does to that interrupt or to the load's end: a
tune that uses decimal mode (`SED`), if only for a moment; one that
moves the stack pointer to memory of its own (of 5,167 HVSC tunes, two
do, and none uses decimal mode); one that waits for a raster line or a
timer as it plays (the I/O is hidden from it while it fades out: it reads
the program's own bytes there), or does any of these things then; and
song 129 of a tune or a later one: the loader starts a tune with its
song's number less one in A, 127 at most. A tune that writes the
KERNAL's own variables ($0281-$02A5: where the screen is, the keys that
repeat; $B2-$C0: the tape's buffer, the file's name and device, the
motor) plays, and they load again after it as a C64 just switched on, or
a `LOAD` from tape, has them, so the program starts as it would by
itself; to 1.0-rc18 its screen could stay elsewhere, and nothing it
printed was seen. Of 400 random HVSC tunes, 77% play
as they are; of 200, 90% of the PSID ones can be moved.

**A tune that reads memory it never set** sounds as it does by what is
in that memory. SID players start with it all 0; a C64 has whatever was
there before. The tool says so (`it reads memory it never sets`; of 717
HVSC tunes tried, 72 did): listen to the tape, or its .tap in an
emulator, before you make copies.

With a **module** the tune must also play once a frame, take at
most 3,700 cycles a call (the demo tunes: about 2,300), keep its zero
page out of the module's $10-$8F except $70-$7F (the music player's,
there for a tune), and sit clear of the module's memory or be movable
(the tool moves it). A game's sound effects are off with a SID (it uses
all three voices), but for one: a tune in **SlopLoad's own player**
(`music/player.asm`, as the demo tunes are; `music/tools/sidc.py` makes them
from songs written in Python) goes at $C000, where the player leaves
voice 3 to the game's effects, and plays in tune on NTSC. The report
says so (`SlopLoad's player: voice 3 for the module's effects`). A
module that makes no effects (OZ GOLD, PETSCII-Load) keeps all three
voices for any tune.

S, pressed twice, starts the tune from its top. Most tunes set themselves
up in well under a frame. A few unpack themselves first (the longest a
module took of 131 tried, Back to the Future III's, needs 62,000 cycles):
the game stands still for those frames, and its status line may show in
the wrong colour (Flappy-Load) or a few pixels off (Crossy-Load) until
the tune plays. The load goes on.

The two steps are tools of their own as well:

```bash
python3 tools/sidstrip.py tune.sid tune.slm
```
Both `sidstrip.py` and `sidfile.py` require a positive `-frames` count.
Song numbers start at 1. Omit `-song` to select the default. If you
made a tune with zero or negative frames on an earlier release, remake
it from its source before using it.

The command above checks and patches a tune once and writes it as a `.slm` (SlopLoad
music): the tune, its rate, its zero page and workspace, its longest
play call, and the bytes to move it. `-sid tune.slm` then masters
without simulating again, and SlopLoad 64 takes it as it is. (The
simulator counts real cycles since October 2026; it counted
instructions before, about a quarter as many. An older `.slm` (SLM1)
still works on the PC, its figure times 4; SlopLoad 64 asks for it to be
made again.) A `.slm` is checked as it is read, and its tune played in the
simulator for five minutes of music, as `sidstrip.py` plays it: a
damaged one that crashes, or stores where the loader is, is refused
before a tape is made. That takes a few seconds the first time (up to a
minute for a tune with very long play calls); what it found is kept (in
`~/.cache/slopload`) for the next. What a tune does
later than its `.slm` knew (one from SID-SLM was tried for a minute) is
taken into account, its longest play call too. If a `.slm` made with
1.0-rc19 or before is refused for the loader's memory where its `.sid`
is taken, make it again.

```bash
python3 tools/sidstrip.py big.sid song3.slm -song 3 -cut
```
Keeps only one song of a tune with many. Such a tune is one player and
the data of all its songs, so the whole of it can be well over SlopLoad
64's 4 KB while each song uses only part of it. `-cut` keeps the memory
pages the song uses in five minutes of play (and those of the code its
branches could reach), packs them together, moves every address in them
with its page, and plays the cut tune beside the whole one: the SID
writes must be the same, frame by frame, or it says the tune can't be
cut. Where the tune makes an address by adding pages to one of its
own (a table's base plus 2 pages), the pages between are kept too, and a
copy loop's compare with the page past the end moves with the pages.
Song 3 of Golden Axe (23 songs, 14,070 bytes) comes to 4,577 bytes, 18
of its 55 pages; song 1 of Mono (8,318 bytes) to 1,647. The report says
whether the result fits SlopLoad 64; it can be moved like any `.slm`
from the PC. In a trial of 48 HVSC tunes of 4.4-16 KB with three songs
or more (songs 1-3, a minute of play each), 103 of the 144 songs cut and
passed every check, 55 of them to 4 KB or less, with at least one song
of 24 of the tunes; one was refused by the cut (Fox Fights Back reads
its own code as a table), the other 40 for what the whole tune breaks
too (mostly the loader's zero page). What a song only does after five
minutes isn't seen: `-frames 30000` watches ten. SID-SLM does the same
cut on a C64 (SID-SLM, below), in half an hour or so.

If that cut is still over 4 KB, `-cut` tries once more, **as the tune's
init leaves it**. Some tunes keep every song in one place and have init
copy the chosen one to where the player reads it: The Last Ninja's init
copies the song's 4 KB to $B000, and play only reads that copy, but the
first cut has to keep the source too, since that's where init found the
bytes. So the tune is taken as init left memory, from its first page
(or the lowest one init wrote) to its last (or the highest), with a
short init of its own on the page after: it puts back the zero page
init wrote, repeats init's SID writes and CIA 1's timer if init set
one, and returns. That tune is cut as before, its longest run of pages
kept where it was and the others packed round it, the new init just
after the last byte kept, and it must play exactly as the whole tune
does. The report says when a cut was made this way (`cut to this song
as its init leaves it`). Song 5 of The Last Ninja comes to 3,808 bytes
(the first cut: 4,387), and 10 of its 11 songs fit in 4 KB (song 4
stays 7 bytes over). A tune whose init sets up more than a page's
worth of zero page and SID writes can't be cut this way (Golden Axe).
Song 5 has one more catch: when it ends and starts again, 4 minutes 36
seconds in, one play call takes 12,334 cycles, too long for the loader
to run beside, so it is refused as music (SlopLoad 64: `TOO MUCH CPU
FOR LOADING`; the PC tool: `too much to load beside it`). Cut over a shorter time instead, `-cut -frames 13800`: the
same 3,808 bytes, its longest call 5,089 cycles, and it plays beside
the loader for any load shorter than that.

```bash
python3 tools/sidreloc.py tune.sid moved.sid -to C000
```
Moves any SID tune by whole pages and writes a standard `.sid`, checked
song by song against the original over 5 minutes of play, with the code
those minutes don't reach moved too (`-song N` for one, `-info` to see
what would move). It works for most tunes; one that builds addresses in
a way it can't follow is reported, and stays where it was.

### A program in more than one file: `-also`

Many programs are a short loader and the files it loads: the game's
code, its graphics, a BASIC program and the machine code it calls.
`-also` puts them on the tape as one program:

```bash
python3 tools/slopload.py game.prg game.tap -also code.prg,data.prg -module build/modules/chute.lm
```

Each file goes where its own load address says, as if it had been
loaded on its own. Files may use $0801 to $FFF9, including RAM under
the ROMs and the I/O, and must not share memory. A file may start at
$0800 if its first data byte is zero. The first file is
the one that starts: RUN, or `-start ADDR`. What a file of the game used
to load itself, it now finds in memory, so take its own LOADs out of the
first file. Parts that fall in the module's memory load after it, as
they do for one file. SlopLoad 64 takes one file.

A game that loads again later, a level at a time, is another matter:
`-levels`, next.

### A game's later files: `-levels`

A game too big for memory loads its levels as it goes. `-levels` puts
those files on the tape after the program, and `-levelsat` puts a small
loader in memory for the game to call:

```bash
python3 tools/slopload.py game.prg game.tap -levels level1.prg,level2.prg,level3.prg -levelsat 0xc000
```

Each file is a `.prg`: it loads where its own load address says. The
tool prints where the loader is (398 bytes from the address given, here
`$C000-$C18D`) and the files with their numbers. In the game:

```
        lda #1          ; the file wanted: 0 is the first of -levels
        jsr $c000       ; the level loader
        ; back: the file is in memory, the carry clear,
        ; x/y the address after its last byte
```

The loader starts the motor, finds the file, loads it and stops the
motor; the tape stands still until the next call. The player leaves PLAY
down all the while.

- **The files come in the tape's order.** A file before the one asked
  for is passed over, so a game may skip one. A file behind on the tape
  can't be reached without the player: when a later file's header comes,
  the border turns red and the loader goes on looking, which is the
  moment for the player to rewind. A game that asks for an earlier file
  (level 1 again after the last) should say so on its screen first:
  after the tape's last file nothing more comes to tell the loader.
- **A tape error** (a file's check byte wrong, or the tape stopped in
  the middle of it) also turns the border red
  (pink where `-stripes 2` made the border red), and the loader waits
  for the file to come again: rewind a little, as with the main load. It
  never gives up, and it has no key to leave by.
- **While it loads** the screen is off (from one frame's bottom to
  another's, so the game's picture is never cut) and the border shows the
  loading lines (none on a tape with a plain border); interrupts are off.
  RESTORE does what it does in the game (with the KERNAL in and its own
  handler, nothing); pressed while a file comes in it can cost the tape
  an edge, which is a tape error like any other.
- **What it puts back:** `$01` (with the motor off), `$D011` (with bit 7
  clear: a raster interrupt's line under 256), `$D015` and `$D020`, and
  the interrupt flag. It uses no zero page: its few variables are in its
  own 398 bytes.
- **What it takes:** both of CIA 2's timers, which it leaves stopped
  with CIA 2's interrupts off, and CIA 1's timer B. CIA 1's timer A and
  its interrupts are left alone, so the KERNAL's own interrupt, or a
  game's on that timer, carries on after a load. A game with its own use
  of the other timers sets them up again.
- **Where things may be:** the loader anywhere the program's files
  aren't, outside $0000-$0800, the vectors at $FFFA-$FFFF and the I/O
  ($D000-$DFFF). If the game switches ROMs in over it, it must switch
  them out before the call. A level anywhere from $0200 up but under the
  I/O, and not over the level loader; under the BASIC ROM and the KERNAL
  is fine (it goes into the RAM there). `$01` may be anything at the
  call, all RAM (`$34`, `$30`) too: the loader switches the I/O in for
  itself and leaves the ROMs as the game has them.
- **A game on the KERNAL's interrupt:** the KERNAL starts the motor
  whenever PLAY is down and its flag at `$C0` is zero. The flag is set
  when a SlopLoad tape has loaded and stays set while PLAY stays down. A
  player who stops the deck and presses PLAY again clears it: a game
  that keeps the KERNAL's interrupt can store 1 in `$C0` now and then,
  or the tape runs on.
- **Speed:** the files are written at `-bootspeed` (`-speed` if not
  given), 2 bits a pulse, each behind two seconds of pilot from which
  the loader takes the deck's speed.

Not with `-nomotor` (a CD or MP3 player can't be stopped between files)
and not on a tape side. SlopLoad 64 doesn't have it. `tests/levelcheck.py`
has a small game that uses it.

### How big things can be

- **The program:** one file, $0801-$FFF9 for a BASIC-started one: 250
  disk blocks. With `-start ADDR` it can sit anywhere in $0800-$FFF9.
  BASIC initialisation clears $0800 even with a direct jump. A file
  starting there must have a zero as its first data byte. This also
  applies to files added with `-also`.
  The loader keeps $0000-$07FF and $FFFA-$FFFF. Whatever falls in the
  memory of what shows while loading (the module, the picture, the music)
  loads after that stops, with the screen off: it still loads, just not
  during the show. The report says how many blocks load during the show
  and how many after.
- **The picture:** a Koala file (10,003 bytes), or any other of
  PICTURE-LM's formats. It goes in VIC bank 3, unless another bank
  leaves more of the program to load during the show; in bank 3:
  screen $CC00-$CFE7 (to $CFFF with `-sprite`: the sprites'
  pointers are its last bytes), bitmap $E000-$FF3F, colours straight into
  colour RAM. It adds about 13 seconds before it appears at speed 0.
- **The music:** a tune in SlopLoad's own player goes at $C000 where it
  can (the demos: 1.9 to 2.7 KB). Any tune can
  be any size that fits beside the program and the show (HVSC tunes:
  3.6 KB typical, 9 KB at the 90th percentile); it loads before the show
  starts, at about 1.5 s a KB.
- **A module:** see Writing a module.

## Tape errors

If a block fails its check, the game's status line says
**TAPE ERROR: REWIND A BIT, PRESS PLAY** (with the screen off, the border
turns red; pink, if you made it solid red). Rewind a few seconds and press play: blocks carry sequence
numbers, so the loader skips the ones it has and picks up from the bad one.
Keep playing meanwhile. From a CD or MP3, skip back a few seconds.

**The last block is the one the loader can't tell you about.** It knows a
block was missed by the next one's number, and nothing follows the last.
A last block that reads wrong is a tape error as any other; one the
loader never saw begin (a dropout just there) leaves it waiting, with no
message. If the tape has run out and the program hasn't started, rewind
a little and press PLAY. It is the same for the last of a tape's
`-levels` files.

Stopping the tape just to go on playing Flappy-Load or Crossy-Load is fine too (as
Invade-a-Load's players did, happier with the invaders than the game
being loaded). The game keeps running with the tape stopped. When you
press PLAY again, the block it stopped in is lost: the status line says
TAPE ERROR; rewind a few seconds, press PLAY, and the load carries on.
(Tapes made before 1.0-rc25 missed such a stop about once in 500, and
started a damaged program: make the tape again and it has the new loader.)

**Before the loader is in**, the C64's own KERNAL loads the tape's first
part, and two things about it hold for any tape:

- `?LOAD ERROR` straight after `LOADING`, when another program ran just
  before: it may have left sprites on, and two of them side by side are
  enough to spoil the KERNAL's reading. Press RUN/STOP and RESTORE
  together (or reset the C64), rewind and `LOAD` again.
- The first C64s sold (NTSC, 1982, with the KERNAL's first version:
  `PRINT PEEK(65408)` says 170) stop at `FOUND` until you press a key,
  the space bar say. The later ones go on by themselves after 13 seconds
  at most.

The RESTORE key does nothing while a SlopLoad tape loads, from the moment
the loader takes over from the KERNAL until the program starts (as TND's
Loader Game Tape Master Kit 3 did it): the loader leaves an interrupt
pending on the second CIA, which holds the NMI line down, so a press
can't interrupt it and cost the tape an edge. The program gets RESTORE
back when it starts.

## CD, MP3 and PC playback

With a cassette adapter in the datasette, or a lead from the player to the
cassette port, a tape can be played from a CD, an MP3 player or a PC.
There is no wow or flutter, but the sound adds its own errors: the samples
(a 44.1 kHz sample is 22 cycles) and, for MP3, the compression. Give the
output file a `.wav` or `.mp3` name:

```bash
python3 tools/slopload.py mygame.prg mygame.mp3 -speed 13 -nomotor
```

The tool synthesises the sound, reads the file it wrote back, decodes it,
and reports how far the edges moved against the margin. It refuses a file
that moves them by half the margin or more:

```
  sound: MP3 320 kbit/s, 44100 Hz; read back, the edges moved at most 4.6 cycles; ...
```

Things to know:

- **Bitrate:** 192 kbit/s or more for any speed; 128 only up to speed 5.
  Below that the encoder loses edges. Use a constant bitrate.
- **`-nomotor`: always, for a player the C64 can't stop.** After
  `FOUND` the KERNAL waits up to 13 seconds (or for a key: space, C=, 1)
  with the datasette's motor off, then loads. A CD or MP3 player plays on
  meanwhile, and the loader would go by unread: `-nomotor` puts 15
  seconds of leader there instead of 2. On a tape made without it, press
  the space bar as soon as `FOUND` shows. (The first C64s sold wait there
  for that key however long: [Tape errors](#tape-errors). Press it within
  those 15 seconds.)
- **... and while the module ends** the loader stops the motor too,
  when part of the program still has to load into the module's memory.
  A CD or MP3 player keeps playing, so that part would go by unread. With
  `-nomotor` the module ends as soon as the rest has loaded, and the rest
  follows straight on. (Programs that don't reach the module's memory are
  unaffected by this part.)
- **Polarity:** if nothing loads at all, the lead or player may invert the
  signal (every edge the C64 counts then falls mid-pulse): master again
  with `-invert`. When reading WAV or MP3 files, `-info`, `-analyse`
  and the inlay tool try both polarities. Use `-invert` with `-info`
  or `-analyse` to force inverted sound. A file read inverted is said
  to be, on the line under its name (`the sound read with its polarity
  swapped`): a file made with `-invert` lists like any other, so that
  line is how to tell one.
- **A .wav for a CD:** burn it as an audio CD track (44.1 kHz). For
  recording to a real cassette from a PC, master for the cassette (speed 0, the default,
  no `-nomotor`).
- **A tape made already:** `python3 tools/audio.py tape.tap out.wav`
  makes the sound from a `.tap` (a `.wav`, or an `.mp3` at 320 kbit/s;
  `-rate` from 8000 to 192000 Hz, `-invert` to reverse polarity) and
  reads it back before keeping it: a rate too low for the tape's pulses
  is refused. `audio.py in.wav out.tap` reads a recording's pulses back
  into a `.tap`. Both channels of a stereo file are read, and the one
  with more of a tape on it is kept, whatever clicks or hum the other has.
  Where both have the tape, it is the one with more blocks that read
  right, then the one with fewer damaged pulses. A `-calibrate` tape is
  known by its own pulses, however low it was recorded beside the hum.
  It reads the recording both ways up, as `-info` does, and says so when
  the inverted one is the tape (one with no KERNAL file in it, such as
  `-calibrate`'s tape, is told by the shape of its pulses); `-invert`
  reads it inverted whatever is found. A silence longer than a `.tap`'s
  pulse can be (16,777,215 cycles, about 17 seconds) is made that long,
  and said: a recording with long pauses in it needn't be split. One with
  no pulses in it at all is refused.

To check an encoder of your own instead of the built-in LAME:

```bash
python3 tools/slopload.py -calibrate cal.wav
# encode cal.wav with your encoder to cal.mp3, then:
python3 tools/slopload.py -analyse cal.mp3
```

`-info` decodes a .wav or .mp3 as well as a .tap.

A dump of a real cassette is seldom whole, and `-info` lists it as it
is: each program with the blocks that decode, and under a program's
name a line for each of its KERNAL blocks (the header and the loader,
each on the tape twice) that is damaged or missing: a dropout in one
copy, or a capture begun after it. A burst of noise, in a block or in
the leader between two, costs the copy it hit and no more: what isn't
leader between a program's blocks is taken for noise up to 2,000
pulses, and the turbo part between two programs has nearly twice that
at the least. A program whose header is gone
altogether is listed as `KERNAL file, its name not known`, with its
blocks. A .tap whose header gives the wrong size (a capture that was
interrupted leaves 0 there, or the whole file's length) is read at the
file's own length, as VICE reads it, with a warning: `-info`,
`-analyse`, `tools/seamcheck.py` and the other tools all take it. A
.tap cut inside its header or inside a long pulse, or of a version
other than 0, 1 and 2, is refused. Mastering a tape side and
`tools/inlay.py` still take whole tapes only. The reader checks each
byte's odd parity and each block's checksum, and takes a loader for a
good copy only if it is as long as its header says. If two headers pass
their checks but disagree, `-info` reports the conflict and uses the one
that matches the loader length. If the length cannot settle it, the
listing says so and shows the first copy. Where `-info` can recover
a name from a single good copy, the inlay tool requires two matching
copies of both the header and the loader.

MP3 encoding and decoding use GStreamer (`gst-launch-1.0` with the
`lamemp3enc` and `mpg123audiodec` or `avdec_mp3` plugins); WAVs need
nothing extra.

## Real cassettes

VICE plays a .tap with perfect timing, so every speed works there. A real
deck has speed error, wow (slow drift), flutter (fast scatter) and peak
shift (a pulse's neighbours move its edges). The loader measures the speed
again on every block and tracks it within the block, so speed error and
wow are covered. The rest needs margin, and that's what you master for:

The quickest test needs nothing but the deck: a test tape with the same
self-checking program at several speeds, each its own file.

```bash
python3 tools/speedtest.py speedtest.tap -show all
```
The music, picmusic and all modes require a tune. Omit `-sid` to use
the demo tune, or use `-show module -sid none` for a silent module.
The tool decodes every program from the final recording and checks
its loader and data before saving the tape.

One tape per mode (`speedtest-module.tap`, `-none`, `-picture`,
`-picmusic`, `-music`), each with six files, `SPEED 3` to `SPEED 13`,
about a minute each; the file name carries the mode (`SPEED 7 PIC+MUS`).
`-show MODE` makes just one, `-speeds 5,6,7,8` picks other speeds,
`-module FILE.lm` another module than the demo Flappy-Load, `-sid
FILE` another tune than Enigma Street (`none`: none with the module),
`-picture` another picture than
`pictures/slopload.koa` (the modes that show one need one), `-kb N` the test program's size (1 to 61 KB,
16 KB by default, subject to the space available with the selected show),
`-precomp deck.json` a deck's measured correction (below), and `.wav`
instead of `.tap` is for
recording from a PC's sound output (the name ends in `.tap`, `.wav` or
`.mp3`, as any tape's). Every tape is made before the first is written,
and each is named in a line of its own when it has been written: a run
that stops while making them has written none. The deck can carry different speeds
in different modes: with the screen on (picture, module) the loader's own
timing is looser, so test each mode you'll use. Record it to a cassette, then on the
C64: `LOAD` loads the next file. Each one starts by itself as soon as
it has loaded, and shows PASS on a green border or FAIL on a red one; a TAPE ERROR on the game's
status line is a fail too. Reset and `LOAD` again for the next. Master
with the fastest speed that passes every time, less one or two.

To measure the deck in detail, with a way to dump a cassette back to a
.tap:

```bash
python3 tools/slopload.py -calibrate cal.tap
```
Every speed's test pulses, about 100 seconds. Record cal.tap to a cassette
on the deck you'll use, then dump that cassette back to a .tap (TAPuino,
DC2N, the Ultimate's tape capture, or the TAP reader on a C64 with an
REU: see "SlopLoad 64").

```bash
python3 tools/slopload.py -analyse dump.tap -out deck.json
```
The profile cannot overwrite the capture, even through a link.
Inside the SlopLoad folder, the tool also protects its symbol tables
(`.sym.json`), module parts files (`.parts.json`) and program binaries.
An existing profile is replaced only after the new one is written,
and not at all if it is write-protected.
When mastering with `-precomp`, the profile must have at least one
pulse set, each with a four-by-four table of numeric shifts. If the
table is missing or damaged, make the profile again from the capture.

A capture may have a pulse set in it twice, as when the tape was wound
back and begun again: the copy with the fewest misread pulses is measured.
A pulse far too long or too short (a dropout, a recorder stopped for a
moment) counts as misread and is left out of the set's speed, wow and
flutter. Every pulse after a set's sync counts for its margin, the first
too.

For each pulse set: the deck's speed, wow, flutter, the margin left with
and without precompensation, and the fastest `-speed` and `-bootspeed`
it recommends (below 0, if even 0 leaves too little). With no module the
screen is off all through, so give the number for `-bootspeed` as
`-speed` too: the program loads at `-speed`. The margins are
judged against a module's edge jitter: 48 cycles, or `-jitter N` (0 to
64, with `-analyse` and `-calibrate`).

```bash
python3 tools/slopload.py mygame.prg mygame.tap -speed N -bootspeed M -precomp deck.json -hires
```
Each pulse is written shorter or longer by what that deck was
measured to do to it after the pulse before.

### A deck's head set to the tape: `-align`

A tape plays best on the deck that recorded it. On another deck the
head may sit at a slightly different angle, which dulls the short pulses
first, and a tape that loads at home fails elsewhere. `-align` gives
the player the means to set their deck to your tape:

```bash
python3 tools/slopload.py mygame.prg mygame.tap -align 45
```

The tape then starts with a small program of its own, **ALIGN**, written
at the slowest speed there is (-12: the one a head out of line is most
likely still to read),
and after it 45 seconds (10 to 600) of the tape's own hardest pulses:
the four lengths of whichever pulse set on the tape has the shortest
pulse, in every order of three. The player types LOAD as always. ALIGN
comes up after about 40 seconds (27 of tape, and the KERNAL's wait at
FOUND, which the space bar ends) and shows those pulses as the deck reads
them:

- **Four peaks**, one for each pulse length, with a line between each
  two where one length would be taken for the next. A deck in line with
  the tape shows four thin bars; a head out of line spreads each into a
  heap that leans towards its neighbours.
- **MARGIN**, as a number and a bar: of the way from a pulse's place to
  the line, how much the worst pulse of the last 128 still had. 100 is
  a pulse dead on its place; at 0 a pulse is on the line and the tape
  won't load. In an emulator a clean tape shows about 90 (the rest is
  the C64's own timing); a real deck's scatter takes more. **BEST** is the most it has
  been, with a mark under the bar: turn the screw a little, watch the
  bar, and come back to the mark when it starts to fall.
- **OTHERS**: pulses that fit none of the four (noise, a dropout).
- **SIGNAL**: about how long the pulses still go on.

When the signal ends, ALIGN leaves: the C64 comes up as if just switched
on, with LOAD already typed, and the program loads the usual way (FOUND
and all). Nothing has to be pressed. If the deck is stopped meanwhile
it says PRESS PLAY ON TAPE and waits, so the signal can be rewound and
played again. On a deck so far out that nothing was read at all, press a
key once the signal is over.

What it costs: ALIGN's own load, the signal, four seconds of silence,
and the program's KERNAL part a second time, about a minute with a
30-second signal. The deck's speed is taken out first, as the loader
takes it from each block's pilot, so the picture shows the head and the
tape and not the motor. On a tape side (`-tapeside ... -align 30`) each
side starts with one section. It shows what the loader will meet; it
doesn't say which way to turn. On a 1530 the screw is reached through
the small hole above the keys, with the tape playing; turn it a little
at a time. None of this has been tried on a real deck yet. SlopLoad 64 doesn't write this section; DECK-CHECK's
line 3 shows any tape's pulses in a simpler picture.

## Tape sides: many programs on a cassette

A whole cassette of programs, each its own file on the tape, the way
slushload's mixtape did it:

```bash
python3 tools/slopload.py -tapeside games.tap mygames/ -tape C60
```

Every .prg in `mygames/` (alphabetical; or name the files, in the order
you want them) goes onto sides of a C60, 30 minutes each: each program
on the first side with room for it, so the order is kept as far as the
sides allow. One file per side: `games-1A.tap` and `games-1B.tap` (tape
1, sides A and B), then `games-2A.tap` and so on if they don't fit on
one cassette. Without `-tape`, or if it all fits on one side,
everything goes in one file, named as given. The report
lists each side: where each program starts on it (minutes and seconds),
its size in disk blocks, its loading time, and the time left on the side.

The side length includes its own alignment signal and pause, any deck
correction and the final trailer. For sound files it also includes the
silence at both ends. SlopLoad decodes each finished side, checking
both copies of the KERNAL files, the loader and the program bytes. (A
tape of one program is read back the same way, its alignment section's
program with it.)
If MP3 padding makes a combination too long, SlopLoad tries a new
arrangement and keeps earlier combinations that fit. A program too
long for a side on its own is refused. Supply a length whenever you
use `-side` or `-tape`.

For multiple sides, use regular files. SlopLoad stages the whole set
and saves the originals until it has replaced every side. If a write
fails it restores the earlier files and removes newly created sides.
If restoration itself fails, the error identifies the saved original.
A power loss or process termination during replacement can still
interrupt the set. Single outputs can also go to a pipe or device.

The inlay
uses the next program's leader for its start time and counter reading
after ALIGN.

On the C64 it's an ordinary tape: `LOAD` loads the first program; after
it, reset and `LOAD` again for the next. `LOAD"NAME"` finds one by name
further on (the KERNAL skips the others, FOUND ...). Each program is
named on tape after its file.

| option | default | |
|---|---|---|
| `-tape CNN` | | the cassette's length: C46, C60, C90 ... (half of it a side) |
| `-side MM:SS` | | or a side's length directly (minutes alone, or the seconds under 60) |
| `-margin S` | 10 | Seconds kept free on each side for clear leader and slack. Supply a finite value of zero or more, even without a side limit. |
| `-random` | | shuffle the programs first (the order used is printed) |
| `-speed`, `-bootspeed`, `-blocksize`, `-leader`, `-precomp`, `-hires`, `-stripes`, `-cycle`, `-rate`, `-bitrate`, `-invert` | | as for one program, for every program on the side |

There's no module, music or picture on a tape side: each program
loads with the screen off, as `-show none`, so the side holds as much as
it can. Every program must load at $0801 and start with RUN (master one
that doesn't on a tape of its own, with `-start`). A side can be a .wav
or .mp3 instead, for recording from a PC; each program is checked by
decoding its tape again, and the sound against its margins as usual.

## An inlay for the cassette

`tools/inlay.py` makes the card that goes in the cassette's case, and
its labels, from the tapes themselves:

```bash
python3 tools/inlay.py games games-1A.tap games-1B.tap -title "THREE GAMES" -picture pictures/slopload.koa -labels
```

It reads each tape (a side each: one program, or a whole `-tapeside`),
decoding every block as `slopload.py -info` does, and writes the card at
its real size, to print at 100%, cut out and fold:

- **`games.pdf`**: a page each for the outside, the inside and (with
  `-labels`) the labels, on A4 unless `-paper` says otherwise;
- **`games.png`**: the outside at 600 dots an inch: the back flap, the
  spine and the front side by side, crop marks at the corners and fold
  marks at the spine's edges, all outside the card;
- **`games-inside.png`**: the card's other face, mirrored so that the
  two line up printed back to back: for each side, every program's name,
  where it starts (minutes and seconds from the tape's start) and how
  long it takes to load;
- **`games-labels.png`**: the cassette's two labels, 89 x 42 mm each.

The card is the standard J-card: 101.6 mm tall, its front 65 mm wide,
its spine 12.7 mm, its back flap 16 mm. The front has the picture and
the title, the spine the title, the flap a few lines of text.
`build/inlay/games.png` is one made here (with the tapes it is of,
`games-1A.tap` and `games-1B.tap`).

| option | default | |
|---|---|---|
| `-title "TEXT"` | a single program's name on tape | the cassette's title: on the front, the spine and the labels, in SlopLoad's own font (capitals, digits and `! % ' , - . : ?`) |
| `-publisher "TEXT"` | none | who it is from: a second line on the front, the spine and the labels |
| `-picture FILE` | coloured bars | the front's picture: a C64 picture in any format `-module` takes as a picture (Koala, Advanced Art Studio, Doodle, Art Studio and the rest), each of its pixels a whole number of dots in the C64's colours; or a `.png` or `.jpg` |
| `-text "LINE"` | how to load a tape | a line for the back flap; several `-text`, several lines (four fit); `-text ""` for none |
| `-counter M:SS=N` | | your deck's counter read N at M:SS from the tape's start: the lists get a counter reading for each program, an estimate (below) |
| `-tape CNN` | C60 | the cassette's length, for that estimate |
| `-labels` | | the two labels too |
| `-colours P,I` | 6,14 | the card's colour and its ink's, C64 colour numbers (blue and light blue) |
| `-font FILE.ttf\|none` | one found on the computer | the small text's font; `none`: SlopLoad's own font for everything |
| `-paper a4\|letter\|card` | a4 | the PDF's page; `card`: the card with its marks and nothing round it |
| `-dpi N` | 600 | 300 to 1200 |
| `-flap MM` | 16 | the back flap's width |

The counter column is an estimate, and says so on the card. A deck's
counter turns with the take-up reel, which fills as the tape plays, so
it counts more slowly the further in the tape is. The tool works out the
reel's turns from the tape's speed and thickness (a C90's tape is
thinner than a C60's: `-tape`) and scales them to your reading; give two
or three readings (`-counter` again) and it fits them all. It takes the
counter as 000 where the recording starts, with the tape wound back.
Decks differ, and so do their belts: check a few against the tape.

It refuses a tape that isn't SlopLoad's or doesn't decode, more than two
sides (an inlay is one cassette's), several programs with no `-title`,
a title too long to print at 1.5 mm, and more lines or programs than
the card holds (about 35 programs). It needs Python's imaging library
(Pillow), which the mastering tools don't.

## SlopLoad 64: mastering on a C64

SlopLoad 64 is the mastering tool as a C64 program, for when there's no
PC: a program on disk in, a SlopLoad tape out, written straight to a
cassette by the datasette, or as a .tap file to a drive with room for
one. It makes the same tapes as the PC tool (any SlopLoad loader reads
them), with the same shows while loading: a module, a picture,
music, a picture and music, or nothing. The module and the tune are
files it reads from disk by name, so any module written to the
standard ([MODULES.md](MODULES.md)), any tune made ready as a `.slm`
(SID-SLM's check) and any picture PICTURE-LM has made into a module
can go on a tape.

### What you need

- A C64 (or a C128 in C64 mode, a C64 with a SuperCPU, an Ultimate 64),
  a disk drive, and the disks, written from the images in `build/`
  (`python3 tools/c64build.py` makes them; the ready-made ones are
  there). Three 1541 disks, by what is on them, or one 1581 disk with
  all three (`build/slopload64.d81`):
  - **The tools**, `build/slopload64-tools.d64`: every program.
    SlopLoad 64 first, then the TAP writer and the TAP reader,
    DECK-CHECK, PETSCII-LM, PETSCII-ED, PAGES-LM, PICTURE-LM, SID-SLM
    and PRG-LM. Each has its section below.
  - **The documents**, `build/slopload64-docs.d64`: NOTES, these
    instructions to read on the C64 itself, and its chapters (NOTES,
    below).
  - **The assets**, `build/slopload64-assets.d64`: what the tools work
    on, all of it demos to try or to start from. The modules
    (`FLAPPY-LOAD.LM`, `CROSSY-LOAD.LM`, `SQUEEZE-LOAD.LM`,
    `RUBBLE-LOAD.LM`, `BOUNCE-LOAD.LM`, `CHUTE-LOAD.LM`, the mixing desk
    `MIX-LOAD.LM`, `OZGOLD.LM`, `PETSCII.LM`, LMGUIDE.md's
    `HELLO-LOAD.LM`, and `PAGES.LM`, pages to read) with the text file
    `PAGES.LM` was made from (`PAGES.SEQ`); three PETSCII screens
    (`DEMO.PET`, `SERIAL.PET`: a mock of Novaload's boot screen, and
    `OZGOLD.PET`: OZ GOLD's screen, which PETSCII-LM makes into
    `OZGOLD.LM` with a counter at row 24, column 24); a Koala picture
    (`SLOPLOAD.KOA`: SLOPLOAD in rainbow letters) and a loading sprite
    (`CASSETTE.SPR`) for PICTURE-LM; three tunes, ready (`SLOPLOAD.SLM`,
    `ENIGMA.SLM`, `OZGOLD.SLM`: OZ GOLD's medley, for any show) and as
    `.sid` files for SID-SLM (`SLOPLOAD.SID`, `ENIGMA.SID`,
    `OZGOLD.SID`); and for a module's writer the sources of Hello-Load
    and the least module as text files for an assembler (`HELLO.S`,
    `LEAST.S`).
- **With one drive**, change the disk when a tool asks for a file: once
  a program is loaded and running it needs its own disk no more.
  SlopLoad 64 reads the module and the tune into memory when you choose
  them, so: the tools disk in, `LOAD"SLOPLOAD64",8` and `RUN`; the
  assets disk in, and choose the module (line 3) and the tune (5); then
  the disk your program is on, and choose it (line 1). The program is
  read as the tape is written, so its disk stays in. **A chain on one
  drive** needs both its modules on the program's disk: the first is
  read once more when you press RETURN to master, and the second as the
  tape is written. (With another disk in, RETURN says `FILE NOT FOUND`:
  the module stays chosen, so put its disk in and press RETURN again.) **With two drives or more**, give each file its
  drive's number and leave the disks where they are.
- The program to master, on any disk in any drive (8 to 30). One file,
  as for the PC tool: $0801-$FFF9.
- If you want them, on any disk: a module (a `.lm` file), a SID
  tune as a `.slm` (SID-SLM makes one from a `.sid` on the C64, and
  `tools/sidstrip.py` on a PC), a picture as a module (PICTURE-LM, on
  the same disk, makes it a `.lm`). Each file
  can be on a drive of its own: the program, a module, a second module,
  the tune, and the .tap file written.
- For a cassette: a datasette and a blank tape (not with a SuperCPU
  switched on: it can't reach the cassette port, so it makes .tap files
  only). Any KERNAL will do, JiffyDOS included (see To a cassette,
  below). For a .tap file: a drive with room for it (below).
- If you have them: an REU writes the tape in one go (as does a
  SuperCPU's SuperRAM, for a .tap file); an accelerator makes the coding
  quicker (below), and SID-SLM's trial run.

### Mastering a tape

```
LOAD"SLOPLOAD64",8
RUN
```

SlopLoad 64 shows its menu: `*** SLOPLOAD 1.0-RC30 ***` (the release) at the top, the machine
it found under it in grey (`C64 PAL`; `SUPERCPU NTSC, 15616 KB SUPERRAM`;
`C128 PAL (2 MHZ), 512 KB REU` ...), then lines 1-9, one setting
each, and a module's options on the next row when they don't fit on its
own. Press a line's number to change it, as often as you like: the
screen clears and its name appears in a light blue bar at the top, with
its questions below. When they are answered, **PRESS ANY KEY** shows the
menu again with the change. RETURN masters the tape. Afterwards SlopLoad 64
comes back to the menu with everything as it was, so the next tape is
one change away. Answers are typed key by key (DEL takes one back), so
nothing else on the screen gets into them.

**@** is the disk: a drive [8], its status, then a line at a time
until RETURN alone, which goes straight back to the menu. `$` lists the directory (`$:SL*` for the names
starting SL, `$0`...; on a 1541 a `*` ends the pattern, so `$:*.SID`
lists every file), 20 lines and then a key for more (RUN/STOP stops it);
anything else goes to the drive's command channel as it is typed
(`S:OLD`, `R:NEW=OLD`, `C:COPY=FILE`, `N:NAME,ID`, `I`, `V`, `UJ`,
an SD2IEC's `CD:FOLDER`...), and the drive's answer is shown
(`00, OK,00,00`, `01, FILES SCRATCHED,01,00`).

| | line | what it asks |
|---|---|---|
| 1 | program | its drive [8] and file name (`$` lists the drive's files, `$:A*` those starting A, then it asks again; `@` alone its status and commands; RETURN alone keeps the program there is, and its drive). SlopLoad 64 reads it through once and shows its address and length (`$0801-$9A1C, 37404 BYTES`). A program outside $0801-$FFF9 is refused. One that doesn't load at $0801 is asked **not at $0801: where it starts, sys** [its load address] (the menu shows `SYS $1000` after its addresses); one at $0801 starts with RUN. The program starts with the ROMs in, as with SYS from BASIC, so not at $A000-$BFFF or $D000 on (the PC tool's `-status` can). |
| 2 | name | the name on tape: what the KERNAL shows after FOUND (16 keys). Control keys are kept as they are typed (CLR, HOME, the colours, RVS ON...), so `{CLR}{WHITE}MY GAME` clears the screen and turns the text white as the file is found; on the menu they show as quote mode shows them (reversed). RETURN alone: the program's name. The PC tool takes the same with `-filename "{clr}{white}my game"` ({name} or {n}, n a code). |
| 3 | module | what shows while it loads: a game, a loading screen or a picture, as a `.lm` file (PICTURE-LM makes a picture's). Its drive, then the `.lm` files there, numbered (the first 16; another by its name); a number or a name. Then, if it keeps them and ends the load, **once the program is in, it starts: 1 at once, 2 when space is pressed, 3 when the game ends** [1] (only what it keeps is offered: OZ GOLD and PETSCII-Load 1 and 2; `+SPACE`, `+END`; the PC tool's `-wait`, `-waitgame`), and **the number by the module's loading bar: 1 the percent loaded, 2 the blocks still to load, 3 the time to load** [1] (`+BLOCKS`, `-countdown`; `+TIME`, `-timeleft`). With a tune on line 5, the music question too (line 5's). 0 (as the drive, or from the list): none. Another module here clears line 4. A name that isn't on the disk changes nothing, here and on lines 1, 4 and 5. |
| 4 | second | a second module, after the first (a chain: below), chosen the same way; 0: none. It needs a module on line 3 first (`CHOOSE A MODULE FIRST (3)`). Then the ending and number questions (as line 3's), if it keeps them: it ends the load. With a tune on line 5, the music question (line 5's). |
| 5 | music | a tune: its drive, then the `.slm` files there; a number or a name. 0 (as the drive, or from the list): none. A `.sid` is refused with `A .SID: SID-SLM MAKES THE .SLM`: run SID-SLM on it first (below), as for a PRG tune from a music editor (`NOT A .SLM`). It fades out at the end, as every module's tune. With a module on line 3, **the music starts: 1 before the modules load, 2 with the first module, 3 with the second module** [1] (3 only with a second on line 4; the PC tool's `-musicstart before`, `first`, `second`). 1, the default, has SlopLoad's own player play it while the module loads, so it plays through the whole load; the menu shows `+MODULE` or `+SECOND` for the others. A module that doesn't keep a tune playing on, or one over 10 KB (a picture from PICTURE-LM), starts it itself, and mastering says so; a picture made to draw in (PICTURE-LM's line 9) needs no player: it starts first and plays the tune itself before its screen and bitmap load. |
| 6 | speed | -12 (the most margin) to 13 [0]: as `-speed` (see Speeds, and Real cassettes for finding what your deck carries). Type a minus for a speed below 0. |
| 7 | colours | the loading lines' colours (the border's stripes as it loads), listed with each one's colours and chosen by its number: 0 rainbow (the loader as it is), 1-12 a palette (mono, c64, blue, red, green, fire, ice, grey, sunset, stealth, gold, candy), or 13 **your own**: 1 to 12 colours, 0-15, typed apart by commas or spaces (`6,14,3,1`; the menu offers the last ones; only the first 6 can show as stripes); one alone is a plain border. A tape error turns the border red; on a plain red border (your own colour 2, or the red or fire palette with no effect) it shows pink. (No `black` palette, as the PC tool has: a plain black border is line 8's 0, no effect, on rainbow, or your own colour 0.) As the PC tool's `-stripes NAME` or `-stripes 6,14,3`. |
| 8 | effect | how the lines are drawn, listed with a few words on each and, on the row under them, the colours it would draw with line 7's as they are (and, ora, eor and line: with the value set, `VALUE 5` after them; black shows as a dark grey check), each chosen by its number: 0 no effect (a plain border in line 7's first colour, no lines: rainbow's is black), 1 classic, 2 sloppy (SlopLoad's own, in line 7's colours: what it starts with), 3 thin, 4 mixed, 5 and, 6 ora, 7 eor, 8 line (1 and 3-8 the effects of classic loaders, starting from line 7's first colour, line's border; and, ora and eor ask their value, 0-15, line **the line's colour**), 9 block (the border a colour a block, through all 16). Then, where it shows (a plain border: no effect, or one colour; thin and eor), **a colour on each page loaded?** (`+CYCLE`, the PC tool's `-cycle`; for line, **the border a colour on each block?**; not asked under classic, mixed, and and ora, which change the border with every pulse), and for anything with bars, unless the cycle is on (it keeps them on), **keep the loading bars in the border while the module or music plays?** (`+DURING`, the PC tool's `-showstripes`; without it the border is plain once the module or the music starts, and the music plays either way; a module whose header doesn't leave the border alone is refused, `THE MODULE KEEPS ITS BORDER`). As the PC tool's `-stripes`: a palette's colour lookup makes the loader's interrupt 4 cycles longer, so with a module showing every pulse is 212 cycles or more (208 otherwise); an effect 8-12 cycles (216 for and, ora, eor and line, 218 for classic, 220 for thin and mixed); rainbow, a plain border and block cost nothing. |
| 9 | write to | 1 cassette, 2 .tap file; for a .tap file, its drive and file name [the name on tape's printable characters with .TAP]. With an REU or SuperRAM: write it in one go from it? [Y] |

What shows follows from lines 3 to 5: the module (the tune playing
beside it, if there is one), the tune alone with the screen off, or,
with neither, nothing (the screen off: the fastest). Once the program is
in, the tune fades out and the program starts, unless the module's
ending was asked for (line 3, or line 4 for a second: SPACE, or the
game's end) or a picture module keeps its own (PICTURE-LM's line 8).

**To a cassette:** put a blank tape in, wound past its clear leader, and
press RECORD and PLAY when asked. SlopLoad 64 writes the KERNAL's file
and the loader, then the blocks (4 KB each). The screen goes blank while
it writes (the VIC's bad lines would upset the timing); between blocks it
stops the motor, reads the next block from the disk and works out its
coding, then starts the motor again ("BLOCK 3 OF 16: $2801-$3800"). With
an REU (an Ultimate has one built in: switch it on in its menu) it reads
and codes every block first, then writes the whole tape without stopping.
**DONE.** at the end; press a key for the menu.

**Any KERNAL, JiffyDOS too.** SlopLoad 64 drives the cassette itself:
its own pulse writer, timed by the C64's timer, and its own motor
control, with its own interrupt routine running instead of the KERNAL's
(which, in a stock KERNAL, starts the motor whenever PLAY is down). It
never calls the KERNAL's tape routines. So a C64 with JiffyDOS, or with
any other KERNAL that gave up the tape code for something else, writes
the same cassette as a stock one, and the switch can stay on JiffyDOS
for all the disk reading. Loading the tape is another matter: it starts
with a file the KERNAL loads, so the machine that loads it needs a
KERNAL with its tape routines. On a JiffyDOS machine, switch to the
stock KERNAL to try the tape (JiffyDOS answers a tape LOAD with
`ILLEGAL DEVICE NUMBER`).

**The motor stops.** Each stop leaves a seam on the tape: a gap, then a
stretch recorded while the motor was still speeding up, which plays back
too fast. SlopLoad 64 puts every seam inside a block's pilot (0.5 s of
it, against 0.08 s written in one go): the loader measures the tape's
speed again every 64 pilot pulses and goes by the last measurement, so
the slow start costs nothing as long as about 80 steady pilot pulses
follow it. The data itself is never written while the motor changes
speed (a 0.1 s trailer after each block lets the motor's stop fall after
it). Playing back, the tape runs straight through. In VICE, with the
motor modelled speeding up from standstill over 0.25 to 0.52 seconds at
every seam (`tests/seams.py`), every tape loaded, a 63 KB program's 24
seams included. To see what your deck does, write a tape with SlopLoad
64, dump it back to a .tap (TAPuino, DC2N, an Ultimate's tape capture)
and run:

```bash
python3 tools/seamcheck.py dump.tap
```

For each seam: how long the slow start lasts on the tape, and how many
steady pilot pulses are left before the block (the loader needs about
80; a 0.25-second spin-up leaves about 950).

**To a .tap file:** the drive needs room. A .tap holds every pulse as a
byte, so it is about six times the program: a 6 KB program with
Crossy-Load is about 510 blocks, a 37 KB one about 1,000, a full 63 KB
one about 1,600. A 1541 has 664 free on an empty disk; a 1581 has 3,160;
a CMD drive or an SD2IEC has plenty. SlopLoad 64 works out the size,
reads the drive's BLOCKS FREE and refuses if it won't fit. Without
expansion memory it reads the program twice (once to choose each block's
coding and size the file, once to write it).

### Modules, music and pictures

**Modules** are `.lm` files (loader modules; a `.lg` from 0.4.0 or
before only needs renaming): a module written to the standard in
[MODULES.md](MODULES.md), built by `tools/build.py` (which writes
`build/modules/NAME.lm`) and copied onto any disk. The ones on SlopLoad
64's assets disk are demos (`flappy-load.lm`, `crossy-load.lm`, `squeeze-load.lm`, `rubble-load.lm`, `bounce-load.lm`,
`chute-load.lm`, a sixth game, `mix-load.lm`, a mixing desk for the tune, `ozgold.lm`,
the OZ GOLD loading screen (a PETSCII screen: choose `ozgold.slm` on
line 5 for its medley), `petscii.lm`, another
PETSCII screen, `hello-load.lm`, LMGUIDE.md's
balloon, and `pages.lm`, pages to read); a module of your own goes beside them, or on a disk of
its own (one you assembled yourself, on the C64 or anywhere: PRG-LM, below, makes its
`.lm`). A `.lm` is the module alone, with no music: choose a tune (5) to play beside it, as on a PC
(`-module flappy.lm -sid enigma.sid`). A **PETSCII screen** of your own becomes one with PETSCII-LM
(below) or `tools/petscii.py` on a PC. SlopLoad 64 checks the file is a module, that it keeps
out of the loader's memory and that its timing jitter is within what the
loader allows, and says where its parts go. If the module keeps them, it
then asks **once the program is in, it starts: 1 at once**, 2 on SPACE (`-wait`:
a game plays on, a loading screen holds at 000) or 3 at a game's end
(`-waitgame`), each offered if the module keeps it, and what its status
line counts: the percentage, **the blocks still to load** (`-countdown`)
or **the time to load** (`-timeleft`: minutes and seconds). A PETSCII
screen's counter isn't asked about: it counts blocks here (the PC tool's
`-timeleft` makes it count seconds);
the line shows `+space` or `+end`, and `+blocks` or `+time`, after the
module's name. For the time, SlopLoad 64 reads the program's blocks once
more before it writes anything (`choosing each block's coding`, a dot a
block) and adds up what they take on this tape, to within a second or
two; in a chain the second module counts it. To take the module off again, choose 0 at line 3; 0 at line 4
takes the second off, and at line 5 the tune.

**Two modules, one after the other** (a chain, the PC tool's `-then`):
line 4 is a second module, after the first: choose another `.lm` the same
way (with no first on line 3 it says so). The first shows while the
second's parts load, then the second while the program loads, the tune
playing on through both (as on a PC: [above](#two-modules-one-after-the-other--then)).
The typical pair is a PETSCII screen with a scroller and counter, written by
PETSCII-LM, then a picture's module from PICTURE-LM. The wait and count
questions are then the second's. Where the two would share memory, one
moves a VIC bank down, as on a PC: the first if that clears them, else the
second, and line 4 says which (`THE FIRST GOES A VIC BANK LOWER`, or `IT
GOES ...` for the second). Two that both keep a screen at $BC00 (a
PETSCII screen, OZ GOLD) chain too: the second's screen waits aside
while the first shows (`ITS SCREEN AT $FB00 TILL THE SWITCH`) and
takes its place when the second starts. Two that can't be parted are
refused (`THE TWO MODULES SHARE MEMORY`). A module file longer than SlopLoad 64's
12,282 bytes of room (a picture from PICTURE-LM with its list of
relocations) is read to there: its parts must fit, and it doesn't move.
The other module does, if its own list is 512 bytes or less: every demo
module's but Crossy-Load's (613), which can't follow a picture on a C64
(on a PC it can). The second
needn't fit in memory beside the first: only its header and where its
parts go are kept, and its bytes are read from its file again as the
tape is written, as the program's are, so leave its disk in the drive.
One thing differs from the PC tool, to keep the code small: the
program's bytes in the first module's memory load after the second, with
the screen off, rather than while it runs.

**Music** is a SID tune of at most 4 KB (4,096 bytes of tune), as a
`.slm` file: a tune already tried out, with the stores the loader can't
allow taken out. Two ways to make one:

- **On the C64, SID-SLM** (on the same disk; below) tries a `.sid`, or
  a PRG tune saved by a music editor (DMC, EMS, Future Composer...), out
  and writes its `.slm`.
- **On a PC, `tools/sidstrip.py tune.sid tune.slm`** (or `tune.prg`,
  with `-init`, `-play` and the rest as its help says): a five-minute
  check instead of SID-SLM's one, and the tune can then also be moved to
  another page when it is in the module's way.

A tune with many songs is often over 4 KB as a whole though each song
uses much less: SID-SLM's cut (offered at its RETURN, below), or
`tools/sidstrip.py big.sid song3.slm -song 3 -cut` on a PC, keeps only
that song's part (Your own music, above), and the `.slm` goes on the
disk for SlopLoad 64.

A tune that can play but not beside the chosen module is refused when you
press RETURN (`REFUSED: THE MODULE'S ZERO PAGE $003B`), so it can still go
with another module or alone.

The tunes on SlopLoad 64's disk are the demo tunes (Enigma Street,
SlopLoad, OZ Gold), as `.slm` files made on the PC (they can move) and
as `.sid` files for SID-SLM. They are in SlopLoad's own player: a `.slm`
made on the PC goes at $C000 beside a game, which keeps its sound
effects, as on a PC. A tune that stays where it is (a `.slm` made by
SID-SLM) plays with all three voices, without them.

**Pictures** are modules: PICTURE-LM (below, on the tools disk too) makes a
picture, in any of 16 C64 formats, into a `.lm`, with up to two loading
sprites and its own ending (wait for SPACE or fire), and SlopLoad 64
takes it as any module (3), with a tune beside it (5). The
assets disk's `SLOPLOAD.KOA` is a picture to try PICTURE-LM with. (Up to 0.12.0
SlopLoad 64 also read Koala and hires pictures itself, on a line of its
own; moving them out made the room for line 7's colours of your own and
line 8.)

### What's different from the PC tool

- **The same format, coded the same way:** each block's pulse set and
  coding (2 bits a pulse or the prefix code) chosen for its data, the
  module's share of the CPU kept in every frame. The PC tool's
  `tools/c64model.py` is SlopLoad 64 in Python, and the tests compare
  them byte for byte.
- **A little longer on tape:** a 63 KB program with Crossy-Load at speed
  0 is about 188 seconds written a block at a time, 178 in one go (an
  REU, SuperRAM, or a .tap file), against the PC tool's 171: its 2-bit
  coding takes the best key for each pair of bits rather than the best of
  all 256, and written a block at a time each block has a longer pilot
  (0.5 s, for the motor to come up to speed) and a short trailer.
- **Tunes:** 4 KB at most, as a `.slm`; SID-SLM tries a `.sid` for a
  minute (the PC: five); only a `.slm` made on the PC can be moved, and
  only when it must be (the PC tool moves a tune wherever it costs the
  program least).
- **Not there:** sound files, precompensation, `-nomotor`, tape sides,
  a program in more than one file (`-also`), a game's later files
  (`-levels`), the alignment section (`-align`), the screen on in the
  loader's own parts (`-screenon`), and the block size and
  leader length options. Pictures and their
  loading sprites are PICTURE-LM's: it makes them into a module that
  SlopLoad 64 takes, in VIC bank 3 (the PC tool picks the bank for a
  picture given as `-module`).

### Expansion memory and accelerators

- **REU** (any Commodore 17xx or compatible, an Ultimate's, one on a
  SuperCPU or a C128), or a **SuperCPU's SuperRAM**: SlopLoad 64 reads
  and codes the whole program into it, then writes the tape in one go.
  On a cassette that means no motor stops: a shorter tape (the pilots
  between blocks are the PC tool's, 0.08 s instead of 0.5 s, and no
  trailers) and writing at tape speed from start to end. For a .tap
  file, the program is read once instead of twice (SuperRAM is for .tap
  files only, see above). It needs about as
  much as the program and the module take, up to twice that for data the
  prefix code suits: a 128 KB REU holds most programs, 256 KB any. If
  it doesn't fit, SlopLoad 64 says so and writes a block at a time. SuperRAM is
  taken from the free area CMD's ROM keeps (so a RAM disk there is
  safe); an REU is written over (what each 64 KB bank held at its first
  byte is put back after sizing it, nothing else).
- **Accelerators** make the coding between disk and tape quicker:
  a **SuperCPU** runs at 20 MHz throughout; an **Ultimate 64** with its
  turbo registers switched on in its menu runs at its top speed while
  coding; a **C128** in C64 mode uses 2 MHz while the picture isn't being
  drawn (the top and bottom borders, about a third of each frame). For
  the disk and the tape an Ultimate and a C128 go back to the C64's own
  speed (the serial bus fails at 2 MHz), so the time spent reading the
  disk stays the same; a SuperCPU's own ROM serves the disk at 20 MHz.

### Messages

| message | means |
|---|---|
| `NO DRIVE THERE` | no drive answered on that number (one with no disk in it says so itself: `74,DRIVE NOT READY,00,00`) |
| `IT MUST BE IN $0801-$FFF9` | the program loads below $0801 or runs past $FFF9 |
| `READ ERROR` | the program couldn't be read |
| `THE FILE HAS CHANGED: CHOOSE IT AGAIN` | the program, or a module, isn't the file it was when it was chosen (longer or shorter, or another file of its name): choose it again on its line. A program that is as long as it was is mastered as it is now |
| `A FILE CAN'T HAVE THAT NAME` | a .tap's name with a character of the drive's own (`" * , : = ?`), or one that starts with `$`, `#` or `@` |
| `NOT ENOUGH ROOM ON DRIVE 9: 1602 BLOCKS NEEDED, 664 FREE` | the .tap won't fit: put another disk in and press RETURN to look again (nothing is lost), or another key to stop and choose another drive |
| `TOO BIG TO WRITE IN ONE GO: A BLOCK AT A TIME` (too big for the expansion memory) | it goes on without it |
| `THE REU DIDN'T KEEP WHAT WAS WRITTEN` | the REU failed its check: master again without it |
| `NO CODING FITS THE MODULE'S SHARE` | the module asks for less of the CPU than the loader needs: a slower speed |
| `NOT A MODULE (.LM)` | the file isn't a module in the standard's form |
| `TOO LONG FOR SLOPLOAD 64` | the file is bigger than SlopLoad 64 has room for |
| `REFUSED: ...` | the tune can't be used, and why (it stays on line 5, in red, until another is chosen; RETURN says why again) |
| `THE MUSIC WAS REFUSED: ... CHOOSE ANOTHER, OR NONE (5)` | the tune chosen at line 5 can't be used, and why |
| `NO ROOM BESIDE THE SHOW MODULE` | the tune alone and the show module that plays it don't fit together beside the loader |
| `A SUPERCPU CAN'T REACH THE CASSETTE: WRITE A .TAP FILE (9), OR SWITCH IT OFF` | choose a .tap file, or switch the SuperCPU off for a cassette |
| `CHOOSE A PROGRAM FIRST (1)` | RETURN with no program on line 1 |
| `IT'S EMPTY` | the file has nothing in it |
| `ITS JITTER IS OVER 64: THE LOADER CAN'T ...` / `IT NEEDS THE LOADER'S MEMORY` | a module the loader can't run beside |
| `THE TWO MODULES SHARE MEMORY ...` | a chain's two modules overlap, even with one of them a VIC bank lower and the second's screen loaded aside: two pictures (neither moves on SlopLoad 64), or a module made with SlopLoad 0.17.0 or before (no relocations: make it again) |
| `THE PROGRAM LOADS WHERE THE MODULES ARE: THE SECOND WOULD SHOW FOR NO TIME` | a chain with a program that covers both modules' memory |
| `TOO MANY BLOCKS` / `TOO MANY PULSE SETS ON ONE TAPE` | more than the tool's tables hold (40 blocks; the pulse sets' tables) |
| `$033C WAS OVERWRITTEN: LOAD AGAIN` | the tool's tables in the tape buffer were changed (a cartridge or a freezer): load SlopLoad 64 again |
| `STOPPED.` | after one of these while the tape is being made, or RUN/STOP at "press record and play"; the others go back to the menu. A .tap that was begun and isn't whole is taken off the disk again |

Anything the drive itself says (`62, FILE NOT FOUND,00,00`) is shown as it
is.

### The TAP writer: a .tap to a cassette

The same disk has the **TAP writer**: any .tap file (SlopLoad's, from
the PC tool or SlopLoad 64, or any other) written to a real cassette by a
C64, for when there's no PC with a tape interface. It needs an REU of
512 KB or more (a Commodore 1750 or larger, an Ultimate's, a C128's in
C64 mode): a cassette takes a pulse every few hundred cycles, far faster
than a disk drive can deliver bytes, so the whole file goes into the REU
first.

```
LOAD"TAPWRITER",8
RUN
```

1. **Drive with the .tap file** [8], and **its file name**. At the name,
   `$` lists the drive's directory (`$:SL*` the names starting SL; 20
   lines, then a key for more) and `@` is the disk as in SlopLoad 64:
   its status, then commands (`S:OLD`, `I`, an SD2IEC's `CD:TAPES`...)
   until RETURN alone; then the name is asked again.
2. It reads the file into the REU, a dot every 16 KB (RUN/STOP stops
   it), then says how big and how long it is: `119 KB, 0:47 OF TAPE`.
3. **Press RECORD and PLAY.** The screen goes blank while it writes; the
   border changes colour every 64 KB, so you can see it's going.
4. **DONE.** Then RETURN writes the same tape again, to another cassette
   (the REU still holds it), Q goes back to BASIC, and any other key
   asks for another .tap.

What fits: about 3 to 4 minutes of a SlopLoad tape per 512 KB of REU at
speed 0 (a 63 KB program with Crossy-Load is about 400 KB). The writer
says `TOO BIG FOR THE REU` for one that doesn't.

How it writes: every pulse as long as the file says, each pulse's start
within a few cycles of where it should be (the C64's timer times them).
A pause in a version 1 .tap is written as long as it says; a version 0
file's overflow bytes as 2,048 cycles. A `-hires` .tap (every pulse as an
exact count) is rounded to 8 cycles, finer than the writer's own timing
anyway. The counts are taken at the machine's clock, so write a tape for
PAL machines on a PAL C64.

Reading is at the drive's speed through the KERNAL: slow on a stock
drive, a few hundred bytes a second, and much quicker with JiffyDOS or a
fast SD2IEC. The writing is the TAP writer's own, as in SlopLoad 64
(its own timing, motor control and interrupt routine, never the KERNAL's
tape routines), so JiffyDOS, or any KERNAL without tape code, can stay
switched on for the whole job. Not with a SuperCPU switched on (it can't
reach the cassette port).

In VICE, put the .tap on a disk image (a .d64 or .d81), not in a host
folder: VICE's host-folder drive sees the tape inside a .tap and hands
over its first file instead of the .tap itself (whatever the file is
called), and the writer says `NOT A .TAP FILE`. A real drive or an
SD2IEC gives the file as it is.

### The TAP reader: a cassette to a .tap

The other way about: `LOAD"TAPREADER",8` (the tools disk, or the 1581 disk)
and `RUN`, on a C64, a C128 in C64 mode or an Ultimate 64 with an REU of
512 KB or more. It says **PRESS PLAY ON TAPE**, then reads the cassette
with the screen off: every pulse timed by the C64 itself and kept in the
REU, a byte a pulse as a .tap has them (a 512 KB REU holds about half a
million pulses, nearly three minutes of a fast tape and more of a slow
one; a 16 MB one a whole C90 side). It stops when the deck stops
(press STOP, or let the tape run out on a deck that stops itself) or
when RUN/STOP is held. It then says what it has (`175 KB, 1:09 OF TAPE`),
asks for a drive and a file name (`$` and `@` as everywhere; `.TAP` is
added), and writes a version 1 .tap: the file any emulator, a TAPuino or
the TAP writer takes. RETURN afterwards writes it again, to another
disk; another key reads another cassette.

- **How exact:** an edge is timed to 11 cycles, so most pulses (two in
  three or more, in the emulator) come out as the very byte a perfect
  dump would have and the rest one either side (8 cycles). A pause
  is kept to the cycle (to 17 seconds; a longer one is cut to that).
- **How fast:** it needs about 145 cycles a pulse, enough for a SlopLoad
  tape's shortest (168 cycles) and for the usual turbo loaders; pulses
  shorter than that come out with their lengths smeared.
- **The time before the first pulse** isn't kept, nor the part pulse
  when the deck stops.
- **The file is big:** a byte a pulse. A minute of tape is 100 to 200
  KB, so a 1541's disk holds a minute or so: a 1581, a CMD drive or an
  SD2IEC for more.
- **A pulse more, now and then:** a file that would be exactly as long as
  a disk image gets a short pulse or two in front, since VICE would take
  it for a disk.
- It reads what the head gives: a dump from a deck out of line carries
  that. An NTSC C64 counts its own clock's cycles (3.8% more a pulse
  than a PAL one), and the file has those.
- Not with a SuperCPU switched on (it can't reach the cassette port).

### DECK-CHECK: which speed your deck can take

On the tools disk (and the .d81). A real deck needs margin, and how much is
the deck's own. The PC tool measures it from a dump of a test tape
(`-analyse`, under Real cassettes); DECK-CHECK does it with the C64 and
the datasette alone. `LOAD"DECK-CHECK",8` and RUN.

| line | |
|---|---|
| 1 write | a test tape, to a cassette you can write over, wound past its clear leader: every pulse set SlopLoad 64 writes (19), a pilot and 6,156 known pulses of each. A minute and a half; RECORD and PLAY when asked |
| 2 read | that tape, rewound, read back: PLAY when asked (the screen goes off, the border shows the pulses). Every pulse is timed, and for each set worked out: the tape's speed, wow (its slow drift), flutter (the scatter from pulse to pulse), the margin its worst pulse left, the pulses that would be misread. First what it comes to: **SlopLoad 64's speed (its line 6) for tapes written and loaded on this deck**, with a module and with the screen off. `1` there shows every set's line |
| 3 watch | any tape's pulses as they come (PLAY when asked; a key leaves): of each 128, the commonest length, how many cycles the pulses about it spread over, how many lie elsewhere, and a picture of them, 2 cycles a column. It knows nothing of what the pulses should be, so any tape will do. **For a head's screw, play a commercially duplicated original** (its leader is a steady tone) and turn for the narrowest peak |
| 4 check | a SlopLoad cassette, rewound: each block read as the loader reads it with the screen off (nothing is loaded), its check byte tried and any gap in it found (the recorder stopped, a dropout). Blocks read, bad and missing (a tape begun too late misses its first; a block whose header is damaged counts as missing), and whether the program's end was reached; `1` lists them (the first 160). The alignment program of a tape made with `-align` is read as part of it |
| 5 jitter | the edge jitter of the module the speed is judged for: 48 for most, 56 or 64 for a picture with one or two loading sprites |

- **The speed it names holds for tapes written and loaded on this
  deck.** It is the fastest whose pulse sets all keep 15% of the quantum
  after the loader's own timing (8 cycles with the screen off, the
  jitter with a module): the PC's rule, for the one speed SlopLoad 64
  has. A set not read counts as not safe, so play the tape from its
  start.
- **The test tape says nothing of the head's alignment.** A tape
  written and read on one deck carries that head's tilt both ways, and
  the deck's speed error too: both cancel out. It measures wow and
  flutter. A tape meant for other people's decks should be written on a
  deck first aligned to a commercially duplicated original (line 3
  shows that tape's pulses), and a speed or two under the one named
  here.
- Its own timing is a few cycles coarse, which leans the margins to the
  safe side.
- **A tape needs a DECK-CHECK as new as the release that made it**: a
  block's check byte changed after 1.0-rc29, and that release's
  DECK-CHECK (and `-info`) finds no blocks on a later tape and says it
  won't load. This one reads the older tapes too.
- **A check that passes** says every block reads with the screen off. A
  module's blocks load with the screen on: there the speed counts.
- **The check ends with the program it began with.** On a side of several
  programs, press 4 again for the next, the tape left where it stopped.
  The files `-levels` puts after a program are not checked: they are read
  by that program's own loader, and by themselves they'd be called bad.
- Not with a SuperCPU switched on (it can't reach the cassette port).
  On a PC, `tools/deckmodel.py -write test.tap` makes the same test
  tape, and `-read dump.tap` says of a dump what DECK-CHECK would.

### PETSCII-LM: your PETSCII screen as a module

Also on the disk, **PETSCII-LM** makes a PETSCII screen into a
module (`.lm`): choose it in SlopLoad 64 as the module (3), and the screen
shows while the program loads, with the music you choose (5), and the
program starts as soon as it's in.

```
LOAD"PETSCII-LM",8
RUN
```

PETSCII-LM shows a menu, as SlopLoad 64 does: `*** PETSCII-LM 1.0-RC30
***` (the release) at the top, then lines 1-8, one setting each. Press a
line's number to change it, as often as you like and in any order: the
screen clears and its name appears in a light blue bar at the top, with
its questions below (a choice as numbers: 1, 2), and the menu comes back
with the change. **S** shows the screen as the module will show
it (the message's start on its row, in its colours, the rows next to
it cleared). **RETURN** writes the module, **@** is the disk (its status
and commands, `$` its files, as SlopLoad 64's @), **Q** goes back to
BASIC. At a file name, `$` lists the drive's files and `@` alone opens
its commands, and the name is asked again.
After writing, the menu comes back with everything as it was, so
another screen, or the same screen with another message, is one change
away.

| line | setting | what it asks |
|---|---|---|
| 1 | screen | the **drive with the .pet file** [the one PETSCII-LM loaded from] and **its file name**. A `.pet` file is Petmate's export: 40 x 25 characters in the C64's upper case or lower case set (`demo.pet` and `serial.pet` on the assets disk are two). A key shows the screen as it will look; another goes back to the menu. RETURN alone at the name keeps the screen there is. **0** as the drive makes **a blank screen** instead, for a scrolling message alone: spaces in white on **its background colour** [0] (the border the same, the upper case set); the menu shows `BLANK`. |
| 2 | message | **a scrolling message**, in an editor of its own: a field of five lines (200 characters) in the screen's case, as the module will show it. Typing goes in at the cursor; the cursor keys move it (up and down a line), DEL takes the character before it, INST puts a space in, HOME goes to the start and CLR (SHIFT HOME) empties it. RETURN ends it; empty is no message. The menu shows its start. |
| 3 | row | **its row** [24], listing the rows that need nothing cleared. The rows above and below the message are cleared when the module is written if anything is on them, and it says so here (`ROW 23 WILL BE CLEARED FOR IT`): the message scrolls in a split of the screen (the fine scroll set before its row and put back after it), and while the loader runs that split can come a few lines late, into the rows next to it, where anything drawn would shake sideways. Your screen itself is kept as it is, so choosing another row later brings those rows back. |
| 4 | speed | **its speed** [2], 1-4 pixels a frame |
| 5 | colours | **the message's colours: 1 as on the screen, 2 edit them** (below) |
| 6 | counter | **a block counter: its row** (RETURN: none), then **its column** (the first of its three digits). Not on the message's rows (its own, the one above and the one below). |
| 7 | font | **the drive with the font** and **its file name**: a font of your own, a `.64c` file as Petmate imports one (a load address, then up to 2,048 bytes, 8 a character). With a screen read, a key shows it in the font, as `S` does. RETURN alone at the name keeps the font there is; `-` goes back to the C64's own. The menu shows the font's file, or `THE C64'S OWN`. A Petmate screen drawn in an imported font exports to a `.pet` that says upper case: give it its font here. |
| 8 | sound | **the sound while it loads: 1 the music, if the tape has a tune, 2 Novaload's screech** [1]. 2: each byte of the program, as it loads, is the pitch of a sawtooth on voice 1, as Novaload's loader made it (`tools/petscii.py -screech`). With the counter (line 6), it makes a Novaload-style loading screen. The screech has the SID: start the tune with a second module (SlopLoad 64's music line, 3) or it is cut off when the screen starts. The menu shows `NOVALOAD'S SCREECH` or `THE MUSIC (IF ANY)`. |

Lines 3-5 are grey while there is no message.

**The message's colours.** The message scrolls through its row's colour
memory, which stays put, so each column keeps its colour as the
letters pass through it. `2` at line 5 opens an editor of its own, on
the screen's own border and background: the row with the message's
start in it, under it a bar showing every column's colour (a column of
spaces shows its colour there too), and an arrow under the column
you're on. LEFT and RIGHT move along columns 1-39, HOME goes to column
1. The C64's colour keys (CTRL or C= with 1-8) put that colour in the
column and move on to the next, so a run of colours is typed like
text. `F` gives every column the colour of the one you're on, `P` puts
the screen's colours back, RETURN ends it. Column 0 always shows the
background: the message leaves the row there, a character at a time.
The edited colours go with the message's row: change the row and they
move with it. `1` at line 5 goes back to the screen's.

**Writing it** (RETURN at the menu): **the module's name** [the
screen's, ending `.lm`; a blank screen has none: type one]; RETURN takes it. If the file is there already,
it asks before replacing it. It says which rows it cleared for the
message.

It writes the same file `tools/petscii.py` makes on a PC with the same
settings (about 4.8 KB, 20 blocks, and the message; a font of its own
adds 8 bytes a character the module shows, cut as on the PC). It
refuses a file that isn't a 40 x 25 `.pet`, and a font file too short
to hold a character. The message's editor and the colour editor show
the C64's own set; `S` and the screen's preview show the font.

### PETSCII-ED: draw or change a PETSCII screen

Also on the disk, **PETSCII-ED** is a small PETSCII screen editor: it
reads and writes the `.pet` files PETSCII-LM makes into modules (and
Petmate exports), and shows the screen in a font of your own, to try
one before PETSCII-LM puts it in a module.

```
LOAD"PETSCII-ED",8
RUN
```

Its menu, as the other tools': `*** PETSCII-ED 1.0-RC30 ***` at the top,
lines 1-5, then the keys, and the editor's keys under them.

| line | | |
|---|---|---|
| 1 | screen | **drive with the .pet file** [the one PETSCII-ED loaded from] and **its file name** (`$` lists the drive's files, `@` its status and commands; RETURN alone keeps the screen there is); **0** as the drive: **a new, blank screen** (spaces in the pen's colour). It starts with a new one. A file that isn't a 40 x 25 `.pet` is refused and the screen kept. The menu shows the file, and `(CHANGED)` once it is edited and not written; with a changed screen, reading another or a new one asks first |
| 2 | colours | **its border colour 0-15** and **its background colour 0-15**, the screen's (in the `.pet` file) |
| 3 | pen | **the pen's colour 0-15**: the colour typed in, the sixteen listed in their colours (CTRL or C= with 1-8 changes it in the editor too) |
| 4 | case | **1 upper case and graphics, 2 lower and upper case**, the C64's two sets (in the file too; grey with a font of its own) |
| 5 | font | **drive with the font (.64c)** and **its file name**: the editor shows the screen in it (as PETSCII-LM reads one: its load address, then up to 2,048 bytes, the rest blank). RETURN alone keeps it, `-` the C64's own again |

RETURN edits the screen, `W` writes it (**drive to write it to**, the
screen's, and **its name**, the screen's or `screen.pet`; asked before
replacing a file), `@` is the disk, `Q` quits (asked first if the
screen isn't written).

**The editor** is the whole screen: the screen itself, its border,
background and case (or font) as it will show, a blinking cursor in the
pen's colour. The keys type as on the C64: letters and SHIFT and C=
with a key for the graphics, CTRL 9 and CTRL 0 reverse on and off, CTRL
or C= with 1-8 the pen's colour; the cursor keys, HOME and RETURN move
(to the next row's start past column 39); DEL puts a space over the one
before. **F1** shows all 256 characters, 16 a row, in the font and the
pen's colour: the cursor keys choose (the one chosen blinks), RETURN
puts it in at the cursor, F1 or F7 goes back without; with a font of
your own, it's the way to find its characters. **F3** colours the one
under the cursor with the pen's colour and moves on, **F5** gives the
pen the colour under the cursor, **F2**, **F4** and **F6** step the
border, the background and the case on, and **F7** (or RUN/STOP) goes
back to the menu. CLR does nothing: a new screen is line 1's.

### PAGES-LM: instructions to read while it loads

A module of pages: a game's instructions, a story, the credits, which
the player reads while the program loads and turns with the stick in
port 2 (right or fire: the next page, and from the last round to the
first; left: the one before). PAGES-LM makes it from text files and
PETSCII screens. It is on the tools disk:

    LOAD"PAGES-LM",8
    RUN

Its menu is SlopLoad 64's: a line's number changes it, in any order.

| line | | |
|---|---|---|
| 1 | module | **the module to build on** and its drive: a PETSCII screen's module, whose code PAGES-LM uses. `PETSCII.LM` on the assets disk will do (return alone at its name takes it), or one PETSCII-LM made, with the screech if you chose it there; its own screen and message are left out. One from before this release can't show pages, and one with a font of its own is refused: PAGES-LM says so |
| 2 | pages | **a file of pages**, added after those there are: its drive and name (`$` lists the drive's files). A `.pet` screen, as PETSCII-ED saves one, is a page; a text file is as many pages as it runs to (below). The menu shows how many pages there are and how many bytes they take of those that fit |
| 3 | counter | **a block counter's place** on every page: its row (return alone: none) and its first digit's column. It starts as the module's own. Leave its three cells free on your pages |
| 4 | seconds | **the seconds a page shows** before the next comes by itself; 0 leaves it to the stick |

**S** shows the pages one after another as the module will (a key for
the next, the back arrow to stop). **C** clears them, to start again.
**Return** asks for the module's name, the first file's with `.lm` for
its ending, and writes it to that file's drive. **@** is the disk, as
in SlopLoad 64; **Q** quits. Then master with SlopLoad 64, the new
`.lm` as line 3's module. It is the file `tools/petscii.py` makes on a
PC from the same files, byte for byte.

**A text file** is one an editor or a word processor on a C64 saves as
a sequential file, in PETSCII:

- a line is a row of the page; 40 columns are kept and the rest of a
  longer line is dropped (nothing is wrapped: lay the lines out as you
  want them);
- a colour code colours what follows, as it does on the screen; the
  text is light green until the first;
- RVS ON and RVS OFF reverse it, and a line's end turns it off;
- CLR (shift and CLR/HOME, typed in quote mode) starts a new page, and
  so does a 26th line;
- lower and upper case, on a black border and background.

`PAGES.SEQ` on the assets disk is one to look at: the three pages of
`PAGES.LM`. A screen from PETSCII-ED can be any page, the first too:
the first page's character set, border and background are every
page's, and a page in the other character set is refused.

About 4,600 bytes of pages fit, packed: nine or so of text, fewer of
pictures. When a file's next page won't fit, PAGES-LM says so and
leaves the rest out. On a PC, `tools/petscii.py notes.txt -seq
notes.seq` writes a plain text file's pages as such a C64 text file.

### PICTURE-LM: a picture with loading sprites, as a module

Also on the disk, **PICTURE-LM** makes a picture, up to two loading
sprites over it and its ending into a module (`.lm`): choose it in
SlopLoad 64 as the module (3), with a tune (5), and it shows while the
program loads. It is the module the PC tool makes of a picture given as
`-module` (the same show module), in VIC bank 3.

```
LOAD"PICTURE-LM",8
RUN
```

The menu works as PETSCII-LM's: a line's number changes it, **S**
shows the picture with the sprites as the module will show them,
**RETURN** writes the module (the picture's name, ending `.lm`), **@**
is the disk (its status and commands, `$` its files, as SlopLoad 64's
@), **Q** goes back to BASIC; the settings stay for the next. At a
file name, `$` lists the drive's files and `@` alone opens its
commands, and the name is asked again.

| line | setting | what it asks |
|---|---|---|
| 1 | picture | the formats it reads (listed first), then the drive and the file: a picture in any of the formats below; it says which it found (`A PICTURE IN ADV ART STUDIO`) |
| 2 | sprites | what a sprites' file is (said first), then the drive and the file: one or two sprites, 64 bytes each (3 bytes a row, 21 rows, a spare byte; 63 will do, a `.prg`'s load address skipped); `-`, or drive 0, for none. `CASSETTE.SPR` on the assets disk is one: a cassette, white, 24 by 15 pixels (`pictures/cassette.spr`, made by `pictures/mkcassette.py`) |
| 3 | where | the sprites' lines (3-7) are set in under line 2, grey with no sprites. Their top left on the picture: x (0-319) and y (0-199), the sprites wholly on it (else S and RETURN say `THEY RUN OFF THE PICTURE: MOVE THEM (3)`); BOTTOM RIGHT until set |
| 4 | colours | their colour, or up to 32 they flash through, typed as hex digits (`1FCB0BCF`); the menu shows each digit in its own colour |
| 5 | speed | frames a colour [2] |
| 6 | mode | **the sprites: 1 hires, 2 multicolour**; for multicolour, then their two shared colours (the menu: HIRES, or MULTICOLOUR and the two) |
| 7 | size | **their size: 1 normal, 2 twice as wide and tall** |
| 8 | ending | **once the program is in: 1 it starts at once, 2 wait for space or fire** (the music fades out after it, as every module's) |
| 9 | loading | **the picture, as it loads: 1 whole, then shown, 2 drawn in as it loads** [1]. 2: as the first module it starts before its picture (its code, colours and sprites first), clears the bitmap, and the screen and bitmap load while it shows, appearing as their bytes come (a few seconds slower: the screen is on); the module's header +27 bit 6, as `tools/picturelm.py -drawin` |

**Picture formats.** PICTURE-LM, `tools/picturelm.py` and the PC
tool's `-module` take these C64 formats, each told apart by its length,
and by its load address where two share one:

| | format | bytes (with the load address) |
|---|---|---|
| multicolour | Koala Painter, and Interpaint, Face Painter, Run Paint (Koala's layout) | 10,000-10,007 |
| | Advanced Art Studio | 10,018 |
| | Blazing Paddles (load address $A000) | 10,242 |
| | Artist 64 / Wigmore (load address $4000) | 10,242 |
| | Image System | 10,218 |
| | Saracen Paint | 10,219 |
| | Vidcom 64, Dolphin Ed | 10,050 |
| | Dolphin Ed (load address $5800) | 10,242 |
| | Drazpaint (unpacked) | 10,051 |
| | Micro Illustrator | 10,022 |
| | CDU-Paint | 10,277 |
| | Paint Magic (one colour for all of colour RAM) | 9,332 |
| hires | Art Studio, Interpaint hires (load address $2000, $4000, $6000, $A000 or $E000) | 9,002-9,011 |
| | Doodle (load address $1C00 or $5C00) | 9,026-9,218 |
| | Image System | 9,194 |
| | Hi-Eddi (load address $2000) | 9,218 |

The layouts are RECOIL's (and, for those it lists, the ShowVIC
picture viewer's), and pictures from RECOIL's own examples were read
and shown in each of them. Packed files aren't taken (unpack them with the tool
that made them), nor FLI and its kind (the loader can't run under a bad
line on every raster line), nor a picture from another computer: that is
a converter's job.

**S** shows the picture as the module will, with the sprites flashing;
the **joystick in port 2 moves them** a pixel a frame, inside the
picture, and **fire keeps the place** (any key leaves them where they
were), as Tape Master Pro's sprite editor does. Lines 3-7 are grey with
no sprites.

It writes the same file `tools/picturelm.py` makes on a PC with the
same settings (`tools/picturelm.py loading.koa loading.lm -sprite
ball.prg -spritepos 200,40 -wait`), about 12 KB (49 blocks; 50 with two
sprites): VIC bank 3, the module and the colours at $C000, the screen
at $CC00 (to $CFE7; with sprites to $CFFF, their pointers at $CFF8 and
$CFF9 in it), the bitmap at $E000 and the sprites at $FF40. A program using that memory loads its part
there after the picture has gone (and then the ending can't happen). On
a PC, such a file goes in as `-module loading.lm` too.

### SID-SLM: a tune made ready for SlopLoad 64

Also on the disk, **SID-SLM** tries a tune out on the C64 and writes the
`.slm` file SlopLoad 64 reads for its music: a SID tune (`.sid`), or a
**PRG tune**, as a music editor on the C64 saves one (DMC, EMS, Future
Composer and the like: the player and the song in one program file, its
load address in its first two bytes).

```
LOAD"SID-SLM",8
RUN
```

Its menu works as SlopLoad 64's: each setting on a line, changed by its
number in any order (the screen cleared, the line's name in a light blue
bar over its questions), RETURN to try the tune out and write it, `@`
the disk, Q back to BASIC. The settings stay after a `.slm` is written.

| Line | Setting | What it asks, [the default] |
|---|---|---|
| 1 | tune | **drive with the tune** [8] and **its file name** (RETURN alone: as it was; so is a tune already chosen when the name isn't on that drive). `$` lists the drive's directory (`$:EN*` the names starting EN; 20 lines, then a key for more), `@` is the disk as in SlopLoad 64 (its status, then commands, `S:OLD`, `I`..., until RETURN alone). A PSID file is a `.sid`; any other a PRG tune (one named `.sid` that isn't a PSID is refused, `NOT A .SID`, as is an RSID: `RSID: TAKES INTERRUPTS`). Under the lines, the tune's place and size (`$1000-$177D, 1918 BYTES`) and its name. |
| 2 | song | a `.sid` with several songs (256 at most): **which one** [its start song]. 128 is the last a `.slm` can have (`PAST SONG 128`). |
| 3 | init | a PRG tune: how its init is called, `LDA #$00 : JSR $1000`: **init: lda #** [$00] (the song, for an editor whose player has several), then **jsr** [its load address], in hex. |
| 4 | play | a PRG tune: **play: jsr** [three past its load address]. |
| 5 | speed | a PRG tune: **play calls a frame, 1-8** [1] (a tune made to play two or four times a frame: with a module it must be 1, as a module plays music once a frame; a tune made for NTSC: 1-6, since 7 or 8 there is more than 8 a frame on a PAL machine, refused when it's tried, as `sidstrip.py` refuses it). |
| 6 | made for | a PRG tune: **the machine it was made for: 1 PAL, 2 NTSC** [1]: the machine its tempo was made on (SlopLoad keeps that tempo on the other). |

Lines 3-6 are grey for a `.sid`, which says them itself (its own init and
play are shown there). Most editors' players have init at the load
address and play three past it, so for those RETURN is all it takes.

1. RETURN tries the tune out: its init and 3,000 calls of its play
   routine (a minute of music) in a 6502 emulated in memory, noting
   what it touches: its zero page, the memory it writes outside itself,
   the stores the loader can't allow (taken out of the tune when they
   don't change its sound, as the PC tool's are), and its longest play
   call. The screen counts the calls. About two minutes on a C64 (the
   SlopLoad tune: 117 seconds; a C128 too: its 2 MHz needs interrupts
   the trial keeps off), much less with an Ultimate's turbo or a
   SuperCPU. RUN/STOP stops it (`REFUSED: STOPPED (RUN/STOP)`). A tune
   over 4,096 bytes (SlopLoad 64's limit) can have its song cut down to
   the part it uses first: `IT IS 8318 BYTES, OVER 4096: CUT IT DOWN TO
   ONE SONG (TO 2 HOURS; Y/N)?` N refuses it (`REFUSED: OVER 4096
   BYTES`), Y cuts it (below; a PRG tune's song is the one init's A
   picks).
2. It says what it found (`PLAYS ONCE A FRAME`, `PLAYS 2 TIMES A FRAME`,
   `LONGEST PLAY CALL: 2253 CYCLES`, `ZERO PAGE: $70-$7F`, `WORKSPACE:
   NONE`), or why the tune can't play beside the loader (`REFUSED:
   LOADER'S ZERO PAGE $0002`, `REFUSED: CRASHES: A BRK $1003`: with a
   PRG tune, mostly an init or play address that isn't one).
3. **The .slm's name** [the file's, its `.sid` or `.prg` ending made
   `.slm`]: RETURN takes it. If the file is there already, it asks
   before replacing it. If it can't be written (a full disk, no drive
   there), RETURN asks for the name again, another disk in or not: the
   tune needn't be tried a second time, and nothing cut short is left on
   the full disk. A PRG tune's `.slm` is named after its file
   (no author or year: a PRG has none). Then any key: the menu again,
   for another tune or the same one called differently (a second
   RETURN reads the file again: the trial used its memory. If it finds
   another file by that name, a disk having been changed, it asks for
   the tune to be chosen again).

On a PC, `tools/sidstrip.py tune.prg out.slm -init 1000 -inita 00 -play
1003 -calls 1 -clock pal` does the same (those are the defaults), and
`tools/slopload.py ... -sid tune.prg` takes a PRG tune directly, with the
same options.

It refuses a tune that turns interrupts off other than by an `SEI`
(`TURNS INTERRUPTS OFF`; an `SEI` is taken out), one that uses decimal
mode, moves the stack pointer, reads `$DC0D` or `$DD0D` in a way that can't
be taken out (`READS $DC0D OR $DD0D`) or `WAITS FOR THE RASTER`, and song 129 or a
later one (`PAST SONG 128`), as the PC tool does. A tune whose workspace is in more than 16 pieces is refused here
(`TOO BIG TO TRY`); the PC joins the nearest ones, so prepare it there.
And it doesn't look for a tune that reads memory it never set, which the
PC says.

The trial covers a minute; the PC's covers five, so for a tune whose
later minutes do something new, prepare it on the PC. It also refuses
the rarer undocumented opcodes (slo, dcp and the like: about one tune in
400 uses any), which the PC tool runs. A `.slm` from SID-SLM plays where
the tune was written for; one from `tools/sidstrip.py` can also move.

**Cutting a song down.** With Y, SID-SLM does on the C64 what
`tools/sidstrip.py -cut` does on a PC, with the same result (byte for
byte on every tune tested; one that reads the raster or the CIA timers
while it plays may come out a little different, as the PC's cut counts
no time between play calls and SID-SLM counts a frame): it plays
the song for five minutes (15,000 play calls) in its emulated 6502,
noting each byte of the tune the song runs, reads or writes, and the
high byte of each address it uses, followed back to where it came from
(an immediate, a table, zero page, the stack); then the code its
branches could reach. It keeps those pages, packs them together, moves
every address in them with its page (`SONG 1: 1647 BYTES (7 OF 33
PAGES)`), and tries the cut tune as in step 1, over the same five
minutes: it must make exactly the SID writes the whole tune made, or
it's refused (`REFUSED: PLAYS DIFFERENTLY CUT`: Fox Fights Back reads
its own code as a table). A cut tune it writes, it says is one: `NOTE:
CUT DOWN, SONG 1 ONLY (1647 OF THE TUNE'S 8318 BYTES: WHAT ITS FIRST 5
MINUTES OF PLAY USE)`; a song that does something new after five minutes
may need what was cut. The screen counts the play calls of each
step. Song 1 of Mono (8,318 bytes) took 27 minutes on a stock C64 or a
C128, song 1 of Fox Fights Back 16, song 3 of Golden Axe 50, song 11
of The Last Ninja 74 and its song 5, cut twice, 124 (a tune whose play routine does more takes longer); much less with an
Ultimate's turbo or a SuperCPU. RUN/STOP stops it. A cut over 4,096 bytes is made again as the tune's init
leaves it, as `sidstrip.py -cut` does (above): `OVER 4096: AGAIN, AS
INIT LEAVES IT`, its own count of play calls (`AFTER INIT: 15000 OF
15000 PLAY CALLS`), and its size as before (`SONG 5: 3808 BYTES (15 OF
139 PAGES)`). That takes as long again. If that one is over 4,096 bytes
too, or can't be made, the tune is refused (`REFUSED: CUT, STILL OVER
4096 BYTES`: song 3 of Golden Axe), as is a tune that writes more memory
than the C64 has room to follow (`TOO BIG TO CUT ON A C64`): the PC's
`sidstrip.py -cut` takes those, and `-sid big.sid -song 3` on the PC
needs no cut at all.

**A tune bigger than SID-SLM's memory** (a file over about 13 KB: The
Last Ninja's is 35 KB, its 11 songs in one) is cut too. SID-SLM keeps
what fits of it, about 5 KB from its start and its last page, and reads
a page it lacks from the disk again when the song first uses it: the
file from its start to that page, which takes up to a minute and a half
on a 1541 for a big file, and up to 15 pages after it at once, into the
memory of pages the song hasn't used. Leave the disk in the drive until
it's done. If the file can't be read again as it was (another disk, a
read error), the cut is refused (`REFUSED: CAN'T READ THE FILE
AGAIN`). The Last Ninja's songs each use 14-18 of its 139 pages; song 11
cuts to 3,491 bytes, and the others, cut again as init leaves them, to
2,943-3,808 bytes, all but song 4 (as on the PC).

### PRG-LM: a module from an assembler's programs

A module you wrote and assembled yourself, with any assembler, is a
program (a `.prg`); SlopLoad 64 wants a `.lm`. PRG-LM writes one: `LOAD
"PRG-LM",8` and `RUN` (it is on the tools disk; [LMGUIDE.md](LMGUIDE.md)
prints its listing as well, 130 lines of BASIC). It asks for the program, then for the same program
assembled a VIC bank lower (0: none), for up to three more parts the
same way, and for the module's drive and name; each file can be on a
drive of its own, and `$` at a file's name lists the disk. With the
build a bank lower it finds the module's relocations, so the module can
move for a chain; without, the module loads and runs as it is. It
writes the same file as `tools/prglm.py` on a PC (`python3
tools/prglm.py my.lm my.prg -lower my8.prg`), and as `tools/build.py`
for the demo modules. It is BASIC, and slow: about four minutes for
Hello-Load's 2.6 KB on a 1541. LMGUIDE.md, "With any assembler, or on a
C64 alone", has the whole way from an assembler to a tape with no PC,
step by step for Turbo Macro Pro (tried with v1.2 in VICE). The assets
disk's `LEAST.S` and `HELLO.S` are the guide's two modules already
spelt for Turbo Macro Pro, as text files its editor reads in (back
arrow, then E).

### NOTES: the instructions, on the disk

The documents disk carries what you are reading, for a C64 with no PC
beside it: `LOAD"NOTES",8` and `RUN`. NOTES lists its chapters with a number
each, about fifty of them over three pages:

- this part of the manual, a chapter for SlopLoad 64's every section
  and each of the tools, and "Tape errors";
- LMGUIDE.md, a loader module written by hand, a chapter for each step;
- LMFORMAT.md, the `.lm` file byte by byte.

Type a chapter's number and RETURN to read it; `+` and `-` turn the
list's pages, `Q` leaves. A chapter shows 23 lines at a time: any key
for the next page, the back arrow (or RUN/STOP) for the list. RETURN
alone at the list reads the chapter in the brackets, which is the next
one after the last you finished, so RETURN reads it all straight
through. Headings are white, listings and what you type light blue.

The chapters are text files (`NOTES.01` on, and the list,
`NOTES.IDX`): any program that reads a SEQ file can show them, in the
lower and upper case set. `tools/c64docs.py` makes them from the
documents each time the disks are built, so they say what the documents
say: lines of 39 columns, a table's row as its first cell with the
others under it, a listing's comment on the line after its instruction.
What they leave out is PRG-LM's own listing (the program is on the tools
disk, and on the `.d81`: `LIST` it) and the rest of this manual, which is the PC tool's.
NOTES looks for them on the drive it was loaded from, and asks for the
drive if they aren't there.

## Writing a module

**Size.** The tool takes any module that stays out of the loader's memory
($0000-$07FF, $FFFA-$FFFF). In practice two things limit it:

- **Time before play:** the module loads first, with the screen off, at
  about 650 bytes a second at speed 0 (1.5 s a KB); with a tune, the
  tune and SlopLoad's player load before it, and the music starts
  after about 6 seconds. Flappy-Load (5.7 KB in two parts) shows after
  9 seconds alone and 15 with a tune; Crossy-Load (9.6 KB in two
  parts) with a 2 KB tune, after 19.
- **The program's memory:** program bytes in the module's memory load only
  after the module ends. Keep the module in $C000-$CFFF and $E000-$FFF9
  (12 KB, VIC bank 3, clear of the I/O at $D000:
  where Flappy-Load and its music live); programs that start at $0801
  rarely reach it. Battle Royale ends at $9A1C, so it all loads while
  the module runs.

Zero page $10-$8F is the module's ($70-$7F if it uses the music).

**A first module, by hand: [LMGUIDE.md](LMGUIDE.md)** writes Hello-Load
(`modules/hello/`, `-module build/modules/hello.lm`), a hot-air balloon
over a bitmap, every line of its assembly explained: the header and the
loader's calls, text, a sprite, a sound effect and bitmap graphics.
**[LMFORMAT.md](LMFORMAT.md)** is the `.lm` file, byte by byte.
A module needs nothing of SlopLoad's to be assembled: the guide's last
part takes one from any assembler (CBM prg Studio, or one on a C64) to
its `.lm` with `tools/prglm.py` or PRG-LM, and prints the least module
there can be, 87 bytes, to start from.

Every module follows one standard, written down in
**[MODULES.md](MODULES.md)**, so a tape works the same whichever module it
carries and your own module drops in beside Flappy-Load and Crossy-Load:
the header from `src/modhead.asm`, and the behaviour every module shares
from `src/modkit.asm`, `modinit.asm` and `fadekit.asm` (the status line with its bar and messages, SPACE
to start, fire on port 2, S for the music, the debug hooks the tests
use). A module supplies its own screens (a game its play and characters
too), and `init`, `frame` and `stop`. Start from `modules/template/` (Template-Load, a
minimal game that already keeps the standard: `-module build/modules/template.lm`).
PETSCII-Load (`modules/petscii/`) keeps the same standard without
being a game: a loading screen for any PETSCII screen, with a counter
and a scrolling message if you want them. OZ GOLD (`modules/ozgold/`) is
one such screen, a `.pet` file the build makes into a module.

Two header bytes tell the tool what the module can stand:

- **byte 12, jitter:** measure it with `tests/jitter.py`; the tool adds it
  to the margin while the module runs.
- **byte 14, CPU share:** the most of the CPU the loader may take while
  the module runs (percent). Profile the module's frame with
  `tests/frameprof.py` (on NTSC too, which has fewer cycles a frame) and
  lower it if frames overrun.

And the tool tells the module, besides the tune's fields and its own
options (byte 28: `-wait`, `-waitgame`, `-countdown`), **byte 26**, the
program's size in disk blocks (a PETSCII screen's counter counts it down).

Put the module in `modules/<name>/<name>.asm`; `tools/build.py` builds every
module it finds there, running `modules/<name>/mkdata.py` first if there is
one. A module that is a PETSCII screen needs no code: put `<name>.pet`
there (and `<name>.opt`, a line of `tools/petscii.py`'s options) and the
build makes it PETSCII-Load with that screen. A module brings no music: the tune is the tape's (`-sid`, or SlopLoad 64's line 5).

**A second part.** A module too big for one stretch of memory can have a
second part below its first: put it first in the source between the
labels `lowpart` and `lowend`, and the header at the label `mainpart`.
`tools/build.py` writes it as `build/modules/<name>_low.prg` and lists it in
the module's parts file, and `slopload.py` loads it with the module and keeps
the program out of it as well. Crossy-Load does this: its status line,
sound, keys and some drawing are at $C8C0-$CFF5, the rest from
$E000 (its setting up runs once from a screen it hasn't used yet).

## Making a release

```bash
python3 tools/release.py [--full] [--force]
```
Builds everything fresh and puts the release together in
`releases/slopload-<version>/` (the version is `VERSION`'s), with a
`MANIFEST.txt` of every file's SHA-256, then zips it. In the release:
the PC tool and what it reads (`tools/`, `build/`, the demo tunes, the
demo picture and loading sprite in `pictures/`), the
C64 tools and their disks, the papers, and the sources (`src/`, `modules/`,
`c64/`, with `build.py`, `c64build.py` and `c64model.py`), so that it can be rebuilt and
new modules made from it. Not in it: the tests (but the two the tools use),
the research, the real-hardware kit and the masters. Before zipping it
checks a copy of the release: it masters with every module and show, a
picture with a loading sprite (and as a module file), a chain, a
style of loading lines, the border's cycle and a name with control codes, makes a .wav, a
tape side, a .slm and a speed test, rebuilds its own binaries and disks
to the byte, and loads one of its tapes in VICE. `--full` runs the test
suites first. A new release: raise `VERSION`, add its notes to
`CHANGES.md`, and run it again (it won't replace a release of the same
version without `--force`).

## Tests

The suites look for tunes under `~/Documents/GAMEBASE`. Set
`SLOPLOAD_GAMEBASE` to the directory containing `C64Music` and the
lettered game folders to use another collection. Each missing tune
is reported with its path and the affected case is counted as skipped.

Each script's own first lines list all its options (most also take
`--prg FILE`, `--timeout N` and the like); a row here gives the ones
that choose what is tested.

| script | does |
|---|---|
| `tests/mktest.py out.prg END [SEED]` | a self-checking test program up to END |
| `tests/loadtest.py file.tap [--ntsc]` | load in VICE, PASS if the program's own check passes |
| `tests/tapload.py tape.tap program.prg [--module crossy\|flappy\|none] [--ntsc] [--machine x64sc\|x128] [--start HEX]` | load a tape in VICE, compare the program in memory at the hand-over with its .prg, byte for byte, check the KERNAL's variables a program starts with, and see the program run (one of `tests/mktest.py`'s to its PASS): for tapes from SlopLoad 64 and the model (`c64tool.py --load` and `tools/release.py` use it) |
| `tests/petfont.py OUT.64c` / `OUT.petmate [many]` | PETSCII-Load's test font (256 different characters) and screens drawn in it, as the suites use them |
| `tests/petsciicheck.py [--module FILE] [--font F.64c] [--ntsc] [--c128 [--fast]] [--tap T] [--music N\|none] [--sid F] [--scroll TEXT --scrollrow N --scrollspeed N --scrollcolours HEX] [--counter R,C] [--screech] [--shots DIR] [--cutoff]` | PETSCII-Load at every tick of a load (a `.pet`, `.petmate`, `.c` or `.lm`): VIC bank 2 and the case's `$D018` (or a font's, with its cut-down font in memory), border (red on a tape error, pink where it is red already) and background, screen and colours as the file has them (the message's row's as given, staying put), one tick a frame (5 in 6 on NTSC), the music; the scroller's split, every `$D016` write's line and value (inside the empty rows), its row always the message's next window, and the counter's digits; once loaded, to the module's stop: 000 held, the music still playing with `$D418`'s volume falling 15 to 0 in 16 steps of 8 ticks, `$01` as the loader has it, the RAM under the SID unchanged; then the program's PASS (`--cutoff`: mastered with `-nomotor` and a program reaching into the module's memory, so the loader cuts it off: its stop's two frames, as ozgoldcheck's) |
| `tests/screechcheck.py [--screen FILE] [--prg PRG] [--ntsc] [--c128] [--sid TUNE]` | PETSCII-Load's screech (`-screech`): its init sets voice 1 as Novaload's ($D400 $F0, $D405 0, $D406 $F0, $D418 $0F, $D404 $21); while the program loads, each store to $D401 the byte the loader stored last (read where the core's store points) and one for nearly every byte (99% measured); the gate off once the program is in, and it starts. `--sid`: the tune cut off as the screen starts, its play routine never called again, the screech as before. `petsciicheck.py --screech` checks the scroller's split with it |
| `tests/petsciilm.py [--machine x128] [--ntsc]` | PETSCII-LM on the C64, its menu worked in one session: .pet files made into modules (a default name, a typed one, replace yes and no, the screen it shows checked, RETURN alone keeping it, a message with a counter, the message editor's keys (typing in, cursor keys, DEL after a quote mark, INST, HOME, CLR: the message checked each time, and the menu's line for it), the rows it lists that need nothing cleared against the file, a row whose neighbours it says it will clear, then clears on writing (as the PC tool does) and puts back, lines that need a message or a screen, a counter refused on the message's rows when asked and when written, the message's row's colours edited (colour keys, cursor limits, HOME, F, P; the editor's row, bar and arrow checked), following the row, and back to the screen's, S's preview, two files refused), a font of its own (read and shown in it, written with a message and a counter, a screen of all 256 characters, `-` back to the C64's own, a file too short, one read before a screen), each .lm the same as `tools/petscii.py`'s; first of all OZ GOLD, made from the disk's `ozgold.pet` with a counter at 24,24: the same file as the build's `ozgold.lm` |
| `tests/petsciied.py [--machine x64sc\|x128] [--ntsc]` | PETSCII-ED on the C64, its menu and editor worked in one session: a .pet that isn't 40 x 25 refused, demo.pet read (the codes, the colours' low four bits, border, background, case), border, background and pen set, then keys typed in the editor, each step's screen against a model of it (letters in the pen's colour, reverse, a colour key, graphics keys, F3, F5, DEL, the cursor keys, HOME, RETURN, F2, F4, F6), F1's 256 characters and one chosen put in, F7 taking the screen back; written as ed.pet and read back from the disk image; a .64c font read (the editor in it, $D018 $1E, the font at $3800 the file's) and `-` the C64's own again; a new screen; Q asking with it not written |
| `tests/piclmtest.py [--machine x128] [--ntsc]` | PICTURE-LM on the C64, its menu worked in one session: a Koala picture with the defaults, two sprites with every setting, S's preview (the VIC in bank 1, the sprites where line 3 put them) and the joystick moving them, then fire keeping the place, a hires picture (Art Studio's) with one sprite twice as big, a Doodle picture, four files and settings refused, line 9 set to drawn in and back; each .lm the same as `tools/picturelm.py`'s |
| `tests/piclmtest.py --formats [--dir DIR]` | PICTURE-LM reading a picture in each of `tools/picturelm.py`'s formats (tests/picformats.py's, on a 1581; `--dir`: the pictures in a folder instead, such as RECOIL's examples) and saying which it is; each module the same as the PC tool's |
| `tests/prglmtest.py [--pc] [--c64 [--ntsc] [--c128]] [--guide]` | a module made without `tools/build.py`: every demo module's parts as an assembler writes them (as built, and with `mb = $8000`) through `tools/prglm.py`, the same file as the build's `.lm`; PRG-LM (BASIC) run in VICE on a disk with such programs: Hello-Load with and without its build a bank lower, a module of two parts, a part that stays, a module there already (replaced, and kept), a build that doesn't move, a moving part with no build a bank lower, a part at $0000 or past $FFFF, two parts in the same memory and a missing file refused, no row reaching column 40, each `.lm` the same as the PC tool's; LMGUIDE.md's listings: the least module assembled, made a `.lm`, mastered as a `.prg`, as the `.lm`, first and second of a chain, and loaded, and PRG-LM's listing the same as `c64/prglm.bas`. In the suite |
| `tests/tmproute.py --tmp DISK.d64 [--module least\|hello]` | the same with a real C64 assembler, Turbo Macro Pro v1.2 (its disk named with `--tmp`: from style64.org, not SlopLoad's to hand on, so not in the suite): LMGUIDE.md's least module or Hello-Load respelt for it (`.byte`, `.word`, a name for every `@` label, brackets round products, lines of one screen row), read in by its editor as a text file, assembled to disk with `mb = $c000` and `$8000`, then PRG-LM run on the two programs: the programs the same as `tools/asm6502.py`'s, the `.lm` the same as `tools/prglm.py`'s |
| `tests/diskcheck.py` | the C64's disks as `tools/c64build.py` makes them: the tools disk every program and nothing else, SlopLoad 64 first; the documents disk NOTES, its index and its chapters; the assets disk what the tools work on and no program; the 1581's disk all three. Each directory exactly the files expected, each file its source byte for byte, the blocks free the disk's less the files'; no name on two of the 1541 disks; every program the build makes on a disk; the disks as they were to 0.20.0 gone. No emulator. In the suite |
| `tests/notescheck.py [--ntsc] [--c128] [--chapters N,N]` | SlopLoad 64's documents disk: every chapter of the notes within 39 columns and in characters NOTES prints, the index in order, the documents disk and the .d81 holding exactly what the tools make now (NOTES, the index, the chapters; the assets disk `least.s` and `hello.s` the same way); then NOTES in VICE from the disk: its list over its pages as the index, four chapters read to their end a key a page (each line as in the file, headings white, listings light blue), the next chapter offered after one, the back arrow, Q, and a disk with no notes (the drive's words, a drive asked for). In the suite |
| `tests/deckcheck.py [--static] [--write] [--read [--decks NAME,...]] [--watch] [--blocks] [--machine x128] [--ntsc] [--wobble]` | DECK-CHECK in VICE against `tools/deckmodel.py` (the same sums in Python): the test tape it writes, recorded, is the model's pulse for pulse; that tape read back through eleven modelled decks (off speed, wow, flutter, a neighbour's shift, mixes, the first pulse of every set misread, a tape played from its middle) gives the model's numbers exactly from the pulses as it timed them (within 10 cycles of the tape's), both screens are the model's character for character, and the speeds it names are `tools/realtape.py`'s rule on the true pulses or a set is within 3 cycles of the rule's limit; a tape watched (a tone with dropouts, a block's mixed pulses, nothing) shows `deckmodel.py`'s numbers and bars of the pulses it kept, all within 8 cycles of the tape's; a SlopLoad tape's blocks (the PC tool's, the same with one pulse spoilt, one begun after the loader's own block, one with SlopLoad ALIGN first, one of 121 blocks, one stopped in a block whose check byte still fits, and one in a block's header, SlopLoad 64's; `--tape`: one of them) are `tools/taplib.py`'s decoder's, block for block; `--wobble`: with VICE's own tape wobble left on (it plays a tape +-0.5% off at 3 Hz unless told not to) |
| `tests/picformats.py [--out DIR]` | a test picture in each format (the demo Koala's, or the hires test picture, each byte where its format puts it, junk in the rest), read back by `tools/picturelm.py` and made a module: its bitmap, screen, colours and background the picture's (no VICE) |
| `tests/petsciifont.py` | PETSCII-Load in a font of its own on the PC (a few seconds): the modules `tools/petscii.py` makes for screens in a test font (each character different), every cell, the message, the space and the counter's digits showing the file's characters through the cut-down font, at $B800 or $B000 as it holds 128 or more; the C64's own set unchanged; a short `.64c` and broken `.petmate` fonts refused |
| `tests/memdiff.py file.tap file.prg` | compare memory with the .prg when the loader exits |
| `tests/channeltest.py ...` | load through a modelled deck (wow, flutter, peak shift) or through sound (`--audio wav\|mp3:192`, `--lowpass`, `--highpass`) |
| `tests/suite.py [--jobs N] [--only NAME ...]` | all the load cases in parallel (PAL, NTSC, C128, decks, CD, MP3, a dull head below speed 0, the slowest speed on a slow deck and NTSC, a tape stopped or damaged while a game runs, the modules' own checks, the tool's options, the interrupt's cycle counts, SlopLoad 64's disk line and the C64 tools' way out, the loading sprites' pointers under a 63 KB program, the border's colour during a tape error, the tests' own clock, the screen on in the loader's own parts, what is on each of the C64's disks, the program's start after a tune or a slow module, every frame of a load's end, frames half drawn by a module or a C64 tool, the modules' rules a long game reaches, SID-SLM's trial against the PC's, the C64 tools in a small C64 of the tests' own). Both suites report each missing GAMEBASE or HVSC tune as a `SKIP` for the affected case and name the file in its log. Skips, including cases that exit with status 77, count separately from passes and failures. |
| `tests/sidcut.py [--quick]` | `tools/sidstrip.py -cut` on HVSC tunes: The Last Ninja song 5 (cut as its init leaves it, 3,808 bytes) and song 11 (the first cut fits), Golden Axe song 3, Mono song 1 (8 KB to 1.6 KB), Parsec song 3 (a copy loop up to the page past the end) and Hades Nebula song 2 (an address made by adding pages) cut, each `.slm` read back, played from the file and moved, against the whole tune (the same SID writes for 3,000 play calls); Fox Fights Back song 1 refused (it reads its own code as data); then Mono's cut song mastered beside Crossy-Load and loaded. A missing tune skips the case with exit status 77. In the suite |
| `tests/skipcheck.py` | Checks all 40 music cases with missing assets, partial collections and skip totals alongside passes or failures in both suites. In the suite as `sid-cut-report` |
| `tests/mastercheck.py` | PC mastering without VICE. Checks the $0800 boundary, failed writes, calibration filenames, TAP validation and multi-program listings; damaged or partial dumps of a two-program side through `-info` (a dropout in a copy of the header or of the loader, a capture begun late, one cut short), a .tap with the wrong size in its header through `-info`, `-analyse` and `tools/seamcheck.py`; links, input collisions, permissions, write-protected files, links to SlopLoad's own files, pipes and devices as the output, what a failed write says, a module's parts file that isn't one, the smaller tools on an output that is one of their inputs, an output they can't write and an input they can't read, every file of SlopLoad's own that a tool's run reads named as its output (on a copy, the run watched to find them), files of SlopLoad's own that a run doesn't read named as the output of each tool (on a copy: as the source tree, and as a release with its `MANIFEST.txt`), damaged `.slm` and `.sid` tunes (one whose damage shows only at a play call well after the first, one that says its play calls are shorter than they are), a play routine in the zero page, captures with pulses of no length, or one far too long, through `-analyse`, the first pulse of each set misread there and in DECK-CHECK's model, `-leader`'s limits and `c64model.py`'s options, a speed test's tapes named only when written, digits that are no numbers, tunes that crash, turn interrupts off, do harm only once their `SEI` is out, use decimal mode, read `$DC0D`, move the stack pointer, jump to where their return goes, wait for the raster, read memory they never set, write the KERNAL's variables or the loader's memory, song 129, a full disk and a mistyped option in every smaller tool, the assembler's, the BASIC tokeniser's and the source converter's odd lines, the model's limits, seams with too little pilot, version 2 `.tap` files, MP3 side packing, rollback after a failed replacement, final TAP and WAV decoding, inverted audio, cached song selection, empty lengths and malformed signs, a sound file's samples read in place for both polarities, the polarity read said, one tape's finished file read back with its alignment program, empty values in every tool, numbers that are not plain digits, numbers too large, `-jitter`'s range, empty WAVs, KERNAL parity, large dropouts, the inlay tool's checks, an output named through a folder that isn't there and back out of it (every tool), a tune's workspace in more than 16 runs, a play routine a tune's init builds outside it, a calibration tape's polarity, pulse sets twice in a capture with one copy damaged, stereo recordings with clicks, hum, the tape turned over or the tape with holes in it on the other channel, a tune's reads of the CIAs' interrupt registers and what it does with the I/O hidden, headers with a gap or no length in them, a speed test's labels, `-nomotor`'s leader, an edge lost or one too many in blocks and level files of one byte repeated, a tape as 1.0-rc29 made it, files with names the output can't show, level files with pulses like a block's in them, a calibration tape captured with no flutter, a tape side's refusal naming the program, options a run of `tools/petscii.py` or `tools/deckmodel.py` would ignore, the model's last limits, and a source `tools/tmpsrc.py` can't turn; and `tools/audio.py` and `tools/deckmodel.py` on files they can't read. In the suite |
| `tests/options.py` | the PC tool's options without VICE (a few seconds): those a run would ignore refused with their reason (a picture with another show, PETSCII options without a screen, a module on a tape side, sound options for a `.tap`, a PRG tune's `-init`... with a `.sid` or a wrong value, one twice a frame beside a module...), and the usual ones still mastering (a PRG tune with the defaults and with every option) |
| `tests/inlaycheck.py [--keep DIR] [--dpi N]` | `tools/inlay.py`, with no emulator (20 seconds): a tape side pair and a tape of one program made here, then inlays of them. The card's flap, spine, front and height to within a dot; its colour over the card and its bleed and no further; crop and fold marks; the inside the outside's mirror. Each side's list against what `slopload.py -tapeside` printed as it made the side (names, starts and loading times), and a single tape against `-info`. Every piece of text in SlopLoad's font against letters the test draws itself, dot for dot, turned on the spine and the flap. All 64,000 pixels of the cover against the Koala file decoded by the test. The PDF's pages the paper's size with each picture at its real size, and drawn by Ghostscript dot for dot the .png files (pdftoppm's the same, smoothed), where they are installed. The counter's estimate through its reading. Twenty-three refusals |
| `tests/retrytest.py [--module none\|flappy\|crossy\|petscii] [--stage1] [--speed N] [--stripes STYLE] [--border N] [--expect N,E]` | a damaged block in the program (not the module's own: found by its load address), then a "rewind": the error flagged while the module runs, and the load finished. `--expect`: the border's colour as the error is flagged and a block after it cleared (N, or `any`), and while it is flagged (E: red, or pink where the border is red: `--stripes 2`, or PETSCII-Load's demo screen with `--border 2`); with a border of one colour or `block`, the flat core's `errshow` first, in the simulator, for every block number. `--stage1 --expect E`: the loader's own block damaged instead, in the tape's first second: stage 1 shows the error in colour E (pink where its border is red), which stays until the core runs, and the load goes on |
| `tests/flappytext.py [--rounds N] [--ntsc] [--machine x128]` | Flappy-Load's texts through a few games: the title's, GAME OVER, PRESS FIRE, SCORE, BEST and LOADING each where it belongs on the screen on show, and the dirt's row never recoloured by a crash into the ground (0.10.0 to 0.15.0 the module's texts sat in its own screen and were drawn over) |
| `tests/playgaps.py [--clock pal\|ntsc\|ntscold] [--picture FILE] [--seconds N] [--sid FILE \| --latch N]` | the show module's play calls, each timed by the emulator's clock: none a frame late (NTSC once: a call aimed at the frame's last line), the tune's own spacing (`--latch`: a tune made here for CIA 1's timer with N in it, 60000 for 16 calls a second, which played at up to 71 once), and the music still playing at the end (a 262-line VIC once: the wait for line 262 never ended) |
| `tests/stoptest.py [--where pilot\|header\|data] [--module flappy\|crossy\|none] [--stripes STYLE] [--seed N]` | the tape stopped and started again mid-block, then a rewind: TAPE ERROR, then a full load |
| `tests/randomload.py levels\|rewinds [--first SEED] [--count N] [--module NAME\|any]` | tapes made at random and loaded whole in the tests' own small C64 (`tests/c64emu.py`, half a second each, no VICE). `levels`: a game with `-levels`, one to six files of any length anywhere they may be, the level loader anywhere, the game's $01, speed, deck and machine at random; each file it asks for back whole, with the registers, $01 and the motor as they should be. `rewinds`: a tape stopped, or with edges lost, noise, another speed or pulses too many, at up to three places, played on, rewound and started again; the program must start whole. `--module`: with that module played at random meanwhile. A seed is one tape, the same each time. About one damaged block in 256 fits its check byte by chance: a seed that fails after a change is looked at before it is called a fault. In the suite (`random-levels`, `random-rewinds`, `random-rewinds-module`) |
| `tests/gaptest.py [--where data\|header\|core] [--gap Q] [--module NAME\|none] [--speed N] [--stripes S] [--ntsc] [--machine x128] [--seed N] [--cia 0\|1] [--tune HEX]` | the tape stopped in a block (the program's data or header, or the loader's own), what was read after it fitting the check byte (in the header, an address that is the block's before): the gap alone must raise the error, and the rewind leave every byte of the program right. `--tune`: with a tune playing that runs those bytes. `--gap`: the gap's length in quanta (from 12 an error; under, a long pulse and none) |
| `tests/ladderload.py speedtest.tap [N] [mode]` | load every file of a speed test tape in turn (reset, `LOAD`) |
| `tests/showcheck.py --show picture [--picture F.koa] [--shot F.png]` | the picture on screen as in the file, the music playing; `--sid tune.sid`: the tune's play calls keep its rate; `--shot`: a PNG of the frame VICE drew |
| `tests/endcheck.py [--show picture\|picmusic\|music] [--hires art\|doodle] [--wait] [--fade] [--sid T] [--ntsc] [--c128]` | the show's ending: `-wait`'s PRESS SPACE OR FIRE against the character ROM's letters, doubled, drawn from line 251 and done before the row's lines; the program not starting by itself for three seconds, then on fire (port 2); `-fade` over 128 play calls, the volume only going down; a hires picture (Art Studio's or Doodle's layout) in hires mode as in the file |
| `tests/exitcheck.py [--module NAME\|FILE\|none] [--sid \| --tune FILE] [--music] [--then NAME] [--screenon] [--showstripes] [--stripes STYLE] [--cycle] [--speed N] [--ntsc] [--machine x128] [--prg FILE] [--basic] [--start HEX] [--wait] [--page HEX] [--sweep STEP [--first LINE] \| --line N] [--runs N] [--tap FILE --core NAME] [--shots PREFIX [--all]]` | the load's end, every frame from the module's end to the program's first instruction: no characters of the loader's or of a picture's memory, no black bars (the screen clear before CINT turns it on, and turned on and off below the picture), and the program's own check of its bytes; `--sweep`: again from a snapshot with the beam on every so many lines of the frame (`--line`: one load held to a line, for the C128); `--page`: a tune that leaves another page in `$0288`; `--tap`: a tape made already, such as SlopLoad 64's; `--shots`: the frames at fault as pictures |
| `tests/leftover.py page\|moff\|then [--module NAME\|FILE] [--then NAME\|FILE] [--no-s] [--ntsc] [--machine x128]` | what one tape, module or program leaves for the next: `page`, the KERNAL's screen moved (`$0288`) before LOAD, with a program where it was moved to; `moff`, S pressed in the last tape's module, the next one's tune playing all the same; `then`, S pressed in a chain's first module, the second quiet too |
| `tests/lastframe.py [--module NAME\|FILE] [--then NAME\|FILE] [--sid [TUNE\|slow:N]] [--screenon] [--showstripes] [--ntsc] [--machine x128] [--speed N] [--seed N] [--opts=...] [--shot PREFIX]` | a module's last frame, and a chain's first module's: line by line on the ground the frame before had, so that a split screen's last split is done; and with a chain the window black from the first to the second (`--showstripes`: the lines in the border alone) |
| `tests/fadecheck.py [--module M] [--sid FILE\|slow:N] [--ntsc] [--machine x128] [--least 0.8] [--seed N]` | a game while its music fades out, from the fade's first tick to the module's stop: the game's ticks a frame (at least `--least`; NTSC's full speed is 0.83), the fade's 128 steps, and in Flappy-Load and Crossy-Load no frame without its split. A SID tune's fade costs about 2,900 cycles a tick more than its play call |
| `tests/fieldcheck.py [--ntsc] [--machine x128] [--speed N] [--sid FILE\|slow:N] [--seed N] [--frames N]` | Flappy-Load's field on show, frame by frame as a tape loads: the bird's characters in its block and nowhere else, and under them the last frame's field or that one moved a column left; with a slow tune, how often the picture waited a frame |
| `tests/waitcheck.py [--module NAME] [--wait [--end space\|game] \| --waitgame] [--countdown \| --timeleft] [--hold N] [--ntsc] [--machine x128] [--poke] [--prg FILE]` | a module's ending and `-countdown`: at every look while it loads, the number after the bar against the progress the kit drew (blocks left, or the percent); without `-wait` the module ending within a few ticks of the load with no key (a game mid-round, a loading screen after its fade); with `-wait` it staying 600 ticks until SPACE (`--end space`; OZ GOLD's PRESS SPACE), or a game going on past its game over until SPACE (`--end game`); with `--waitgame` a game played past the load ending at its game over; the program's own check; `--timeleft`: the minutes and seconds in its place, header +26 as seconds |
| `tests/tapread.py [--ntsc] [--machine x128] [--speed N] [--reu KB] [--stop]` | the TAP reader in VICE: a mastered tape (with an alignment section, for its pause) in the deck, read into an REU and written to a 1581 disk on drive 9: what it says it has, the file's header and size, its pulses against the tape's (each within one byte, a pause within 24 cycles), and the file as a tape (its KERNAL part and every block decode, the program's bytes right). `--stop`: RUN/STOP held part of the way. With no REU it says so and leaves |
| `tests/screenon.py [--module NAME\|FILE\|none] [--then NAME] [--sid [TUNE\|slow:N]] [--music] [--showstripes] [--stripes STYLE] [--cycle] [--speed N] [--bootspeed N] [--ntsc] [--machine x128] [--shot PREFIX]` | `-screenon`: a 63 KB test program mastered with it and loaded. Every edge stage 1 takes, and the core's interrupt to the module's last block, timed by the machine's clock and held to the tape: the worst difference between a pulse as read and as written, within what the tool allows for the screen's bad lines (52 and 48 cycles); pictures on the way, the window black and the lines in the border. A module's init from the core's call frame by frame: the screen off only from a frame's bottom, every frame with the screen off one colour all over (black where the lines go on through the module), the lines back below the window at the earliest, every frame in the black mode black in its window. The module's stop the same way: its last picture whole, then the black screen, 40 columns whatever the module had. The final part's pictures, and the program's own check. `--sid`: the music first (the player's init, then the module's at the hand-over); `--music`: a tune alone; `--then`: a chain |
| `tests/aligncheck.py [--ntsc] [--machine x128] [--speed N] [--module NAME] [--secs N] [--shift S] [--beam] [--shot FILE.png] [--screenon]` | `-align`: the tool's tape (ALIGN's own load, the signal as the tightest pulse set, the pause, then the very tape written without it; 9 and 601 seconds refused), then loaded: at each picture ALIGN draws, its pulses as its interrupt timed them against the tape's four lengths, and from them `slopload.py`'s `align_model()` against the program's own places, bounds, columns, worst pulse and margin; the screen (the bars, the margin and its bar, the best and its mark, the pulses outside, the time counting down, the bottom line); once, the deck's button answered as let go (PRESS PLAY ON TAPE); it leaving by itself, and the tape's program loading and passing its check. `--shift S`: the signal's pulses moved as a dull head moves them, the margin falling to what that leaves; `--beam`: every change to the picture and the numbers with the beam outside its row |
| `tests/levelcheck.py [--ntsc] [--machine x128] [--speed N] [--module NAME] [--at HEX] [--port HEX] [--case load\|skip\|retry\|stop\|screen\|nmi]` | `-levels`: the tool's refusals and its tape's tail read back as the files; then a small game (assembled by the test) that waits three seconds by the KERNAL's clock before each call, the tape having to stand still. `load`: four files in turn (one under the KERNAL), each whole in memory, the carry and x/y, `$01`, `$D011`, `$D015`, `$D020`, the motor off, interrupts and the KERNAL's clock going again, CIA 2's timers stopped. `skip`: a file passed over, then one behind on the tape: the error colour, the lines off, still looking. `retry`: a file twice on the tape, the first copy with a pulse wrong: the error, then the second copy loaded. `stop`: the first copy with a second of nothing in it and two bytes wrong whose errors cancel in its check byte: the same. `screen`: a game with a bitmap picture on, its every frame as the loader takes the screen and gives it back, from any raster line: the picture or the border, nothing else. `nmi`: RESTORE pressed again and again while a file loads. `--port`: the game's `$01` at the call (`$34`: all RAM) |
| `tests/alsocheck.py [--ntsc] [--machine x128] [--module NAME]` | `-also`: the self-checking program with four more files (under BASIC's ROM, in free memory, under the I/O, under the KERNAL), loaded in VICE: its own check passes and every byte of each file is in the RAM at its address; with a module, the files in its memory load after it; then refusals (two files in the same memory, one in the loader's, one that isn't there) |
| `tests/timeleft.py [--prg FILE]` | `-timeleft` against the tape itself: the PC tool's tapes with a game, a PETSCII screen with a counter, a tune and a chain are read back with `tools/taplib.py`'s decoder, and the seconds in each module's header (+26) must be the seconds, to the nearest one, that its part of the tape lasts in the tape's own pulses; at each block's start the count the kit works out from the progress there is within 5 seconds (and a tenth) of the time the tape really has left (it printed 1.6 at most); without the option +26 is blocks; a module with nothing that counts, a screen with no counter, a picture and no module are refused. Then SlopLoad 64's count as time, by its model (a game a block at a time and in one go, with SPACE, a chain): its seconds, summed before it writes with a round figure for a block's pilot and header, within 2 seconds (or 3%) of the tape's own; a chain's first module keeps its blocks |
| `tests/pagescheck.py [--pc] [--ntsc] [--machine x128] [--pagetime N] [--shots DIR]` | PETSCII-Load's pages. On the PC: `modules/petscii/pages.txt` laid out as its rules say, every page packed and unpacked again, a C64 text file (colour codes, RVS, CLR, an over-long line, a 26th line) against pages worked out by hand, five refusals. In VICE, a module of four pages with a counter and a tune: every frame the screen and colour memory are the page shown (or the new one down to where its drawing has reached, the old below); every frame of the emulator's own picture has each row whole, the new page's or the old one's; each row is written with the beam out of its lines (it came no nearer than 27 lines); the stick turns the pages right, left and round both ends, once for a held stick; the music's tick comes every frame all through. `--pagetime N`: the pages follow by themselves |
| `tests/pageslm.py [--machine x64sc\|x128] [--ntsc]` | PAGES-LM on the C64, its menu worked in one session: a PETSCII-Load from before pages, one with a font, one with pages already and a file that is no module refused; `PETSCII.LM` read (return alone at its name) and its counter's place taken; a C64 text file (three pages) and a screen added, an upper case screen refused, the menu's count of pages and bytes against the PC tool's; `s` showing each page; three modules written (a counter and seconds; the screen first, no counter; a long file cut off where the room ends), each the same as `tools/petscii.py`'s for the same files, byte for byte. First, with no VICE: the tools disk, the assets disk and the .d81 hold what the tools make |
| `tests/restorecheck.py [--module NAME\|none] [--ntsc] [--machine x128] [--cia 0\|1]` | RESTORE locked out: one NMI in stage 1, cia2's interrupt pending (the NMI line held low) at the core's start, at every edge from one block's check byte to the next one's data (the core reads $DD0D there), at every look while it loads and at the exit, and clear once the program runs |
| `tests/movecheck.py MODULE [--second] [--partner FILE] [--ntsc] [--c128] [--shots DIR]` | a module moved a VIC bank down, first in a chain (or `--second`) whether or not it must be (`slopload.py`'s test hook `SLOPLOAD_MOVE=first\|second`), in VICE with a stick that wanders: any read or write of $C000-$CFFF or $E000-$FFF9 by its code fails, with where it was as built (a relocation missed); its frame runs every frame, the VIC in bank 2; the program loads. Every demo module passes, first and second |
| `tests/stagecheck.py [--first FILE] [--then FILE] [--sid FILE] [--ntsc] [--c128] [--shots DIR] [--tap T]` | a chain whose second keeps its screen where the first's is (a PETSCII screen, then OZ GOLD by default): the report says the second's screen is staged; in VICE, while the first shows, its screen changes only by its own counter and messages (40 bytes at most), never by the second's loading there; the second's bytes wait at their staging place, and at the second's init they are in place, byte for byte; the program loads |
| `tests/chaincheck.py [--first FILE] [--then FILE] [--nosid] [--opts "..."] [--ntsc] [--c128] [--shots DIR] [--tap T --picture P]` | `-then` (or `--tap`: a chain SlopLoad 64 or the model wrote, `--first` and `--then` its .lm files): a PETSCII screen with a scroller and counter, then a picture (or a game): the first in VIC bank 2, its counter read every frame counting the second's blocks down to 000, never up; the screen off at the switch in the vertical blank; the core's frame vector then the second's; the picture as in the file; the tune's init called once (no restart) and the second's first play call within 2 frames of the screen going off (4 for a game); the program loaded. The tune with the first (`-musicstart first`; `--late`: with the second) |
| `tests/musicfirst.py [--module M] [--then FILE] [--drawin] [--ntsc] [--c128] [--tap T]` | the music first (the default with a tune): the show module's init starting the tune once, its play calls at about 50 a second while the module's parts load (the screen off), the hand-over when its header's blocks are in (the core's vectors the module's, its +28 bit 4), and the tune keeping time through it and the module's init: no two play calls more than 1.5 frames apart (2.2 on NTSC), through a chain's switch too; never started again; the program loaded. `--tap`: a tape SlopLoad 64 wrote |
| `tests/spritecheck.py [--sprites 1\|2] [--pos X,Y] [--colours C,...] [--mc A,B] [--expand] [--lm] [--drawin] [--prg FILE] [--tap FILE] [--ntsc] [--c128]` | `-sprite`: the VIC's sprite registers, pointers and bytes as asked, every store to the sprites' colour made outside their lines, the flash's colours in order, the pointers still the sprites' at the show's end (`--prg build/test_big.prg`: a program that covers them, its own bytes there once it is in), the program loaded; `--lm`: the same from a picture module file (`tools/picturelm.py`'s, `-module`), its picture, screen and colour RAM as in the file; `--drawin`: the picture drawn in; `--tap`: a tape SlopLoad 64 wrote with such a module, checked as it is |
| `tests/cyclecheck.py [--stripes thin,6\|black\|eor:N,B\|line:N,B] [--show picture] [--ntsc]` | `-cycle`: the border one colour on at each of 40 page crossings (`line`: its border's colour one on at each block's end) (or back to the effect's own at a block's end), the program loaded |
| `tests/jitter.py [--speed N] [--module flappy\|crossy\|none] [--show S] [--ntsc] [--machine x64sc\|x128]` | measure the edge timing error with the module running |
| `tests/frameprof.py [--ntsc] [--prg F]` | time each part of Flappy-Load's frame with the loader running |
| `tests/crossyprof.py [--ntsc] [--machine x128] [--sid F\|slow:N] [--auto 2] [--ticks LEAST] [--seed N] [--keys] [--error] [--zeros] [--opts=...]` | Crossy-Load's frame: when the vertical blank's work starts, when the split starts (by line 85) and ends, frames with it skipped (there must be none), each colour row written before the beam, when the frame's work ends (none so late that the next frame is lost), and how many game ticks a frame (`--ticks`: the fewest); `slow:N`: a tune whose play call takes N cycles |
| `tests/splitlook.py [--speed N] [--ntsc]` | Crossy-Load's frames as the emulator draws them (its own picture) against the screen memory: the play field where the split puts it, nothing moved sideways |
| `tests/splitmodel.py` | the split's stores against a model of the VIC's rows, for every fine scroll and start line |
| `tests/crossycheck.py [--god] [--ticks N]` | Crossy-Load's screen against its own lane tables as it plays (`--god`: the autopilot never dies) |
| `tests/squeezecheck.py [--frames N] [--crash N] [--ntsc] [--machine x128]` | Squeeze-Load as the emulator draws it, every frame, against its own tables (the girders' rows, line and gaps, the rocket's place and frame), pixel for pixel; its vertical blank work once a frame (none missed); the rocket never shown touching a girder while it plays, and every crash shown touching one (`--crash N`: every N frames the autopilot lets go of the stick until it hits) |
| `tests/rubblecheck.py [--frames N] [--crash N] [--ntsc] [--machine x128] [--fast]` | Rubble-Load as the emulator draws it, every frame, against its own tables (the blocks' heights, styles and window colours, the charge's column and line, a blast, the plane's place and frame, the town's colours), pixel for pixel, a town going up row by row too; its vertical blank work once a frame (none missed); the plane never shown touching a block while it flies, and every crash shown touching one (`--crash N`: every N frames nobody bombs and the plane is moved down to the tallest block's row); `--fast`: a C128 at 2 MHz |
| `tests/bouncecheck.py [--frames N] [--crash N] [--clear N] [--ntsc] [--machine x128] [--fast]` | Bounce-Load as the emulator draws it, every frame, against its own tables (the wall's bricks, plain, tough or cracked, the bat's and the ball's places), pixel for pixel; its vertical blank work once a frame (none missed); the ball's box never shown over the frame, a brick, or the bat (until it has gone past the bat's top); every turn the ball takes shown with it touching what turned it, and every brick knocked out or cracked shown touched the frame before (`--crash N`: every N frames nobody moves the bat until a ball is lost, games ending too; `--clear N`: the next brick hit ends the wall, the next built and checked); `--fast`: a C128 at 2 MHz (no picture: the tables, collisions and frames) |
| `tests/chutecheck.py [--frames N] [--stick] [--seed N] [--ntsc] [--machine x128] [--fast]` | Chute-Load as the emulator draws it, every frame, against its own tables (what flies: the plane, the clouds and the gulls, each one's column and cells; the jumper's sprite; the pad, the windsock, the ground), and its play against a model of its rules in Python: every tick of the jumper's (his speed across towards the wind's and the stick's, his fall, the canopy's opening), each jump, each landing's score from where his feet came down, and a gull's hit against the picture (a touch shown is a tumble within three frames, and no tumble without one: the game reads the VIC's own collisions). `--stick`: no autopilot, joystick 2 held at random, so men are lost and games end |
| `tests/mixcheck.py [--frames N] [--auto] [--sid FILE\|slow:N\|none] [--ntsc] [--machine x128] [--seed N]` | Mix-Load, every frame, joystick 2 held at random (or `--auto`: its own autopilot): its settings against a model of the stick in Python (choosing round the ends, turning, the repeat after 14 ticks then every 4, each control's range, fire); the desk on screen against its settings (each knob's cell and half, the slots, the values' texts, the pointer and the names' colours) and the emulator's picture against the screen memory; the SID's `$D415`-`$D418` after each tick against the settings, and untouched before the stick first moves; SlopLoad's player's flags against voice 3's switch; no voice through the filter in the fade. `--sid`: another tune (voice 3 can't go off), or none |
| `tests/framecap.py [--ntsc] [--machine x128] [--auto 1\|2] [--walk] [--frames N]` | Crossy-Load as the emulator draws it, every frame: how far the play field moved, frames whose vertical blank work never ran (a frame missed: shown with the split's scroll), pauses; `--walk`: the joystick held right, then left, as she hops; `--plain --tap T` for an older tape |
| `tests/crossyrules.py [--ntsc] [--deaths N] [--ticks N]` | Crossy-Load's world: nothing moves (lanes, the play field's screen and colours) from the tick after the hen dies to the game over; and every river made next to another goes the other way |
| `tests/crosstear.py [--ntsc] [--machine x128] [--walk] [--auto 1\|2] [--frames N] [--save DIR]` | Crossy-Load's play field as the emulator draws it, row by row, against memory just before and just after the frame's changes: a row that is neither was written as the beam crossed it, and a lane whose two rows come from different moments is torn (a train's halves out of line) |
| `tests/crossywalk.py [--ntsc] [--machine x128]` | Crossy-Load's hen walked with the joystick (the monitor's joyport): a pixel a tick each way, stopping two columns from each edge, her block on show where she is; then walking while hopping nonstop, within the play field |
| `tests/lanelag.py [--ntsc] [--machine x128] [--auto 1\|2] [--seed N]` | how far behind Crossy-Load draws each lane on show, and for how many ticks in a row (`--auto 2`: hopping forward nonstop, the screen scrolling every tick) |
| `tests/crossylook.py [--auto] [--ticks a,b,c]` | pictures of Crossy-Load at those ticks, drawn from VICE's memory (`tests/vicshot.py`) |
| `tests/frametime.py [--ntsc] [--frames 600] [--speed N] [--music N]` | Flappy-Load's work in a frame, from its first: a status-line split that comes late fails |
| `tests/irqcycles.py` | the core interrupt's cycle counts per path and class, against the shortest pulse and the tool's model, and each loading line effect's cost |
| `tests/sfxcheck.py [--module M] [--sid F] [--ntsc] [--expect effects\|music]` | a game's sound effects beside a tune in VICE: every store to voice 3 while the module runs. With a tune in SlopLoad's own player: the tune at $C000, the header's +24 1, the player's flags handing voice 3 over (and its NTSC pitch table on NTSC), voice 3 written by the effects only; with any other tune, or a module that makes no effects (OZ GOLD): +24 2, voice 3 the tune's |
| `tests/demos.py` | (for the tests) the demo modules and tunes as the files the PC tool takes: a test's `--module flappy` is `build/modules/flappy.lm`, and a module that brought the old built-in songs plays Enigma Street unless told otherwise |
| `tests/stripecheck.py [--stripes STYLE] [--showstripes] [--module M \| --show S] [--music N] [--ntsc] [--c128] [-n N]` | the loading lines in VICE: every store to the border caught while a program loads, before the show and during it, and checked against the style or effect (`classic` one colour on a pulse, `eor:N` by turns, `and:N`'s bits...); with `-showstripes` the core's lines go on and nothing else touches the border, without they stop |
| `tests/pllsim.py` | Monte Carlo of the speed tracking under wow |
| `tests/sideload.py side.tap a.prg b.prg ...` | load every program on a tape side in turn (reset, `LOAD`), each compared with its .prg |
| `tests/seams.py out.tap SPINUP [--prg F]` | SlopLoad 64's block-at-a-time tape with each motor stop modelled (a gap, switching noise, the next pilot recorded while the motor speeds up over SPINUP seconds), then loaded |
| `tools/seamcheck.py dump.tap` | a real cassette written by SlopLoad 64, dumped back: each seam's slow start and the steady pilot left after it |
| `tests/tapwrite.py in.tap [--reu KB] [--machine x64sc\|x128] [--ntsc] [--kernal FILE] [--load prog.prg] [--expect TEXT] [--browse]` | the TAP writer in VICE: VICE's recording of what it wrote against the .tap, pulse by pulse, then loaded; the motor must be off until it writes (PLAY is down from the start); `--kernal`: another KERNAL, such as JiffyDOS; `--browse`: first `$` (two pages), `$:T*` and `@` with a command at the file question, the text's colour kept after "more" |
| `tests/c64disk.py [--truedrive] [--many]` | SlopLoad 64's @ (the disk) in VICE: the directory listed, a file renamed and scratched through the command channel with the drive's answers checked, then RETURN alone: the menu again; `--many`: a directory long enough to stop for a key; `--truedrive`: an emulated 1541 |
| `tests/c64exit.py [--machine x128] [--ntsc]` | SID-SLM, PICTURE-LM, PETSCII-LM and the TAP writer left for BASIC: its pointers as a fresh machine has them (the tools keep theirs in the same bytes: a LOAD after one went astray) |
| `tests/c64tool.py [--prg FILE] [--name NAME] [--start HEX] [--speed N] [--module NAME\|FILE.lm [--modulerefused TEXT]] [--wait \| --waitgame] [--countdown \| --timeleft] [--musicstart before\|first\|second] [--chain FILE.lm [--chainrefused TEXT]] [--music FILE.sid\|FILE.slm\|FILE.prg [--prgtune a=HH,init=HHHH,play=HHHH,calls=N,ntsc=1]] [--cleared] [--colours STYLE\|C,C,...] [--effect NAME [--fxn N]] [--cycle] [--showl] [--out tap\|tape] [--machine x64sc\|x128\|xscpu64] [--xmem reu\|sram] [--reusize KB] [--says TEXT] [--fast] [--dirfirst] [--tapdisk d64\|d81] [--scpurom cmd] [--tname TEXT] [--expect TEXT] [--tuneat HEX,N] [--then MODULE] [--prgdrive 8\|9] [--chaindrive 10] [--ntsc] [--kernal FILE] [--load] [--exit] [--shipped]` | SlopLoad 64 in VICE, its menu worked through the keyboard (each "press any key" answered): its .tap (or the cassette it recorded) against `tools/c64model.py`'s, then loaded (`--exit`: its end looked at frame by frame, `tests/exitcheck.py`). A `.sid` or a PRG tune is made a `.slm` by SID-SLM first, on the same disk (`--prgtune`: a PRG tune's menu lines 3-6). `--fast`: a C128's 2 MHz forced on at the start; `--tapdisk`: the .tap to a 1541 or 1581 image (true drive emulation); `--scpurom cmd`: CMD's SuperCPU ROM; `--cleared`: the module and tune chosen, then cleared with 0 (the tape has neither); `--colours`: line 7 (a palette's name, or your own colours: one number, a plain border); `--effect`: line 8 (none, classic, sloppy, thin ... line, block; `--fxn` and, ora, eor and line's value), `--cycle` (only with a plain border, thin, eor or line) and `--showl` its questions (and line 8's list checked: each effect's words, and its colours on the row under them as line 7's make them); `--dirfirst`: `$` at line 1's name first, the drive's files listed with the program among them; `--tname`: the name on tape typed as keys (`{clr}{white}...`); `--expect`: a refusal it must stop with; `--tuneat c000,1`: where the tune must go and the header's +24; `--then`: a second tape in the same session with that module, against the model too; `--prgdrive 9`: the program read from drive 9, with the .tap; `--ntsc`; `--kernal FILE`: another KERNAL (x128: its C64 mode's), such as JiffyDOS: the cassette must come out the same. To the cassette, the motor must be off each time a block is coded (PLAY is down all along). After a tape (not with `--then`) a key is pressed and the menu must come back as it was before it `--shipped`: the disks as they are made (the tools disk in drive 8 as it is, the assets disk in a 1541 on drive 10 for the module and the tune, with `--prgdrive 9`); the assets' drive is taken away once they are chosen, as a disk taken out of a single drive |
| `tests/c64suite.py [--jobs N] [--only NAME ...] [--list]` | SlopLoad 64's 189 cases in parallel: every kind of show, speeds below 0, modules (the games, OZ GOLD and PETSCII-Load, and PETSCII-Load in a font of its own, one beside a 63 KB program, loaded), the load's end of its tapes frame by frame (four cores, RUN and SYS, NTSC), tunes (a `.sid` made a `.slm` by SID-SLM, PRG tunes made `.slm` files by SID-SLM's menu (one beside a module, loaded, one twice a frame alone), `.slm` files from the PC and the disk, one moved, then a second tape in the session with another module, one song of a tune too big for SlopLoad 64 cut by `sidstrip.py -cut`), a module and a tune chosen then cleared, pictures as modules (PICTURE-LM's: Koala, the disk's own, one with a tune that must move, hires ones with their own wait), loading lines (palettes, your own colours, block, one colour, no effect on a palette, your own colours and rainbow, the effects from line 7's colours, on through a module, a picture and music), cassette and REU (512 KB, 1 MB, 16 MB: its size said), C128, SuperCPU, 1581, 63 KB, a SYS start, the program read from drive 9 (VICE's host folder, a 1541 image), a tune in SlopLoad's own player (a `.slm` made on the PC at $C000 beside a game, loaded, and for the show's NTSC pitch; a `.sid`, and a module that makes no effects, where the tune is), the tune alone's fade, a picture module's own ending (wait and fade), hires pictures (Art Studio's, loaded; Doodle's on NTSC), the border cycle (under an effect it shows under, one colour, a plain black border to the cassette), a picture module from `tools/picturelm.py` with two sprites and a tune (loaded), one drawn in (with a tune, and as a chain's first; loaded), each with a 63 KB program that covers the sprites' pointers (the tape then loaded by `tests/spritecheck.py --tap`), a PETSCII screen with Novaload's screech first in a chain, the tune with the second (loaded), chains that move the first module a VIC bank down (two games, loaded; a game and a picture, the music first; a game and a PETSCII screen, loaded) or the second (a game and OZ GOLD, loaded, and with the music first; a game and a PETSCII screen to the cassette, and from an REU), chains of two screens at $BC00, the second's staged (a PETSCII screen then OZ GOLD, loaded; OZ GOLD then a PETSCII screen to the cassette; two PETSCII screens, the music first, loaded; from an REU), a picture then OZ GOLD (the picture's file fills SlopLoad 64's memory, so OZ GOLD moves, loaded), the disks as they are made (the tools disk in drive 8, the assets disk in a 1541 on drive 10 for the module and the tune, the program and the .tap on drive 9, the assets' drive taken away before the tape is written; a chain's second module from the assets disk too; loaded), a tune that writes the KERNAL's variables (alone and beside a module, loaded: the program must start; and the tape's, $B2-$C0), a `.sid` with `SEI`s in it (loaded), two tapes in one session with an effect changed or the module taken off between them (`tests/twotapes.py`), a tune whose init builds its play routine outside it (moved, beside a module, loaded), and twenty-six refusals (a module that keeps its border, with the lines on through it; the cassette on a SuperCPU; six tunes; a tune that writes in the loader's memory, three ways, one that crashes, one that turns interrupts off by `PLP`, one that leaves decimal mode on, a `.slm` cut short and nine damaged in one field each; a module cut short in its list of bytes to move; a .tap with no room on its disk; a chain's modules sharing memory, even one a bank lower: two pictures). After every tape the menu must come back as it was |
| `tests/c64modes.py` | SlopLoad 64's core made in one loading-lines mode after another in the same session (rainbow, styles, block, one colour in three colours, and back): each as that mode alone makes it |
| `tests/twotapes.py CASE \| --list` | two .tap files mastered in one SlopLoad 64 session with an effect changed or the module taken off between them: the second byte for byte what a fresh start makes. `tests/c64suite.py` runs them |
| `tests/startcheck.py --case left\|handover\|called [--module NAME] [--then NAME] [--ntsc] [--c128] [--root DIR]` | the program's start in VICE after what a tune or a module did on the way: a tune with `SEI`s that writes the KERNAL's variables (each as it should be at RUN, the program whole); a module whose init takes a third of a second, the music first, and a program that loads where the music's own player is; a tune that never comes back unless it is called just as its trial calls it (the registers, the flags, the interrupts), alone, under a picture, in a module or in a chain |
| `tests/rulescheck.py [--build DIR]` | the modules' rules only a long game reaches, in the simulator: Crossy-Load's, Flappy-Load's and the template's score to 999 and no further, Squeeze-Load's to 9999, the template's a point every 8 ticks and one ball on its row, Crossy-Load's difficulty past 256 lanes and no railway in its first 12, Squeeze-Load's and Rubble-Load's level to 99, and the music turned off in a chain's first module off in the second |
| `tests/roundcheck.py [--frames 900] [--speed N] [--ntsc] [--machine x128] [--sid FILE \| --heavy CYCLES] [--most N] [--keys] [--error] [--zeros] [--build DIR] [--seed N] [--opts=...]` | Flappy-Load's rounds in VICE while a tape loads: the status rows' split on every frame, as a round ends and the next begins too |
| `tests/msgcheck.py [--module chute\|squeeze\|rubble\|bounce] [--frames 1200] [--speed N] [--ntsc] [--machine x128] [--build DIR]` | the games' score and message rows in VICE while a tape loads: no frame with one half written |
| `tests/swapcheck.py [--tool NAME] [--ntsc] [--machine x128] [--build DIR] [--shots DIR]` | PETSCII-ED, PETSCII-LM, PAGES-LM and PICTURE-LM in VICE, every frame as a screen of theirs takes the menu's place and the menu comes back: one or the other or a dark one, never one's text in the other's font or colours |
| `tests/mixkey.py [--ntsc] [--root DIR]` | Mix-Load's S key beside SlopLoad's own tune, in VICE: voice 3 is written as often after the music goes off and on again as before |
| `tests/emucheck.py [--build DIR] [--list] [CASE ...]` | the C64 tools in a small C64 of the tests' own (`tests/c64emu.c`, with `tests/c64emu.py`; needs gcc, a minute): the TAP reader with an edge at every cycle about its clock's turn, the TAP writer on headers with a wrong length, recordings and SlopLoad 64's tapes that would be a disk image's size, a drive typed and then RETURN alone, PRG-LM's list full, names with the drive's own characters in them, names mistyped (SlopLoad 64's module and SID-SLM's tune chosen before them kept), a drive that isn't there or has no disk in it, a read error, SHIFT and C=, the menus' last column, RUN/STOP held, DECK-CHECK's line 4 on a side of two programs, on a tape as 1.0-rc29 made them (`tests/oldchecks.py`) and on damaged ones, SlopLoad 64's questions in the orders that once went wrong, a program or a module changed on the disk after it was chosen, a .tap that can't be finished, a drive gone between two blocks, SID-SLM after a BASIC program with `DATA`, with another file by the tune's name and on a full disk, and a `-nomotor` tape from a player that can't be stopped; each tool starts in memory at random; and each module through a whole load played at random, no byte of it read before it is set, none written outside its own |
| `tests/disksize.py [--rules \| --pc \| --c64]` | a .tap that comes out at a disk image's size, which VICE takes for a disk: `--rules` (no VICE, a second) every size VICE knows against the tools' rule, and SlopLoad 64's header and the TAP reader's test in the simulator for every length near one; `--pc`, `--c64` a program looked for whose tape would be exactly a D64's size, mastered by `slopload.py` or as SlopLoad 64 does it, and started in VICE |
| `tests/trialtest.py [tunes...] [-n CALLS] [--vice] [--src 50\|e0\|both] [--synth] [--lockstep] [--trial] [-v]` | SID-SLM's trial run (`c64/trial.asm`) in the simulator and in VICE against `tools/sidstrip.py`, tune by tune and instruction by instruction |
| `tests/sidslm.py [--machine x128] [--ntsc] [--quick] [--prg] [--tunes WORDS]` | SID-SLM in VICE, its menu worked through the keyboard (`--tunes`: those `.sid` tunes only, to run the long ones side by side; `--prg`: the PRG tunes only, on a second disk in drive 9 as always): `$`, `$:E*` and `@` with a command at line 1's file question first (the text's colour kept after "more"); tunes made `.slm` files (a song chosen on line 2, a CIA-timed tune, a name replaced), each compared with the PC's check of the same 3,000 play calls field by field; PRG tunes (lines 3-6: the defaults; init's A, twice a frame, NTSC; init and play typed; Mono's, over 4 KB, cut), each against `sidstrip.py` with the same settings, and the menu's init line checked; seven refusals, each with the PC's reason (a PRG too short to be a tune one); damaged `.sid` headers refused (a tune past $FFFF, data inside the header, no songs, over 256), and of a tune with 256 songs, song 128 written, 129 and later refused; then songs of tunes over 4 KB cut (Mono song 1 written, against `tests/cuttest.py`'s reference cut tried over 15,000 play calls; Golden Axe song 3 still over 4,096 bytes; Fox Fights Back song 1 plays differently cut; the Last Ninja, 35 KB, its pages read from the disk again: song 11 written, song 5 written as its init leaves it, its first cut over 4,096), with the C64 minutes each took |
| `tests/cuttest.py [tune.sid[:song] ...] [-n CALLS] [--vice] [--pc] [--paged N] [--after]` | SID-SLM's cut (`c64/sidcut.asm`) in the simulator (or VICE) against `tools/sidstrip.py`'s `cut_pages`, step by step: the code run, the bytes used, the trace's marks, spans and compares, the static walk, the ends, the pages kept and their places, the cut's bytes, init and play; its opcode tables against the simulator's. A cut over 4,096 bytes (any, with `--after`) is made again as the tune's init leaves it (`cutafter` against `after_init`): that tune's range and stub, then the same comparisons. `--paged N`: only N of the tune's pages in memory, the rest read in as the cut asks (a tune too big to lie whole, as the Last Ninja, is paged with 40). In the suite (`sid-cut-c64`, and `sid-cut-c64-paged` with 6 pages) |
| `tests/trackcheck.py [--ntsc]` | the tests' own monitor client (`tests/vicemon.py`) at the READY prompt: the clock and the last instruction at a stop, the same however a run is cut into legs, and VICE 3.10's CPU history command caught where it never answers (`tests/vicefault.md` says why; `tests/vicefault.py` shows the fault with nothing of SlopLoad's). In the suite (`track-check`, `track-check-ntsc`) |

They start their own headless VICE (`tests/vicerun.py`) with a throwaway
config, so your VICE settings are never touched. `VICE_MORE` gives that VICE
more switches, for another C64 (the suite's `-oldntsc` cases do so themselves): `VICE_MORE='-model oldntsc' python3 tests/suite.py
--only NAME ...` runs a case on the first NTSC C64s (262 lines of 64 cycles, the
old CIA and SID), `-model drean` on the Argentinian one, `-model c64old -kernal
FILE` on an old PAL one with another KERNAL.

On real hardware: [REALTEST.md](REALTEST.md) lists the tests VICE can't
do (a real datasette's motor and heads, an Ultimate's turbo), and
The companion archive is `slopload-realtest-1.0-rc30.zip`. From the full source tree,
`python3 tools/realkit.py` after both builds puts the files in `realtest/` and the archive in `releases/`.
