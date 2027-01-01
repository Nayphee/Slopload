# SlopLoad releases

## 1.0-rc30 (2026-12-31)

**The tape format has changed: a block's check byte.** A tape carries its
own loader, so every tape made before still loads, and this release's
tools read both kinds. An older release's DECK-CHECK and `-info` don't
know the new one: rc29's DECK-CHECK says "THIS TAPE WILL NOT LOAD AS IT
IS" of a good tape made now. Use this release's.

**The loader**

- **A program could start with wrong bytes after a dropout in its empty
  memory** (every version). Where a program is one byte repeated (zeros,
  $FF, a blank picture), one edge lost from the tape, or one too many,
  could go unseen: the check byte was the XOR of the block, and errors
  in step cancel in that. With a module, or at speed 0 and slower, about
  one such block in eight was taken for a good one where one in 256 was
  meant, and the program ran with up to 2 KB of it wrong and no TAPE
  ERROR. The check is a sum now, as fast and no longer. In code, pictures
  and other mixed bytes the old check found damage as well as the new.
- The level loader (`-levels`) had the same, in files of two bytes in
  turn, and has the same cure.

**The modules**

- **Crossy-Load jumped for a frame on the first NTSC C64s** (those of
  1982, 262 lines a picture) with a slow tune and a long run of zeros in
  the program (2 of the 60 starts tried): its loading bar's next cell was
  drawn too late. It waits for the next frame then, as the status
  line's text does.

**The PC tools**

- **A file's name that the screen can't show stopped the work** with a
  Python traceback (every version): a letter that the output's character
  set lacks (on Windows with the output sent to a file or another
  program, or a plain ASCII terminal), or on Linux a name copied from a
  disk with another encoding. `slopload.py` made no tape; `speedtest.py`,
  `inlay.py`, `sidstrip.py`, `petscii.py`, `sidreloc.py`, `picturelm.py`
  and `seamcheck.py` stopped too, most of them after writing their file.
  Such a letter is written as `\u65e5` now.

**The documents**

- README.md: what to do at `?LOAD ERROR` after another program (sprites it
  left on spoil the KERNAL's own loading), and that the first C64s sold
  wait at `FOUND` for a key however long, which matters with a CD or MP3
  player (`-nomotor`).

**Tests**

- `VICE_MORE` gives the tests' VICE more switches, for older C64s: the
  first NTSC ones (262 lines), the Argentinian Drean, an old PAL one with
  the KERNAL's second version. `petsciicheck.py`, `musicfirst.py` and
  `swapcheck.py` know such a C64's frame.
- `tests/randomload.py`, new: tapes made at random, damaged and rewound,
  and games with `-levels` files anywhere, loaded in the tests' own small
  C64. It found the check byte's fault. In the suite, with three loads on
  the first NTSC C64s (593 cases now, 587 before).
- `tests/mastercheck.py`: files with names the output can't show, edges
  lost in blocks of one byte repeated, a tape as 1.0-rc29 made it.
  `tests/emucheck.py`: DECK-CHECK on such a tape and on damaged ones. The
  tests' C64 (`tests/c64emu.c`) has the VIC's raster flag and the
  joystick for every test now.

## 1.0-rc29 (2026-12-30)

A further search for faults, in what the tests cover least: the games
with a tune whose play call takes long (as they play, as they end, with
S pressed), a module's memory before it is set, and the C64's editors
and tools against models of them. The tape format and the loader are
unchanged, but Crossy-Load, Flappy-Load and Mix-Load have changed: make
a tape with one of them again to have these.

**The modules**

- **Crossy-Load slowed to a crawl with a slow tune** (every version).
  With a tune whose play call takes 2,000 cycles or more, on a tape of
  speed 5, it ran at a fifth of its speed on NTSC; with 2,700 at half its
  speed on PAL, and with 3,600 it stood still there. The load was never
  harmed. With 2,000 cycles it runs at nearly its full speed on NTSC now,
  and with 3,600 at two thirds to three quarters of it. The demo tunes
  gain too, at speed 5 on NTSC: 0.83 game ticks a frame, its full speed
  there, for 0.75 to 0.77.
- **Crossy-Load drew one lane that was never asked for in its first
  frame**, in 5 of 12 starts on NTSC in the tests: the number of the lane to
  draw was read before anything had set it. Second in a chain it could
  also write one byte outside its memory, among the KERNAL's variables
  (`$0259-$02C0`).
- **Flappy-Load's sky flashed black for one frame as the load ended**, on
  NTSC with any SID tune (one that isn't in SlopLoad's own player), on PAL
  with one of 3,000 cycles or so. The last call of the fade ran on into
  one more picture, which no frame of the game's drew the sky of. The
  game now ends before that call.
- **Crossy-Load stood still while the music faded out** (2.6 seconds) with
  a SID tune of 2,000 cycles or more, and on NTSC ran at a fifth of its
  speed then with any. On PAL it plays on, at half its speed at least; on
  NTSC at two thirds or more, but a fifth still with the slowest tunes
  (3,700 cycles).
- **Crossy-Load's picture jumped 8 pixels for one frame during a tape
  error** (every version, with any tune, PAL and NTSC): the error's text,
  and the status line drawn again after it, made the frame's work run on
  into the next picture. They wait for a frame with time for them now.
  With a program (or a long part of one) of zeros it did the same every
  few seconds with no tape error, on NTSC with any tune and on PAL with a
  slow one: a crash, a point or the hen riding a log took too long.
- **Flappy-Load's status rows turned the sky's blue for a frame** now and
  then, on NTSC at speed 13 with a tune of 3,300 cycles or more (up to
  one frame in a hundred): the tune ran so far into the next picture that
  a long tick after it missed the split. Now the picture waits for that
  one frame and moves two steps in the next; the game and the tune keep
  their time.
  With a tape error's text to draw after the tick it happened from 2,500
  cycles on: the status line waits for a frame with time for it.
- **Crossy-Load and Flappy-Load show a new best score a moment later**: at
  GAME OVER, and as the bird lands, not at the hit.
- **Mix-Load's hint was torn for one frame** as the stick first moved, on
  NTSC with a tune of 2,000 cycles or more: it was drawn while the beam
  was in its row. It is drawn in the vertical blank now.

**Tests**

- `tests/emucheck.py` plays each module (and a chain's second) through a
  whole load at random, in memory at random: no byte of it read before it
  is set, none written outside its own. 12 more cases, 45 in all.
- `tests/fadecheck.py` (new) plays a game through the fade, counting its
  ticks and its splits, and `tests/fieldcheck.py` (new) checks
  Flappy-Load's field on show frame by frame. `tests/lastframe.py` and
  `tests/screenon.py` take any tune (`--sid`). `tests/roundcheck.py` and
  `tests/crossyprof.py` show tape errors (`--error`) and load a program of
  zeros (`--zeros`). The second presses S as well (`--keys`), and counts
  the frames between two splits by the clock: it saw only the raster
  line, so a tick that ran on for whole frames passed.
- The suite has 25 more (587): the last frames and the fade with SID
  tunes; S, the counters and tape errors with slow ones; Crossy-Load's
  frames timed with slow tunes on PAL, NTSC and the C128, with a floor
  under the game's speed (`tests/crossyprof.py --ticks`); how far behind
  its lanes are drawn (`tests/lanelag.py`); and Mix-Load with a slow tune
  on NTSC. `--sid slow:N` makes a tune whose play call takes N cycles,
  and `--seed` a run that can be had again.
- `tests/crossyprof.py` times the split's store itself (an interrupt just
  after it counted as a late one), and a frame whose work ends in the
  next one's picture is a fault.
- `tests/roundcheck.py` allows no frame without its split with a slow tune
  either (three passed), and `tests/trackcheck.py` waits longer on a busy
  computer.
- `tests/jitter.py` missed its stopwatch's wrap in a pilot's first 16
  pulses, and now and then said one edge was 80 to 112 cycles off: 52 at
  most, as before.
- `tools/deckmodel.py`, DECK-CHECK's arithmetic for the tests, takes a
  silence in 16 bits, as the C64 does.

## 1.0-rc28 (2026-12-30)

A search for faults that are left: 400 random tapes loaded byte for byte
on PAL, NTSC and the C128, 400 more as sound and 40 tape sides, 400
damaged files, 410 random sessions with the C64's tools, every module's
and chain's transitions frame by frame, and a fresh reading of the
loader, the tools, the music and the documents. The tape format is
unchanged, but the loader and the modules are part of the tape: make a
tape again to have these.

**New in 1.0-rc27, and gone again**

- **SlopLoad 64: a name mistyped at line 3, with a long module (Crossy-Load,
  a picture) and a tune chosen, damaged the module on the tape.** "File
  not found" was said and the module stayed on the menu, but its length
  was lost, and the player that starts the music first was put over a
  part of it. If you mistyped a module's name in SlopLoad 64 1.0-rc27,
  make that tape again.
- **S in one tape's module kept the next tape's tune silent**, when both
  were loaded without switching the C64 off: the mark that S leaves for a
  chain's second module was still there.
- **The level loader (`-levels`) never came back to a game that calls it
  with all RAM switched in** (`$01` at `$34` or `$30`): it waited for the
  bottom of the frame at a VIC it couldn't see.

**The loader**

- **A program with something where `$0288` points lost 1,000 bytes of
  it** (every version). The end of a load clears the C64's screen where
  the KERNAL has it, and a POKE, or a program run before, can have moved
  it: to `$C400`, say, over a program that has just loaded there. The
  loader puts the screen back at `$0400` first, and BASIC's start at
  `$0800`.
- **The level loader and RESTORE** (every version): pressed while a file
  loads, with the KERNAL in the game, it crashed the game. It does what
  it does in the game now.
- **A chain's switch with `-showstripes` drew the lines over the whole
  window** for one to five frames (every version): the screen went off
  while the second module set itself up. It is black now, and the lines
  stay in the border.

**The modules**

- **A tune played fewer than about 22 times a second played much too
  fast** beside a picture or alone (every version): one of 16 calls a
  second came at 20 on PAL and 71 on NTSC. Few tunes are that slow.
- **Flappy-Load's status rows turned the sky's blue for one frame** as
  the load ended, and as a chain went on to its second module. The loader
  lets a module's last picture go to its bottom (1.0-rc27), and
  Flappy-Load put its split at the start of the next frame, which never
  came. The split is the last thing in the frame now; its time is the
  same.
- **A chain: with S pressed in the first module, a picture second started
  the music again.** It stays off, as with a game second.

**slopload.py**

- **`-start` where the program can't be seen is refused.** With $01 at
  $37 the C64 sees the BASIC ROM at $A000-$BFFF, the I/O at $D000-$DFFF
  and the KERNAL from $E000: a program that starts there loaded whole and
  then never started, without a word. The refusal names the `-status`
  that shows the program.
- `-start` at an address that nothing on the tape loads at is noted in
  the report.
- An option that needs a module (`-countdown`, `-waitgame`, `-timeleft`,
  `-wait`, `-scroll` ...) is refused in the words of the command line:
  "slopload.koa is a picture", "there is no -module here", and no longer
  with a `-show` value nobody typed.
- `-nomotor` on a tape side is refused with its own reason.
- The report gives the fade's own length (0.3 to 7.8 seconds for a tune
  that isn't played once a frame, where it always said 2.6), and
  `-bootspeed` as it is used.
- A tune refused beside a picture's `.lm` was said to play "with a
  picture": it does with the picture's own file, and that is said.
- A `.sid` whose header starts with a song it hasn't got plays its first,
  as SID-SLM has it. Everything runs on Python 3.8 again.

**The C64's tools**

- **SID-SLM: a name that isn't on the disk lost the tune chosen before
  it.** It stays, with its song and its calls. If the file read again for
  a second `.slm` is another by the same name, it asks for the tune to be
  chosen again.
- **A file cut short by a full disk is scratched**, by every tool that
  writes one, and no longer left there under the file's name.
- SlopLoad 64: a .tap's name made from a tape name that starts with `$`,
  `#` or `@` had it first too, which no drive takes; a drive switched off
  between two files was reported as `00, OK`; and a name mistyped at line
  4 (or RETURN alone there) asked how the program starts again, RETURN
  putting `+SPACE` and `+BLOCKS` back to nothing.
- PRG-LM: RETURN's empty name, or `""`, stopped it with an error; two of
  its lines were too long to type in as printed (over 79 characters).
- PAGES-LM: another drive typed with RETURN alone at the name was
  forgotten. PICTURE-LM: a sprite's x of 512 to 575 was taken, as 0 to 63.
- Two of SID-SLM's refusals ran over the end of the line.

**Tests**

- New: `tests/lastframe.py`, a module's last frame against the one before
  it, and a chain's switch; `tests/leftover.py`, what one tape leaves for
  the next. 31 more cases in the suite (562) with the level loader's
  (`$01`, RESTORE), two slow tunes, Flappy-Load's time in a frame
  (`tests/frametime.py`, a late split a fault now) and its rounds with a
  heavy tune on NTSC; `tests/options.py` has 15 more and
  `tests/emucheck.py` one more and five longer. Each fault above that a
  C64 shows fails one of them with 1.0-rc27.

**Papers**

- MODULES.md: "The last frame", where a module's split goes; `init`
  leaves `$D011` and the sprites to the first frame, since a chain's
  second starts on a black screen that is on. A module that turns the
  screen off in `init` still works.
- Sizes, addresses and defaults that had moved on, in every document.

## 1.0-rc27 (2026-12-30)

The end of a load, looked at frame by frame after a report that garbage
flashes up there, and then a sweep of everything else for faults. The
tape format is unchanged, but the loader and the modules are part of the
tape: make a tape again to have these.

**The loader**

- **Garbage characters showed for one to three frames just before the
  program started**, on every tape, of every version. They were the
  loader's own bytes: it sits in the screen's memory, and the KERNAL's
  CINT turns the screen on before it clears it. The screen is cleared
  first now, while it is off.
- **A picture with a tune could end in the middle of a frame.** The rest
  of that one frame then showed the picture's memory as characters. The
  loader now waits for the bottom of the frame before it turns the screen
  off, whatever the module.
- **Black bars down the screen for one frame**, about one load in a
  hundred, with a program that has something at `$3FFF`: the screen
  turned on just as the beam came to the top of the picture. It comes on
  at the bottom of a frame now.

The program starts two or three frames later than it did (up to about 60
ms). None of this could harm a load: the programs were right.

To make room the start with RUN and the start of a machine code program
(`-start`) are one piece of code now, and three things stage 1 has done
already aren't done again. Every core is 2 bytes shorter than 1.0-rc26's,
and SlopLoad 64, whose tapes have the same loader, has 2 bytes to spare.

**Tests**

- New: `tests/exitcheck.py`, every frame from a module's end to the
  program's first instruction, with the beam on any line of the frame:
  twelve cases in the suite, and four with SlopLoad 64's own tapes
  (`tests/c64tool.py --exit`).

### The sweep

Each of these was seen to happen, fixed, and has a test that fails on the
version before. Most are as old as the part they are in.

**Tapes from a CD, an MP3 player or a PC**

- **A tape played from one didn't load unless a key was pressed at
  FOUND.** The KERNAL waits up to 13 seconds there with the datasette's
  motor off, and a player that can't be stopped plays on past the loader.
  `-nomotor` now puts 15 seconds of leader there (2 before), for ALIGN
  too, and a `.wav` or `.mp3` made without it says so. On one made
  already, press the space bar as soon as FOUND shows.

**The level loader (`-levels`)**

- **The game's picture was cut in the middle of a frame** as the loader
  took the screen, and bars could show for a frame as it came back. Both
  happen at a frame's bottom now. The loader is 394 bytes (378 before),
  `$C000-$C189` with `-levelsat $C000`.

**The modules**

- **Flappy-Load's status rows flashed in the sky's blue** for a frame as
  a round began. The new scene is drawn over several ticks now. Its score
  went from 999 to 000; it stays at 999.
- **Chute-Load, Squeeze-Load and Rubble-Load** could show their score or
  message half written for a frame, on NTSC most of all.
- **Crossy-Load got easy again after 256 lanes**, as at the start.
- **Squeeze-Load's score** showed a letter for a digit past 9999. It
  stays there now.
- **The template** left the last round's ball on the screen.
- **A chain: music turned off with S** in the first module came back in
  the second. It stays off until S is pressed again.

**SlopLoad 64**

- **A program changed on the disk after line 1 read it** (longer,
  shorter, at another address) was mastered with the old length or
  address: a tape that loads wrong, or an error that came back at every
  RETURN. It now says `THE FILE HAS CHANGED: CHOOSE IT AGAIN`. So with a
  chain's two modules.
- **A .tap that couldn't be finished** (a read error, the program gone,
  a full disk) stayed on the disk cut short, and the next try was refused
  because the file was there. It is taken off again.
- **A drive gone between two blocks** could put the tape's bytes on the
  screen, or leave the tool waiting for the keyboard. It says so and
  stops.
- **A mistyped name** at lines 1, 3, 4 or 5 lost what was chosen there
  (at line 3 the second module too). Nothing changes now.
- **A drive with no disk in it** was said not to be there. Its own words
  are shown.
- **A .tap's name the drive takes for something else** (`A,B`, `X*`) is
  refused and asked again. A `-` alone isn't a speed, and the music's
  start WITH THE SECOND MODULE is offered only when there is one.
- Messages that ran into the screen's last column are shorter.

**The other C64 tools**

- **PETSCII-ED, PETSCII-LM, PAGES-LM and PICTURE-LM** showed a frame or
  two of one screen's text in another's font or colours whenever a screen
  took the menu's place. The screen is off for that moment.
- **A name with the drive's own characters** (`A,B`) could open another
  file to read, and what was written went nowhere, with no error. Every
  tool that writes a file asks again, PRG-LM too, which also refuses the
  name of a file it reads.
- **A font whose file's name is one letter** crashed PETSCII-ED and
  PETSCII-LM. In these and PAGES-LM a read error was called a wrong file.
- **RUN/STOP held a moment too long** took DECK-CHECK's findings and
  SID-SLM's `STOPPED` away before they could be read.
- **SHIFT and C=** no longer change the tools' characters, and a long
  message in PETSCII-LM's menu no longer runs into the last column.
- **The TAP reader's and writer's times** were for PAL on an NTSC
  machine, and the writer's border kept a colour after a tape.
- **PRG-LM** lost everything to a drive that isn't there, and made
  modules no mastering tool takes (an end past `$FFFA`).

**The PC tools**

- **`-info` called a good `-levels` tape damaged** when a level file's
  pulses looked like a block of the program's.
- **`-analyse` took one pulse set for another** on a capture with no
  flutter that was a little off its speed: up to a sixth off, and a deck
  file from it.
- **`-leader` took 256 to about 860 pulses**, which no C64 loads: the
  least is 2000 (0.8 seconds).
- **The inlay tool** counted ALIGN as a program, and wouldn't take its
  title from a tape of one program with `-align`.
- **`-tapeside`** names the program it refuses.
- **`tools/c64model.py`** refused a module's share in phase 2 that
  SlopLoad 64 finds a coding for, and could put 100% before the last
  block.
- **`tools/build.py`** built a module with a main part at `$8000` and a
  screen below `$C000` in the wrong order a bank lower.
- **`tools/tmpsrc.py`** left a product inside brackets, a label that
  starts with a digit after `@` and an `incasm` in what it wrote.
- `petscii.py`, `deckmodel.py`, `sidstrip.py`, `asm6502.py` and
  `prglm.py` say in a line what they can't do, where they ignored an
  option, called a `.slm` a crash, or stopped with a traceback.

**Tests**

- New: `tests/swapcheck.py`, `tests/roundcheck.py`, `tests/msgcheck.py`
  and `levelcheck.py --case screen` look at every frame; seventeen cases
  for the C64 tools in `tests/emucheck.py`, one with a player that can't
  be stopped; the modules' rules (`rulescheck.py`); 27 more cases in the
  suite.
- Put right: four tests that went by something other than what they test.
  `mixcheck.py` took a byte of the KERNAL's for the module's once that was
  gone; `lanelag.py` held NTSC to PAL's limit; `crossyrules.py` failed when
  chance made no two rivers side by side (`rulescheck.py` looks at that rule
  over 620 lanes now); and `deckcheck.py` could begin its late tape in data
  that looks like a pilot, which DECK-CHECK then takes for the loader's own.

## 1.0-rc26 (2026-12-29)

Nine faults ChatGPT's review of 1.0-rc25 found. Two of them could load a
damaged program after the tape was stopped in a block, with no TAPE ERROR
or after a rewind that looked fine. The tape format is unchanged, but the
loader is part of the tape: a tape has the first of these once it is made
again, and one with a tune the next four.

**The loader**

- **A tape stopped in a block's header** could have the rest of the block
  stored in the wrong place. The error showed, but if that was over a
  block already in, a short rewind didn't bring that one back. The loader
  now looks for the stop at the header's end, and stores nothing by a
  header with one in it. It takes a header that fits by chance (one in
  256) with a wrong address, so it was rare; every version had it.

**Tunes that passed and could damage a load**

- **A tune that reads `$DD0D`**, CIA 2's interrupt register, took from the
  loader what 1.0-rc25 finds a stop of the tape by: a stop in a block was
  back to going unseen one time in 256. Such a read is taken out, as one
  of `$DC0D` is, and one that can't be is refused.
- **The undocumented three-byte `NOP`s** (`$0C`, `$1C` ...) read memory,
  which the trial didn't know: one that points at `$DC0D` gave a tape
  error on a good tape. They count as reads now.
- **A tune that does something else as it fades out**, when the I/O is
  hidden from it, was only asked whether it came back. One that stored at
  `$02FF` just then went over the loader's last instruction: all of the
  program was in, and it never started. What a tune does there is now
  looked at as the rest is, and the memory it writes there counts as its.
- **A tune that waits for the raster** was tried with `0` and `$FF` in the
  hidden I/O, but there it reads the program's own bytes, any of them. One
  that waits while the raster is on line `$55` hung on a program with
  `$55` there. Every byte is tried now.

`tools/sidstrip.py` and SID-SLM have the same rules, and say `$DD0D` where
that is what a tune reads (SID-SLM: `READS $DC0D OR $DD0D`, which was
`READS THE TAPE'S IRQ`; and `WRITES I/O OR THE LOADER'S`, which was
`WRITES I/O ONCE PATCHED`). A `.slm` made before with such a tune is refused
by the PC tools as they read it; SlopLoad 64 takes a `.slm` as it is, so
make it again from its `.sid`.

On 1,200 tunes picked at random from a collection the rules refuse none
that 1.0-rc25 took (984 of them, tried where they load). Four write a byte
or two of zero page as they fade that wasn't in their list before.

**The other tools**

- **`slopload.py -info`** stopped with a traceback at a block, or a file
  for the level loader, whose damaged header says it has no bytes. It is
  listed as bad and the next one looked for. So it did at a damaged header
  that names a pulse set there isn't. A gap in a header is named
  (`BAD, A GAP IN ITS HEADER`), and a gap in a level file too, which was
  only called `BAD CHECK`.
- **DECK-CHECK** counts a block with a gap in its header as missing, as
  the loader has it.
- **`-wait`** refused a tune that writes `$C6` (or `$B0`, `$B1`, `$C1` to
  `$C7`) as one that writes the KERNAL's tape variables, `$B2` to `$C0`.
  With other pictures, and in SlopLoad 64, such a tune had 15 bytes load
  again after it for nothing.
- **`speedtest.py`** made tapes labelled `PIC`, `PIC+MUS` or `GAME` with no
  picture or module on them when given `-picture none` or `-module NONE`.
  A mode that shows a picture now needs one, and `none` is `none` in any
  case.
- **`audio.py`**, given a stereo recording of a `-calibrate` tape with loud
  hum on the other channel, kept the hum. It now knows a calibration tape
  by its pulses.

**Tests**

- New: `gaptest.py --where header` damages the address too, and compares
  the whole program after the rewind (seven more cases in the suite, two
  of them with a tune that reads `$DD0D`); `deckcheck.py --blocks --tape
  header`; 14 made-up tunes in `trialtest.py`; five more tunes in
  `c64suite.py`; and six tests in `mastercheck.py`, with more in three
  others. 1.0-rc25 fails them (but for
  the gap just under the limit, which is to pass).

## 1.0-rc25 (2026-12-29)

The loader notices every stop of the tape. The tape format is unchanged,
but the loader is part of the tape: a tape has this once it is made again.

- **A tape stopped in the middle of a block** could load as if nothing had
  happened, about once in 500 stops: no TAPE ERROR, and a damaged program
  started. What the loader reads after a stop is noise, and all that told
  it so was the block's one check byte, which noise fits one time in 256.
  Every version since the first had it, and the loader's own block and
  the files of `-levels` as well. The loader now also looks for the gap
  the stop leaves, in every block it reads: a gap is a tape error, however
  well the check byte fits. Rewind a little and press PLAY, as before.
- **A tape stopped in the loader's own block** (the red border before the
  module or the program begins) is noticed at once, not at the block's
  end, so a short rewind is enough.
- **DECK-CHECK's** line 4 and `slopload.py -info` judge a block the same
  way: a block with a gap in it is bad, and `-info` says so (`BAD, A GAP
  IN IT`). Tapes made by older versions are read as before.
- A tape is 0.1 seconds longer (6 bytes more in the part the KERNAL
  loads). The loader is 5 bytes shorter, a pulse takes no longer, and the
  RESTORE key stays locked out.

**Tests**

- New: `tests/gaptest.py`, a stop whose noise always fits the check byte,
  in the program, a block's header and the loader's own block, with each
  kind of border, a game, PAL, NTSC and a C128, both kinds of CIA, and
  gaps just over and just under the limit (18 cases in the suite);
  `levelcheck.py --case stop`, `deckcheck.py --blocks --tape stopped`,
  and two tests in `mastercheck.py`. 1.0-rc24 fails them (but for the
  gaps just under the limit, which are to pass). `restorecheck.py` now
  also looks at every edge round a block's end.

## 1.0-rc24 (2026-12-28)

A tape VICE took for a disk, in every tool that writes a .tap. The tape
format and the loader are unchanged.

- **A .tap as long as a disk image** didn't load in VICE: autostarted, it
  was attached as a disk, VICE typed `LOAD"*",8,1` and the C64 said
  `FILE NOT FOUND`. VICE knows a disk image by its length alone, and 17 of
  those lengths lie between 174,848 and 206,114 bytes, where the tape of
  a program of 16,000 to 34,000 bytes ends up (by its data and its
  module): about one tape in 1,800 there. Nothing was wrong with the tape
  itself, and a cassette made from it loads. Such a file now gets a short
  pulse more, or two: at the end from the PC tools, and in front, among
  the first of the leader's 27,000, from SlopLoad 64 and the TAP reader.
  Any other tape is byte for byte what 1.0-rc23 made. A .tap from before
  that VICE won't start can be made again, or attached as a tape (File,
  Attach tape image) and loaded with `LOAD`.

## 1.0-rc23 (2026-12-28)

Four faults ChatGPT's review of 1.0-rc22 found, all in what a tune may do
beside the loader, and the faults of the same kind that turned up beside
them. The tape format and the loader are unchanged.

**Tunes that passed and could damage a load**

- **A tune with its `SEI` taken out** was run again, but only its SID
  writes and its stores to the loader's core and the chips were looked at.
  One that looks at the interrupt flag goes another way without the
  `SEI`, and could use the loader's zero page or the stack there, call
  the ROMs, or bank the I/O out. The second run is now looked at for all
  the first is.
- **Decimal mode for a moment** (`SED` ... `CLD` within a call) made the
  loader's sums wrong when a tape edge came just then. 1.0-rc22 refused
  only a tune that came back in it; now any that uses it is refused. None
  of 5,167 HVSC tunes does.
- **A tune that reads `$DC0D`**, CIA 1's interrupt register (or one of its
  mirrors), took the tape's interrupt before the loader saw it. "Rhaa
  Lovely intro" does it once a frame: with a program of 37,000 bytes its
  tape stopped with a tape error. The read is taken out, as an `SEI` is;
  a tune where it can't be is refused.
- **A tune that points the stack pointer at its own data** lost some of it
  to each interrupt, or its way back: "A Chipful of Love for You" and
  "Specular Highlight" passed, and their tapes never loaded. Refused.
- **A tune that waits for a raster line or a timer** never came back while
  it faded out, and the program never started. Refused.
- **A tune that jumps to `$FFFE`** passed for one that returned: that is
  where the simulator's own return goes. Refused, as code outside the
  tune.

SID-SLM on the C64 does the same as the PC tools in each of these. A
`.slm` made by an older version is checked as the PC reads it; SlopLoad
64 can't check one, so make those again.

**How a tune is called**

- The modules called a tune with whatever they had in X and Y (and, for
  its play routine, in A), while its trial had 0 in them. About one HVSC
  tune in 150 goes by what it finds there, and could play otherwise than
  it was tried. Every module and the picture module now call it as the
  trial does: X and Y 0, A the song or 0, the carry clear. So does
  Hello-Load, and its listing in `LMGUIDE.md`: a module made from the
  older listing should have the same lines added.
- While it fades out, a tune has the interrupts on, as in its trial. One
  that waited for them to be on never came back.

**Tests**

- New: `tests/startcheck.py --case called`, a tune that stops dead unless
  it is called as its trial calls it, alone, under a picture, in modules
  and in a chain; seven cases in `tests/c64suite.py`, and five tests in
  `tests/mastercheck.py`. Each fails on 1.0-rc22.
- VICE takes a file of exactly a disk image's size for a disk, a `.tap`
  too, and types `LOAD"*",8,1`. A test's tape came out at 183,552 bytes,
  a 37-track D64's. The tests now start VICE with a copy one pulse longer
  when a tape has such a size. (If a tape of yours doesn't start in VICE
  this way, attach it as a tape.)

## 1.0-rc22 (2026-12-28)

One more pass over the whole code, looking for what is left: what was
found, fixed; the tune checks made more than twice as quick. The tape format is
unchanged. The loader is as it was but for three details at its start and
its end (below), so a tape is not byte for byte as 1.0-rc21 made it.

**Tapes that didn't load**

- **A tune that turns interrupts off** (`SEI`, in its init or its play
  routine) stopped the load or damaged it: the loader takes the tape's
  edges by interrupts. Of 1,278 HVSC tunes that `slopload.py` took, 12 do.
  `sidstrip.py`, `slopload.py` and SID-SLM take the `SEI` out, make sure
  the tune plays the same, and say so; a tune that turns them off some
  other way is refused.
- **A tune that comes back in decimal mode** made the loader's sums wrong.
  It is refused.
- **Song 129 of a tune, or a later one,** never started: to the loader it
  means no music. It is refused; a `.slm` that asks for one isn't a `.slm`.
- **The music first, a module whose init takes a fifth of a second or
  more, and a program that loads where the music's own player is:** the
  module came back to memory the program was in by then, and the program
  never started. None of the demo modules is that slow.

**The program's start**

- **A tune that writes the KERNAL's tape variables** ($B2-$C0: the tape
  buffer's address, the last file's name and device, the motor) left them
  to the program: with $C0 at 0 the motor ran on after the load, past a
  tape's `-levels` files. They load again after the tune, as those at
  $0281-$02A5 do.
- **A BASIC program that loads its next part** showed the KERNAL's
  messages (`SEARCHING FOR`...) on its own screen, as it doesn't after a
  `RUN` typed at the keyboard. The loader leaves them off now.
- **$FE and $FF are 0 as the loader starts**, as on a C64 just switched
  on. A few tunes read them and never set them.

**Tape errors**

- **A tape error in the loader's own block** (the tape's first seconds)
  turned the border red for one pulse with the rainbow's lines, which drew
  over it. It stays red.
- The README says what the loader can't tell you: that the very last
  block was missed altogether.

**Tunes**

- `sidstrip.py` and `slopload.py` say when a tune **reads memory it never
  sets**: it can sound different on a C64 from a SID player. 72 of 717
  HVSC tunes do.
- A tune's zero page and workspace are taken from the tune as it goes on
  the tape, its stores taken out: one refused for writing in the loader's
  memory only by a store that is taken out plays. (A `.slm` made before
  has the old list: make it again.)
- A tune that calls the KERNAL was refused as one that crashes in a BRK
  (`$EA31`). It is refused for calling the KERNAL.
- **All the undocumented NOPs, `ANC` and the second `SBC #`** run in the
  tune simulator; a tune with one was refused, or taken for crashed. The
  flags of `ADC` and `SBC` in decimal mode are the 6510's.
- **More than twice as quick.** A tune made ready the first time, beside
  Crossy-Load: Enigma Street takes 25 seconds where it took 66, OZ GOLD
  22 where it took 54.

**Modules**

- **Crossy-Load's and the template's score** went from 999 to `A00` and
  `:00`. It stays at 999.
- **The template's score with fire held** stopped after five seconds.
- **Squeeze-Load's and Rubble-Load's level** after 99 was shown as `:0`.
  99 is the last.
- **Mix-Load beside SlopLoad's own tune:** the music switched off and on
  again with S came back without its third voice.

**SlopLoad 64**

- **A chain's second module had no sound effects** on a tape without
  music, if the tape before it in the session had a tune.
- **A tune refused beside a module** stayed refused with the module taken
  off again, where it plays.
- **A slip in a file's name on line 3** took the chain's second module
  off, and gave its ending and its countdown to the first.
- **The first module is read again** for a chain's second to be chosen
  anew. With another file of that name there by then, not a module, the
  tape was written without a module and said to be done. It is refused.
- **The time to load** was wrong when nothing of the program loads while
  the module runs.
- **A module of four parts that draws in, with a tune or a chain**, could
  need more parts than the tool's table held (a made-up module did).
- **The .tap's name** as it is offered left in characters a drive takes
  for its own (`" * , : ?`).

**The smaller tools**

- **The TAP reader** now and then made one long pulse 17 seconds long: a
  pause that ended just as its 16-bit clock turned over (one in about
  6,000), or the tape's first pulse (one tape in about 3,000).
- **The TAP writer** believed the length in a `.tap`'s header: with 0
  there the file had no pulses in it, and with too little the tape was cut
  short and said to be done. It writes all of the file, and says its
  header is wrong.
- **PETSCII-LM and PICTURE-LM:** with another drive typed at a file's
  question, then RETURN alone to keep the file, it was taken to be on the
  new drive, and the module went there too.
- **SID-SLM** refused every tune (`UNSUPPORTED OPCODE`) if a BASIC program
  that reads `DATA` from line 256 or later had run since the C64 was
  switched on: it took a byte of BASIC's to be 0.
- **PRG-LM** stopped with `?BAD SUBSCRIPT  ERROR` on a module with nearly
  1,000 bytes to move and the last of them far on. It says `TOO MANY
  RELOCATIONS`.
- **DECK-CHECK's line 4** checks one program's blocks, and said the tape
  was read to its end: later programs of a side, and `-levels` files,
  weren't looked at. It says so. 4 again checks a side's next program.
- **`petscii.py`:** a line of dashes after four spaces is text, as its
  help says (it started a new page). `-seq` refuses a screen a C64 text
  file can't hold (the upper case set, a font of its own), and says when
  its border and background are left out.
- **`speedtest.py`** took `-module none` with `-show picture`, and made
  the tape with no picture. It is refused.

## 1.0-rc21 (2026-12-23)

What a review of 1.0-rc20 found, eight faults, and the same fault as one
of them in DECK-CHECK. The tape format and the loader are unchanged, and
a tape made from the same good files comes out byte for byte as 1.0-rc20
made it, but for one with a `.slm` from SID-SLM whose tune has a longer
play call after its first minute (below).

**Tunes**

- **A damaged `.slm` that stored over the loader from its second play call
  on** passed mastering and its self-check, and the program on the tape
  never started: the stores were looked at in the first call only. The
  tune is now played for five minutes of music as a `.slm` is read, as
  `sidstrip.py` plays it, and everything it does is looked at. This takes
  a few seconds the first time (up to a minute with very long play calls),
  and is kept for the next. A tune that
  does something later than its `.slm` knew (SID-SLM tries it for a
  minute) has that taken into account, or is refused if the loader can't
  allow it: make its `.slm` with `sidstrip.py`, which takes such stores out
  if the tune sounds the same without them.
- **A `.slm` that said its play calls were short** was believed: a tune of
  5,142 cycles a call went beside a module that has room for 3,700. The
  calls are measured as it is read, and the greater figure counts. Its
  times between play calls, there for PAL and for NTSC, have to agree.
- **SlopLoad 64 refused a tune whose init builds its play routine in the
  zero page** (`NOT A .SLM`), a file SID-SLM and `sidstrip.py` make, and
  `slopload.py` takes. SlopLoad 64 takes it too.
- **SID-SLM took a version 2 `.sid` whose tune starts inside its header**
  ($76 to $7B). It says `NOT A .SID`.
- **SID-SLM read a `.sid`'s count of songs from one byte of the two**: no
  songs as 1, 257 as 255, and song 256 of 256 couldn't be chosen. None and
  over 256 are `NOT A .SID`, as on the PC, and all 256 can be chosen.

**Recordings and decks**

- **A stereo recording with the tape on both channels, one of them
  damaged after its KERNAL file,** could be read from the damaged one. The
  channel kept is the one with more blocks that read right, then the one
  with fewer damaged pulses.
- **One pulse far too long in a calibration set** (a recorder stopped for
  a moment) threw the whole set away. It counts as one misread pulse, and
  the rest of the set is measured.
- **The first pulse after each set's sync was not judged**, by `-analyse`
  or by DECK-CHECK: a deck that misread it in every set was told that its
  top speed was safe. It counts for the margin like any other.

## 1.0-rc20 (2026-12-22)

What a review of 1.0-rc19 found, seven faults and a line of the README,
and what turned up beside them. The tape format and the loader are
unchanged, and a tape made from the same good files comes out byte for
byte as 1.0-rc19 made it.

**A file that could be written over**

- **An output named through a folder that isn't there and back out of it**
  (`none/../tape.wav`) is no file's name to the system. The smaller tools
  (`audio.py`, `sidstrip.py` and the rest) dropped both parts and wrote
  over the file of the name left. Every tool now says `No such file or
  directory`, and nothing is written.

**Tunes**

- **A damaged `.slm` whose init or play address is wrong** passed
  mastering and its self-check, and the program on the tape never
  started. A `.slm`'s addresses are now checked against its tune, and on
  the PC the tune is played for six seconds in the simulator as it is
  read. A list of bytes to move that is longer than the tune, or out of
  order, is refused too.
- **SlopLoad 64 took a damaged `.slm`** with those faults, and one cut
  short whose list said 32,768 or more: it counted the list's bytes in
  16 bits, and came to none. It says `NOT A .SLM`.
- **A `.slm` could be refused where its tune was taken.** Its workspace is
  kept in 16 runs at most, the nearest joined, and two on either side of
  the loader's memory were joined over it. Others are joined first now. A
  `.slm` refused for that has to be made again.
- **SlopLoad 64 moved the play address of a tune whose init builds its play
  routine outside it** when it moved the tune out of a module's way, and
  the program on the tape never started. `slopload.py` had it right. Few
  tunes meet it: with the demo modules, one of the 36,500 in the High
  Voltage collection small enough for SlopLoad 64, `Fungus_II.sid` beside
  Crossy-Load or Chute-Load.
- **SID-SLM** says at once that a damaged `.sid` runs past $FFFF, or isn't
  one (its tune starts inside its own header). It tried the tune first,
  and gave a reason that wasn't the cause (`CALLS THE ROM $FFF0`).
- **SlopLoad 64 took a module cut short in its list of bytes to move**, the
  last thing in a `.lm`: in a chain it could be moved by whatever came
  after it in memory. It says `NOT A MODULE`.

**Recordings**

- **Three clicks on the empty channel of a stereo recording** were taken
  for the tape, and the tape on the other channel left. Both are read now,
  and the one kept that has more of a tape on it. An `.mp3`'s two channels
  are no longer made one.
- **A loud click in a weak recording** set the level the whole of it was
  read at, and lost the tape.
- **A version 2 `.tap` of a calibration tape begun on the other half of a
  wave** was made a sound with none of its 26 pulse sets in it, and
  reported whole. A tape with no KERNAL file is now told by which way the
  halves of its pulses go together, and `audio.py` reads an inverted
  recording of one without `-invert`.
- **`-analyse` lost a pulse set that had a damaged copy before the good
  one.** The copy with the fewest misread pulses is the one measured.

README.md said a recording with a long pause is refused. It is shortened,
since 1.0-rc19.

## 1.0-rc19 (2026-12-22)

What a wide review of 1.0-rc18 found: it read and ran nearly every tool,
the C64's too, where the reviews before looked mostly at what each
version changed. Nearly all of it is older than 1.0-rc18, some as old as
the tools. The tape format and the loader are unchanged, and a tape made
from the same files comes out byte for byte as 1.0-rc18 made it, but for
the cases below.

**Tapes that were reported done and failed**

- **SlopLoad 64 carried settings into the next tape.** After a tape with
  the `and` or `ora` effect, one with the default effect said `DONE` and
  never loaded; so did one made after Flappy-Load (or any module that
  keeps the border) was taken off again. Each tape now starts from its
  own settings.
- **SlopLoad 64 took tunes that write in the loader's memory** ($02F9 to
  $02FF, and in a chain the switch at $0378): the program never started,
  or the load never ended. They are refused, as `slopload.py` refused
  them (`IN THE LOADER'S MEMORY`).
- **A tune that writes the KERNAL's variables** ($0281-$02A5) left them
  to the program: with the screen's page changed, nothing it printed was
  seen. About one small tune in fifty does. Both masters now load them
  again after the tune, as a C64 just switched on has them: 37 bytes,
  two seconds of tape, only with such a tune.
- **`-screenon` with a module and a tune that writes in its two blocks**
  ($02A7, $0334) crashed in the load; **a tune at $D000-$DFFF that can't
  move, beside a module**, too. Both are refused.
- **A tune that crashes** (its init or play runs into a BRK: a damaged
  file, or a wrong `-init` or `-play`) passed every check. Refused by
  `sidstrip.py`, `sidfile.py`, `sidreloc.py`, `slopload.py` and SID-SLM.
- **A module's part that ends past $FFFF, a program at $0800 and a
  `.slm` cut short** were taken by SlopLoad 64, and a second module cut
  short. All refused.

**The C64 programs**

- **Files:** a disk error while `$` lists a disk no longer scrolls blank
  lines for ever; a drive that has gone away is said, not waited for;
  PAGES-LM, the font readers and NOTES say a read error instead of
  taking it for the end of the file; PAGES-LM adds no page that isn't
  there.
- **A chain on one drive:** a first module that isn't on the disk that is
  in stays chosen: put its disk in and press RETURN again.
- **SID-SLM** offers its `.slm`'s name again when it couldn't be
  written, instead of throwing the trial away (hours, for a cut). A
  timer-driven tune's rate is the timer as init leaves it, as on the PC.
- **DECK-CHECK's tape check** passed a tape whose start is missing,
  stopped after the alignment program of an `-align` tape, and failed a
  good tape of over 96 blocks. The blocks before the first one heard count
  as missing now, the check goes on past the alignment program, and a
  tape's length is no matter (`1` lists the first 160 blocks).
  Reading its test tape, it could time a pulse up to 26 cycles late as it
  set the limits for the pulses to come: now and then one good pulse of a
  bad deck's went uncounted, and that set's speed was 0.1% off.
- **PRG-LM** refuses a part at $0000, one past $FFFF and two in the same
  memory, as `tools/prglm.py` now does.

**`slopload.py`**

- `-analyse` of an ordinary tape gave a deck profile made of nonsense.
  A block that isn't a calibration section's is left out, and a sound
  read with its polarity swapped is suggested where that would explain
  it.
- `-info` lists the files of `-levels`, and says how to use it when no
  file is named.
- An MP3's report gives the bitrate it was made at (at 22,050 Hz and
  below, 160 kbit/s at most), and one that loses pulses says which of
  `-bitrate` and `-rate` to raise.
- A version 2 `.tap` (half-waves) that starts with the other half read
  as empty; a stereo recording with the tape on its right side too.
- What couldn't be read or written is named in every message; times
  never read `0:60.0`; `-play 0x9010` works as the README says.

**The smaller PC tools**

- **Python 3.8 and 3.9:** writing over any file ended in a traceback
  (since 1.0-rc12).
- **A full disk** went unnoticed by `sidstrip.py` and `sidreloc.py`, and
  by `inlay.py` for its PDF. And a write that failed halfway left part of
  a file where a good one had been: every tool now writes beside the old
  file and puts the new one in its place when it is whole, as
  `slopload.py` did.
- **Mistyped options** were passed over, or taken for a file's name
  (`audio.py a.tap -typo o.wav` wrote a file called `-typo`), by
  `audio.py`, `sidfile.py`, `sidreloc.py`, `c64model.py`, `prglm.py`,
  `speedtest.py`, `bastok.py`, `tmpsrc.py` and `deckmodel.py`. `-h` shows
  the help in every tool, and is no error; the build scripts, which take
  no arguments, built everything when asked for it.
- **`audio.py`** wrote a WAV under an `.mp3`'s name; lost pulses in
  silence at a low `-rate`; and read a long opening pause wrong. A
  silence of over 17 seconds, which 1.0-rc18 refused, is cut to 17 and
  said: the tape after it was good.
- **`sidreloc.py`** with `-frames 0`, or a song the tune hasn't, said the
  moved tune "plays the same" of nothing. **`sidstrip.py`** took a
  timer-driven tune's rate from its last frame, and always called a tune
  fit for a picture; it now asks what the master asks. A tune with more
  than 16 runs of workspace (SlopLoad 64's most) has the nearest joined.
  **`sidfile.py`** gave instructions as cycles.
- **`c64build.py`** took the tools disk away, then failed, where
  `c1541` isn't found. It asks first, and puts a disk in place whole.
- **`c64model.py`** made tapes SlopLoad 64 wouldn't: a program outside
  $0801-$FFF9, a module of more than four parts.
- **`seamcheck.py`** left out the seams with too little steady pilot,
  the ones it is there to find, and called the rest plenty.
- **`inlay.py`** ran a long `-publisher` across the spine and off the
  card; it is refused, by its own name.
- **`speedtest.py`** says when a file given isn't used by the `-show`.
- **`asm6502.py`** assembled some lines to the wrong bytes and said OK:
  `byte 'z'-'a'`, `word 'a'`, an address over $FFFF, code past $FFFF,
  `align` (passed over). **`bastok.py`**: `data` ends at a colon, `?` is
  PRINT, a `{name}` counts as one character, line 0, a program too long
  for BASIC. **`tmpsrc.py`**: `#';'`, `text`, capitals in quotes, a
  product beside brackets. **`petscii.py`** takes a text with the mark
  Windows editors put first. **`tests/sim6502.py`** runs from the shell
  as its notes say.

**The tests.** Two gaps let the worst of these through. The load test
stopped when the loader handed over; it now checks the KERNAL's
variables and waits for the program to run (`tests/tapload.py`). And no
test changed an effect or took a module off between two tapes
(`tests/twotapes.py`). There are 26 new tests in
`tests/mastercheck.py`, twelve new cases in `tests/c64suite.py`, and
more in `tests/trialtest.py`, `tests/prglmtest.py` and
`tests/deckcheck.py`.

## 1.0-rc18 (2026-12-22)

Nine PC tool fixes, covered by nine new tests in `tests/mastercheck.py`.
The C64 loader and tape format are unchanged.

- Speed tests decode each program from the finished TAP, WAV or MP3,
  including the KERNAL copies, loader and payload.
- SID inspection and stripping require a positive frame count. A run
  with no play calls could miss a tune that interferes with the loader.
- SID stripping rejects unknown and duplicate switches and extra
  filenames before a stray argument can become an output path.
- WAV and MP3 conversion refuses pulse intervals beyond the 24-bit TAP
  limit. Previously, a 20-second pause became about three seconds.
- Inverted mastering checks the original sample buffer directly, saving
  the memory used to make a second copy as Python integers.
- PETSCII conversion diagnoses missing input, incomplete options and
  invalid output arguments before writing a module.
- SID inspection rejects song zero. Omit `-song` for the default tune.
- Inlay generation reports an out-of-range counter reading if applying
  the calibration overflows at a later program.
- Audio conversion refuses recordings without pulses and preserves the
  previous output.

## 1.0-rc17 (2026-12-22)

What a review of 1.0-rc16 found, in the PC tools: one fault new in
1.0-rc16 and four older ones of the kinds it had mended elsewhere. The
C64 loader and the tape format are 1.0-rc16's, and a tape comes out as
1.0-rc16 made it, all but one made with `-align`: ALIGN shows the
release's name. The ten C64 programs that show the name differ from
1.0-rc16's in that one character, and nothing else built changes but
the disks they are on and the three demo tunes' stamps
(`build/*.slm.sha256`, which follow the tune tools' sources).

- **Listing a sound file took six times the memory** (new in 1.0-rc16).
  To try a `.wav` or `.mp3` both ways up, `-info`, `-analyse` and the
  inlay tool made a second copy of the whole sound with its polarity
  swapped, as a list of Python numbers: 1,024 MB for eight minutes of
  sound where 1.0-rc15 took 158 MB, some 3.4 GB for a 30-minute side.
  Both ways are read from the file's own samples now (`audio.py`'s
  reader takes the rising edges as it takes the falling ones): 184 MB
  for the same file, and the same listing. `-analyse` also worked out
  the chosen polarity's analysis twice; it keeps the first.
- **One tape's finished file wasn't read back as a side's is.**
  1.0-rc16 gave `-tapeside` a check of each finished file: both copies
  of the KERNAL file's header and loader, and SlopLoad ALIGN's own
  program. A tape of one program still had only its turbo blocks read
  back from the file, and with `-align` the alignment program was read
  before the file was written. So an extreme deck correction that left
  ALIGN unreadable in a `.tap`'s 8-cycle steps was refused as a side
  and written as one tape (`-info` then listed the tape without ALIGN's
  blocks). One tape is checked as a side is now, and refused the same
  way (`out.tap: ALIGN: self-check failed reading the recorded loader
  or program`), with nothing written.
- **An empty value was taken for the option left out.** 1.0-rc16
  refuses `-tape ""` and `-side ""`; `-sid ""`, `-then ""`, `-sprite
  ""`, `-also ""`, `-show ""`, `-pages ""`, `-font ""` and the rest
  still made a tape without the tune, the second module, the sprite
  (a shell variable that isn't set, mostly). Every option of
  `slopload.py` that takes a value refuses an empty one now (`-sid
  needs a value: an empty one was given`), and so do `speedtest.py`,
  `inlay.py`, `petscii.py` and `picturelm.py`. A name (`-filename`) and
  a message (`-scroll`) may be blanks; a line of `inlay.py`'s `-text`
  and its `-publisher` may be empty. A list with a name missing
  (`-also "$A,$B"` with one of them not set; `-levels`, `-pages`) went
  on without that file: it is refused too.
- **Nothing said which way up a sound file had been read.** A `.wav`
  made with `-invert` listed exactly as one made without, so `-info`
  could not tell you which you had. A file read with its polarity
  swapped has a line saying so under its name, from `-info` and
  `-analyse`. `audio.py in.wav out.tap` read a recording one way only
  and ignored `-invert`: it reads both ways now, as `-info` does, says
  when the swapped one is the tape, and reads swapped with `-invert`
  whatever is found.
- **A number was whatever Python reads as one.** `-start 5_0` started
  the program at 50, `-side 1e3` was a side of 1,000 minutes, `-speed`
  took the digits of other scripts and `"$ 5"`. A number is the digits
  typed now (`$c000` or `0xc000` a hex one, one sign before it where a
  sign has a meaning; seconds as `12`, `12.5` or `.5`), in every option
  of `slopload.py` and in the smaller tools' (`speedtest.py -kb` and
  `-speeds`, `sidstrip.py` and `sidfile.py -song` and `-frames`,
  `sidstrip.py -calls` and its hex values, `deckmodel.py -jitter`,
  `audio.py -rate`, `inlay.py -dpi`, `-flap`, `-colours` and
  `-counter`, `petscii.py -screen`, `-counter`, `-scrollrow`,
  `-scrollspeed` and `-pagetime`): `tools/fileguard.py` has the two
  readers they share. `petscii.py -screen two` is refused in the tool's
  words (it gave Python's: `invalid literal for int()`). The sprite
  options and a colour of `-stripes` no longer take `0o17` or `0b11`,
  and take `08`.
- README's paragraph on a set of sides still said the sides were put in
  place one by one, and that a write error could leave the earlier
  ones: 1.0-rc16 puts a set in place together and puts the earlier
  sides back. It says so now.

Five regression tests in `tests/mastercheck.py` (89): 58 of their cases
fail on 1.0-rc16's tools.

## 1.0-rc16 (2026-12-21)

Seven PC tool fixes, each covered in `tests/mastercheck.py`. The C64
loader code and tape format are unchanged.

- `-tapeside` decodes each finished TAP, WAV or MP3 before publication,
  including ALIGN. It checks KERNAL copies, loader and program contents
  after pulse rounding or audio encoding.
- If replacing one side fails, the tool rolls back earlier replacements.
  Multi-side outputs must be regular files. A single output can still
  be a pipe or device.
- `-info`, `-analyse` and inlays detect inverted audio. The first two
  also take `-invert` to select inverted audio explicitly.
- A cached SID default song can no longer make `-song 0` valid. The
  changed cache key means tunes may take longer on first use.
- MP3 replanning excludes only combinations that exceeded the side
  length when encoded. It keeps earlier sides that already fit.
- Empty `-tape` and `-side` values are refused.
- Numeric options reject repeated signs, including `-jitter --5`.

## 1.0-rc15 (2026-12-21)

Three small faults a review of 1.0-rc14 found, in two PC tools:
`tools/slopload.py` and `tools/deckmodel.py`. The C64 loader and the
tape format are 1.0-rc14's, and a tape comes out as 1.0-rc14 made it,
all but one made with `-align`: ALIGN shows the release's name. The ten
C64 programs that show the name differ from 1.0-rc14's in that one
character, and nothing else built changes but the disks they are on.

- **An `.mp3` side that only ran over once it was made was refused, with
  the sides before it already written.** An MP3's coding pads the sound
  (about 0.05 s here), which is known only when the file is there, so a
  side planned to fit by less than that came out too long. `-tapeside`
  now makes and checks every side before it writes the first: a set is
  whole or not there. If a side of several programs runs over, the
  sides are planned again leaving that much free, and written then (a
  side that had fitted split in two, where 1.0-rc14 stopped). A side of
  one program that is too long as an `.mp3` is refused as before, with
  nothing written. A set that fitted in 1.0-rc14 comes out the same.
- **With `-align`, a program too long for a side was given the alignment
  section's seconds as its own** (`a.prg: 117.176 s, longer than a
  side`, of a program that loads in 26). It says them apart now: `a.prg:
  117.176 s with its alignment section (91.308 s), longer than a side
  (80.000 s after the margin)`.
- **A hex number of thousands of digits ended `-song`, and `-jitter`
  with `-analyse`, in a traceback** (1.0-rc13 and before, too: Python
  reads a hex number of any length and prints none of over 4,300
  digits). Such a number is refused where it is read now, as larger
  than any an option takes, and cut short in what is said of it.
- **`-jitter` took any number**: `-calibrate -jitter -5` made a tape.
  It is 0 to 64 now, as DECK-CHECK's line 5 takes it, in `slopload.py`
  (`-analyse`, `-calibrate`) and `deckmodel.py -read`. `-jitter 0` is
  a jitter of none: it was taken for no `-jitter` given (48).

Three regression tests in `tests/mastercheck.py` (77): ten of their
cases fail on 1.0-rc14's tools.

## 1.0-rc14 (2026-12-21)

Seven fixes in the PC tools, each covered by a regression in
`tests/mastercheck.py`. The C64 loader and tape format are unchanged.

- Tape side planning uses the pulse sets and deck correction of each
  side's ALIGN section, the encoded TAP pulse lengths and one final trailer.
- WAV and MP3 sides include the opening and closing silence. SlopLoad
  checks the recorded length before publishing each side, including any
  MP3 padding.
- A tape output cannot overwrite either file of a custom `-core`, even
  through a symbolic link or a hard link.
- Inlay times and counter readings account for the alignment signal and
  pause before the next program.
- Speed tests refuse `-sid none` with `-show picmusic`, `music` or `all`
  before making any tapes. Silent modules remain available.
- Oversized decimal strings in filename control codes, screen numbers
  and inlay cassette lengths get the usual option errors.
- SlopLoad checks `-margin` even without `-side` or `-tape`.

## 1.0-rc13 (2026-12-21)

Two small faults a review of 1.0-rc12 found, in the PC tools, and three
things 1.0-rc12 changed that its list doesn't say. Three tools change:
`tools/speedtest.py`, `tools/inlay.py` and `tools/slopload.py`. The C64
loader and the tape format are 1.0-rc12's, and a tape comes out as
1.0-rc12 made it, all but one made with `-align`: ALIGN shows the
release's name. The ten C64 programs that show the name differ from
1.0-rc12's in that one character, and nothing else built changes but
the disks they are on.

- A speed test names a tape when it has been written, and no other.
  1.0-rc12 makes every tape of `-show all` before it writes the first,
  and said each one's line (`out-module.tap: 6 files, ...`) as it was
  made: a run refused after the mastering, or stopped at a later tape
  (`-show all -sid none`: the music tape needs a tune), had named tapes
  it never wrote. Now the tapes are written in their order when all are
  made, each one's line after it; a tape that can't be put in place
  leaves the ones before it written and said. What a run of one tape
  prints is as it was.
- A digit that is no decimal digit (a superscript two, `²`) is no
  number: `tools/inlay.py -tape`, a control code's number in `-filename`
  (`{²}`) and `-screen` say so as for any other wrong value. The first
  two ended in a traceback, the third in a message of Python's own.
  1.0-rc12 had put this right for `slopload.py -tape`.

What 1.0-rc12 changed without saying, kept as it is:

- A speed test's tape is named as any other tape: ending in `.tap`,
  `.wav` or `.mp3`. Before, any other name got a `.tap`.
- `-side MM:SS` wants its seconds under 60: `0:90` and `45:75` are
  refused, where they were taken as 90 seconds and 45 minutes 75.
- In a release, a file of yours put straight into `src/` (an `.asm` or a
  `.py`), `c64/` (an `.asm` or a `.bas`) or a bundled module's folder
  (`modules/flappy/`) is taken for one of SlopLoad's own once it is
  there, and no tool writes over it: the list the tools share
  (`tools/releasefiles.py`) takes those folders whole, as the source
  tree did before. A module of your own in a folder of its own,
  `modules/NAME/`, is yours as ever.

Two regression tests in `tests/mastercheck.py` (67): eight of their
cases fail on 1.0-rc12's tools.

## 1.0-rc12 (2026-12-20)

Nine PC-tool fixes. The C64 loader and tape format are unchanged.

- Speed tests check every destination against inputs, the release files
  and other outputs. The tapes are staged until all modes have been made.
- The file guard follows directory links before resolving `..` on both
  reads and writes.
- Inlays check the font, pictures, tapes and all the PNG and PDF names
  before saving the first sheet. Two outputs cannot share one file.
- Mastering assembles temporary code in memory. It no longer writes
  listings, labels or symbol files through links in the build folder.
  Explicit builds still produce those files.
- SID files need at least one song. The data must start after the whole
  header, including the six extra bytes from PSID version 2 on.
- A WAV with a zero sample rate is refused by the converter, tape
  inspection and deck analysis.
- The release builder and installed tools share `tools/releasefiles.py`.
  A missing or truncated MANIFEST.txt no longer removes protection for
  bundled files.
- Speed tests reject unknown shows and program sizes outside 1 to 61 KB
  before starting the program generator.
- Tape-side lengths, margins and inlay counter readings are checked
  before use. Negative margins and non-finite values are refused.

Nine regression tests in `tests/mastercheck.py` cover the fixes.

## 1.0-rc11 (2026-12-20)

One thing 1.0-rc10's test record left open, in the PC tools. Two tools
change, `tools/fileguard.py` and `tools/slopload.py`. The C64 loader and
the tape format are 1.0-rc10's, and a tape comes out as 1.0-rc10 made
it, all but one made with `-align`: ALIGN shows the release's name. The
ten C64 programs that show the name differ from 1.0-rc10's in that one
character, and nothing else built changes but the disks they are on.

- No tool writes over a file of SlopLoad's own, whether its run reads
  the file or not. 1.0-rc10 refused the files a run reads, and which
  those are depends on what the run makes: `c64model.py` reads
  `src/abi.asm` for a module with a tune and not for a plain tape, so
  `c64model.py game.prg src/abi.asm` still made a tape in that source,
  and `picturelm.py`, which reads it, then ended in a traceback.
  SlopLoad's own files are now known as such: the ones a release holds.
  `MANIFEST.txt` lists them in a release; the source tree has
  `tools/release.py`'s list of what goes in one, and the tree's tools
  and tests besides. Each of the twelve smaller tools whose run is
  watched (`inlay.py` among them) refuses one as its output, named
  outright, through a link or by a second name for the file: `would
  overwrite src/abi.asm, a file of SlopLoad's own`. It is asked before
  the work, and again of every file a run opens to write. The build
  makes these files again (`tools/build.py`, `tools/c64build.py`), not
  a tool's command line: a bundled module or tune named as the output
  is refused too, where 1.0-rc10 replaced it.
- `slopload.py` asks the same list, besides its rule by endings. That
  rule left the papers and pictures out: `-analyse -out README.md`
  wrote a deck's profile there (in the list of what 1.0-rc7's review
  left). It is refused now, as is any other file a release holds.
- A file in SlopLoad's folder that is not SlopLoad's is written as
  before: a by-product in `build/`, a module or a tune of your own,
  a profile.

`tests/mastercheck.py` has one new test (56 in all): on a copy of the
tools, once as the source tree and once as a release with a
`MANIFEST.txt`, files of SlopLoad's own that the run doesn't read are
named as the output of each tool's command line, through a link and by
a second name as well, and files that aren't SlopLoad's are written. It
fails on 1.0-rc10's tools in 27 of its cases.

Not changed: a source of SlopLoad's own that is no text any more (it
took another program's doing, now) still ends a tool that reads it in a
traceback. Finding the list costs a run 6 milliseconds in a release and
about 40 in the source tree.

## 1.0-rc10 (2026-12-20)

What a review of 1.0-rc9 left open, in the PC tools: Python tracebacks
on damaged tune and tape files, and tools that could write over files of
SlopLoad's own that they read. None of it came in with 1.0-rc9; the
tape analysis fault is in 0.21.0 too. The C64 loader and the tape format
are unchanged, and a tape comes out as 1.0-rc9 made it, all but one made
with `-align`: ALIGN shows the release's name. Three stamp files in
`build/` change (`slopload.slm.sha256`, `enigma.slm.sha256`,
`ozgold.slm.sha256`): each records the sources of the tools that prepare
a tune, and all four of those are among the files changed here. The
tunes themselves come out the same.

The release's name is a character longer than any before it, and that
shows in two places:

- The ten C64 programs that show the name in their title line. In six
  the line keeps its length, with a space less before the title. In
  four it is a byte longer (SlopLoad 64, SID-SLM, NOTES and ALIGN), so
  each of those programs is a byte longer than 1.0-rc9's and what
  stands after the title line in it sits a byte higher. Nothing else
  in a C64 program changed.
- The tools disk and the 1581 disk are named `slopload 1.0rc10`. A
  disk's name holds 16 characters and `slopload 1.0-rc10` has 17, the
  first release that doesn't fit: `tools/c64build.py` stopped on it.
  It now leaves the hyphens out of a name that is too long
  (`disk_name()`); the title lines and everything else say `1.0-rc10`.

- No tool writes over a file the same run reads, named on its command
  line or not. The smaller tools asked only of the files named, and
  `c64model.py` of a list besides that missed four: with
  `src/abi.asm`, `src/fadekit.asm`, `VERSION` or (a module given with a
  tune) `modules/show/show.asm` as its output, named outright or through
  a link, it made a tape there, and the next run of any tool that reads
  the file ended in a traceback. `picturelm.py` did the same to
  `modules/show/show.asm`, `src/abi.asm` and `src/fadekit.asm`, and
  `petscii.py` to `build/modules/petscii.prg` and `petscii_low.prg`.
  A list can't keep up with what a tool reads, so `tools/fileguard.py`
  now watches the run: Python tells it of every file opened
  (`sys.addaudithook`), it keeps the ones opened to read, with the
  tools' own program files and `VERSION` (read before the run began),
  and an open to write one of them is refused before anything is
  written: `would overwrite src/abi.asm, a file this run reads`. The
  file is known by itself, not its name, so a link to it or a second
  name for it is refused too. What a run makes itself it may read back
  and write again. Each of the twelve tools runs as such a run
  (`asm6502.py`, `audio.py`, `bastok.py`, `c64model.py`, `deckmodel.py`,
  `inlay.py`, `petscii.py`, `picturelm.py`, `prglm.py`, `sidreloc.py`,
  `sidstrip.py`, `tmpsrc.py`); a build or a test that calls their
  functions is not watched. `slopload.py` keeps its own checks.
  A file of SlopLoad's own that the run doesn't read is still written
  when it is named as the output.
- A damaged `.slm` is said in a line when it is read, by `slopload.py
  -sid` and `c64model.py -slm` alike. Both gave a traceback for one
  with no time between its play calls (a division by zero) and for one
  with a byte to move that lies past its tune (an index, when the tune
  had to move); `c64model.py` gave one for a `.slm` cut short as well,
  which `slopload.py` already refused. A `.slm` with no tune in it (a
  length of 0) made a tape with no music and no word of it: it is
  refused now.
- A tune that can't be run is said in a line by `sidreloc.py`, with and
  without `-info`, and by the master when it has to move a prepared
  tune: a byte that is no instruction, a play routine that never
  returns. The 6502 simulator's error came out as a traceback. A tune
  that runs where it is and stops once moved is one that can't be
  moved: `sidstrip.py` prepares it to play where it is (it ended in a
  traceback), `sidreloc.py` and the master refuse the move.
- A `.sid` whose header gives more than 256 songs, or puts its data
  inside the header itself, is not a SID file to any of the tools. With
  65,535 songs in a damaged header `sidreloc.py` set out to run every
  one, which doesn't end in days.
- `-analyse` of a capture with pulses of no length in it (a version 1
  `.tap` can hold them, and a damaged capture does), or of one that
  ends at a calibration section's sync pulse, measures what is there or
  says it found no calibration sections. It divided by zero, in three
  places.
- `-leader` has a most, 1000000 pulses (six and a half minutes of
  leader; the standard is 27136). 99999999 made a tape eleven hours
  long, and more ran out of memory.
- `c64model.py -speed` takes -12 to 13 as SlopLoad 64 does (99 made
  speed 13's tape), `-phase` 1 or 2 (9 made phase 1's), and `-then`
  goes with a module (with `-module none` it was dropped without a
  word).

`tests/mastercheck.py` has seven new tests (55 in all), and each fails
on 1.0-rc9's tools. The own-files test copies the tools and what they
read into its own folder, watches a run of each of four tools to find
the files it reads, and names every one of them as the output: the
files themselves are never the ones tried.

Not changed: a `.slm` holds no check of its bytes, so a damaged tune
that still fits its fields, and needs no move, goes on the tape as it
is. SlopLoad 64 on a C64 takes a `.slm`'s fields as they are.

## 1.0-rc9 (2026-12-19)

Five fixes to PC tools. The C64 loader and tape format are unchanged.

- `c64model.py` resolves short names for both modules in a chain before
  checking the output. A tape can no longer replace the named module
  through a link or by giving the module's full path as the output.
- `c64model.py -start` rejects an address outside $0000 to $FFFF
  instead of truncating it to two bytes.
- `audio.py` checks the sample rate before opening the WAV. Rates from
  8000 to 192000 Hz are accepted, as in `slopload.py`.
- `asm6502.py` requires separate files for the assembled program and
  VICE labels, even if one name is a link to the other.
- `slopload.py -precomp` checks the deck profile's pulse sets and shift
  tables, including when adding an alignment signal to a tape side.
  Empty or malformed tables give a diagnostic and leave the output alone.

Each fix has a regression test in `tests/mastercheck.py`.

## 1.0-rc8 (2026-12-19)

Older faults in the smaller PC tools, found in a review of 1.0-rc7 by
running each tool on files it can't use. `tools/slopload.py` had lost
these faults one release candidate at a time; the tools beside it still
had them, most since 0.21.0 and before. The C64 loader and the tape
format are unchanged, and a tape comes out as 1.0-rc7 made it but for
the version in ALIGN's title. Beside the version, three stamp files in
`build/` change (`slopload.slm.sha256`, `enigma.slm.sha256`,
`ozgold.slm.sha256`): each records the sources of the tools that prepare
a tune, four of which are among the files changed here. The tunes
themselves come out the same.

- None of the smaller tools writes over a file it reads. Given the name
  of its input as its output, `asm6502.py`, `audio.py`, `bastok.py`,
  `c64model.py`, `petscii.py`, `picturelm.py`, `prglm.py`,
  `sidreloc.py`, `sidstrip.py` and `tmpsrc.py` each replaced the input
  (`petscii.py demo.pet demo.pet` left a module where the screen had
  been, `asm6502.py game.asm -o game.asm` a program where the source
  had been). Each now refuses, also through a link to the input and by
  a second name for it.
- An output a tool can't write is said in a line, of the name given,
  before the work is done: in a folder that isn't there, a folder named
  as the file, a write-protected file. `asm6502.py`, `audio.py`,
  `bastok.py`, `c64model.py`, `petscii.py`, `picturelm.py`, `prglm.py`,
  `sidstrip.py`, `tmpsrc.py` and `deckmodel.py -write` gave a Python
  traceback.
- An input a tool can't read is said in a line by `asm6502.py`,
  `bastok.py`, `c64model.py`, `sidfile.py` and `tmpsrc.py` too (no such
  file, a folder, a file that isn't text or isn't a tune: a traceback
  each). So are a listing `bastok.py` can't take (a `{name}` it doesn't
  know, a `{` not closed), a source line `tmpsrc.py` can't, and a number
  that isn't one after `audio.py -rate`, `sidfile.py -song` and
  `-frames`, `deckmodel.py -jitter` and `c64model.py`'s options
  (`c64model.py` with too few names shows its usage). `bastok.py` and
  `tmpsrc.py` opened their output before they read: a mistyped input
  name left the output empty, one that was there too. It is kept now.
- A module's `.parts.json` or a deck's file nested deeper than Python
  reads (a thousand brackets) is said in a line by `slopload.py`.
- A sound file with nothing in it (no bytes at all) is said to have no
  audio samples at once, by `audio.py`, `-info` and `-analyse`. It was
  handed to GStreamer, whose `gst-launch-1.0` (1.24.2) reports the empty
  stream and then, on a busy machine, sometimes doesn't end (3 runs of
  12 here, 11 of 30): the tool waited for it without end. Files with
  bytes in them that aren't sound end in two seconds, as before.

The checks are one small module, `tools/fileguard.py`, which each of
these tools asks; `tools/slopload.py` keeps its own. The tools write
into the file named, as before: nothing is staged. `tests/mastercheck.py`
has three new tests and two extended (43 in all); the new ones and the
parts-file test fail on 1.0-rc7's tools, and the empty-file test fails
there whenever GStreamer doesn't end.

## 1.0-rc7 (2026-12-19)

Four fixes to the PC tools. The C64 loader and the tape format are unchanged.

- A malformed module parts file can no longer silently drop a piece of
  the program. Each part must name a PRG and set `always` to `true`.
  A PRG that advertises relocations needs its matching `.parts.json`.
- A deck profile cannot replace SlopLoad's symbol tables, parts files
  or program binaries, even through a link with the same extension.
- The PC tool checks relocation lists before mastering. It requires
  one list per part, unique integer offsets within each part and bank
  offsets within the first 32 bytes of the main part. Binary `.lm`
  modules get the same bounds checks.
- A multi-side job checks that it can create its temporary directories
  before replacing the first side. This includes directories reached
  through links to tape files that do not exist yet.

The regression cases are in `tests/mastercheck.py`.

## 1.0-rc6 (2026-12-19)

Five fixes to the PC tool, found in a review of 1.0-rc5. The C64 loader
and the tape format are unchanged, and a tape comes out as 1.0-rc5 made
it but for the version in ALIGN's title.

- A write-protected file is left as it is, and the tool says so. The
  staged write replaces a file, which a folder allows whatever the
  file's own permissions say: from 1.0-rc1 a read-only tape was replaced
  (0.21.0 was refused, writing into it), and from 1.0-rc5 a read-only
  deck profile too. A master, each side of `-tapeside`, `-calibrate` and
  `-analyse -out` check before any work, a multi-side job before its
  first side.
- A name linked to one of SlopLoad's own files is refused, unless that
  file ends as the name does. A tape's name linked to
  `build/modules/show.prg` overwrote it, and every picture's master
  failed until `tools/build.py` had run again (`petscii_low.prg` was
  overwritten the same way). A link to a file elsewhere may still have
  any name.
- A pipe or a device given as the output is written into. 1.0-rc5 put a
  plain file in a pipe's place and could not write a profile to
  `/dev/null` (run as root its replace would have gone through, by the
  code: not tried).
- What stops a write is said of the name given: `nodir/deck.json: No such
  file or directory`, not the staging file's path; a folder given as the
  output is called one.
- A module's `.parts.json` that isn't one (not JSON, a part with no
  `prg`, relocations that aren't `tools/build.py`'s) is said in a line.
  It gave a Python traceback, in 1.0-rc5 and before.

`tests/mastercheck.py` has a test for each (35 in all); the five new ones
fail on 1.0-rc5's tools.

## 1.0-rc5 (2026-12-18)

Four fixes to the PC tools. The C64 loader and the tape format are
unchanged.

- Mastering protects a module's `.parts.json` and the PRGs it names,
  including those of the second module in a chain. A tape name linked
  to one of these files is refused.
- `-analyse` refuses to write the deck profile over the capture, even
  through a link. It writes the complete profile beside its destination
  before replacing an existing file, so a failed write leaves it intact.
- When two KERNAL headers pass their checks but disagree, `-info` says
  so. If only one matches the length of the loader on tape, it uses that
  header. Otherwise it shows the first and reports the ambiguity.
  The inlay tool still requires matching copies.
- The reader excludes the KERNAL end marker when counting noise in the
  leader. A burst of exactly 2,000 pulses no longer splits a program in two.

`tests/mastercheck.py` covers all four fixes. The test suites also accept
`SLOPLOAD_GAMEBASE` for collections outside `~/Documents/GAMEBASE`.

## 1.0-rc4 (2026-12-18)

Three faults of 1.0-rc3's, found in a review of it, and an older one
that showed while the third was tested. The PC tools and the papers
only: the loader, the tape format and every tape the tool makes are as
in 1.0-rc3, and the C64 programs differ in the release they show.

- **The papers name the release they are in.** 1.0-rc3's README still
  showed `*** SLOPLOAD 1.0-RC2 ***` in three places, which are three
  chapters of the notes on the documents disk too, and REALTEST.md's
  first test told its tester to look for SLOPLOAD 1.0-RC2 where the
  screen says RC3. The release is written into those two papers by
  hand, eight times. `tools/release.py` and `tools/realkit.py` now stop
  with the lines that name another release than VERSION's.
- **A tape isn't written over a `-pages` file.** 1.0-rc3 refuses a
  tape name that is a link to one of the mastering's own input files,
  and its README says so of every file the command line names; the
  pages weren't among the files it looked at, and were overwritten.
- **`-info`: a small program keeps its blocks.** A block hit by noise
  comes off the tape as pieces. To keep them in one program, 1.0-rc3
  let a piece have a header's length of noise before it, 4,040 pulses:
  more than the whole turbo part after a program of 450 bytes or less
  at the default speed. So on a tape of several small programs, with
  noise in one's second loader copy and at the start of the next one's
  first header, the next program's header pieces were taken for the
  small program's, which was then listed without its core and blocks
  (1.0-rc2 listed them). Now what isn't leader between two pieces is
  noise up to 2,000 pulses, wherever it lies, and a turbo part beyond
  that: the shortest there can be, a one-byte program's, has some 4,000
  at any speed, and a test holds it to half as much again as the noise
  allowed. A longer burst still joins its program where a piece of the
  block it hit is left: what it took and what is left can't be more
  than the block. Noise in the leader between a header and its loader
  made two programs of one, in 1.0-rc3 as in 1.0-rc2, from 257 pulses
  on; that is one program now.
- **`-info`: a loader is as long as its header says.** The older
  fault, in 1.0-rc2 and 1.0-rc3: a header copy that has lost two bytes
  the same (its name's padding) still passes its check, was taken for
  a loader by its length, and put the real loader into a program of its
  own. A block that isn't as long as the header tells is now no good
  copy, and where no loader is left for that reason the listing says
  what is there (`a block of 65 bytes is there: its header says 66`);
  `tools/inlay.py` refuses such a tape as before.
- `tests/mastercheck.py` has each of them (24 tests), and each fails on
  1.0-rc3's tools. Of 4,392 damaged copies of a two-program side
  (bursts of noise, of dense noise and of silence, dropouts and parity
  errors, one to three a tape), the listing is right for 4,358 whatever
  the first program's size, from one byte to 6,000; 1.0-rc3's is right
  for 4,041 with a one-byte program and 4,321 from 700 bytes on, and
  1.0-rc2's for 2,781. None that either of them lists right is listed
  wrong now. All 1,565 .tap files at hand list as they did.

## 1.0-rc3 (2026-12-18)

RC3 fixes two ways a tape could overwrite the wrong file in RC2 and
improves the PC tools' checks on damaged recordings. The C64 loader
and tape format are unchanged.

- A master refuses to overwrite an input, including a PRG reached through
  a link. A multi-side job checks every destination before writing the
  first side. Two sides cannot share a destination.
- Directory links are followed before resolving `..`. A circular link
  gives an error and stays intact. A link to a new tape still works.
- `tools/inlay.py` checks both KERNAL headers and both loader copies.
  The copies must decode, agree and match the length in the header.
- `-info` keeps fragments separated by a burst of noise in the same
  program, including damage near the start or end of a header or loader.
  It checks odd parity as well as the block checksum and uses the other
  copy where possible.
- `-info`, `-analyse` and `tools/audio.py` report an empty WAV in one
  line and return an error.

The regression cases are in `tests/mastercheck.py`.

## 1.0-rc2 (2026-12-18)

Two things 1.0-rc1's checks refused that 0.21.0 read, both of them what
a dump of a real cassette looks like; a link given as the tape, which
1.0-rc1 replaced; and two small tools' tracebacks. The loader, the tape
format and every tape the tool makes are as in 1.0-rc1.

- **`-info` lists a damaged or part dump.** 1.0-rc1 wanted four KERNAL
  blocks a program and refused anything else as "not a tape slopload.py
  made": a dump with a dropout in one copy of a header (the block
  decodes as two pieces), or a capture begun after the first header. It
  now lists every program with the blocks that decode, and says under a
  program's name which of its KERNAL blocks is damaged or missing (the
  header and the loader are each on the tape twice); a program with no
  header left is `KERNAL file, its name not known`. The blocks are
  grouped by what joins them, not by count: a file's four blocks have
  leader and nothing else between them and come in one order
  (`taplib.rom_files`). Where neither copy of the loader is left to say
  how long the core is, the length whose check holds is used. 0.21.0
  read such dumps but listed them wrongly, the last program's blocks
  under the first one's name. `tools/inlay.py` still refuses a tape
  that isn't whole.
- **A .tap with the wrong size in its header is read.** A capture that
  was interrupted leaves 0 there, or the whole file's length; the
  pulses are all in the file. 1.0-rc1 refused it everywhere: `-info`
  and `-analyse` stopped, and `tools/seamcheck.py` showed a Python
  traceback. The file's own length is now used, as VICE uses it, and a
  warning says so. Still refused, as in 1.0-rc1: a file cut inside its
  header or inside a long pulse, and a version other than 0, 1 and 2.
  `seamcheck.py` says so in one line for a file it can't read.
- **A link given as the tape is written through.** 1.0-rc1 writes a
  tape beside its name and moves it into place once it has passed its
  checks; where the name was a symbolic link, that put a plain file in
  the link's place and left the file it pointed to as it was. The tape
  now goes to the file the link points to (staged beside that file, so
  the move stays on one filesystem), and the link stays. A file that is
  there also keeps its permissions: 1.0-rc1 gave it a new file's. Both
  as 0.21.0 had it, which wrote into the file. A master, a tape side
  and `-calibrate` alike; a master that fails still leaves everything
  as it was.
- **No Python traceback for a file that can't be read.**
  `tools/audio.py` and `tools/deckmodel.py -read` showed one for a
  file that isn't a .tap, or isn't there; they say it in a line now and
  exit with status 1. So do `-info` and `-analyse` for a .wav too short
  to be one (an `EOFError` until now, in 0.21.0 too).
- `tests/mastercheck.py` has all of it (11 tests): ten damaged dumps of
  a two-program side, each listed whole with the right lines; wrong
  sizes through `-info`, `-analyse` and `seamcheck.py`; links and
  permissions through a master, a side, `-calibrate` and a failed
  master; the small tools on files they can't read. Its 1.0-rc1 test
  that a wrong size is refused is now a test that it is read with a
  warning.
- `tests/aligncheck.py --beam` watches until it has seen 40 writes to
  the picture (four pictures at least, twelve at most). Four pictures
  alone gave 28 to 38 writes on a clean tape, by the phase the emulated
  machine started in, and the test wants 30 before it will judge: the
  C128 case failed on a tape that passed every check, and 0.21.0's tape
  fails it the same way about one run in four.

## 1.0-rc1 (2026-12-18)

First release candidate for SlopLoad 1.0. The loader and tape format
remain compatible with 0.21.0.

- Mastering rejects a nonzero byte at $0800 in an extra PRG and a level
  loader placed at $0800. BASIC initialisation clears that location.
- A failed master preserves the existing destination. Multi-side output
  is committed per side. Calibration accepts TAP, WAV and MP3 names only.
- Tape inspection lists each program with its own blocks. TAP reading
  checks the header, version, payload size and extended pulse lengths.
- The source test runners name and count missing GAMEBASE and HVSC cases.
- The companion hardware kit includes current disks and instructions,
  an alignment signal, a screen-on load and a three-file motor restart
  test. See REALTEST.md for the first recording and expected results.

## 0.21.0 (2026-12-07)

**The lines in the border alone: `-screenon`** (the PC tool). The
loader's own parts have the screen off, which shows the border's colour
all over: the loading lines cross the whole picture. With `-screenon`
the screen is on and black from stage 1's first instruction, so a tape
starts with a black screen in a black border and the lines come up in
that border, as classic loaders had them; then the module shows; after
it the black screen and the lines again to the program's start. The
black is a mode the VIC shows as black whatever is in memory (`$D011` =
`$7B`), so nothing is cleared and the loader's code at $0400 doesn't
show; the tool changes two bytes on the tape it makes (stage 1's and
the core's stores to `$D011`) and the loader's code is the same as on
every tape. A module is still called with the screen off: 94 bytes in
two small blocks ahead of it (`src/scron.asm`, $02A7 and $0334) turn
the screen off at the bottom of a frame before its init, pause the
lines where they go on through the module until its first frame has its
own screen up, and after its stop put 40 columns back for the final
part. A screen that shows
delays tape edges by up to 43 cycles on every eighth line, so those
parts get 48 cycles more margin (the loader itself, read by stage 1's
loop, 52) and are slower: a 29 KB program with Flappy-Load at speed 0
96.5 seconds, 102.4 with the option; with no module 64 and 86. At speed
0 and below the loader's 3 pages keep ±72 cycles for the deck (the tool
says so). With a tune its own screen is as without; `-showstripes`
keeps the screen on and black through it. `tests/screenon.py` times
every edge stage 1 and the core take with the screen on (49 and 46
cycles out at the worst, PAL, NTSC and the C128), and goes frame by
frame through a module's start and stop: no frame with anything in the
window but black before the module's own picture, and none after it.
Tapes made without the option are the same, byte for byte.

**The C64's disks by what is on them.** Three 1541 disks, and the
1581's with all three, as before; but no longer a side at a time as
things were added. `build/slopload64-tools.d64` has every program:
SlopLoad 64 first, the TAP writer and the TAP reader, DECK-CHECK,
PETSCII-LM, PETSCII-ED, PAGES-LM, PICTURE-LM, SID-SLM and PRG-LM (429
of 664 blocks). `build/slopload64-docs.d64` has NOTES and its chapters
(555). `build/slopload64-assets.d64` has what the tools work on: the
demo modules (the six games, Mix-Load, OZ GOLD, the PETSCII screen's,
Hello-Load, the pages'), the PETSCII screens, `pages.seq`, the picture
and its loading sprite, the tunes as `.slm` and `.sid`, and the sources
`least.s` and `hello.s` (456). The old images (`slopload64.d64`,
`slopload64-b.d64`, `slopload64-c.d64`) are gone. With one drive,
change the disk as files are asked for: SlopLoad 64 keeps the module
and the tune in memory once they are chosen, so the assets disk can
come out before the program's goes in. `tests/diskcheck.py` holds each
disk to its list, each file to its source, and nothing on two of them;
five new cases run SlopLoad 64 from the disks as made, the assets in a
drive of their own that is taken away before the tape is written.

## 0.20.0 (2026-12-05)

**The TAP reader: a cassette to a .tap file, on the C64.** The TAP
writer's other half (`c64/tapreader.asm`, `TAPREADER` on the C side and
the 1581 disk), for a C64, a C128 in C64 mode or an Ultimate 64 with an
REU of 512 KB or more. PRESS PLAY ON TAPE: it reads the cassette with
the screen off, every pulse timed by the C64 and kept in the REU, until
the deck stops or RUN/STOP is held; then it asks for a drive and a name
and writes a version 1 .tap. An edge is timed to 11 cycles: most pulses
(two in three or more in the emulator) come out as a perfect dump's
byte, the rest one either side; pauses to the cycle. It needs about 145 cycles a pulse, enough for a
SlopLoad tape's shortest. `tests/tapread.py` reads a mastered tape in
VICE and holds the file to the tape pulse by pulse, and loads it back
through the tool's model of the loader. With it the whole round is on
the C64: DECK-CHECK's test tape or a master written, read back, and
kept.

**An alignment section first on a tape: `-align SECONDS`.** For a deck
whose head isn't set as the recording deck's was. The tape then starts
with a small program, SlopLoad ALIGN (`src/align.asm`), mastered at the
slowest speed, and after it the tape's own tightest pulses (the pulse set
with the shortest pulse, its four lengths in every order of three) for
the seconds asked, 10 to 600. The program shows them as the deck reads
them: four peaks, each pulse where it falls about its place, and the
margin, how much of the way to the next length the worst pulse of each
128 still has, as a number and a bar with the best so far marked. A head
out of line dulls the short pulses and pushes each pulse towards its
neighbours' lengths: the peaks widen and the margin falls, so the head's
screw is turned for narrow peaks and the most margin. When the signal
ends the program leaves as a C64 just switched on with LOAD typed, and
the tape's program loads as always. The deck's speed is taken out first,
as the loader does from each pilot; the picture is copied to the screen
behind the beam, so nothing on it tears. It goes with `-tapeside` too
(one section first on each side). `tests/aligncheck.py`: the program's
numbers against `slopload.py`'s `align_model()` from its own pulses, its
screen, a signal dulled as a tilted head dulls it, the beam, and the
program's load after it, on PAL, NTSC and a C128. A deck with its motor
under the C64's control is assumed for the pause after the signal; a
written sound file has it as silence. The PC tool only.

**A game's later files: `-levels FILE,... -levelsat ADDR`.** The files
go on the tape after the program, each with a pilot of its own, and the
level loader (`src/level.asm`, 378 bytes) is assembled at ADDR and loads
with the program. The game calls it with the file's number in A (0 the
first): it starts the motor, finds the file, loads it where its load
address says, stops the motor, and comes back with the carry clear and
X/Y the address after the last byte. It reads the tape as the boot
loader does (polled, the screen off, each file's pilot measured for the
deck's speed), uses no zero page, and puts `$01`, `$D011`, `$D015` and
`$D020` back. A file before the one asked for is passed over; a tape
error, or a file past the one asked for, turns the border red and it
goes on looking, so the player rewinds. `tests/levelcheck.py`: a small
game loading three files (one under the KERNAL), one passed over, one
damaged and repeated, with and without a module, on PAL, NTSC and a
C128. The PC tool only.

**SlopLoad 64 counts the time too.** Its question of the number by a
module's loading bar has a third answer, **3 the time to load**
(`+TIME` on the menu; the PC tool's `-timeleft`). It reads the program's
blocks once more before it writes anything, adds up what each takes on
this tape (a block at a time or in one go), and writes the seconds into
the module's header; in a chain the second module counts them.
`tools/c64model.py` sums them the same way (the tapes are the same byte
for byte), and `tests/timeleft.py` holds the sum to the tape's own time:
within a second or two.

**An inlay for the cassette: `tools/inlay.py`.** It reads a cassette's
tapes (a side each: one program, or a whole `-tapeside`) and writes the
card for its case at real size, a PDF to print at 100% and a PNG at 600
dots an inch: the front with a picture (a C64 picture in its own pixels
and colours, or a .png) and the title, the spine, the back flap with a
few lines of text, crop and fold marks, and on the inside a list for
each side: every program's name, where it starts on the side and how
long it loads, read from the tape by decoding it. `-labels` adds the
cassette's two labels. `-counter 5:00=120` adds an estimated counter
reading for each program from one reading of the deck's counter (a model
of the reel it turns with; the card says it is an estimate). It needs
Pillow. `tests/inlaycheck.py` (in the suite, no emulator) checks the
card's measures, the lists against the tapes, the text and the picture
dot for dot, and the PDF as Ghostscript and pdftoppm draw it.

**The B side's programs are black, as the others.** NOTES and PRG-LM
set the border and the background black when they start, as SlopLoad 64
and the other tools do; they came up on the C64's own blue. PRG-LM's
listing in `LMGUIDE.md` has the two POKEs (line 120). Both programs'
tests check it, on PAL, NTSC and a C128.

**Chute-Load, a new game module.** `-module build/modules/chute.lm`
(`chute-load.lm` on the C side and the 1581 disk: the first disk is
full): a plane crosses the sky, fire jumps, and the canopy opens after a
moment's free fall. Left and right steer a little, up slows the fall,
down sinks fast. The
wind carries the jumper (arrows on the score line, a windsock, drifting
clouds) and changes as he comes down; gulls cross in their lanes and one
touch tumbles him. The target's mark scores 500, its middle 200, its
outer cells 100; the grass or a gull costs one of three men. Every three
safe landings: stronger and quicker-changing winds, more and faster
gulls, a faster plane, a narrower pad. Sound effects on voice 3; all
three endings (`-wait`, `-waitgame`, or at once).

- **How it is drawn.** The jumper is its one sprite (56 cycles of
  jitter, as Squeeze-Load and Rubble-Load; measured 51 on PAL and NTSC,
  50 on a C128, 59 at most). The plane, gulls and clouds are characters:
  every 2-pixel step of each is in the character set already (128
  glyphs, made by its `mkdata.py`), so moving one is four screen codes
  in the vertical blank and nothing is redrawn.
- **A gull's hit is what was on screen.** The game reads the VIC's own
  sprite-to-background collisions (`$D01F`, each vertical blank, no
  interrupt). The gulls are drawn in the bit pairs the VIC counts as
  foreground, the clouds in the one it doesn't.
- **Tests.** `tests/chutecheck.py` compares every frame of VICE's
  picture with the module's tables, and its play with a model of its
  rules in Python: every tick of the jumper's, each jump, each landing's
  score, and each gull's hit against the picture. `--stick` holds
  joystick 2 at random in place of the autopilot. In the suite on PAL,
  NTSC and a C128 at 2 MHz, with the load cases, the endings, the sound
  effects, a chain, a move a bank down, a stopped tape and a damaged
  block, as the other games have; SlopLoad 64 masters it
  (`tests/c64suite.py`'s `chute-load`).

**The time still to load: `-timeleft`.** Beside the percent and the
blocks (`-countdown`), a module can now count time: minutes and seconds
on a game's status line ("2:31"), the seconds on a PETSCII screen's
counter ("151").

- **Where the time comes from.** The PC tool builds the tape, measures
  the part that loads beside the module, and builds it again with those
  seconds in the module's header (byte 26, in place of the blocks; byte
  28's bit 7 says so). The module shows the share still to come, going
  by the program's bytes loaded, so it stops when the tape is stopped
  and never runs backwards. In a chain the first module's count is the
  second's loading time.
- **The kit shows it** (`src/modkit.asm`, 35 bytes more: every game
  module rebuilt). Crossy-Load's second part starts 32 bytes lower for
  it ($C8C0; the demo tunes still fit below), and Flappy-Load's texts
  moved into its second part.
- **Limits.** 4:15 at most (a byte of seconds); more than any program
  takes beside a module. A module made before this release shows the
  seconds as three digits. SlopLoad 64 doesn't offer it yet.
- **Tests.** `tests/timeleft.py` reads the tapes back with the decoder
  and checks the header's seconds against the tape's own pulses (they
  agree to the second; the count stays within 1.6 seconds of the time
  really left); `tests/waitcheck.py --timeleft` checks the status line
  at every look, on PAL, NTSC and a C128.

**Pages to read while it loads: a game's instructions as a module.** A
PETSCII screen can have more pages (`-pages FILE,FILE...`), which the
player turns with the stick in port 2: right or fire the next, left the
one before, round both ends; or `-pagetime N` has them follow by
themselves.

- **A page is a whole screen**, so it can be text, a picture or both: a
  `.pet`, `.petmate` or `.c` screen, or a text file of one or more
  pages. A `.txt` is wrapped at 38 columns, with `# ` headings, lines
  kept as they are (four spaces), three dashes for a new page, and a
  foot saying which page it is. A `.seq` is a C64 text file, its colour
  codes, RVS and CLR obeyed.
- **A text file is a module:** `-module instructions.txt`. A counter
  still goes where you put it (`-counter 0,36`, and `-timeleft` for
  seconds). `modules/petscii/pages.txt` is one to try.
- **Drawn with no tearing.** The colour memory has no second copy, so
  a page is drawn from the top down, each row only while the beam is
  clear of it: five or six frames a page, no row ever half and half, the
  music's tick every frame.
- **Limits.** About 4.5 KB of pages, packed: nine or so of text. Every
  page in the first one's character set, border and background. Not
  with a scrolling message or a font of their own.
- **On a C64: PAGES-LM**, a new program (on the C side). It builds on a
  PETSCII screen's module (`PETSCII.LM`, or one PETSCII-LM made), takes
  `.pet` screens and C64 text files as pages, a counter's place and the
  seconds a page, shows the pages, and writes the same `.lm` as
  `tools/petscii.py`, byte for byte. `tools/petscii.py notes.txt -seq
  notes.seq` writes a PC text file's pages as a C64 text file for it.
- **Tests.** `tests/pagescheck.py`: the text files' layout and packing
  on the PC; in VICE every frame's screen, colour memory and picture,
  where the beam was through every row's writing (never nearer than 27
  lines), the stick, the tick; PAL, NTSC, a C128. `tests/pageslm.py`
  works PAGES-LM's menu in VICE and compares each module it writes with
  the PC tool's.

**Mix-Load, a mixing desk for the tune.** `-module
build/modules/mix.lm` (`mix-load.lm` on the C side and the 1581 disk):
seven faders worked with the stick. Voices 1, 2 and 3 straight out or
through the filter, the filter's kind, cutoff and resonance, the
volume; with a tune in SlopLoad's own player, voice 3 can be switched
off too. It takes the sound chip's filter and volume registers, which
SlopLoad's player sets only when a song starts, and writes them after
each step of any other tune, so every tune can be mixed. Nothing
changes until the stick is first moved, and the desk lets go when the
fade begins. No sprites (48 cycles of jitter, measured 48); it keeps
`-wait`, `-countdown` and `-timeleft`. `tests/mixcheck.py` checks its
settings against a model of the stick, the desk on screen against its
settings, and the chip's registers against them, every tick, on PAL,
NTSC and a C128, with SlopLoad's tune, another, and none.

**A program in more than one file: `-also FILE,FILE...`.** More files
loaded with the program, each a `.prg` at its own load address: a
game's code and its data, a BASIC program and the machine code it
calls. They are one program on the tape, and the first file is the one
that starts. Anywhere from $0801 to $FFF9, under the ROMs and the I/O
too; files that share memory are refused. `tests/alsocheck.py` loads
four such files in VICE and finds every byte in its place, with and
without a module. PC tool only. A game that loads its levels later
still needs a loader left in memory, which is not built.

**A C side: `build/slopload64-c.d64`.** Both sides of the 1541 disk are
full, so what is new goes on a second disk's first side (and on the
.d81, which has all three): PAGES-LM with `PETSCII.LM` to build on,
`PAGES.SEQ` and `PAGES.LM` to try; DECK-CHECK and the TAP reader;
`CHUTE-LOAD.LM` and `MIX-LOAD.LM`. The B side keeps the notes and what
a module's writer needs, with room for the notes to grow.

**DECK-CHECK: which speed a deck can take, found on the C64.** Until now
a deck was measured on a PC, from a dump of a test tape (`-calibrate`,
`-analyse`); someone with a C64 alone had to guess a speed. DECK-CHECK,
a new program on the C side and the .d81 (42 blocks), does it with the
datasette:

- **1 write**: a test tape, a minute and a half: every pulse set
  SlopLoad 64 writes (19), a pilot and 6,156 known pulses of each
  (`tools/realtape.py`'s calibration tape in its form; two long pulses
  and the pilot's length say which set is which, whatever the deck's
  speed).
- **2 read**: that tape read back, every pulse timed by the program's
  own interrupt (the screen off, the border showing the pulses): for
  each set the tape's speed, wow, flutter, the margin its worst pulse
  left and the pulses that would be misread, and from those SlopLoad
  64's fastest speed (its line 6) for tapes written and loaded on this
  deck, with a module and with the screen off: the PC's rule (15% of
  the quantum left after the loader's own timing). A tape written and
  read on one deck carries that head's tilt both ways, so the test tape
  says nothing of the head's alignment.
- **3 watch**: any tape's pulses as they come, the screen on: of each
  128 the commonest length, the spread of the pulses about it, how many
  lie elsewhere, and a picture of them 2 cycles a column. It knows
  nothing of what the pulses should be: for a head's screw the tape to
  play is a commercially duplicated original, since a deck reads its own
  tapes best wherever its head sits.
- **4 check**: a SlopLoad cassette's blocks, each read as the loader
  reads it (the loader's own interrupt, nothing stored) and its check
  byte tried: blocks read, bad and missing, whether the tape's end was
  reached.
- **5 jitter**: the module's edge jitter the speed is judged for.

`tools/deckmodel.py` is the same in Python (the test tape, the reader's
whole-number sums, the screens), and reads a dump on a PC
(`-read dump.tap`). `tests/deckcheck.py` compares the two in VICE on
PAL, NTSC and a C128: the tape written, ten modelled decks read back,
tapes watched, a SlopLoad tape's blocks. Not tried on a real deck
(REALTEST.md, test 10). Saving a cassette as a `.tap` was thought of
and is not in it.

**Found on the way: VICE moves a tape itself.** Its datasette plays a
tape +-0.5% off at 3 Hz unless told not to (`-dstapewobbleamp 0`):
every load test here has been through that, which is no bad thing, but
a test that compares pulse lengths with a model must switch it off, as
`tests/deckcheck.py` does.

## 0.19.1 (2026-11-20)

A second 1541 disk, the B side: the suite's instructions to read on the
C64 itself, with what a module's writer needs beside them. Both suites
pass in VICE on this build, run side by side, with no case run a second
time (303 PC cases; 129 SlopLoad 64 cases); PETSCII-LM's and
PICTURE-LM's own tests pass on PAL, NTSC and a C128, SID-SLM's short one
on PAL, and Hello-Load goes through Turbo Macro Pro and PRG-LM to the
build's own file. Not played on a real C64.

**The B side: a second 1541 disk for a module's writer, with the
instructions on it.** `build/slopload64-b.d64` (the .d81 has both sides):

- **NOTES**, a reader for the suite's instructions on the C64 itself:
  `LOAD"NOTES",8`, `RUN`, a numbered list of 48 chapters, a page at a
  time (`c64/notes.asm`, 1.5 KB of machine code, the other tools' look).
  RETURN alone reads the next chapter;
- **the chapters**, text files made from the documents at every build
  (`tools/c64docs.py`): the manual's C64 part (SlopLoad 64 and every
  tool on the disks, tape errors), LMGUIDE.md and LMFORMAT.md, in 39
  columns with headings white and listings light blue. Any program that
  reads a SEQ file can show them;
- **PRG-LM**, which 0.19.0 had on the 1581 disk only, and
  `hello-load.lm`, the demo;
- **`least.s` and `hello.s`**: the least module and Hello-Load already
  spelt for Turbo Macro Pro, as text files its editor reads in
  (`tools/tmpsrc.py`).

The A side is unchanged. `tests/notescheck.py` (in the suite on PAL,
NTSC and a C128) reads chapters through in VICE against their files and
holds both disks to what the tools make.

## 0.19.0 (2026-11-20)

A module can be made with any assembler, or on a C64 with no PC at all:
a converter from an assembler's program to a `.lm` (PC and C64), the
code a module needs printed in the guide, and the whole way tried with
Turbo Macro Pro. The tests' occasional stall is traced to a fault in
VICE, and the tests now keep clear of it. Both suites pass in VICE on
this build, run side by side, with no case run a second time (300 PC
cases; 129 SlopLoad 64 cases); PETSCII-LM's and PICTURE-LM's own tests
pass on PAL, NTSC and a C128, SID-SLM's short one on PAL, and Hello-Load
goes through Turbo Macro Pro and PRG-LM to the build's own file. Not
played on a real C64.

**A module from any assembler, or made on a C64 alone.** A module needs
nothing of SlopLoad's to be assembled, and now nothing of the PC's to
become a `.lm`:

- `tools/prglm.py OUT.lm MAIN.prg [PART.prg ...] [-lower ...]` writes a
  module's `.lm` from the programs any assembler wrote (CBM prg Studio,
  an assembler on a C64), and its relocations from the same programs
  assembled with `mb = $8000`: the same file `tools/build.py` writes,
  for every demo module;
- **PRG-LM** does the same on a C64: a BASIC program (`c64/prglm.bas`,
  105 lines), `prg-lm` on SlopLoad 64's 1581 disk (the 1541's has no
  room for it) and printed in `LMGUIDE.md` for typing in. Each file on
  a drive of its own, `$` for a disk's files. Slow, as BASIC is: about
  four minutes for Hello-Load on a 1541. It asks the drive whether each
  file opened before it reads one: reading a file that isn't there can
  leave a C64 waiting for ever (about one try in 25 in VICE; the suite
  caught it). `tools/bastok.py` makes the listing a program for the
  disk;
- `LMGUIDE.md` has a new part, "With any assembler, or on a C64 alone":
  what the build does and how to do without it, the least module there
  can be (87 bytes: the header and three routines, to type in or start
  from), the same listing's spelling in other assemblers, and the way
  from an assembler to a tape with no PC. `LMFORMAT.md`, `MODULES.md`
  and `README.md` say where it is;
- `tests/prglmtest.py` (in the suite: `prglm-pc`, `prglm-guide`,
  `prglm-c64` on PAL, NTSC and a C128) checks all of it, the guide's
  printed listings included.

SlopLoad 64 itself is unchanged: it reads `.lm` files as before.

**Tried with a real C64 assembler: Turbo Macro Pro v1.2**, in VICE. The
least module and Hello-Load, respelt for it, assemble there to the same
bytes as here, PRG-LM makes the same `.lm` files from its programs, and
SlopLoad 64 mastered a tape with the least module's that loaded.
`LMGUIDE.md` has the steps and what the respelling is: `.byte` and
`.word`, a name for every `@` label, brackets round a product in a sum
(Turbo Macro Pro works sums out left to right), lines that fit a row of
the screen, C= and @ for `_`, assembling to disk, and `NEW` before
`LOAD"PRG-LM"`. `tests/tmproute.py --tmp DISK` repeats it (not in the
suite: Turbo Macro Pro's disk is not SlopLoad's to hand on). The source
went in as a text file its editor reads, not key by key; no other C64
assembler was tried.

**The tests' stall, found: a fault in VICE.** The tests that timed out
now and then with the emulator's monitor silent (0.18.1's
`cutoff-petscii-ntsc`; `cutoff-ozgold` before it) met a fault in VICE
3.10, not one in the loader or in the tests: its CPU history command
never answers when the history's write position is on the buffer's last
entry, one position in 50,701, and a test that read the clock at every
frame of a load asked thousands of times a run. The machine being busy
had nothing to do with it. Two of 0.18.0's three cases "timed out while
the machine was busy" read the clock the same way (`playgaps-ntsc`,
`playgaps-ntscold`), so this is the likely cause there too; the third,
`piclm-formats`, reads no clock, and its one timeout isn't explained by
this.

- `tests/vicefault.md` has the cause (the lines of VICE's source) and a
  report ready for VICE's bug tracker, in the form the tracker asks for:
  AI use said at the top, every statement a link to VICE's source or
  the output of a reproduction, the fix apart for its patches tracker.
  `tests/vicefault.py` shows the fault with nothing of SlopLoad's: with
  the position set to 0 and 50,699 instructions run VICE answers, with
  50,700 it never does (its text monitor's `chis` prints the history
  without end), with 50,701 it answers. The fault is still in VICE's
  current source (r46417, 15 November 2026) and unreported there. The
  fix, one line, was tried on a copy of 3.10: all cases answer, and the
  history elsewhere is as before. The VICE here is not changed, and
  nothing was sent to anyone;
- the tests' monitor client keeps clear of it (`tests/vicemon.py`,
  `DESIGN.md` section 14). A test that reads the clock says so
  (`TestVice(..., clock=True)`); its emulator then runs in legs of
  60,000 instructions, the history's position set back before each,
  where the position can't come near the end, and `clock()` and `last()`
  give what the history gave before. A history command left unanswered
  is said so by name in 30 seconds, where it took the test's whole
  timeout. The tests that never read the clock run as they did;
- `tests/trackcheck.py` (in the suite: `track-check`,
  `track-check-ntsc`) checks the client, and catches the fault where a
  leg as long as the history's buffer forces it;
- a test's VICE now has a minute to exit before it is killed (it had 5
  seconds): VICE writes its disk images as it exits, and a file read
  back from one could be missing. Its log is cut to its start and end
  when it grows past 256 KB.

With the client's change, in VICE: the two cutoff tests 24 times each,
six at once, 48 of 48 (about one run in ten stalled before). The
suites' first run with it found PRG-LM's fault above (`prglm-c64-c128`
timed out, for a reason of PRG-LM's own, not the clock's); this
release's runs are at the top.

## 0.18.1 (2026-11-20)

OZ GOLD, the loading screen, is now made as any PETSCII screen is.
Both suites pass in VICE on this build (293 PC cases, one of them,
`cutoff-petscii-ntsc`, on a second run: in the full run the emulator's
monitor stopped answering the test and it timed out, which it does now
and then while the machine is busy, and the cause isn't found; 129
SlopLoad 64 cases); PETSCII-LM's and PICTURE-LM's own tests pass on PAL,
NTSC and a C128. Not played on a real C64.

**OZ GOLD is a PETSCII screen now.** It was a module of its own code;
it is now its screen (`modules/ozgold/ozgold.pet`, the same design) in
PETSCII-Load, with the counter in its BLOCKS TO LOAD box: what
`tools/petscii.py` and PETSCII-LM make of that file with a counter at
row 24, column 24. `tools/build.py` makes it (any `modules/NAME/NAME.pet`
with no `NAME.asm` is built this way, its options in `NAME.opt`), and
`ozgold.pet` is on SlopLoad 64's disks, where PETSCII-LM makes the same
`ozgold.lm` from it, byte for byte. It looks and counts as before, and
chains as any PETSCII screen does. What changed with it:

- its medley is no longer built in: choose it as the tune
  (`-sid music/build/ozgold.sid`; `ozgold.slm` on SlopLoad 64's line 5).
  With no tune chosen it is silent;
- a tape error shows as a red border, as on every PETSCII screen, in
  place of the flashing TAPE ERROR on row 21;
- with `-wait` it holds at 000 without writing PRESS SPACE (put a prompt
  in the screen if you want one);
- `ozgold.lm` is 4,358 bytes (it was 7,043): 18 blocks on the disk, and
  it loads about 4 seconds sooner at speed 0.

`tests/ozgoldcheck.py` is gone: OZ GOLD is checked as any PETSCII
screen (`tests/petsciicheck.py --module build/modules/ozgold.lm`).

## 0.18.0 (2026-11-20)

Any module can now be first or second in a chain: where the two would
share memory, the tools move one of them a VIC bank down, and two
screens that need the same place take turns in it. A guide to writing a
module by hand, with a demo module of its own, and the `.lm` format
described byte by byte. Both suites pass in VICE on this build (290 PC
cases, three of them on a second run after timing out while the
machine was busy; 129 SlopLoad 64 cases); PETSCII-LM's and PICTURE-LM's
own tests pass on PAL, NTSC and a C128. Not played on a real C64.

**Every module first or second in a chain.** Until now a chain's two
modules had to be built apart: a PETSCII screen made for a chain at
$A000 (`petscii.py -chain`, PETSCII-LM's line 8), and anything that
needs $BC00 for the C64's font (OZ GOLD) could never be second after a
game. Now each module's `.lm` carries the list of its own addresses
(a block after its parts, at $0000), and where a chain's two modules
would overlap, `slopload.py -then` and SlopLoad 64's line 4 move one of
them a VIC bank down, from $C000-$FFF9 to $8000-$BFF9: the first if
that clears them, else the second; the report (`moved a VIC bank
down`) and line 4 (`THE FIRST GOES A VIC BANK LOWER`, `IT GOES ...`)
say which. Every pair of the demo modules chains now, in either order.
`tools/build.py` finds a module's list by building it a second
time a bank lower and comparing, so a module of your own moves if it
writes every address of its own from one name (`mb = $c000`) and picks
its VIC bank with the kit's new `gk_bank` (MODULES.md). PETSCII-LM and
PICTURE-LM write the list with the module, as `tools/petscii.py` and
`tools/picturelm.py` do. All the demo modules are rebuilt this way, so
make your own `.lm` files again: one from before still loads and plays,
but can't move. `petscii.py -chain` and PETSCII-LM's line 8 are gone
(its line 9, the sound, is now 8). `tests/movecheck.py` plays a module
moved, first or second, and stops on anything it reads or writes in
its old bank: every demo module passes both ways.

**Two PETSCII screens, or a PETSCII screen and OZ GOLD, in one chain.**
Both keep their screen at $BC00, where the VIC sees the C64's own font.
Now the first moves a bank down, and the second's screen (its parts
below $C000) loads aside while the first shows, at the top of memory;
the switch copies it into place once the second is in, with the screen
off, so the first screen stays whole until the second takes over. The
report says where it waits (`load at $FB00`), and so does SlopLoad 64
under line 4 (`ITS SCREEN WAITS AT $FB00 TILL THE SWITCH`).
`tests/stagecheck.py` plays such a chain in VICE: the first screen
unchanged but for its own counter and scroller for every frame it
shows, and the second's in place, byte for byte, before its init.

**SlopLoad 64** moves the first module in its own memory, and the
second as its blocks are read from the disk (its list kept in memory
beside the first's file). A module file longer than its 12,282 bytes
of room (a picture with its list) is read to there: it loads as before,
and doesn't move. The other module does, its list then in a buffer of
its own, 512 bytes: enough for every demo module but Crossy-Load, which
can't follow a picture on a C64 (on a PC it can). Room for all this: data moved
out of the program into memory it didn't use, the tune's relocations
packed a byte each, and the KERNAL file's second copies, which differ
from the first only in their countdown bytes, now written from the
first's symbols but for their first 45 bytes (1,297 bytes of buffers
freed). It has 234 bytes to spare.

**LMFORMAT.md: the `.lm` format,** every byte of the file, the header,
the calls, the memory, and the relocations: how a module is moved and
how to make one that moves.

**The module papers, checked against the code.** MODULES.md's quick
start gave a `-module` name the tool no longer takes (it wants the
file: `build/modules/mymodule.lm`); its header example, the chain's
switch (now 136 bytes at $0378), the `.lm` section and the five games'
memory table are as the code is now, and its tests list has the two new
checks.

**LMGUIDE.md: your first module, by hand.** A beginner's guide that
writes Hello-Load (`modules/hello/`), a red hot-air balloon steered
over green hills under HELLO WORLD, with a loading bar: every line of
its assembly explained, with no kit, from the header and the three calls
to text in a font of its own, a sprite, a sound effect on the SID, and a
hires bitmap a pixel at a time. `hello-load.lm` is on SlopLoad 64's
.d81. The .d64 now has 18 blocks free (34 in 0.17.0): every module on
it carries its list of relocations, so Hello-Load is on the .d81 only.

## 0.17.0 (2026-11-16)

A PETSCII screen editor joins the C64 tools: PETSCII-ED, on both disks.
SlopLoad 64's effect list shows the colours each effect would draw with
line 7's, its line 1 lists the drive's files with `$`, and a tape error
in the loader's first second shows pink on a red border too. Both
suites pass in VICE on the changed build (284 PC cases, 117 SlopLoad 64
cases); PETSCII-ED's test passes on PAL, NTSC and a C128. Not played on
a real C64.

**PETSCII-ED, a PETSCII screen editor, on the disks.** It reads and
writes `.pet` files (the screens PETSCII-LM makes into modules, as
Petmate exports them) and shows a screen in a font of your own, to try
one first. A menu in the other tools' style: the screen (a file, or a
new blank one), its border and background, the pen (the colour typed
in), the case, a font (a `.64c`). RETURN edits the screen, the whole
C64 screen as it will show: the keys type as on the C64 (SHIFT and C=
for the graphics, CTRL 9 and 0 for reverse, CTRL or C= with 1-8 for the
pen's colour), F1 shows all 256 characters to choose one from (in the
font: the way to find a new font's characters), F3 colours the one
under the cursor, F5 takes its colour for the pen, F2, F4 and F6 step
the border, the background and the case on. W writes it (the drive and
the name asked), Q quits, asked first if the screen isn't written. 6,159
bytes (25 blocks; the d64 has 35 free). `tests/petsciied.py` works it
through the keyboard in VICE, every step's screen against a model of
the editor, and reads the file it writes back: three new cases in the
PC suite (284), PAL, NTSC and a C128.

**SlopLoad 64: each effect's colours, and the directory at line 1.**
Line 8's list keeps its few words on each effect and shows, on the row
under them, the colours it would draw with line 7's as they are: no
effect the first; classic and mixed every colour from it; sloppy line
7's by the pulse's length; thin it and the next; and and ora the
colours the value lets through; eor it and it eor the value; line the
border and the line's colour; block all sixteen (and, ora, eor and
line say the value: `VALUE 5`). Black, which wouldn't show on the
black screen, is a dark grey check, on line 7's colours too. At line
1's file name, `$` lists the drive's files and asks again (`@` alone:
its status and commands), as the other tools' file questions do; and
a new drive with RETURN alone at the name no longer moves the program
there is to that drive (it was read from the old one, and mastering
would have looked on the new). The room for it: the machine's
detection, run once at the start, moved where the buffers go
(`machdet.asm`), about 440 bytes; SlopLoad 64 has 274 to spare.
`tests/c64tool.py` checks the list's words and colours each time it
opens line 8 (in every case of SlopLoad 64's suite that sets an
effect), and `--dirfirst` types `$` at line 1 first: a new case (117).

**A tape error in the first second, on red.** In a tape's first
seconds stage 1 loads the loader, the border one colour in every
style but rainbow (the style's first). Its tape error was red, so
where that colour is red (`-stripes 2`, `red`, `fire`, an effect from
red) an error there showed nothing. It is pink there now, as the
loader's own is on a solid red border. `slopload.py`, the model and
SlopLoad 64 change the same byte in the KERNAL header (SlopLoad 64 9
bytes longer: 94 to spare); every other tape is as it was.
`tests/retrytest.py --stage1` damages the loader's own block and wants
stage 1's error in the colour given and a full load after: four new
PC cases (281), red, fire, blue and rainbow, and one in SlopLoad 64's
suite (116), thin from red, its tape the model's.

## 0.16.0 (2026-11-16)

SlopLoad 64's menu comes back whole after a tape, which it has not
since 0.14.0; its effect line starts at 0 NO EFFECT, with CLASSIC 1
and SLOPPY 2; a tape error shows pink where the border is solid red;
and the disks have a mock of Novaload's boot screen, `SERIAL.PET`.
The README was checked against the code, section by section, and
about sixty statements put right (what `-wait` and `-waitgame` do,
when the tune starts, what is on the disks, the messages, the
tests' options). Both suites pass in VICE on the changed build (277
PC cases, 115 SlopLoad 64 cases, each of those now checking the menu
after its tape). The menu's damage was seen on an Ultimate 64
before the fix; nothing else was played on a real C64.

**SlopLoad 64's menu after a tape.** Since 0.14.0 the menu came back
damaged once a tape had been made, any tape: reversed letters where
its title was and across the screen, lines 1 and 2 in reverse, the
machine's line at the bottom. The tape itself was right, and so were
the settings; only the screen was wrong. The title's text (it has the
release's number, so the build has made it since 0.14.0) had been put
last in the program, after the loader's core, where the tool's
buffers go once it has started: every tape fills them with the
KERNAL header's pulses, and the menu printed those for a title,
control codes and all. Seen on an Ultimate 64 after a 51 KB
program's tape, and then in VICE after any. The title is before the
core now, and the build stops if anything but the start's own code
and data is where the buffers go. `tests/c64tool.py` presses a key
after every tape and wants the menu back as it was before it, so
every case of SlopLoad 64's suite checks it. (The buffers start 31
bytes later for it: 103 bytes to spare.)

**SlopLoad 64's effect line: 0 NO EFFECT, 1 CLASSIC, 2 SLOPPY.** Line
8 chooses by the number shown, from 0. 0, no effect, is a plain border
in line 7's first colour (a palette's, your own's, rainbow's black),
with no lines: until now that took a list of one colour on line 7.
Classic is 1, and SlopLoad's own stripes, which were 1 standard, are 2
sloppy: still what it starts with, and the same tapes. Thin to line
are 3-8, block 9. Three new cases in SlopLoad 64's suite (115), its
tapes the model's, one loaded.

With that, two things on lines 7 and 8 said nothing new, and are gone.
The **BLACK palette** (line 7): with sloppy it was rainbow with no
effect, a plain black border, and under any effect it was rainbow
under that effect, both starting from black. (The PC tool keeps
`-stripes black`.) And the question **a colour on each page loaded?**
is asked only where the step shows: a plain border (no effect, or one
colour), thin, eor, and line's own (a colour on each block). Classic,
mixed, and and ora change the border with every pulse, so there it
only made the shortest pulses longer.

**A tape error on a red border is pink.** A tape error turns the
border red until the loader recovers, which said nothing where the
border was red already. Two places can be: a border of one colour
(`-stripes 2`; SlopLoad 64's one colour) and a PETSCII screen with a
red border. Both show pink (light red, 10) there now, and red as
before on any other colour; with `-stripes block`, a red block's own
turn shows pink too. The loader's part fits in the bytes it had (the
flat core's `errshow`, 19 bytes, its padding used: the core is no
longer), so SlopLoad 64 is the same size; PETSCII-Load showed white
on a red border before, and is 4 bytes shorter. The effects (`thin,2`
and the like) are as they were: their lines stop and the border is
red, on a border that was red with lines. So is the first second of a
tape, while the loader itself loads (stage 1): an error there on a
solid red border still shows red, which is no sign.

`tests/retrytest.py` reads the border as the error is flagged, while
it is, and a block after it cleared (`--stripes`, `--border`,
`--expect`), and runs the flat core's `errshow` in the simulator for
every block number: five new cases in the PC suite (277).

**A Novaload-style boot screen to try: `SERIAL.PET`.** A mock of the
screen a Novaload tape shows once its first program is RUN and the
screech begins, taken from Spy Hunter's (Kixx) in VICE at the screech's
first byte: a black border, a dark grey screen, the tape's name in
white on row 8, `NOVALOAD A100222` in light grey on row 23 (columns
12-27), and nothing else. Ours says `SLOPLOAD A000000` (a serial
number of zeros in Novaload's form, a letter and six digits), and
`1234567890123456` stands where the name goes: its 16 characters,
centred, over the bottom line's 16. `modules/petscii/serial.pet`
(written by `mkserial.py` beside it) for the PC tool, and `SERIAL.PET`
on both disks for PETSCII-LM: with the screech (`-screech`,
PETSCII-LM's line 9) it is Novaload's start, sound and all. The d64
has 60 blocks free with it.

PETSCII-Load shows it as the file has it on PAL, NTSC and a C128, and
with the screech; PETSCII-LM reads it from the d64 and the d81, and
the `SERIAL.LM` it writes is the PC tool's, byte for byte.

## 0.15.2 (2026-11-14)

One fix: the loading sprites under a program that loads over their
pointers. Both suites pass in VICE on the changed build (272 PC cases,
112 SlopLoad 64 cases), and a tape without sprites is byte for byte
what 0.15.1 made. Not played on a real C64.

**A loading sprite's pointers.** The VIC reads a sprite's pointer from
the last bytes of the screen's page ($CFF8 and $CFF9 with the picture
in the top bank), and nothing kept those from the program: one that
loads over them turned the sprites to garbage until the picture ended
(in VICE, with a program to $FFEF: 27 3C there at the show's end, not
FD FE). With sprites the picture's screen part is 1,024 bytes now, the
pointers in it, so the program's bytes there load after the show, as
the rest under the picture does. `slopload.py -sprite`,
`tools/picturelm.py` and PICTURE-LM (the same file, byte for byte; 51
bytes longer for it) make it so, and SlopLoad 64 takes such a module as
it is: its own code is unchanged. A picture module with sprites made
before this is as it was: make it again.

`tests/spritecheck.py` reads the pointers again at the show's end, and
the program's own bytes there once it is in, with a program that
covers them (`--prg`), drawn in too (`--drawin`), and on a tape
SlopLoad 64 wrote (`--tap`): four new cases in the PC suite (272), two
in SlopLoad 64's (112), each of those two followed by that check of its
tape.

## 0.15.1 (2026-11-14)

A pass over the whole project: six code reviews, a battery of the tests
neither suite ran, and what they found put right. The tools' own tests
pass on the changed build (SID-SLM, PICTURE-LM, PETSCII-LM, the TAP
writer, the trial and the cut against the PC's), and so do both suites
in VICE: 268 PC cases (25 of them new) and 110 SlopLoad 64 cases (2
new). Not played on a real C64.

**Flappy-Load's texts, and a load that never finished.** Since 0.10.0
the module had grown past $F400, where its own screen begins, and its
texts sat there: drawn over at the first frame. `GET READ` for GET
READY!, no PRESS FIRE, SCORE, BEST, LOADING or GAME OVER, white blocks
and pipe pieces where the messages go. Worse, the status line redrawn
after a tape error took its length from a screen cell: with a pipe
there it wrote 99 characters, over the sprite pointers and CIA 1's
registers, the loader's stopwatch among them, and no further block
loaded. The texts are back below the graphics (84 bytes were free
there; the unused "PRESS FIRE TO FLAP" went), `tools/build.py` refuses
a module whose `runend` is past its screen, and `tests/flappytext.py`
reads the screen through four games. A crash into the ground at full
speed also left three dirt cells green for good (the bird's block is
kept on the grass now).

**The loader.**
- *The slowest speed on NTSC.* Stage 1 timed 128 pilot pulses (512h) on
  a 16-bit timer: at h = 124 (`-speed -12`) that is 65,903 cycles on an
  NTSC machine. It never measured the pilot, and the tape never loaded
  (in VICE: NTSC with the deck 1% slow, PAL with it 4% slow). It times
  64 now, as the core does.
- *The music on NTSC.* The show module (a tune alone, with a picture,
  and the music first) waited for each play call's raster line in a
  loop longer than a line: a call aimed at the frame's last line was
  passed unseen and came a frame late, about 45 times in 75 seconds,
  the tune a frame behind each time. On a 262-line VIC (the first NTSC
  C64s) line 262 never comes: the music stopped after 52 seconds and
  the program never started. Each look at the raster is kept now, so a
  new frame is seen at once. `tests/playgaps.py` times every call.
- *A note left on voice 3.* With the music first, a game takes voice 3
  for its effects when it starts; the note the tune had on it sounded
  on until the first effect. The kit's `sidinit` cuts it.
- *The progress count* could run to 100% for a block when a header's
  interrupt came between two reads in the main loop; it can't now.
- *The screech* droned on through a picture after it in a chain when
  the tape had no tune (the picture's module clears the SID now), and
  PETSCII-Load's tape error is white on a red border as meant (it
  compared with the VIC's register, which never reads as 2).
- *Crossy-Load:* every new game after a game over put two lanes over
  the hen's start lanes (a road or a river under her on the title).
- The interrupt's rarest path is 187 cycles (205 on a block's last
  byte), not the 164 the notes gave: the test timed the commonest
  completing pulse only. It sweeps every state now and bounds the
  overrun; DESIGN.md says what it means (19 cycles of the fastest set's
  44, once in tens of kilobytes, screen off only). Speeds are as they
  were.

**The PC tools.**
- `-analyse` ended in a traceback unless `-jitter` was given.
- A release left out Bounce-Load's and Flappy-Load's second parts
  (`-module build/modules/bounce.prg` failed there; the `.lm` files
  were whole) and `tools/seamcheck.py`, which the papers name.
  `release.py` finds the second parts itself now, masters with each
  such `.prg`, and removes what it rebuilds before comparing.
- `tools/realkit.py` deleted everything in `realtest/` first, other
  tapes kept there too. It removes its own files only.
- `speedtest.py -show all` made three tapes, not five.
- A picture as a chain's first module skipped the option checks
  (`-scroll` and the like dropped in silence, `-countdown` unchecked).
- A tape side's file with braces in its name was refused, or named in
  control codes.
- `-status` without `-start`, `-rate` and `-bitrate` out of range: said,
  not ignored. A program with a byte at $0800 is refused (the start
  clears it). A tune's workspace on stage 1's last bytes ($02F9-$02FF)
  or, with `-then`, on the chain's switch is refused.
- A CIA-timed tune made for NTSC that sets no timer got the PAL
  KERNAL's ($4025: 62.3 a second); it gets $4295 now, in `sidstrip.py`
  and SID-SLM.
- The simulator told sidstrip nothing of stores by SAX, DCP, ISC, SLO,
  RLA, SRE and RRA; the tune caches are keyed by the simulator too.
- `tools/asm6502.py` took an undefined label in `byte`, `word` or
  `text` as 0; it is an error.

**SlopLoad 64 and its tools.**
- *Three drives.* With the program on one drive, a .tap written to a
  second (a block at a time: no REU) and a chain's second module on a
  third, the tape came out cut short and SlopLoad 64 said it was done
  (in VICE: 70,011 bytes of 186,335). Asking the third drive's status
  closed the second's command channel, and a drive closes its files
  with it. Each drive in use keeps a command channel of its own now
  (three, and a .tap's drive's is never given up while it is written):
  the program, the modules, the tune and the .tap can each be on a
  drive of their own.
- A chain whose modules had five parts or more between them, with a
  tune, overflowed a list: the tune could be put where a picture's
  bitmap loads. The lists hold the worst case now.
- A second tape in a session could be silent: the "tune playing
  already" bit stayed in a module's header from the tape before.
- Leaving the TAP writer, SID-SLM, PICTURE-LM or PETSCII-LM left BASIC's
  pointers as the tool had used them: the next `LOAD` went wherever
  they pointed. They are put back (and NEW) on the way out.
- SID-SLM: a tune file within 253 bytes of its buffer's size could be
  cut wrong; a refused cut left BASIC's ROM in, so later cuts in the
  session weren't checked; a branch in a tune's last three bytes was
  refused as code outside it; 7 or 8 play calls a frame made for NTSC
  are refused, as on the PC.
- PETSCII-LM: a blank screen took the case of the last `.pet` read;
  colour bytes over 15 are masked as on the PC. PICTURE-LM: drive 0
  ("none") moved the picture's drive to the last one typed.
- The tools' unused routines went (`io.asm` and `machine.asm` split:
  `iohex.asm`, `ioprg.asm`, `machsay.asm`): with everything above
  added, the TAP writer is 641 bytes shorter than 0.15.0's, SID-SLM
  455, PICTURE-LM 434 and PETSCII-LM 359, and SID-SLM's file buffer is
  13,568 bytes (13,312).

**The module tools' menus, one style.** PICTURE-LM's values start at
column 12 as the others' do; SID-SLM's "made for" is a numbered choice
like every other; no text reaches the 40th column any more (PICTURE-LM's
list of formats had a comma alone on two rows, a few messages left a
blank row, two prompts split their default from its bracket), in
SlopLoad 64 too; "CHOOSE IT IN SLOPLOAD 64: 3, THE MODULE" reads the
same in all three.

**Tests.** Six scripts neither suite ran had gone stale and are
repaired: `stoptest.py` and `retrytest.py` (since the music came first
they stopped the tape in a module's block, before the game was there),
`irqcycles.py` (the 10-byte effect slot), `frametime.py`, `jitter.py`
(the measuring core's ring ran into the music first's player),
`crosstear.py` on a C128 and `c64disk.py`. The PC suite runs the stop
and retry tests, the cycle counts, `options.py`, `c64disk.py` and the new
`c64exit.py` now: 268 cases.

**Known, and left as they are.**
- A loading sprite's two pointers (the last bytes of the picture's
  screen: $CFF8 and $CFF9 with the picture in the top bank) are not
  kept from the program: one that loads over them turns the sprites to
  garbage until the picture ends. The program itself loads right.
- Crossy-Load's difficulty starts again after 256 lanes; a score past
  999 runs out of digits; OZ GOLD's own tune plays 3.8% sharp on NTSC
  (read in the code, not heard).

## 0.15.0 (2026-11-14)

PETSCII-Load can sound like Novaload: its screech, the program's own
bytes played as they load, so that with a screen of your own and the
block counter PETSCII-LM makes a Novaload-style loading screen. Heard on
the C64 and found close enough. Passes the test suites in VICE (243 PC
cases, 108 SlopLoad 64 cases), PETSCII-LM's test on PAL, NTSC and a
C128, and the screech's own on all three. Not played on a real C64
beyond the screech's sound.

**Novaload's screech, for PETSCII-Load.** The noise Novaload made as it
read its data (found in Spy Hunter's Kixx tape: its loader set voice 1
to a sawtooth at full volume and stored each byte it loaded into
`$D401` as well). PETSCII-LM's new line 9 ("the sound while it loads: 1
the music, 2 Novaload's screech"), `tools/petscii.py -screech` and
`slopload.py -module screen.pet -screech` play the program's own bytes
that way as they load, from the loader's running XOR of each block
(`ld_chk`), which the module checks many times a byte in its waits for
the next frame: the new value against the last one seen is the byte.
In VICE about 99% of the bytes come through exactly, on PAL, NTSC and a
C128; the scroller's split lands as before. With the block counter, it
makes a Novaload-style loading screen. The screech has the SID: a tune
isn't started beside it, and one already playing is cut off when the
screen starts; with a second module (`-then`) the PC tool cues the tune
to start with that one (as `-musicstart second`; on SlopLoad 64, the
music line's 3). The PETSCII module grew 127 bytes (its settings' bit
2); PETSCII-LM has about 360 bytes to spare. Tests: `tests/
screechcheck.py` (the SID set as Novaload's, each pitch the byte just
loaded, the gate off at the end; with a tune, the tune cut off), and
`petsciicheck.py --screech` (the split's lines); a SlopLoad 64 suite
case with the screech first in a chain and the tune with the picture
after it.

## 0.14.0 (2026-11-13)

The music comes first now: with a tune and a module, SlopLoad's player
starts the tune before anything else loads, and it plays through to the
end of the load (`-musicstart`, SlopLoad 64's music line, picks the
other two starts). A picture can draw in as it loads (an option).
SID-SLM takes PRG tunes from the C64's music editors (DMC, EMS, Future
Composer and the like), with their init and play given in hex, and the
PC tools take the same. A module's ending is one of three: at once, on
SPACE, or at the game's end. A new loading line effect, `line`.
SID-SLM, PICTURE-LM and PETSCII-LM have menus that work as SlopLoad
64's, and PETSCII-LM a blank screen for a scrolling message alone.
Passes the test suites in VICE (238 PC cases, 107 SlopLoad 64 cases;
one PC case, `cutoff-petscii-ntsc`, timed out once under load and passed
alone), SID-SLM's test (every tune, its cuts and its PRG tunes) and
PICTURE-LM's and PETSCII-LM's on PAL, NTSC and a C128. Not played on a
real C64.

**A new loading line effect: `line`.** `-stripes line:N,B` (SlopLoad 64:
line 8's `line`, its colour asked, the border line 7's first colour):
each pulse a thin line of colour N on a border of B, `LDA #N : STA
$D020 : LDA #B : STA $D020` as classic loaders did it (`line:14,0`:
light blue on black). With `-cycle` (SlopLoad 64: "the border a colour
on each block?") B goes one on at the end of every good block, the
loaders' `INC` of the `LDA #B`'s value. It needs 10 bytes in the
loader's interrupt, so the effect's slot grew from 8: the other effects
end with a `CMP #$00` and take 2 cycles more a pulse (classic 10, thin
and mixed 12, and, ora and eor 8; line 8), the effects core filling
its 1,024 bytes. Tested: `tests/stripecheck.py` (each pulse the line's
colour then the border's), `tests/cyclecheck.py` (the border's colour
one on at each block's end), and SlopLoad 64's tapes with it the same
as the model's, loaded.

**A module's ending: three choices, not one.** Once the program is in, a
game module now starts it at once (no option), when SPACE is pressed
(`-wait`, which is SPACE alone now: a game over starts a new game), or
when the game ends (`-waitgame`, new: the player plays on to the end of
the game). A module keeps `-waitgame` with its header's byte 27 bit 5
(`g_end = 1`; the five demo games do), the tool sets byte 28 bit 5, and
the kit's `gk_done` and `startkey` follow them (MODULES.md). SlopLoad 64
asks it as one question, "once the program is in, it starts: 1 at once,
2 when space is pressed, 3 when the game ends", offering only what the
module keeps, and the menu shows `+space` or `+end`. The kit's status
line says just `LOADED!` when nothing waits for SPACE (it said `LOADED!
PRESS SPACE...` while the music faded out). The kit grew by 36 bytes:
Flappy-Load's sound effects moved into its low part (now $CE10), Crossy-
Load's low part to $C92B, and OZ GOLD's set-up code after its tune.

**The music first, and it plays through to the end.** With a tune and a
module, the tune now starts before anything else loads: SlopLoad's own
player (the show module, the screen off) loads straight after the tune
and plays it while the module's parts load, then hands over to the
module, the tune playing on (the module's header +28 bit 4). It plays
through the whole load and stops only where the modules stop for the
last of the program. `-musicstart` picks when: `before` (the default),
`first` (with the first module, as before) or `second` (with a chain's
second module, the first silent). SlopLoad 64 asks it on lines 3 to 5
once a module and a tune are both chosen ("the music starts: 1 before
the modules load, 2 with the first module, 3 with the second module"),
and shows `+module` or `+second` when it isn't the default. Where the
music first can't be had, the music starts with the module, and the
tools say why: the module doesn't keep a tune that plays on, or (on the
C64) its file is over 10 KB, the show module's room in SlopLoad 64's
memory (pictures: they start the tune themselves). With speed 0 the
tune starts about 5.6 seconds into the turbo load, before the module's
parts (about 8 more for a game).

- **Through the module's set-up too.** A module's set-up draws its
  screens for 2-4 frames; the kit's new `gk_keep` (called in a long
  set-up's loops) and `gk_kend` (its last call) keep the tune in time
  meanwhile, and its end-of-frame hook bridges to the module's own first
  play call. Every demo module calls them. Measured in VICE across the
  hand-over and a chain's switch: play calls 0.27 to 1.31 frames apart
  on PAL (a module's own rhythm is one frame), within the usual two on
  NTSC (5 calls in 6 frames). `tests/musicfirst.py` checks it, on the PC
  tool's tapes and SlopLoad 64's.
- **The show module's music pacing on NTSC.** A play call that ran into
  the next frame (a long tune beside the loader's interrupts) made it
  miss a frame: about one call in ten on NTSC (45 a second, not 50). It
  now notes the line before each call, and plays at once when late.
- The kit grew again: Bounce-Load's sound effects moved into its low
  part (now $CDA0), Flappy-Load's `drawall` into its own (now $CD90),
  Crossy-Load's low part to $C8E0, OZ GOLD's tape-error display and kit
  after its tune.

**`-cycle` keeps the loading bars on through a module or the music.** It
needed `-showstripes` (SlopLoad 64: "the border cycle needs the bars
during the module or music"); the cycle is pointless without them, so it
now implies them and SlopLoad 64 no longer asks the bars question after
a yes to the cycle.

**SlopLoad 64's menu, clearer.**
- The release in its top line (`*** SLOPLOAD 0.13.0 ***`).
- Each line clears the screen and puts its name in a light blue bar at
  the top, its questions under it.
- Line 8's effects one a row, each with a few words on what it does.
- The bars question reworded: "keep the loading bars in the border while
  the module or music plays? (n: a plain border; music plays either
  way)".
- The module's counter question reworded: "the number by the module's
  loading bar: 1 the percent loaded, 2 the blocks still to load" (it was
  "count the blocks down?"); the menu shows `+blocks`. A module's options
  that don't fit on its row go on the next.
- `@` (and PICTURE-LM's and PETSCII-LM's): return alone goes straight
  back to the menu, no "press any key".
- Writing a .tap file to a disk without room for it: "another disk in:
  return to look again; another key stops", so a full disk can be
  swapped without starting over.

**PICTURE-LM and PETSCII-LM's menus work as SlopLoad 64's.** The
release in the top line; each line clears the screen and puts its name
in a light blue bar at the top; their y/n questions are numbered choices
now (PICTURE-LM: the sprites "1 hires, 2 multicolour", their size "1
normal, 2 twice as wide and tall", the ending "1 it starts at once, 2
wait for space or fire"; PETSCII-LM: the message's colours "1 as on the
screen, 2 edit them", where it goes "1 at $e000, 2 at $a000: first in a
chain").

**PETSCII-LM: a blank screen, for a scrolling message alone.** Drive 0
at line 1's question makes a blank screen (spaces, white) on a
background colour asked; the menu shows `BLANK` (the PC tool makes the
same module from a blank screen saved as a .pet: `tests/petsciilm.py`
compares the two). PETSCII-LM's message buffer moved
to $C000 and its screen buffer to $C100 (the kit's growth had pushed it
into its font at $3800); it has about 830 bytes to spare.

**A picture can draw in as it loads.** An option, made with the
picture module: `-drawin` (`slopload.py -module picture -drawin`,
`tools/picturelm.py -drawin`) or PICTURE-LM's new line 9 ("the picture,
as it loads: 1 whole, then shown, 2 drawn in as it loads"). As the first
module, such a picture loads in front of you: the module starts first
(its code, the tune, the sprites), clears the bitmap to 0 and puts the
screen on; then colour RAM, the screen RAM and the bitmap load while it
shows, the bitmap drawing itself down the screen as its bytes come, then
the program. On a Koala picture the colours show nothing until the
bitmap's bytes arrive; a hires picture's screen RAM is cleared too, and
its cells' colours show as it loads. The tune plays from the start,
before the picture (no music-first player needed). It loads at the
screen-on pace, about 6 seconds more at speed 0 (Battle Royale with its
picture: 115 s whole, 121 s drawn in). By default, and second in a
chain, a picture loads whole and then shows, as before. The show
module's header: +27 bit 6 (its maker's choice), +28 bit 6 (the tools'
when it draws in). SlopLoad 64 cuts such a picture's parts at $CC00,
$D000, $E000 and $FF40 and loads the screen and bitmap pieces last; its
own copy of the show module (a tune alone, the music first's player)
now leaves off the picture code, 500 bytes shorter, which gave it the
room.

**PRG tunes, from the music editors on a real C64.** SID-SLM takes a
tune saved as a program by DMC, EMS, Future Composer and the like (its
load address in its first two bytes) as well as a `.sid`: a file that
isn't a PSID is a PRG tune. Its menu (below) has a PRG tune's init,
`LDA #$00 : JSR $1000` (init's A and address, in hex), its play, `JSR
$1003`, its play calls a frame (1-8) and the machine it was made for
(PAL, NTSC). Init at the load address and play three past it are the
defaults, as most editors' players have them, so for those RETURN does
it. It is tried out as a `.sid` is (over 4,096 bytes, the song init's A
picks can be cut down), and the `.slm` is named after its file. On the
PC, `tools/sidstrip.py tune.prg` and `slopload.py -sid tune.prg` take
the same, as `-init 1000 -inita 00 -play 1003 -calls 1 -clock pal` (the
defaults). A tune played more than once a frame plays alone or with a
picture; with a game module it is refused, as a module plays music once
a frame.

**SID-SLM's menu works as SlopLoad 64's.** Its questions in a row are
now a menu: 1 the tune (drive and file, `$` and `@` as before; RETURN
alone keeps it), 2 a `.sid`'s song, 3-6 a PRG tune's init, play, play
calls a frame and clock (grey for a `.sid`, its own shown), RETURN to
try it and write the `.slm`, `@` the disk, Q to quit; the release in
the top line and the light blue bar on each line's screen, as the other
tools. The settings stay after a `.slm` is written: another RETURN reads
the file again and tries it once more.

- **Found on the way.** The three tools' two-choice questions answered
  with something other than 1 or 2 took choice 1, not the default
  (`readline` cleared the byte the default was kept in). Five questions
  were a character too long for the screen's line and wrapped: the file
  question in SID-SLM, PICTURE-LM and PETSCII-LM, PETSCII-LM's block
  counter row and SlopLoad 64's "the border a colour on each block?".
  `slopload.py`'s help for `-musicstart` still said `first` was the
  default.
- **Tests.** `tests/sidslm.py` drives the menu, with four PRG tunes (the
  defaults; init's A, twice a frame and NTSC; init and play typed; and
  Mono cut down) each against `sidstrip.py`'s check of the same tune, and
  a PRG too short to be a tune. `tests/c64tool.py --music tune.prg
  --prgtune a=02,calls=2` makes one on SID-SLM, then masters with it:
  two new SlopLoad 64 suite cases (a PRG tune beside a module, loaded;
  one twice a frame, alone). The PC suite has a Flappy-Load case without
  music (`small-flappy-silent`): its music-first change had called the
  player with no tune there, which only SlopLoad 64's suite caught.

## 0.13.0 (2026-11-07)

A picture is a module now, on the PC and in SlopLoad 64, and SlopLoad
64's menu was redone around that: nine lines, the second module of a
chain on a line of its own, the loading lines' colours (a palette, or
your own) apart from their effect. Every module's music fades out at the
end, games included. PICTURE-LM and PETSCII-LM have the disk's `@` and
`$`, and PICTURE-LM a tidier menu and a cassette sprite to try. Two new
game modules: Rubble-Load, a city bomber, and Bounce-Load, a breakout.
Passes the test suites in VICE (211 PC cases, 94 SlopLoad 64 cases; one
PC case, `cutoff-ozgold`, passed its check but VICE then hung closing,
as it did once before 0.12.0), and PETSCII-LM's and PICTURE-LM's own
tests on PAL, NTSC and a C128. Not played on a real C64.

**A picture is a module, and SlopLoad 64's menu is shorter.** Pictures
no longer have options and lines of their own; they go where every other
show goes, the module.

- **On a PC:** `-module loading.koa` makes the picture module there and
  then, in any of PICTURE-LM's 16 formats (it took only Koala, Art
  Studio and Doodle before), with `-wait` and `-sprite` as before, and the picture still placed in the VIC bank that leaves most
  of the program loading. A picture can also start a chain (`-module
  loading.koa -then ...`). `-show picture`, `-show picmusic` and
  `-picture` are refused with a pointer to `-module`. `-sid` alone now
  means the tune alone, so `-show` is seldom needed.
- **SlopLoad 64's menu is nine lines:** 1 program, 2 name, 3 module, 4
  second module, 5 music, 6 speed, 7 colours, 8 effect, 9 write to;
  RETURN: MASTER TAPE.
  - SHOW goes: what shows follows from lines 3 to 5.
  - PICTURE goes: PICTURE-LM's `.lm` is chosen on line 3.
  - START goes: a program that doesn't load at $0801 is asked for its
    SYS address on line 1.
  - The second module of a chain has its own line, 4, which needs line
    3's first; another first module clears it.
  - 0 clears the module, the second or the tune, as the drive or from
    the list.
- **Colours and effects, split:** line 7 is the colours, a palette or
  your own (1-12 colours typed as `6,14,3`, as the PC tool's `-stripes
  6,14,3`); line 8 is the effect, SlopLoad's standard stripes first, then
  classic, thin, mixed, and, ora, eor (starting from line 7's first
  colour) and block, then the colour-a-page cycle and "bars during the
  module or music?" (`+DURING`).
- **The room for it:** SlopLoad 64's own picture reading went, freeing
  about 1,150 bytes (1,243 to spare now, from 91).

**Every module's music fades out at the end.** Once the program is in,
the tune fades over about 2.6 seconds (16 volume steps) before the
program starts, whatever plays it: a game (which plays on meanwhile:
the kit's new `gk_exit`, each game's frame's last call), a picture, the
tune alone, a loading screen (as before). With no music, or S pressed in
a game, the program starts at once. The fade is the loading screens'
`src/fadekit.asm`, which every module now includes where it has room
(about 300 bytes and 84 of scratch, `src/fadescr.asm`): Squeeze-Load,
Rubble-Load and the template after their code; Flappy-Load and
Bounce-Load in a second part at $CE80; Crossy-Load's low part now starts
at $C94F, not $CAEA, and ends where it did. The fade is no longer an
option: `-fade` is kept for old command lines, SlopLoad 64's music line
no longer asks, PICTURE-LM's ending is the wait alone, and a fade with
part of the program loading into the show's memory isn't refused any
more (the show fades, then that part loads).

**PICTURE-LM and PETSCII-LM: the disk, and clearer menus.** Both have
SlopLoad 64's `@` (a drive's status and commands, `$` its files) on the
menu, and `$` and `@` at their file names. PICTURE-LM lists the 16
formats it reads before asking for a picture; its sprites' lines (3-7)
are set in under SPRITES; the sprites' colours show each digit in its
own colour; THE END is ENDING (the wait); drive 0 means no sprites, as
`-` does. Both say RETURN: WRITE THE MODULE.

**A loading sprite to try: a cassette.** `pictures/cassette.spr` (made
by `pictures/mkcassette.py`), one hires sprite, 24 by 15 pixels, is on
SlopLoad 64's disks as `CASSETTE.SPR`; PICTURE-LM's line 2 says what a
sprites' file is (64 bytes a sprite) and names it. On a PC:
`-module pictures/slopload.koa -sprite pictures/cassette.spr`.
`tests/spritecheck.py --sprite FILE` loads a file of your own over a
picture.

Tested: SlopLoad 64's suite, 94 cases (new: your own colours as stripes,
on a cassette and under an effect; a module and a tune chosen then
cleared), every tape the same as `tools/c64model.py`'s to the byte; the
PC tool's option tests and suite.

**PICTURE-LM's menu lines up.** The settings' names were printed with
nothing after them, so each ran into its value (SPRITESNONE,
MULTICOLOURNO, THE ENDTHE PROGRAM STARTS AT ONCE); they are twelve
characters now, and every value starts in column 14, as PETSCII-LM's
do. THE END with both choices reads SPACE OR FIRE; MUSIC FADES, which
fits the line. `tests/piclmtest.py` unchanged and passing (its modules
the PC tool's to the byte).

**Rubble-Load, a new game module.** `-module build/modules/rubble.lm`
(`rubble-load.lm` on SlopLoad 64's disk): the old town is coming down,
and you fly the demolition plane. It crosses the screen back and forth
over sixteen blocks, a row lower at every turn; fire drops a charge from
under it, and the block it lands on loses its top storey. Flatten the
town and the plane glides down and lands on the street; the next town is
taller, the plane faster and the sky another colour. Fly into a block
and the game is over. An original design in the city-bomber genre,
written to MODULES.md like Squeeze-Load: the plane one multicolour
sprite (jitter 56: measured 53 on PAL, 54 on NTSC and a C128, 59 at
most), the town, the charge and the blasts characters, everything on
screen changed in the vertical blank; sound effects on voice 3 beside
SlopLoad's own player; `-wait` and `-countdown`; second in a chain.
`tests/rubblecheck.py` compares VICE's picture with the module's tables
every frame (towns going up, charges, blasts, landings, crashes) on PAL,
NTSC and a C128, at 2 MHz too; the suite has its loading cases (speeds 0
to 13, MP3, a SID tune, each way of starting, a 250-block program),
sound effects, `-wait`/`-countdown` and chain cases, and SlopLoad 64's
suite two more (with a tune and without, loaded). Not yet played on a
real C64.

**Bounce-Load, a new game module.** `-module build/modules/bounce.lm`
(`bounce-load.lm` on SlopLoad 64's disk): knock a wall of bricks down
with a ball, bounced off a bat at the foot of the field. Left and right
on port 2 move the bat; fire serves (or the ball goes by itself); where
it meets the bat sets its angle. Eight walls in turn, some bricks taking
two hits; the ball speeds up with each wall and the longer it is kept in
play; three balls. An original design in the breakout genre (its own
name, pictures, walls and sounds), written to MODULES.md: no hardware
sprites (jitter 48: measured 48 on PAL, NTSC and a C128, 51 at most).
The ball and the bat are soft sprites in characters of their own, two
sets taking turns, drawn during the tick and swapped in the vertical
blank with everything else that changes on screen, so nothing tears.
Collisions go by what is drawn: the ball moves a pixel at a time and
stops at what it meets, so the frame after a bounce shows it touching
what turned it, and a brick is seen touched before it goes. Sound
effects on voice 3 beside SlopLoad's own player; `-wait` and
`-countdown`; second in a chain (the tune pauses 3 frames at the switch,
as for Flappy-Load and Squeeze-Load). `tests/bouncecheck.py` compares
VICE's picture with the module's tables every frame and checks every
bounce and brick hit, through lost balls, games over and new walls, on
PAL, NTSC and a C128, at 2 MHz too; the suite has its loading cases
(speeds 0 to 13, MP3, a SID tune, each way of starting, a 250-block
program), sound effects, `-wait`/`-countdown` and chain cases;
`tests/stoptest.py` and `tests/retrytest.py` pass with it; and SlopLoad
64's suite has two more (with a tune and without, loaded). Not yet
played on a real C64.

`tests/waitcheck.py` now stops at the start of the kit's `status` before
each look at the status line: looking part way through its drawing (the
progress stored, the number not yet written) failed now and then, more
often with some modules' frame timing than others.

## 0.12.0 (2026-11-06)

Two modules on one tape, a PETSCII screen with its scroller and block
counter while a loading picture loads, then the picture while the
program loads: `-then` in the PC tool, and in SlopLoad 64 a second
module on line 4 (with PETSCII-LM's new line 8, a screen made for it).
PICTURE-LM and `tools/picturelm.py` read 16 kinds of C64 picture, tried
on 24 real pictures. SlopLoad 64's messages are packed to make the room.
Passes the test suites in VICE (156 PC cases, 87 SlopLoad 64 cases;
three PC cases that time out or sample late under the suite's load pass
alone), and PETSCII-LM's and PICTURE-LM's own tests on PAL, NTSC and a
C128.

**Two modules on one tape (`-then`).** `slopload.py prog.prg prog.tap
-module title.pet -scroll "..." -counter 20,26 -then loading.koa -sid
tune.sid` shows the PETSCII screen, its scroller going and its counter
counting the picture's 48 blocks down to 000, while the picture loads;
then the picture while the program loads. The tune plays on through the
switch without starting again. `-then` takes a module (`.lm`, a module's
`.prg`, a PETSCII screen) or a picture in any of PICTURE-LM's formats,
which it makes into the picture module (`-wait`, `-fade`, `-sprite` go
to it). The loader core is unchanged: the switch is 93 bytes the tool
loads to the tape buffer, set off by a spare block flag. In a chain a
PETSCII screen is built at $A000 (`petscii.py -chain` makes such a .lm).
The kit and the picture module now keep a chain's tune playing (header
byte 27 and 28, bit 4); PETSCII-Load's counter shows 000 at full
progress. Tested in VICE on PAL, NTSC and a C128 (`tests/chaincheck.py`:
the counter every frame, the switch in the vertical blank, the picture
as in its file, the tune's init called once, the program loaded), into
a multicolour and a hires picture, Flappy-Load and Squeeze-Load, and a
game first with a PETSCII screen second.

SlopLoad 64 chains too: line 4 asks **then a second module, after it?**
once the first is read. The second's bytes are read from its file as the
tape is written, so a PETSCII screen and a 12 KB picture need not fit in
memory together. PETSCII-LM's new line 8 writes the screen at $A000 for
a chain. Its tapes are the model's (`tools/c64model.py`) byte for byte,
to a cassette and a .tap, from an REU, on NTSC and a C128, and load in
VICE as the PC tool's do (`tests/chaincheck.py --tap`). To make room,
SlopLoad 64's messages are packed at the build (a table of 64 pieces:
855 bytes freed, the text on screen unchanged).

Also: with `-wait`, a module's report no longer says PRESS SPACE OR FIRE
across the picture's bottom row, which only a picture does.

**PICTURE-LM takes more C64 picture formats** (and `tools/picturelm.py`,
which makes the same file): Advanced Art Studio, Blazing Paddles, Artist
64, Image System (multicolour and hires), Saracen Paint, Vidcom 64 and
Dolphin Ed, Drazpaint (unpacked), Micro Illustrator, CDU-Paint, Paint
Magic, Hi-Eddi, and Koala's kind up to 10,007 bytes (Face Painter),
beside Koala, Art Studio and Doodle. Each is told apart by its length
(and its load address where two share one); the layouts are RECOIL's,
and ShowVIC's where it lists them. One table in `tools/picturelm.py`,
from which `tools/c64build.py` makes PICTURE-LM's. PICTURE-LM says which
format it found. `-show picture` and SlopLoad 64's picture line keep
their three. Tested with a picture in each format made from the demo's
(`tests/picformats.py`): PICTURE-LM writes the same module as the PC
tool for every one, and modules from five of them load in VICE with the
picture as in the file. Then with 24 real pictures, RECOIL's own
examples in every format: each read as its format and drawn right,
PICTURE-LM's module the PC tool's for all 24, and seven of them loaded
in VICE as in their files. They showed two layouts the first table
missed: Doodle saved at $1C00 (it was taken for Hi-Eddi, which is now
$2000 only) and Dolphin Ed's 10,242-byte files (load address $5800).

## 0.11.0 (2026-11-06)

Features borrowed from TND's Tape Master Pro 5.1: the end of the load
held for SPACE or fire, the music faded out, hires pictures, the border
a colour on each page, and loading sprites over the picture, with a new
C64 tool, PICTURE-LM, that makes a picture with its sprites into a
module; and from TND's Loader Game Tape Master Kits, `-wait` and
`-countdown` for modules and RESTORE locked out while a tape loads.
Passes the test suites in VICE (117 PC cases, 78 SlopLoad 64 cases),
PICTURE-LM's own test on PAL, NTSC and a C128 (each module the same as
`tools/picturelm.py`'s), and the new checks: the ending
(`tests/endcheck.py`), the sprites (`tests/spritecheck.py`) and the
cycle (`tests/cyclecheck.py`).

**The end of the load** (`-wait`, `-fade`; SlopLoad 64: asked with the
picture and the tune). With a picture, `-wait` puts PRESS SPACE OR FIRE
across its bottom row once the program is in, the letters from the
character ROM twice as wide, drawn below the picture so the row changes
whole, and the program starts on SPACE or fire (port 2). With music,
`-fade` fades it out over about 2.6 seconds first (the modules' fade,
src/fadekit.asm). Neither goes where part of the
program loads into the show's memory (both tools say so).

**Hires pictures.** `-picture` (and SlopLoad 64's line 6) takes Art
Studio's layout (a bitmap, then its screen: load address $2000, 9,009
bytes; $4000, $6000, $A000 and $E000 as well) and Doodle's (load address
$5C00), told apart from a Koala picture by size and load address.

**A colour on each page** (`-cycle`; SlopLoad 64's line 0): the
border's colour one on with every 256 bytes loaded, under an effect or
one colour (black, or `-stripes 6`: a plain border through all 16). A
3-byte place in the core's page crossing, which skips itself in 3
cycles when off (the worst path still fits: 167 cycles of the 168) and
is `INC $D020` when on (the shortest pulses 3 cycles longer). With a
module or a show it needs `-showstripes`.

**Loading sprites** (`-sprite FILE`, `-spritepos`, `-spritecolours`,
`-spritespeed`, `-spritemc`, `-spriteexpand`): one or two sprites over
the picture, flashing through up to 32 colours, their colour changed
only while the beam is outside their lines. Measured, a sprite on a
line adds 8 cycles to the worst edge timing error (51 with none, 59
with one, 64 with two side by side, 118 with eight): the tool counts 8
and 16, and two is the most the loader's pilot window allows. At speed
0 with a picture the margin is already at the core's most, so there
the sprites use some of the tape's own margin (the report says how
much).

**PICTURE-LM** (on SlopLoad 64's disks; `tools/picturelm.py` on a PC
makes the same file): a picture, its sprites and its ending made into a
module (`.lm`), with a menu as PETSCII-LM's and S showing the picture,
the joystick moving the sprites over it. SlopLoad 64 had no room left
for sprites; it takes the module as any other, with a tune beside it.

**Found on the way.** The show module was placed by its bytes, not by
the memory it claims (the PC tool, the model and SlopLoad 64 all now use
the claim). `tests/showcheck.py` and other tests read the placed show
module's symbols from a file every run writes: two runs at once could
read each other's (they now work it out from their own report).
SlopLoad 64's model failed on an effect with no show (a key missing).

**From TND's Loader Game Tape Master Kits** (the three loader-game kits
of 2013-2017, studied in VICE; their six games stay TND's and Joonas
Lindberg's: not ported):

- **Nothing waits by default; `-wait` with a module** (the user's rule:
  the loading doesn't wait for the player unless whoever masters the
  tape asks for it). Once the program is in, every module ends and the
  program starts: a game mid-round too (it used to play on to the end
  of the round, or wait for SPACE), OZ GOLD and PETSCII-Load after their
  000 and fade as before. `-wait` (SlopLoad 64: asked with the module,
  when it keeps it) makes it stay, as the kits' games played on until
  their key: a game until SPACE or the end of a game, round after round
  until then; OZ GOLD and PETSCII-Load at 000 with the music on (OZ GOLD
  with PRESS SPACE on its tape error row) until SPACE, then the fade. Not
  with `-nomotor` when part of the program loads into the module's
  memory.
- **`-autorun` is gone** (the user chose it): it is what happens now
  anyway. The tool refuses it with that hint; SlopLoad 64's line 8 no
  longer asks "start as soon as it is loaded?". The loader still cuts a
  module off itself when `-nomotor` leaves part of the program to load
  after it.
- **`-countdown`** (SlopLoad 64: asked the same way): a game's status
  line counts the blocks still to load down to 000 ("024", as the kits'
  games did) where it showed the percent.
- **RESTORE locked out while it loads**: stage 1 enables cia2's timer A
  interrupt and never reads it, so the NMI line stays low and the key
  can't interrupt the loader (a press used to cost the tape's interrupt
  about 13 cycles, at any edge); the exit reads it after ioinit, and the
  program has RESTORE back. Nothing added to the core: stage 1 arms it in
  its header part's spare bytes (its own code 6 bytes shorter), and 7
  bytes at the end of its KERNAL-loaded block release it (about 0.15
  seconds more KERNAL boot).
- **The module standard** (MODULES.md): the header's byte 27 says what a
  module keeps (bit 2 `-wait`: `g_wait`, bit 3 `-countdown`: `g_count`)
  and byte 28 is the tool's options for every module (the show module's
  bits as before); the kit's `startkey` ends the module once the program
  is in (with `-wait`, on SPACE), its `gk_done` at a game over (with
  `-wait`, a game's end starts the program), its `status` counts; `gk_musinit` copies the options and blocks into the
  kit, as Flappy-Load draws over its header. `src/modinit.asm` holds the
  kit's init-only routines (`gk_musinit`, `sidinit`), so a module can run
  them from memory it draws over afterwards: Crossy-Load from its boot
  code in screen A, Flappy-Load after its texts in screen A, which made
  the room. All five modules keep the new rules. The percent is now
  progress × 100 / 256 (it reached 97% at most; now 99%).
- **SlopLoad 64** writes stage 1's block straight from its own copy, its
  length from the build (it was a fixed 58 bytes, in a buffer that
  couldn't grow past $CFFF).
- **Tests**: `tests/waitcheck.py` (the number after the bar at every
  look; without `-wait` the module ended within a few ticks of the load
  with no key, with it held until SPACE or ended at a game over),
  `tests/restorecheck.py` (one NMI in stage 1, the line held through the
  load, freed for the program), suite and SlopLoad 64 suite cases, and
  `tests/options.py`'s refusals; `tests/c64tool.py` answers the module's
  questions on a second tape in the session too; `tests/ozgoldcheck.py`
  and `tests/petsciicheck.py`'s `--autorun` is `--cutoff` (`-nomotor`
  with a program in the module's memory). `tests/crossyprof.py` looked for an
  instruction an earlier change had replaced (it and
  `tests/framecap.py` stopped at their start): fixed.

**Squeeze-Load**, a new game module (`build/modules/squeeze.lm`; an
original design in the falling-rows genre the kits' games come from):
a rocket at the foot of a mine shaft, steel girders falling down it, each
with a gap; left and right on port 2 slip the rocket through. Every five
girders the fall speeds up, the gaps narrow and the girders change
colour (the gaps never move further from one to the next than the
rocket can reach); touching one ends the round. The girders fall
smoothly with no scrolling: they share one line in their row, so only
six characters' glyphs change each frame (in the vertical blank), and
their screen codes change only when the cells show a blank glyph. The
rocket is one multicolour sprite (`g_jitter` 56: measured 52-53 at
99.9%, 60 at most). Collisions go by what each frame shows, the rocket's
rows against the girders' lines. Sound effects only, on voice 3; it ends
once the program is in, or keeps `-wait` (SPACE, or the end of a round)
and `-countdown`. Tests: `tests/squeezecheck.py` (VICE's own picture of
every frame against the module's tables, pixel for pixel; no frame
missed; no frame showing the rocket in a girder while it plays, every
crash showing it), suite cases as Crossy-Load's (PAL, NTSC, C128, speeds
0 and 13, MP3, the whole program, a SID tune, the effects, `-wait` and
`-countdown`), `tests/stoptest.py` and `tests/retrytest.py`, and
SlopLoad 64 mastering it (`tests/c64tool.py --module
build/modules/squeeze.lm --load`).

## 0.10.0 (2026-11-06)

More loading lines: six effects as classic turbo loaders ran them
(`classic`, `thin`, `mixed`, `and:N`, `ora:N`, `eor:N`), and the lines
on through a module, picture or music (`-showstripes`), on the PC and
SlopLoad 64. And nothing is built into the tools any more: modules and
tunes are files, the demos included, and the games keep their sound
effects beside a tune in SlopLoad's own player. Passes the test suites
in VICE (90 PC cases, 64 SlopLoad 64 cases), each loading line effect
checked store by store in the border, a game's effects and a tune's
voices checked store by store on voice 3, and SID-SLM, PETSCII-LM, OZ
GOLD and PETSCII-Load's own checks.

**More loading lines: six effects, as classic loaders did them.**
`-stripes` (and SlopLoad 64's line 0, `EFFECT`) gains the 6502 code old
turbo loaders ran for each pulse: `classic` (`LDA $D020 : EOR #$00 :
INC $D020`, multicolour stripes), `thin` (`INC $D020 : DEC $D020`, thin
lines on a plain border), `mixed` (`INC $D020 : EOR #$00 : INC $D020`),
`and:N` and `ora:N` (the byte coming in off the tape, `AND` or `ORA #N`,
into the border) and `eor:N` (`LDA $D020 : EOR #N : STA $D020`, two
colours by turns). `,B` sets the colour each starts from (`thin,6`: a
blue border with thin lines). They live in a third core, the effect's 8
bytes patched in by the tool (SlopLoad 64 patches its one copy in
place). Each lengthens the loader's interrupt by 6 to 10 cycles, and
the shortest pulses grow to match. Every style from before is still
there.

**The lines on through the module, picture or music** (`-showstripes`;
SlopLoad 64 asks `ON THROUGH THE MODULE OR SHOW?` and shows `+SHOW`):
the loading lines no longer have to stop when the screen comes on. The
border is then the loader's, a tape error turns it red until the loader
recovers, and the module leaves it alone. Modules say so in a new
header byte (+27, `g_border`) and set the border through the kit's
`gk_bord`; the five demo ones and the show module do, and a module
of your own that doesn't is refused with it (MODULES.md).

**Modules and tunes are files: nothing built into the tool.** The PC
tool looked the demo modules up by name (`-module flappy`, the default)
and played two songs built in beside them (`-music N`). Now a module is
always a file (`-module build/modules/flappy.lm`; with no `-module` the
screen stays off) and a tune is always a file (`-sid music/build/enigma.sid`;
`-music` is gone, and says where the songs went). The demos are files
like anyone else's: `build/modules/*.lm` and `music/build/*.sid`, as on
SlopLoad 64's disk. The games keep their sound effects with the demo
tunes: those are in SlopLoad's own player, now marked ("SLP1" after its
jump table), and a tune in it goes at $C000, where the player leaves
voice 3 to the game and plays in tune on NTSC, on the PC and on
SlopLoad 64 (a `.slm` made on the PC). Modules say in their header
whether they make effects (+27 bit 1, `g_sfx`); one that makes none
(OZ GOLD, PETSCII-Load) now plays any tune with all three voices.
`speedtest.py` takes `-module FILE` and `-sid FILE` (the demos by
default). A release carries the new effects core (`core_fx`) too.

**Found on the way:** moving a tune in SlopLoad's own player left its
stop routine pointing at the old place (the tool moves the addresses a
trial run uses, and the trial never stopped the tune). Nothing called it
before; with the tune at $C000 a game's stop jumped into the program and
hung at the hand-over. The trial now also stops the tune and plays it
with each of its flags.

Flappy-Load could write voice 3 once as it started (an effect timer left
over in memory), cutting a note of a tune that has all three voices: it
clears it now.

## 0.9.0 (2026-11-02)

A song of a big tune is cut again as the tune's init leaves it when the
first cut is over 4 KB, so The Last Ninja's song 5 fits in SlopLoad
64's 4 KB (on the PC and the C64, with the same bytes); PETSCII screens
can be drawn in a font of their own, on the PC and in PETSCII-LM; and
SlopLoad 64 says an REU's size up to 16 MB. Passes the test suites in
VICE (76 PC cases, 53 SlopLoad 64 cases), with SID-SLM's cuts on a C64
(The Last Ninja's song 5 in 124 C64 minutes), and PETSCII-LM's menu
with a font on a C64 and a C128 in C64 mode.

**A song cut as its tune's init leaves it: The Last Ninja's song 5
fits.** Cutting a song of a big tune keeps the memory the song uses, but
some tunes keep all their songs in one place and have init copy the
chosen one where the player reads it, so the cut had to keep the
source too: The Last Ninja's song 5 came to 4,387 bytes, over SlopLoad
64's 4,096. Now a cut over 4,096 bytes is made again from memory as
init left it, with a short init of its own (the zero page init wrote,
its SID writes, CIA 1's timer) placed just after the last byte kept,
and the pages packed round their longest run. It must play exactly as
the whole tune does. Song 5 comes to 3,808 bytes, and 10 of the 11
songs fit (song 4 is 7 bytes over). `sidstrip.py -cut` on the PC and
SID-SLM on the C64 both do it, with the same bytes; on the C64 it takes
as long again (`OVER 4096: AGAIN, AS INIT LEAVES IT`). Song 5 still
can't play beside the loader as cut over five minutes: its restart at 4
minutes 36 seconds takes one play call of 12,334 cycles; on the PC,
`-cut -frames 13800` stops short of it. SID-SLM grew to 75 blocks (the disk has
221 free), and keeps about 7 KB of a big file in memory (was 9).

**PETSCII screens in a font of your own.** PETSCII-Load showed the
C64's own character sets only, and refused a Petmate screen drawn in an
imported font. Now such a `.petmate` file brings its font with it, and
`-font myfont.64c` gives one to a `.pet` or `.c` screen (`slopload.py`
and `tools/petscii.py`). On the C64, PETSCII-LM has a seventh line, the
font: a `.64c` file, read as Petmate reads one, shown with the screen
(`-` at its name goes back to the C64's own). The module keeps only the
characters it shows, numbered again from 0, so a font costs 8 bytes a
character shown: 128 or fewer go just under the screen at $B800, more
at $B000, and a program reaching there loads that part after the
screen goes. PETSCII-LM writes the PC tool's file byte for byte. The
module has two more settings (the codes of the space and the digit 0),
so modules made before still work as they are. Tested in VICE: the
loads with a font at $B800 and at $B000 (the second under a 63 KB
program), PETSCII-LM on a C64 and a C128, and SlopLoad 64 writing
tapes with both.

**SlopLoad 64 says an REU's size up to 16 MB.** It measured an REU only
up to 1 MB (more than a tape needs), so an Ultimate's 16 MB REU showed
as `1024 KB REU`. It now measures up to 16 MB and says sizes from 1 MB
on in MB (`16 MB REU`).

## 0.8.0 (2026-11-02)

SID-SLM cuts tunes bigger than its memory, such as The Last Ninja
(35 KB), and says when a .slm is cut down; SlopLoad 64 and the TAP
writer write cassettes with any KERNAL, JiffyDOS active included;
PETSCII-LM has a menu; and a PETSCII screen's scrolling message can
have colours of its own, on the C64 and the PC. Passes the test suites
in VICE (73 PC cases, 49 SlopLoad 64 cases), with both programs'
cassette writing also run under JiffyDOS and stand-in KERNALs, and
PETSCII-LM's menu, on PAL, NTSC and a C128 in C64 mode.

**SID-SLM cuts tunes bigger than its memory.** A .sid file over about
17 KB was refused (`TOO BIG FOR A TUNE`), so a big multi-song tune such
as The Last Ninja (35 KB, 11 songs) couldn't be cut on the C64 at all.
SID-SLM now reads the whole file, keeps what fits (about 9 KB from its
start, and its last page), and when the cut's song first uses a page it
lacks, reads the file again from the disk up to that page, with up to
15 pages after it, into the memory of pages the song hasn't used. The
cut comes out byte for byte as the PC's (`tests/cuttest.py`, now also
with only a few pages in memory: `--paged`, in the suite as
`sid-cut-c64-paged`). The Last Ninja's song 11 cuts to 3,491 bytes; its
other songs stay over 4,096, as on the PC. A file that can't be read
again as it was is refused (`CAN'T READ THE FILE AGAIN`). SID-SLM is 67
blocks (5 more); the disk has 241 free.

**SID-SLM says when a .slm is cut down.** After writing a cut tune:
`NOTE: CUT DOWN, SONG 11 ONLY (3491 OF THE TUNE'S 35491 BYTES: WHAT ITS
FIRST 5 MINUTES OF PLAY USE)`, so it isn't taken for the whole tune.

**Cassettes written with any KERNAL, JiffyDOS too.** SlopLoad 64 and the
TAP writer always wrote the pulses themselves, never through the
KERNAL's tape routines, but they still leaned on a stock KERNAL in one
place: its interrupt routine's motor code, which starts the motor
whenever PLAY is down unless a program sets the interlock byte at $C0.
JiffyDOS skips that code (its IRQ never touches the motor), and another
KERNAL that reuses the tape code's space could do anything there, or
use $C0 for something else. Both programs now run their own interrupt
routine (the KERNAL's clock, STOP key and keyboard, through its jump
table, and nothing else), never write $C0, set the cassette port's write
and motor lines as outputs themselves, and stop the motor when they
start. The TAP writer used to leave a motor that a stock KERNAL had
started at READY running until it wrote; it now starts the motor itself
a frame before the first pulse. A C128's 2 MHz border interrupt passes
on to the interrupt routine that was there before it, not to the
KERNAL's. So a C64 with JiffyDOS active writes the same cassette as a
stock one; loading the tape still needs a KERNAL with tape routines
(switch JiffyDOS off for that). Tested in VICE with JiffyDOS, and with
stock KERNALs changed to lack the tape code, or to run the motor
whenever PLAY is down whatever $C0 says, with the write line left an
input; on PAL, NTSC and a C128 in C64 mode. `tests/c64tool.py` and
`tests/tapwrite.py` take `--kernal FILE` and `--ntsc`, and now check that
the motor stays off while PLAY is down and nothing is being written.

**PETSCII-LM has a menu.** Its questions came in a fixed order, and the
only way back was `M` at the row question, so a slip at the counter
meant starting the screen again. It now shows a menu, as SlopLoad 64
does: the screen, the message, its row, its speed, its colours and the
counter, each on a line of its own, changed by its number at any time
and in any order. `S` shows the screen as the module will show it;
RETURN writes the module, and the menu comes back with everything
kept, so another screen or another message is one change away. The
rows next to the message are cleared only in the module written (said
when the row is chosen, and again when written), so choosing another
row brings them back.

**A scrolling message's colours of its own.** The message scrolls
through its row's colour memory, which stays put. It had the colours
the screen had on that row, and Petmate doesn't show the colours of a
row of spaces. PETSCII-LM's line 5 keeps the screen's colours or edits
them in an editor of their own: the row with the message's start in
it, a bar of every column's colour, the C64's colour keys to colour a
column and move on, `F` to give every column one colour, `P` for the
screen's colours again. The edited colours go with the message's row.
On a PC, `tools/petscii.py` and `tools/slopload.py` take
`-scrollcolours HEX`: a hex digit a column from column 1, repeated if
shorter (`7`: all yellow). PETSCII-LM and `petscii.py` write the same
file for the same colours (`tests/petsciilm.py`), and
`tests/petsciicheck.py --scrollcolours` checks at every tick of a load
that the module shows them, in place, while the message scrolls.
PETSCII-LM is 9,900 bytes (39 blocks, 9 more); the disk has 233 blocks
free.

## 0.7.0 (2026-11-01)

SID-SLM cuts one song of a big multi-song tune down on the C64 itself,
as `sidstrip.py -cut` does on a PC, and tries tunes that write a lot of
memory; the TAP writer shows the disk; and a long directory keeps its
colour after "more". Passes the test suites in VICE (72 PC cases, 49
SlopLoad 64 cases), with SID-SLM's cut also run on NTSC and a C128 and
the TAP writer's directory on a C128.

**SID-SLM cuts one song of a big tune down, on the C64.** A tune over
4,096 bytes no longer just gets `REFUSED: OVER 4096 BYTES`: SID-SLM asks
whether to cut its song down, and with Y does what `sidstrip.py -cut`
does on a PC: the same cut, byte for byte, on every tune tested. It plays the song for
five minutes in its emulated 6502, following every address the song
uses back to where it came from, keeps the pages it uses, packs them
together and moves the addresses in them, then tries the cut tune over
the same five minutes: the same SID writes as the whole tune, or it's
refused. Song 1 of Mono (8,318 bytes) comes to 1,647 in 27 minutes on a
stock C64 or a C128; less with an Ultimate's turbo or a SuperCPU.
RUN/STOP stops it, and any trial. `tests/cuttest.py` checks the C64's
cut against the PC's step by step (in the suite as `sid-cut-c64`).

**SID-SLM tries tunes that write a lot of memory.** Its trial had 21
pages for what a tune writes outside itself, and refused more as `TOO
BIG TO TRY`; it now has 116 (the RAM under the I/O and the KERNAL, and
the file's area once the tune is in place). SID-SLM is 62 blocks (21
more), so the disk has 246 free.

**The TAP writer shows the disk.** At the file name, `$` lists the
drive's directory (`$:SL*` the names starting SL) and `@` gives its
status and takes commands, as in SID-SLM and SlopLoad 64.

**The directory's colour after "more".** "More: a key" left the text
white, so in SID-SLM (whose text is green) the rest of a long directory,
and everything after it, came out white. The text now keeps its own
colour; "more: a key" is still light grey.

## 0.6.0 (2026-10-31)

One song of a big multi-song tune cut down for SlopLoad 64
(`sidstrip.py -cut`), a message editor in PETSCII-LM with any row for
the message, and the disk's directory and commands in SID-SLM. Passes
the test suites in VICE (71 PC cases, 49 SlopLoad 64 cases), with
PETSCII-LM also on a C128 and the scroller beside cleared rows on PAL
and NTSC.

**PETSCII-LM: a message editor, and any row for the message.**
The scrolling message is typed in a field of its own (five lines, in the
screen's case): the cursor keys move through it, typing goes in at the
cursor, DEL, INST, HOME and CLR work as on the C64's screen, and the next
screen starts with the same message. Any row can take it now: the rows
above and below it are cleared if anything is on them, and it says so
(before, such a row was refused and the message thrown away, to be typed
again). The rows that need nothing cleared are listed, and `M` at the
row goes back to the message. The PC tool (`-scrollrow`) clears them the
same way and lists the rows too; the module files are the same.

**One song of a big tune for SlopLoad 64: `sidstrip.py -cut`.** A tune
with many songs is one player and the data of all of them, so it can be
far over SlopLoad 64's 4 KB though each song uses much less.
`tools/sidstrip.py big.sid song.slm -song 3 -cut` keeps the pages that
song uses in five minutes of play (and those of the code its branches could
reach), packs them together, moves every address in them with its page,
and plays the cut tune beside the whole one: the same SID writes, frame
by frame, or it is refused. Song 3 of Golden Axe: 14,070 bytes to 4,577;
song 1 of Mono, 8,318 to 1,647. In a trial of 48 big HVSC tunes (songs
1-3, a minute each), 103 of 144 songs cut and passed every check, 55 of
them to 4 KB or less; one was refused by the cut itself (it reads its
own code as a table), the others for what the whole tune breaks too. The
report says when a tune is over 4 KB, and that `-cut` can help.

**Tunes that copy themselves page by page can move.** A tune whose init
copies its pages in a loop up to a compare with the page past its end
(`cmp #$7E`) ran past it once moved, so it played only where it was.
`tools/sidreloc.py` (and with it the PC tool's and `sidstrip.py`'s
moves) now moves such a compare with the pages. Of song 1 of 48 HVSC
tunes, three more now move (Parsec, Dan Cooper, On Field Football) and
none moves less.

**Tests:** `tests/sidcut.py` (in the PC suite: 71 cases) cuts songs of
five HVSC tunes and checks each against the whole tune, then masters one
beside Crossy-Load and loads it; SlopLoad 64's suite has a case with a
cut song beside Crossy-Load (49).

**SID-SLM shows the disk.** At the file name, `$` lists the drive's
directory (`$:EN*` the names starting EN; 20 lines a page) and `@` is the
disk as in SlopLoad 64's menu: the drive's status, then its commands,
until RETURN alone. The code is shared with SlopLoad 64 (`c64/disk.asm`).
SlopLoad 64's `@` help no longer suggests `$:*.sid`: on a 1541 a `*` ends
the pattern, so that lists every file.

## 0.5.1 (2026-10-31)

The issues 0.5.0 left known, fixed, and the PC tool refuses options a run
would ignore. Passes the test suites in VICE (70 PC cases, 48 SlopLoad 64
cases), with the changed modules and PETSCII-LM also checked on NTSC and
a C128.

**SlopLoad 64 reads a program from VICE's host-folder drive.** A program
on a drive that is a host folder in VICE stopped with THE FILE ENDED
EARLY: after opening the program again the tool asked the drive to talk
while it was talking already, and VICE's host-folder drive drops a byte
then (a 1541 doesn't). The drive's turn is now ended first. Tested with
the program and the `.tap` both on the host folder, and both on a 1541
image in drive 9.

**A second tape in one session places a moved tune as the first did.**
A `.slm` moved out of a module's way stayed where it was moved, so the
next tape in the same session could put it somewhere other than the PC
tool's model does (the tape was still valid). It now goes back to its
own address before each tape is planned.

**The block counter.** OZ GOLD's and PETSCII-Load's counter counted down
from the program's whole size but only counted the part that loads
while the module shows, so with part of a program loading into the
module's memory afterwards (25 blocks of a 250-block program beside OZ
GOLD) it reached 000 early. Header byte 26 is now the blocks that load
while the module runs, in the PC tool, its model and SlopLoad 64, and is
the number the PC tool reports ("226 blocks load while the module
runs"). With `-autorun` (or `-nomotor` when part of the program loads
after the module) the counter was cut off at 001 or 002; the module's
stop now shows a whole frame of 000 first.

**PETSCII-LM:** DEL after a typed quote mark moves back, as it does
without one (it printed a reversed character).

**The TAP writer in VICE:** the README now says to put the .tap on a
disk image. VICE's host-folder drive recognises a tape inside a .tap
and hands over the tape's first file instead (a VICE feature, not a
fault in the writer; a real drive or an SD2IEC gives the file as it is).

**The PC tool refuses options it would ignore:** `-picture` without
`-show picture` or `picmusic`; `-module`, `-scroll`, `-counter` or
`-screen` with another show; `-scrollrow` or `-scrollspeed` without
`-scroll`; `-screen 1` with a `.pet` (it has one screen); `-module`,
`-autorun` and the rest on a tape side; `-tape`, `-side`, `-margin` and
`-random` without `-tapeside`; `-rate`, `-bitrate` and `-invert` with a
`.tap`, and `-bitrate` with a `.wav`; `-out` outside `-analyse`, and
`-jitter` outside `-analyse` and `-calibrate`. `-music` with a `.lm`
says a `.lm` brings no songs (`-module flappy` does); the README says
so too.

**Tests:** `tests/c64tool.py --then MODULE` (a second tape in the same
session) and `--prgdrive 9`, and three SlopLoad 64 cases for them (48);
`--autorun` for `ozgoldcheck.py` and `petsciicheck.py`; `petsciilm.py`
types a quote and then DEL; `tests/options.py` checks the refusals.

## 0.5.0 (2026-10-31)

Modules, not loader games: `-module`, `.lm` files and PETSCII-LM; a demo
Koala picture on the disks; SlopLoad 64 about 14% quicker to the
cassette; and the fixes from a review of the whole system before the
release:
SlopLoad 64 and its tools no longer hang on a drive that isn't there or
master a program short after a read error, the PC tool finishes a
program that lies wholly in the show's memory and refuses bad input
with a message, Flappy-Load no longer shows a frame without its sky on
NTSC, PETSCII-Load's scroller no longer moves the border, Crossy-Load's
music keeps time, and a picture or music no longer makes the grey dot.
Passes the test suites in VICE (70 PC cases, 45 SlopLoad 64 cases) on
PAL, NTSC and a C128.

**Modules, not loader games.** What runs while a program loads is a
module: a game to play is one kind, a loading screen (PETSCII-Load, OZ
GOLD) another, pictures and music a third. The names follow: the PC
tool's `-game` is now `-module` (and `-show game` is `-show module`; the
old spellings are gone), the sources are in `modules/`, the built ones
in `build/modules/`, the guide is `MODULES.md`, the kit is
`src/modkit.asm` and `src/modhead.asm`, and SlopLoad 64's item 4 is
MODULE. A module's file is a `.lm` (loader module) instead of a `.lg`:
the same inside, so an old one only needs renaming (the PC tool says
so when given a `.lg`), and PETSCII-LG, which makes them on the C64, is
PETSCII-LM. PETSCII-Load's demo screen and message say `-MODULE
SCREEN.PET` (they still said `-GAME`).

**SlopLoad 64's show question lists its choices one a line:** 0
nothing, 1 loader module, 2 picture, 3 picture and music, 4 music.

**A demo picture:** `pictures/slopload.koa`, SLOPLOAD in slanted
rainbow letters with a reflection, to try `-show picture` with, and
`SLOPLOAD.KOA` on SlopLoad 64's disks. `pictures/mkslopload.py` draws it
(no fonts needed).

**OZGOLD.SID on SlopLoad 64's disks,** beside `OZGOLD.SLM`, for SID-SLM
to try as it does the other demo tunes.

**PETSCII-Load's and OZ GOLD's fade is a little slower:** the music
fades out over about 2.6 seconds once the program is in (1.9 in 0.4.0),
and with no music 000 stays up for 1.3 seconds. Each loading screen sets
its own fade (`fstep` in its source).

**A program wholly in the show's memory loads.** With nothing of the
program to load while the module or show runs (all of it falling in its
memory, as a program at $C000 does beside the built-in music), the PC
tool's tape never stopped for the module and never finished; SlopLoad 64
already made it right, and the PC tool now makes the same tape.

**Flappy-Load on NTSC:** when the music ran on past the frame's last line
(a few times in a thousand frames, more with a long SID tune) the next
frame showed with a black sky. It now does that frame's vertical blank
work at once, as the module standard says.

**No grey dot with a picture or music:** the show module wrote the
border colour every frame, which a C64C's VIC (8565) shows as a grey dot
on the border; it writes it only when it changes.

**PETSCII-Load's scroller keeps 40 columns:** with 38, the side borders
moved in on whichever line the split's write landed, so a few pixels of
border flickered beside the row above the scroller (with a border unlike
the background). The row's column 0 now has the background's colour: the
message comes in smoothly under the right border and leaves at the left
a character at a time.

**Crossy-Load's music keeps time:** it played only in frames whose game
tick ran, so the tune faltered whenever the screen scrolled a row (and
more on NTSC); it now plays every frame (NTSC 5 in 6). The hop's chirp
read the SID's frequency back, which can't be read: it keeps its own.

**The PC tool refuses what it can't do, and says so:** a bad number
(`-speed abc`) or one out of range (`-start`, `-status`, `-leader`,
`-blocksize`, which hung at 0), a tape over 256 blocks, an output that
isn't `.tap`, `.wav` or `.mp3`, a module whose header is short or whose
`.lm` parts overlap, a module's own music over the module, a `.sid` or
`.slm` cut short, a tune playing fewer than 16 times a second, `-song`
with a `.slm`, and a damaged `.petmate`, each with a message, not a
Python traceback. Names with letters such as ß, or braces in a file's
name, no longer stop it; the report shows a name's control codes and
says when a name is cut to 16. The loader's share of the CPU beside a
show's music is worked out in whole numbers, as SlopLoad 64 does (they
could differ by 1%).

**SlopLoad 64 is quicker:** choosing each block's coding takes about a
third less time (its prefix code worked a symbol at a time in place, and
the code a block was chosen with kept for laying it out, not made
again), so a 63 KB program with a picture and music goes to the
cassette in 13 minutes, not 15, and a 6 KB one with Crossy-Load in 1:56,
not 2:13. The rest is the disk (read the KERNAL's way, which works with
every drive) and the cassette itself.

**SlopLoad 64, PETSCII-LM, SID-SLM and the TAP writer:**
- a drive number with no drive on it hung the C64 (waiting for ever for
  a drive to talk): they now say NO DRIVE THERE;
- a read error part way through the program was taken as its end, and
  the tape mastered short without a word: now READ ERROR (the TAP writer
  too);
- after the program's drive changed, the drive status came from the one
  before, so a `.tap` that couldn't be written (63, FILE EXISTS; a full
  or protected disk) said DONE: each drive's status is its own now, and
  an error as the `.tap` closes counts as one;
- a program ending at $FFFA-$FFFE was taken (and its tape never
  started it): $FFF9 is the end, as on the PC;
- a number over 255 (speed 264) wrapped round to another (9); a SYS
  address of 0 (which meant RUN) or of five digits is asked again;
- an REU or SuperRAM writes the tape in one go from the start, as the
  README says, not only once 9 had been answered;
- SID-SLM wrote a `.slm` for a tune it had just refused for its rate,
  RESTORE no longer crashes it during the trial, and a tune's name shows
  in capitals (its capitals were graphics); PETSCII-LM, SID-SLM and the
  TAP writer leave the KERNAL's vectors as they found them when they
  quit to BASIC.

**A `.sid` is checked once:** the 20 seconds of simulating it are kept
in `~/.cache/slopload`, so mastering with the same tune again takes a
second.

**`tools/speedtest.py`** takes `-module`, and its picture tapes use
`pictures/slopload.koa` (it pointed at a file of the author's).

## 0.4.0 (2026-10-30)

SID-SLM, a tool of its own for trying a `.sid` on the C64; borders
without stripes in SlopLoad 64; PETSCII-Load and OZ GOLD show 000 and
fade their music; Crossy-Load scrolls more smoothly and no longer tears
its trains; and speeds below 0 for decks that need more margin.
OZ GOLD's medley is on SlopLoad 64's disks as `OZGOLD.SLM`, for any
show. Passes the test suites in VICE (70 PC cases, 42 SlopLoad 64
cases) on PAL, NTSC and a C128.

**SID-SLM: the `.sid` trial moved out of SlopLoad 64.** A new program on
SlopLoad 64's disk tries a `.sid` out on the C64 (the same trial, the
same refusals) and writes the `.slm` file SlopLoad 64 now reads for its
music. SlopLoad 64 is 5.4 KB smaller (22,905 bytes), room for features
it had none for. The disk's demo tunes come as `.slm` files made on the
PC (they can move) and as `.sid` files for SID-SLM. A `.sid` given to
SlopLoad 64 is refused with a pointer to SID-SLM.

**Speeds below 0.** `-speed` (and SlopLoad 64's item 7) now go down to
-12, for a deck that speed 0 is too tight for: 4 cycles more margin a
step, to ±124. Speeds 0 to 13 are as they were. The pulses are longer,
which is what a badly aligned head (one losing the highs) needs: through
a modelled dull head, -12 loads a tape that speed 0 can't. Only the
parts loaded with the screen off get slower (a 63 KB program alone, 95 s
at 0, 140 s at -12): with a game or a picture showing, speed 0 has the
most margin the loader takes already. `-calibrate` recommends below 0
when even 0 leaves too little.

**Crossy-Load: a smoother scroll, no torn trains.** With the hen hopping
fast (and steering), the scroll stopped for 2-4 frames at every row
while the game redrew its hidden screen; it now copies that screen from
the one on show, two rows at a time, and the camera asks for the next
row as soon as it gets there. On PAL the field stands still in 3% of the
frames the camera is chasing her, from 27%. The screen's own slow creep
is as it was. A train drawn when the frame was short of time could be
caught by the beam: its top and bottom halves a cell apart, or a piece
of it half drawn, for a frame. It now waits for the beam to pass. The
cars and logs keep up better too (on PAL, at most 4 pixels behind
hopping nonstop, from 10). Setting up moved into a screen the game
hasn't used yet, for the room.

**SlopLoad 64: borders without stripes.** Item 0 (colours) now has the
PC tool's block (the border a colour a block) and one colour (it asks
which, 0-15) after the styles, and black is made as the PC tool makes
it (before, a style of one colour, with the lookup's cost). The three
use `core_flat`, made from the core on the C64 in place, and cost
nothing in speed. The tapes
match `tools/c64model.py`'s byte for byte, and the core and stage 1
match the PC tool's for the same mode. Stage 1 is held at the mode's
colour for the styles too now, as the PC tool has it since 0.3.0.
The three take 317 bytes of the room SID-SLM made (SlopLoad 64: 23,222
bytes).

**PETSCII-Load and OZ GOLD: 000, then the music fades.** Once the
program is in, the counter stays at 000 and the music fades out over
about 2 seconds before the program starts (no music: 000 for a second),
as U.S. Gold's Novaload did. Before, the loader stopped in the frame
the counter reached 000, so it never showed, and the music cut off. A SID tune is faded with its own filter
settings: its play routine runs with the I/O banked out during the fade
and its writes are passed on with the volume scaled (GAMES.md). The
PC tool, `tools/petscii.py` and PETSCII-LG all make the new module,
and SlopLoad 64's disk has both; `-autorun` still starts the program at
once. The fade is in the kit (`src/fadekit.asm`) for any loading screen
to use.

## 0.3.0 (2026-10-26)

New loading borders for the PC tool: one flat colour (a black screen
until the loading screen comes up), or a colour a block; and no more
grey dots on a C64C. Passes the test suites in VICE (68 PC cases, 35
SlopLoad 64 cases) on PAL, NTSC and a C128.

**No stripes: a flat border, or a colour a block.** `-stripes black`
(or any one colour: `-stripes 6`) keeps the border one colour while the
screen is off, from the moment the C64's own loader hands over; `-stripes
block` steps the border's colour once a block. Neither slows the loader
(its own core, `core_flat`); a tape error still turns the border red
until it recovers. Every style but rainbow now also holds the first few
seconds (stage 1) at one colour. The PC tool only: SlopLoad 64 keeps its
styles as they are.

**Fixed: grey dots.** On a newer VIC-II (the 8565 in the C64C) every
write to a colour register leaves a grey dot. A flat border, and
PETSCII-Load's border, are now written only when their colour changes.

## 0.2.0 (2026-10-26)

Loading screens that aren't games: OZ GOLD, and PETSCII screens of your
own with a scrolling message and a block counter, on the PC and on a
C64. Two fixes to the loader's timing for every game. All of it passes
the test suites in VICE (65 PC cases, 35 SlopLoad 64 cases) on PAL,
NTSC and a C128.

**OZ GOLD** (`-game ozgold`, `ozgold.lg` on SlopLoad 64's disks): a
loading screen in the style of U.S. Gold's Novaload one. The Australian
flag in PETSCII, OZ GOLD in U.S. Gold's own letters, ALL AUSTRALIAN
SOFTWARE, BLOCKS TO LOAD counting down, and a medley of Advance
Australia Fair, Waltzing Matilda and Bound for Botany Bay, one part of
each, in the spirit of U.S. Gold's own. A module that isn't a game, on
the same standard (GAMES.md).

**PETSCII screens while loading**: `-game myscreen.petmate` (or a
`.pet`, or Marq's PETSCII editor's `.c`) shows your PETSCII screen while
the program loads, through the game mode (PETSCII-Load). For SlopLoad
64, `tools/petscii.py` or **PETSCII-LG**, a new program on its disk,
makes the screen into a `.lg` module. The PC tool also takes any `.lg`
as `-game`. A PETSCII screen can have a smooth scrolling message
(`-scroll`) and a block counter counting down as it loads (`-counter`),
as U.S. Gold's Novaload screens had; PETSCII-LG asks for them.

**Header byte 26**: both tools now tell a game the program's size in
disk blocks.

**Fixed: the progress jumped as a game started.** The loader counted the
pages of the game's own last block as program loaded, so a game's bar
(and OZ GOLD's counter) jumped on a little, then back when the program's
first block came.

**Fixed: Template-Load ran too fast.** Its frame waited for line 251 but
not for the vertical blank to end, so it ticked three times a frame on
PAL (its music at triple speed) and every frame on NTSC instead of five
in six. GAMES.md now shows the wait a frame needs.

## 0.1.0 (2026-10-26)

The first release: the PC tool, SlopLoad 64 and the TAP writer, with
two loader games and the standard for making more. Everything here
passes its tests in VICE (PAL, NTSC, a C128, a SuperCPU, REU and
SuperRAM); the tests on real cassettes and machines in REALTEST.md are
still to be done.

**The PC tool** (`tools/slopload.py`): a program (`.prg`) in, an
autobooting tape out, as a `.tap`, a `.wav` or an `.mp3`. Speeds 0
(safest) to 13. While it loads: a loader game (Flappy-Load,
Crossy-Load, or your own), a Koala picture, music (two built-in songs,
or a `.sid` of your own, moved where it fits), or nothing. Loading lines
in a style (`-stripes`), control codes in the tape's name (`-filename
"{clr}{white}MY GAME"`), whole tape sides of programs (`-tapeside`), a
deck's limits measured (`-calibrate`, `-analyse`), any tape decoded and
listed (`-info`).

**SlopLoad 64** (on `slopload64.d64` / `.d81`): the same tapes made on
a C64, a C128 or an Ultimate, to a cassette or a `.tap` file. Its menu
reads the program, the game, a tune and a picture from disk by name; a
`.sid` is tried out on the C64 first (4 KB at most); a block at a time
to the cassette, or in one go with an REU or SuperRAM; loading lines in
a style; the drive's directory and commands (@).

**The TAP writer** (on the same disks): any `.tap` file to a cassette,
with an REU of 512 KB or more.

**Loader games**: Flappy-Load and Crossy-Load (hop the hen up the lanes;
walk her with left and right), and Template-Load to start your own.
GAMES.md is the standard a game keeps to, with the shared kit in `src/`.
