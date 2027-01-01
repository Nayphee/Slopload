# SlopLoad — design notes

How the loader, the tape format, the mastering tool and the module
interface fit together, and where the ideas came from. The user-facing
guide is [README.md](README.md).

## 1. What we studied

### Invade-a-Load (Mastertronic/Ricochet, Richard Aplin, 1987)

Decoded from `Way of the Exploding Fist The (Ricochet).tap` with
`research/tapread.py` and `research/ial.py`:

- **Boot:** a KERNAL file (`FIST!`) of type 3 loading $0326-$04FF. It replaces the
  CHROUT vector at $0326 with $0340, so the KERNAL's own "READY." print
  starts the loader.
- **Turbo:** an interrupt on the cassette line (CIA1 FLAG). Each edge restarts
  CIA1 timer A, a one-shot from $0368. The timer's high byte says short or long:
  288 cycles = 0, 528 = 1, threshold about 360 cycles. About 300 bytes/s.
- **Blocks:** a pilot of $40 bytes, a $5A sync, a 4-byte header (start and
  end address), data, and an XOR check byte. The state machine is
  self-modifying branch offsets.
- **The mini game:** blocks 1-3 load the invaders game ($F800 code,
  $E000 data/music, $7000 data). The foreground then calls $F800 (init)
  once and $F803 (one frame) in a loop until the 4th block, the main game
  ($0801-$B4B3), has loaded. It then sets up BASIC and RUNs. VIC bank 3:
  charset $F000, screen $F400. No raster interrupts and no sprites: the
  tape owns the IRQ line and the game polls the raster.

### slushload v3 (SLC/Nostalgia, 2021)

Studied from `readme.txt` and `huffmanloader.asm`; none of its code is used.

- **CIA timer chain:** CIA2 timer A ticks a quantum, and timer B counts those ticks
  (CRB $59). One read of timer B gives the pulse's length class with no
  arithmetic.
- **Pilot calibration:** pilot pulses are timed and the quantum is set from
  them, so the deck's speed doesn't matter.
- **Multi-length pulses:** four pulse lengths with a prefix code (1, 01, 001, 000),
  about 1.75 bits per pulse; a 3-pulse loader is the other option.
- **Tight interrupt:** no RTI, the stack wraps, and the V flag carries "work
  pending" into the next interrupt. The screen is off for the whole load,
  so there is no bad-line DMA and pulses can be very short (72 cycles at
  speed 13).
- **Speeds 0-13.** Read from `slushload_v3.exe`'s .NET bytecode with
  `research/ildis.py`: base = 19 − speed, pulses of 1.5, 2.5, 3.5 and
  4.5 × base × 8 cycles. Speed 5 means 168, 280, 392 and 504 cycles:
  classes 112 apart, ±56 of margin. Its readme puts real decks at speeds
  6-8 (more with its skew and precompensation options); the rest is for
  playback without a tape.
- **Real tapes:** `-addskew`, `-wpcomp` (precompensation from a calibration
  tape read back from the user's deck) and `-hires` (exact cycle counts).

### Gyrospeed (csdb release 153648)

Looked at as a reference for what real decks carry reliably. Its shortest
pulse is about 168 cycles, the same as slushload speed 5's. SlopLoad never
writes a shorter pulse: 168 cycles is the floor with the screen off.

## 2. What SlopLoad does differently

| | Invade-a-Load | slushload | SlopLoad |
|---|---|---|---|
| foreground | mini game | nothing (screen off) | module |
| coding | 1 bit a pulse | prefix code | per block: 2 bits a pulse or the prefix code, with an XOR key |
| pulse lengths | fixed | fixed per speed | per block: the quickest set that keeps the speed's margin |
| timing | CIA1 TA high byte | CIA2 TA->TB chain | CIA2 TA->TB chain |
| speed setting | fixed | measured on the pilot | measured on every block's pilot, then tracked pulse by pulse |
| block check | XOR, last block only | XOR at the end | a sum per block, header check |
| errors | — | red border, stop | rewind a little and press play: blocks carry sequence numbers |
| CPU left to the foreground | most | none | at least what the module asks for, in every frame |

## 3. Speeds

Speed N keeps slushload speed N's margin for the tape's timing errors:
a pulse may be ±h off and still be read right, with h = (19 − N) × 4
cycles. While a module runs, its own timing jitter is added
(section 4), so h = (19 − N) × 4 + 48 for Flappy-Load.

Below 0 the same formula goes on, to -12 (h = 124: the longest the
core's pilot window takes, `H_MAX`, `pilot_fits`). Every h it uses is
one the tapes with a module already use, so the core and its tests are
unchanged. With a module, speed 0's h is at 124 already (76 + 48, rounded
up to 4), so below 0 changes only the parts loaded with the screen off.
The margin is in cycles, so it helps against errors of a fixed length
(edge jitter, the interrupt's latency) and against a head that loses the
highs (the pulses are longer: lower in frequency), not against wow and
flutter, which stretch a pulse by a share of its length.
`tests/suite.py`'s `dull1300` cases put the tape through a one-pole
1.3 kHz filter: -12 loads it, 0 doesn't (speed 0 holds to 1.9 kHz, -6
to 1.6, -12 to 1.1). SlopLoad 64 keeps the speed as an index (the speed
+ 12) into tables built for -12 to 13.

A class-k pulse is (m + 2k) × h cycles, k = 0-3. m picks the pulse set:

| m | pulses | used when |
|---|---|---|
| 2 | 2h, 4h, 6h, 8h | h is large enough that 2h is still long |
| 3 | 3h, 5h, 7h, 9h | |
| 4 | 4h, 6h, 8h, 10h | pilot and headers always; small h |

The shortest pulse must outlast the core's interrupt: 168 cycles with the
screen off (the path that completes a byte, crosses a page and moves the
quantum is 167, `tests/irqcycles.py`), 208 with a module (bad lines
stretch the interrupt). Not every path is under 168: a prefix-code pulse
that completes a byte on its third bit, with the page crossing and the
speed step both, takes 187, and 205 on a block's last byte. Those come
perhaps once in tens of kilobytes; the next edge is then taken up to 19
cycles late (37) and the pulse after it read that much short, inside
the +-44 cycles of the fastest set, and only at the top speeds with the
screen off (with a module the shortest pulse is 208). The test sweeps
every state and fails if that overrun passes 40 cycles.

For each block the tool tries every pulse set with at least the speed's
h (in steps of 4, up to 124) whose shortest pulse meets the floor, both
codings, and every XOR key, and takes the quickest. A faster speed allows
everything a slower one does, so it is never slower. Rates for a 63 KB
program, PAL, bytes per second:

| speed | random data, screen off | with a module | zeros, screen off | with a module |
|---|---|---|---|---|
| -12 | 455 | 449 | 948 | 766 |
| -6 | 563 | 449 | 1175 | 766 |
| 0 | 670 | 449 | 1394 | 766 |
| 5 | 793 | 534 | 1408 | 848 |
| 9 | 832 | 535 | 1408 | 866 |
| 13 | 832 | 585 | 1408 | 866 |

The scale flattens where the floors bind: past speed 9 with the screen
off, the 168-cycle pulse; with a module, the 208-cycle pulse and the
CPU share (section 4). Invade-a-Load is about 300 bytes/s.

### Codings

- **2 bits a pulse:** each byte is 4 pulses, most significant pair first.
  The key is chosen per 2-bit position, so the commonest pair at each
  position gets the shortest pulse.
- **Prefix code:** class 0 = 1, 1 = 01, 2 = 001, 3 = 000, about 1.75 bits
  a pulse. The key maximises 1 bits (class 0 carries a bit on its own).
  Quicker on random data; dearer per pulse in the interrupt.

## 4. What a running module costs

### Jitter

A tape edge is timed when the interrupt restarts timer A. Anything that
delays the interrupt shifts that moment: the instruction being finished
(up to 7 cycles), a bad line (the CPU stops for 40-43 cycles), sprite
DMA. `tests/jitter.py` timestamps every edge with a measuring build of
the core and compares with the tape:

| | error between two edges, 99.9% | worst |
|---|---|---|
| screen off | ±5 | 6 |
| Flappy-Load with 4 sprites (first version) | ±60 | 99 |
| Flappy-Load, no sprites | ±49 | 52 |
| Crossy-Load, playing | ±49 | 52 |
| Crossy-Load, scrolling all the time (speed 0; speed 13) | ±50; ±48 | 52; 50 |
| Template-Load | ±48 | 51 |
| a Koala picture (the show module) | ±49 | 81 |
| a Koala picture, speed 0 (measured again, 2026-11-06) | ±49 | 51 |
| ... with one sprite on its lines | ±54 | 59 |
| ... one twice as tall | ±55 | 60 |
| ... two side by side | ±59 | 64 |
| ... three side by side | ±62 | 68 |
| ... four side by side | ±67 | 73 |
| ... eight, twice as tall | ±97 | 118 |
| music alone, screen off (the show module) | ±6 | 8 (and a few edges at block starts, as with the screen off) |

So modules used no sprites at first (Invade-a-Load has none either),
and a module states its jitter in its header (byte 12; all three say
48). Since 2026-11-06 a module may have up to two sprites on a line,
counted in its jitter (8 cycles for one, 16 for two: the loader's pilot
window takes 64 in all); the show module's loading sprites (`-sprite`)
are the first. The
games' rows were measured again after the core's stopwatch changed (it
counts from $FF7F now: `tests/jitter.py` finds where it restarts and
wraps, and leaves out the record that spans a restart). An earlier
worst of 96 for Flappy-Load was most likely such a record, which the
old measurement kept.

### CPU share

The interrupt takes, per pulse (from `tests/irqcycles.py`, worst over
the decoder's states, entry and RTI included):

| coding | class 0 | 1 | 2 | 3 | completing a byte adds |
|---|---|---|---|---|---|
| 2 bits a pulse | 85 | 85 | 85 | 85 | 44 |
| prefix code | 88 | 99 | 108 | 105 | 50 |

At 208-cycle pulses that is half the CPU. An unpacked program is mostly
zeros, which the key turns into a stream of the shortest pulses: in the
first profile Flappy-Load overran its frames there on NTSC. A module
states in its header (byte 14) the most it can give up (35% for
Flappy-Load), and the tool keeps every frame's worth of tape (19656
cycles) within it, by choosing keys and pulse sets that lengthen the
pulses where needed. Random data rarely notices; zeros load at
850 bytes/s instead of 1100.

`tests/frameprof.py` times each part of Flappy-Load's frame in VICE with
the loader running. Worst frame at speed 13, against the last line where
a late status split is still unseen:

| | PAL (unseen to 295) | NTSC (unseen to 246) |
|---|---|---|
| random program | 192 | 189 |
| all-zero program | 218 | 205 |

A tune with a long play call is the other thing that makes a frame late.
It plays after the split, and at 3,300 cycles or more on NTSC (speed 13)
it runs on into the next picture, to about line 40 and at times 80. That
frame does its vertical blank's work at once. Its tick may copy seven rows
into the hidden buffer and then draw the bird's block, up to 85 lines
more. Where that would run past the split, the status rows would show in
the sky's blue for a frame. So the block is drawn only from above line
160 (`birdlate`). Later, the field's scroll and the bird both stay as
they are for a frame, and move two steps in the next: the game loses no
speed. A tick that swaps the buffers copies nothing and always draws. With
the slowest tune a module takes, 3,700 cycles, the picture waits like that
in one frame of nine (at speed 5 one in 22), at 3,300 one in 32, on PAL
never (`tests/fieldcheck.py`, `tests/roundcheck.py --heavy 3690`).

The status line comes after the tick, and is drawn only from above line
166: a new cell of its bar takes up to 20 lines with the loader at its
busiest (a program of zeros), a tape error's text 60 and the whole line,
after an error, 80. Past that line it waits, four frames at most
(`--error`, `--zeros`). The best score is compared and drawn as the bird
lands, not in the tick of the hit.

The first rule tried left out a whole tick when it would begin too late.
The game then ran a tenth slower with the slowest tune, stood still while
a SID tune faded out (its calls take 2,900 cycles more, `src/fadekit.asm`:
every frame began late), and a program of zeros still broke it.

## 5. Tape format

A pulse is the time between two falling edges of the cassette signal, in
PAL cycles; a .tap stores cycles/8.

**A file's length.** VICE (3.10, `fsimage-probe.c`) takes a file for a
disk image by its length alone, before it looks for a tape's header: a
.tap of 183,552 bytes is a D64 of 37 tracks to it. Every length it knows
is a whole number of 256-byte sectors, or of 257 with the sectors' error
bytes, so the tools keep clear of both kinds rather than hold a list of
35: a .tap whose length divides by either gets a KERNAL short pulse
($30) and is looked at again (two are enough). The PC tools add it at the
end (`taplib.tap_write`), after the last block's trailer. SlopLoad 64
(`taphead`) and the TAP reader know the length before the first byte but
write as they go, so theirs come first, before a leader of the same
pulse. The remainder by 257 needs no division: 256 is -1 there, so it is
the low byte less the middle one plus the high one. SlopLoad 64 leaves
the carries out of that sum, which takes in a few lengths more; one of
them, 197,375, is a D64's less one, and that is why the pulse is followed
by another look and not by the write.

**KERNAL part** (standard ROM-loader encoding, both copies):
- the header block: type 3, start `s1lo`, end $0304, the 16-character name,
  then stage 1's main part in the spare bytes ($0351-$03FB);
- a 71-byte data block, $02BD-$0303: stage 1's subroutines, then the BASIC
  vectors with IMAIN ($0302) pointing at stage 1. After LOAD, BASIC's idle
  loop jumps straight into it.

**Turbo part.**

- **Pilot:** class-0 pulses of set 4 (4h). Until it is measured, the
  decoder counts with h = 122: a pilot pulse may last 122-609 cycles.
  The tool's pilots run from 176 cycles (h = 44) to 496 (h = 124), and
  `pilot_fits` checks every block's with the module's edge jitter, a deck
  3% off speed and an NTSC machine, which counts 3.8% more cycles in a
  pulse than the PAL cycles the tape is written in. The window used to
  be h = 104 (to 519 cycles): at speed 0 a module's ordinary bad-line
  delay pushed a pilot pulse past it, the count started again, and a
  block whose pilot restarted late was missed (Crossy-Load's tape errors
  in long sessions).
- **Measure:** stage 1 and the core time pulses 17-80 (256h) with CIA1
  timer B counting from $FF7F, so its high byte is h rounded, and set
  CIA2 timer A to h; the core then times the next 64, and so on until
  the sync. 256h stays inside the 16-bit timer on NTSC at h = 124. 512h
  does not (65,903 cycles), and until 0.15.0 stage 1 still timed 128
  pulses: the slowest speed (-12) never got past stage 1 on an NTSC
  machine with a deck a hair slow, or on PAL with one 4% slow. A
  "pilot" the decoder found in a block's data, after a rewind, is
  measured again on the real one.
- **Sync:** one class-3 pulse (10h).
- **Core block** (read by stage 1, set 4, 2 bits a pulse): N pages to
  $0400, then the XOR check byte. A gap (12h or more) or a glitch (under
  1h) among its pulses is a tape error at once, below.
- **Every other block:** a 9-byte header in set 4, 2 bits a pulse, then
  the body in the block's own set and coding:

  | byte | meaning |
  |---|---|
  | 0-1 | load address |
  | 2-3 | length (low byte, then pages rounded up) |
  | 4 | XOR key |
  | 5 | flags: $01 module complete, $02 main part complete, $80 last, $08 stores under I/O, bits 4-5 the set (m − 2), $40 prefix code |
  | 6 | sequence number |
  | 7 | progress (0-255) at the block's start |
  | 8 | check: $69 XOR bytes 0-8 = 0 ($A5 up to 1.0-rc29) |
  | body: pad | one byte in the longest pulses, thrown away: the header's set-up (~310 cycles) runs over its first edge |
  | body: data | XOR key applied |
  | body: check | $1B, and each byte of the data and 1 more, summed (up to 1.0-rc29 the data's XOR) |

**The decoder** (`src/core.asm`, an interrupt per edge):
```
restart timer A (quantum phase) -> read timer B -> restart timer B (8 cycles)
```
Timer B holds 11 − (quanta since the last edge); a table per pulse set
maps it to the class. Class k is read for anything from (m + 2k − 1)h to
(m + 2k + 1)h: ±h.

**A gap in a block** (1.0-rc25). The tape stopped in a block and started
again leaves noise in the rest of it, and one check byte takes noise for a
good block one time in 256: up to 1.0-rc24 a stop slipped through about
once in 500 (11 of 6,000 stops in the model), with no TAPE ERROR and a
damaged program. A real stop always has one long gap, and the
hardware keeps a note of it: timer B is one-shot, started from 11 at each
edge, so only a pulse of 12h or more lets it run out, and that sets bit 1
of $DD0D, which stays set until the register is read. No pulse on the
tape is longer than 10h, or read as a class past 12h. So the core reads
$DD0D at a block's sync, to clear it, at the end of the header, and at
the check byte, where the bit set is a tape error whatever the byte says.
It costs nothing in the pulses between, where the budget has a cycle to
spare (section 6). The header has its look before anything in it is used
(1.0-rc26): its own check byte is one XOR too, and up to 1.0-rc25 one that
noise fitted could have the block stored anywhere until its end, over
blocks already in and not on the tape again after a short rewind. Stage 1 and the level loader poll the tape and have the
time: they look at each pulse's count itself (11: run out, or not begun)
and turn back at once. What is left to the check byte alone is damage with
no gap in it (next). A tune that read $DD0D as it plays would clear the bit too:
such a read is taken out of it (section 8, SID tunes).

**An edge lost, or one too many** (after 1.0-rc29). A dropout can take one
edge from the tape, or leave one that isn't the tape's: two pulses are
read as one, or one as two, no gap among them. Every pulse after it moves
by one place, so nearly every byte after it is wrong, and one byte of
check should let one such block in 256 by. The data's XOR let far more
by in a block of one byte repeated, as a program's empty memory is (the
pulses of a byte the same four over and over): each byte after the edge
is then wrong by the same bits, which cancel in pairs, and the check
byte, itself 0 or one of the same bytes, moves along with them. With a
module at speed 5, 12% of the blocks of zeros and 10% of those of $FF
were taken for good ones, and as many at the slow speeds without one (`tests/randomload.py` found it: a program of
zeros under a module, started with 36 bytes wrong). The check is now a
sum: $1B, and for each byte the byte and 1 more (`adc` for `eor`: the
carry is set whenever a byte is complete, so it costs no cycle and no
byte). Errors in step add up instead of cancelling, and a start of four
different pairs of bits (00 01 10 11) is no other value moved by a
place. Of 2,800 such blocks in the model 5 were
taken now, fewer than one in 256. The header's own XOR stays: its nine bytes are never a run.
Its value says which check byte the block has ($69 a sum, $A5 an XOR), so
the tools read tapes of both kinds; the level loader's files have the
same change ($96 for $5A). The core block's check stays an XOR: stage 1
has no byte to spare, and the core is no run of one byte.

**Speed tracking.** A pulse of nominal length sits on the boundary
between two timer-B counts, so each data pulse votes "late" (on or past
it) or "early". Interrupt jitter is symmetric and cancels; a tape
running slow or fast tips the votes, and after a net 32 the quantum
moves by a cycle. In the channel model, 6% wow fails without it and
loads with it (`tests/suite.py`, the `_nopll` cases).

## 6. The interrupt's budget

The usual worst path (a pulse that completes a byte on its first bit,
crosses a page and moves the quantum, prefix code) is 167 cycles, under
the 168-cycle shortest pulse (the rarest combinations: above). To get there: the progress count moved to the foreground (the
module loop follows the store pointer's page), the speed vote became a
signed add with the overflow flag, completions jump through a vector,
the data store ends in its own RTI, banking for stores under I/O is
patched out for blocks that don't need it, and there is no CLD (modules
may not use decimal mode). The jumps for the three kinds of pulse are in
one page (`tools/build.py` checks), so only the low byte of the jump is
set: 15 bytes and 6 cycles less than before 1.0-rc25, which paid for the
gap's check. A sync's interrupt is 153 cycles and the 13 of an NMI
(section 7).

**Border stripes.** The prologue's `stx $d020` puts the timer-B value
(11 less the pulse's quanta) on the border at every edge: a band for
each pulse, its colour by pulse length. `-stripes STYLE` uses
`core_stripes`, built from the same source with `lda stab,x : sta
$d020` and a 12-byte colour table the tool fills (1,013 bytes). The
lookup costs 4 cycles: its worst path is 168, so the tool raises the
shortest pulse to 172 with the screen off and 212 with a module (checked by
`tests/irqcycles.py`).

**No stripes** (`black`, `block`, a single colour) use `core_flat`,
which keeps the core's layout: the prologue's store becomes `bit $d020`
(as `fstr`'s operand, so the final phase doesn't turn stripes back on),
and `errshow` becomes `bflat`, `ldx ld_seq` (the block's number: a
colour a block) or `ldx #colour` (the tool's patch), red on a tape
error (pink when that colour is red itself: a border of solid red is
the user's to choose, and the error must still show; `errshow`'s 19
bytes are all used for it, `bset` in a branch's reach), then `bset`
after the core's end, which stores X only when the
border differs: on the 8565 (a C64C, VICE's default) every write to a
colour register leaves a grey dot on the border, so a store each time
round the wait would show. The border changes where `errshow` ran, in
the boot and final phases' wait loops; nothing is added to the
interrupt, so it costs nothing. 33 bytes differ from the core
(`tools/build.py`'s `flat_check` asserts where). Stage 1 is held at the
mode's colour (a style's first) for every mode but rainbow: its
`stx $d020` (`s1str`) becomes `bit`, and `s1bc` stores the colour once.
Where that colour is red, its tape error (`s1bad`, `lda #2` as built)
becomes `lda #10`, pink: the border is one colour then, so red on red
would show nothing (`slopload.py`, `c64model.py` and SlopLoad 64's
`mkhead`, with `cs1er`, the same byte). `s1bad` also makes `s1str` a
`bit`, so the error's colour stays until the core runs: with the
rainbow, the next pulse's line used to draw over it.

## 7. Memory

| range | use |
|---|---|
| $02-$03 | `ld_state`, `ld_progress` (for the module) |
| $04-$0F | loader |
| $10-$8F | module (the music player uses $70-$7F) |
| $0200-$0258 | free for the module: the BASIC input buffer, which the program's start never reads (Crossy-Load keeps a buffer, two tables and six variables at $0200-$0256; $0257 is the kit's `gk_moff`: $A5 once S has turned the music off, which a chain's second module goes by) |
| $0259-$02BC | KERNAL variables, kept for the program's start: a tune may write $0281-$02A5 (one HVSC tune in fifty does, mostly the screen's page), so with one that does they load again after it, 37 bytes as a cold start leaves them; the same for one that writes any of $B0-$C7: $B2-$C0, 15 bytes as a `LOAD` from tape leaves them |
| $02BD-$03FA | stage 1 (only until the core runs), but for its last 7 bytes, $02F9-$02FF: the exit's ioinit and RESTORE release (`s1ioi`), kept to the end |
| $0334-$0373 | exit code (copied there at the end) |
| $0400-$07FC | core (in the default screen's memory; the module shows its own) |
| module's claim | Flappy-Load $E000-$FBFF, Crossy-Load $C8C0-$CFF5 and $E000-$FFF1, a tune in SlopLoad's player at $C000 (the demos: to $CA87) |
| $FFFA-$FFFF | interrupt vectors in RAM |

The program can use $0801-$FFF9: 250 disk blocks of 254 bytes. Bytes
inside the module's (and music's) claim go into blocks read after the
module has stopped. The motor is stopped while the player finishes; the
blocks after the stop have a 2-second pilot for the deck to get back up
to speed. A CD or MP3 player can't be stopped: `-nomotor` ends the
module as soon as the rest has loaded instead. It also puts $9800 pulses
of leader (15.2 seconds) between the KERNAL header and stage 1's block,
where the KERNAL writes $1500. The KERNAL stops the motor when it has
the header, prints FOUND and waits until $A1, the clock's middle byte,
is three on (its `adc #2` finds the carry set), so 512 to 768 jiffies,
8.5 to 12.8 seconds, unless a key of the STOP key's column is down; then
it starts the motor and listens after another 0.33 seconds, 870 pulses,
which is why `-leader` below that never loads (2000 is its least).
Measured in `tests/c64emu.py` with a player that runs on: $8000 pulses
don't load, $9000 do, on PAL, NTSC and a C128.

RESTORE is locked out from stage 1 to the program's start: stage 1
points the KERNAL's NMI vector ($0318) at an `rti` and enables cia2's
timer A interrupt, which it never reads; the timer runs from the first
edge (the quantum timer), so its first underflow pulls the NMI line low
and leaves it there. The core reads $DD0D three times a block (the gap's check,
section 5): the line goes up, timer A's next underflow, within a quantum,
pulls it down again, and the one NMI that makes goes to an `rti` (13
cycles, never at an edge: the next is 4 quanta away at the least). The 6510's NMI is edge-triggered, and the RESTORE
key shares that line, so a press makes no edge: no NMI can delay the
tape's interrupt. The exit stub calls `s1ioi` in place of the KERNAL's
ioinit: ioinit (the masks off, the timers stopped), then a read of
$DD0D, which clears the pending interrupt and frees the line for the
program. (TND's Loader Game Tape Master Kit 3 locked RESTORE out the
same way, with no release.)

**The screen at the end.** Three things could show for a frame or more
up to 1.0-rc26, each found or checked by `tests/exitcheck.py`, which looks
at every frame from the module's end to the program's first instruction:

- The core is in the default screen's memory, and the KERNAL's CINT sets
  the VIC up ($E5A0: the screen on) before it clears the screen, about a
  frame's work: the core showed as characters. The exit stub calls $E51B
  first, CINT past its VIC set-up, with the screen still off: it clears
  the page $0288 names. Then CINT, whose own clearing changes nothing
  that shows. ($E51B is the same in every C64 KERNAL VICE has, and in the
  C128's.) $0288 is set only at the reset, so 1.0-rc27's exit cleared
  whatever page a POKE had left in it, spaces over the program just
  loaded, and CINT before it always had: the stub calls $FD90 first, the
  end of RAMTAS, which sets the RAM's start and top ($0282 = 8) and $0288
  = 4 and is at the same place in all of them. The core has no byte left
  for it in its effects build (1,024 of 1,024).
- The VIC looks at the screen's on bit twice in a frame: on line 48 for
  the bad lines, and on line 51 to open the border. Turned on between the
  two, it shows a frame with no characters read, the byte at $3FFF all
  over: black bars. The stub waits for line 256 (bit 7 of $D011) before
  CINT.
- `gend` waits for line 256 too before the screen goes off after a
  module: `$0B` in $D011 also ends the bitmap mode, and in mid-picture the
  rest of that frame was drawn as characters. Most modules end where their
  frame does, below the picture; a tune with a time of its own can end one
  anywhere.

## 8. Module interface

A module is a PRG with this header at its load address:

```
+0  "PLG1"
+4  init    (word)   once; screen off, loader interrupt running
+6  frame   (word)   in a loop; one frame including its own wait for the
                     raster; return carry set to say "go on" (only
                     looked at once ld_state bit 7 is set)
+8  stop    (word)   once; silence the SID
+10 claim end (word) end of the memory it uses, run-time buffers included
+12 jitter    (byte) its worst edge timing jitter in cycles (tests/jitter.py)
+13 song      (byte) set by the tool: the song to play, $FF none
+14 CPU share (byte) the most of the CPU (%) the loader may take; 0: 35
+15           (byte) the show module: the picture's background colour
+16 music init (word) set by the tool; init takes A = byte 13
+18 music play (word)
+20 PAL period (word) raster lines between play calls, in 1/64 lines
+22 NTSC period (word)
+24 music kind (byte) 1 the built-in player (stop $C006, flags $C009),
                      2 a SID tune (all three voices; stop: clear the SID)
+25           (byte) the show module: the picture's VIC bank ($DD00 bits)
+26 blocks    (byte) set by the tool for a module: the program's size in disk
                      blocks (a PETSCII screen's counter counts them down)
+27 keeps     (byte) the module's: bit 0 the border to the loader (-showstripes),
                      1 effects on voice 3, 2 -wait, 3 -countdown
+28 options   (byte) set by the tool: bit 1 -wait (SPACE alone starts the
                      program), bit 3 -countdown (the status line counts
                      blocks); the show module: bit 0 -fade, 2 hires too
```

A module that plays music calls play once a tick (the other modules) or
every period's worth of raster lines (the show module), and copies the
words it needs at init: the header may be overwritten after.

Rules: run with $01 = $15 (I/O in, ROMs out) and never write $01. Never
`sei`, never touch CIA timers/interrupts or $FFFA-$FFFF, no raster
interrupts: poll $D012. No sprites. No decimal mode. Zero page $10-$8F
only. Read `ld_state` (bit 7 loaded, bit 6 tape error: tell the player
to rewind, bit 1 autorun, bit 0 NTSC) and `ld_progress`. Any instruction
can be delayed by the loader's interrupt (up to ~170 cycles), so
raster-timed writes need slack.

A module with music lists it in `modules/<name>/parts.json`; the tool loads
it first, as part of the module, and puts the chosen song in byte 13.

### The module standard

Every module behaves the same way, so a tape works the same whichever
module it carries and a new module drops in. The standard is written
for module authors in [MODULES.md](MODULES.md): the header
(`src/modhead.asm`), the shared kit (`src/modkit.asm`: status line,
start key, fire, music), when the program starts, the debug hooks, the
memory a module may use (including a second part), and the tests a
module passes. Flappy-Load, Crossy-Load, the minimal Template-Load
and PETSCII-Load (OZ GOLD is a screen in it) all keep it.

**The end: the music fades, in every module.** A game asks to end
through the kit (`startkey` at the load's end, `gk_done` at game over);
its frame's last call is `gk_exit`, which with music playing turns that
into the fade (`gk_fade` 1: the kit's `mplay` plays `fadekit.asm`'s
tick, which calls the tune's own play routine, `mplayr`) and returns
the carry set only when the fade is done (`fdone`), so the game plays
on for its 2.6 seconds. The loading screens drove the same fade
themselves and still do; the show module too. Each module includes
`fadekit.asm` where it has room, about 300 bytes and 84 of scratch:
Flappy-Load and Bounce-Load had none beside their code, so the fade is a
second part at $CE80 (below the module, past SlopLoad's player at
$C000), and Crossy-Load's low part starts $19B lower.

### Crossy-Load's frame

A vertical scroller with a status bar on top, and no interrupts to split
the screen with. The status rows (0-2) are shown with the normal fine
scroll 3 (bad lines at 51, 59, 67); rows 3 and 4 are blank, and the play
field's fine scroll f + 3 is written while the beam is in them, so that
row 5 on starts at line 91 + f.

A store to $D011 must never start a bad line in the middle of a line
(the "VSP" case: the rest of the screen shifts sideways, and some C64s
crash), make two bad lines in a row, or start a row early. The first
version read the raster line and stored when it was in a two-line
window, and missed the window in about one frame in 14 when the
loader's interrupt (up to 164 cycles) and a bad line fell between two
reads: that frame showed the play field unscrolled, a flicker. No
window is safe from that: an interrupt can always come between the read
and the store. So `split` doesn't decide once. From line 60 it reads
the line y and stores, over and over:

| line read | value stored | |
|---|---|---|
| below 85 | 3 | as the status rows have it: rows 3 and 4 start at 75 and 83 |
| 85 to 84 + f | (y - 1) & 7 | the line just passed: the next line it matches is 8 on |
| 85 + f on | f + 3 | then it returns |

Any store may still be in force up to 6 lines after its read (two
interrupts and a bad line between a read and the next store). At every
line, every value that may be in force agrees on whether that line is a
bad line, so no store starts one mid-line, and row 5 starts at 91 + f
whatever the delays. `tests/splitmodel.py` checks this for every f and
every line the loop may start on, against a model of the VIC's rows;
with 7 lines of delay it fails, as it must. The loop must start by line
85; the work before it in the frame (colour rows to line 58, background
rows started before line 12) ends by about line 81, and the music plays
after it. `tests/crossyprof.py` counts frames where it starts too late
(none in 1,500 frames each on PAL, NTSC, a C128, speed 13 and with a
SID tune, the play field scrolling all the time), and
`tests/splitlook.py` compares the emulator's own picture of each frame
with the one the screen memory gives.
The same write sets the 24-row border, so the bottom of the play field
ends cleanly at line 247 for every scroll; the vertical blank puts 25
rows back for the status.

The colours are black, white ($D022) and red-brown ($D023) everywhere,
plus one colour per lane from colour RAM (green grass, blue river, a
colour per road, white rails that flash red). Lanes are two rows high;
a lane's bottom-row characters are its top-row ones + 10.

A car, a log or a train is a left end, a run of identical middle cells
and a right end, over the lane's ground. A car's or a log's end is two
multicolour pixels wide (outer, inner): a log's rounded, ringed cut end;
a car's bonnet with its light below the cabin, and a wheel. Pre-shifted
to the four multicolour positions that is L0-L3, R0-R3 and two more
cells: LX (the cell after L3, holding the inner column) and RX (the
last cell at shift 1). An end's inner column has the middle's top half,
so LX and RX need characters for the bottom row only: 22 per kind.
A move of one pixel still rewrites at most three cells, and only at the
ends of each object. Trains move a whole cell a tick. The first version
had one-pixel ends (20 characters per kind): flat bars, cars and logs
hard to tell apart; the four characters came from the status bar,
which now fills 2 pixels a step (`gk_barhalf`).

**Scrolling a whole row** needs every row moved down one. The other
screen buffer is the one on show a row lower: its rows are copied from
it two at a time (`copyrow`, about 20 lines a pair with the loader busy),
the cells under the hen's block from the 9 she keeps under her, in the
vertical blank's spare time and at the end of each frame; every change
to the rows on show is written to it too, a row lower, so the copy stays
right. (They were drawn from the lane tables a row at a time, 25-60
lines each. With the hen hopping and steering, the camera waited 2-4
frames at every row for the buffer: the scroll stuttered. A new world is
still drawn from the lane tables.) When the camera reaches fine scroll 7
and the other buffer is ready, the step gets a frame of its own: that
frame's tick is held (on NTSC it counts as the sixth, so the game is no
slower there), and it makes the new lane, draws the row coming in at the
top of the other buffer and places the hen in it (`camstep`). The
vertical blank after it switches buffers. Chasing the hen, the camera
asks for the step in the tick it reaches 7; asked a tick later, the
field stood still a frame at every row. Creeping, it waits for the next
creep's step as it always has: asked at once, it crept 8 pixels in 7
steps, a seventh faster, and caught a walking hen sooner
(`tests/crossywalk.py` found it). If the other buffer isn't ready, the
camera waits. Where the step itself ends late (past line 185, NTSC 160:
a tune with a long play call, the loader busy), the switch and the hen
are left for the next frame (`bready` 3: the row is drawn, not shown
yet). In 600 frames of hopping and steering on PAL, the field
stands still in 3% of the frames the camera chases her (27% before), on
a C128 9%, and on NTSC little more than its held sixth.

Colour RAM can't be double-buffered, so the rows whose colour changes
are rewritten from the top down, each before the beam reaches it in the
first frame of the new buffer. A row written as the beam crosses it shows
its old colour on a few lines, for one frame. Each row needs about 7
lines (up to 19 with the loader busy), and on the screen the beam gains
on a row being written. So the rows start early: from the camera's step,
a row is rewritten as soon as the beam has passed it in the frame still
on show (`colrows`, called while the game waits for the vertical blank,
up to line 240). The vertical blank then does more, up to line 58. The
rest come after the split, ahead of the beam.

The step had first been made in the tick, after the hen's move, with the
new lane and the top row drawn in the next vertical blank. With the hen
hopping nonstop and the program loading at speed 0, that tick's frame ran
into the next frame's top. The next frame's blank then started late, and
the lane and row took most of it (about 63 lines on NTSC), so the colour
rows started behind the beam and never caught up: a few lines of a lane
in its neighbour's colour, for one frame, in about one row scroll in 15.
With the step in a frame of its own, `tests/crossyprof.py` finds no
colour row late in 2,400 frames of nonstop hopping on PAL and 3,600 on
NTSC.

**A frame that runs late.** The scroll glitch a user saw on PAL was not a
drawing error. It was frames whose work ran past the next frame's top.
That next frame got no vertical blank work and no split, so it showed
with the split's last value: the play field 8 px off, for one frame. With
the hen hopping nonstop the old build did that 50 times in 600 frames on
PAL and 78 on NTSC (`tests/framecap.py`, which looks at the emulator's
own picture each frame). Now:

- The game knows when it is late. `$D012` = 251 is set once, and the
  split clears the VIC's raster latch (`$D019` = 1). From then on `beam`
  reads 255 once line 251 has passed, even after the line count has gone
  back to 0. No interrupt is used: `$D01A` stays 0.
- A tick that would start past line 205 (NTSC 185) is held, as NTSC's
  sixth is. The game loses a 50th of a second; the picture stays right.
  (It was line 150, NTSC 115. A tune whose play call takes 2,000 cycles
  or more, the loader busy at speed 5, then held nearly every tick: the
  game ran at a sixth of its speed on NTSC, and with 3,600 cycles on PAL
  it all but stood still. What made the later line safe is the next
  points' work: whatever a late tick has no time for is owed, and the
  next frame does it instead of a tick.)
- `lanedraw` starts no lane past line 150 (NTSC 130); in a held frame,
  180. A rail lane whose warning flash only changes colour waits a tick
  when time is short.
- The hidden buffer's work (`bgtail`) stops when `beam` says the frame is
  over. `lanevb` gives way to it while the buffer isn't ready.
- The hen's block waits when it would start past line 205 (NTSC 185):
  with her render it can take 100 lines. She is then a frame behind, as
  she already is when a lane is redrawn under her. The block is owed
  (`hlate`): if the next frame is late as well (past line 150, NTSC 130),
  it draws her in place of a tick, and the frame after has a tick again.
- The status line, last in the frame, draws the bar's next cell at any
  time (up to 20 lines). A tape error's text and the whole line after it
  take up to 80, so they start before line 251 (NTSC 222) or wait for a
  later frame: up to 18 frames, a third of a second, with the slowest
  tunes. Drawn regardless, they ended as low as line 58 of the next
  picture.
- In the hen's own lane, a character is kept from her nine cells by its
  column (`putc`). It read each cell and looked for her characters
  there, twice as slow: with her on one of four logs and a program of
  zeros, the lane took 96 lines, and NTSC's blank has room for 82 before
  the split. Now 79.
- A point draws its three digits, not the whole top row, and a new best
  score is drawn at GAME OVER, when nothing moves: both were 25 lines or
  more on top of a tick that may be one of the longest.
- On NTSC a train whose turn comes past line 231 is owed too (`tlate`),
  and drawn by the next frame before any tick: a train takes up to 57
  lines, and two trains' work after a slow play call ended on line 58 of
  the next picture. A train is drawn as its two ends, a cell further each
  tick, so a draw simply left out would leave cells of it behind.
- A frame whose work ends in the next frame's top border (before line 41)
  does that frame's vertical blank work at once, rather than missing it.

In 4,800 frames of nonstop hopping on PAL and 2,400 on NTSC, no frame is
missed and the field never moves the wrong way, and none in normal play.

**Drawing a lane while the beam is away from it**: lanes that moved are
redrawn before the beam reaches them or after it has passed, never while
it is on them, so each frame shows every lane whole. Railways go first
(their trains move a cell a tick). A train used to be drawn at once when
the frame was short of time, wherever the beam was; with the hen hopping
and steering that tore it now and then, its top row from one tick and
its bottom row from the next, or a cell half drawn. It now waits for the
beam to pass like any lane (40 lines at most), and no frame is missed
for it. `tests/crosstear.py` checks every row the beam draws against
memory as it was before and after the frame's changes. Then the rest from both ends: the
bottom ones while the beam is well above them, the top ones once it has
passed. After line 150 no more lanes start; the rest catch up next tick.
A lane behind by more than a pixel catches up by up to 3 pixels at once,
redrawing the three cells at each end of every object (a whole cell's
step would leave its old tail). Lanes off the screen are kept drawn
where they are, so one coming in at the top appears in the right place.

**The hen** is drawn into 9 characters like Flappy-Load's bird. A lane
redraw that falls on her block doesn't overwrite her: the new character
goes into the 9 she keeps under her, which go back when she moves on.

**Memory.** The character set is 128 characters at $E000, so the two
screens fit in the half of its 2 KB the VIC never reads glyphs from
($E400 and $E800); code and tables from $EC00. A second part, loaded
with it, holds the status line, sound, keys, the camera and the row
copy at $CAEA. Setting up runs once, from screen a's rows 6-24
(`boot.asm`, at $E500): nothing writes there until it is done (it draws
the play field in buffer b), and its last step (`inidone`) clears them.
That made the room for the row copy; `tools/build.py` checks it ends
before the screen's last 24 bytes, which hold tables. 4 bytes are spare
at the top, none in the second part.
Characters 125-127 are never shown: they hold the hen's state on show
(`hshown`), the road speeds and `putv`'s addresses, with 1 byte spare.

**Rules of the world.** The lanes move (`lanemove`) only in the title
and in play: when the hen dies everything stops where it is, through the
game over (no `lanedraw` then, and no `lanevb` catching a lane up).
Lanes get a random direction, but a river lane takes its lane number's
parity: two rivers side by side (a run of water is one or two lanes)
always go opposite ways. Going the same way at speeds alike, their logs
kept the same offset for good, and a pair whose logs never overlapped
couldn't be crossed. `tests/crossyrules.py` checks both.

The hop is held back while the hen is near the top of the play field
(her block must stay below row 5), and the camera follows her there at a
pixel a tick. `tests/crossycheck.py` compares the screen with the lane
tables as the game plays; `tests/crossyprof.py` times the frame.

**Walking.** Joystick left and right move the hen a multicolour pixel a
tick, on the ground or in the air (`henmove`, before the collisions, so
a car or the river is checked where she now is), from `playlo` to
`walkhi`: columns 2-37, clear of the edge trees (a log can still carry
her to `playhi`). A walking hen is redrawn every tick, and that ate the
spare time the hidden buffer is drawn in: with her walking while
hopping nonstop, the scroll stood at fine scroll 7 waiting for the
buffer for up to 46 frames. So while the camera waits for it in play,
the tick is held (NTSC: as its sixth) and the frame's time goes to the
buffer: the longest pause was then 3-4 frames (with the buffer copied,
see above, 2-3 and rare), and the field moves in as many frames as
without walking. (The hold found an old fault: the
buffer's drawing waited for 16 lanes made (`lgen`), a new world's rule,
and `lgen` counts to 256 and starts again, so after 256 lanes it stood
still until the ticks made more. Held ticks make none: the game froze
248 hops in, the program loaded but never started. The rule is now the
build's alone.) `tests/crossywalk.py` walks her with the
monitor's joystick; `tests/framecap.py --walk` captures frames while she
walks and hops.

**Keeping every lane drawn.** A road or river lane is redrawn only while
the beam is clear of it, and the tick's `lanedraw` runs after the split
(from about line 105-150 with the loader busy) and stops at line 150. A
lane the beam was near all that time waited for the next tick, and with
the timing the same every tick the same middle lanes waited for good;
`drawlane` also returned early unless the lane had moved on that very
tick, so a slow lane that missed its turn was never caught up. Their cars
and logs stood still on screen while the hen met them where they really
were (a user's real C64, Battle Royale loading). Now:

- `drawlane` catches a lane up whenever it is drawn behind, one step of
  up to 3 px a call (so a call stays under about 75 lines). A 3 px step
  redraws the three cells at each end of every object, and the cell one
  in from its right end: a step right into the next cell leaves the old
  end piece there (`crossycheck.py` found it).
- `lanevb` draws the lanes furthest behind in the vertical blank while
  the beam is below the picture (each started between lines 200 and 290,
  so it is done before the split; a lane of four objects by line 277: 29
  lines an object have been measured, loading a program of zeros, and
  ones started by line 280 ended as late as 87). NTSC's blank is too short to look for
  them first, so the tick picks the first one (`lanepick`, kept in
  `vbpick`) and the blank starts drawing at once. There, a draw moves a
  lane one pixel (`vb1`: about 3 cells an object, at most 63 lines) and
  starts by line 255: a 3-pixel step redraws 7 cells an object and took
  up to 97 lines with the loader busy, which ran past the next frame's
  split now and then (1 to 4 skipped splits in 800 frames of nonstop
  scrolling with a SID tune playing, `tests/crossyprof.py`).
- The hen's collisions use where the lanes are drawn, so a lane drawn
  late is never an unfair death.
- The play field is rows 5-20, eight lanes (`lastrow`); rows 21-24 stay
  blank. Drawing all ten in time was the trouble, and the user allowed
  the cut. The camera starts four rows further down (`cutrows`), so the
  start lanes keep their places on screen, and every write to a row that
  isn't there goes to a 40-byte buffer at $0200 (with `rowcol` and
  `ldrawn` and seven variables after it, to $0258, all but $0257, the
  kit's: the room the code needed).

`tests/lanelag.py` measures how far each lane on show is drawn behind:
at most 4 px on PAL in normal play (5 now and then; 5 to 9 with a tune of
2,000 cycles a call), and 11-28 px with the hen hopping
forward nonstop (the screen scrolling every tick; it varies from run to
run), 17-26 px on a C128. On NTSC, whose frame has the least time, up to
23 px in normal play and 32-53 px hopping nonstop, a lane staying behind for seconds at a time (before:
128 px on PAL, one lane frozen for 412 ticks). The held ticks and lane
budgets that keep every frame whole cost this. With the hidden buffer
copied rather than drawn (above), the frame has more time for the lanes:
hopping nonstop, 4 px on PAL and 26 on NTSC in a 600-tick run. On NTSC under the heaviest
load the game also runs slower, by the held ticks. No frame's
split is skipped, also with tunes of up to 3,695 cycles a call on NTSC
(`crossyprof.py`, `splitlook.py`), and `crossycheck.py` finds the screen
as the lanes say.

### The show module

`modules/show/` covers the shows with no module file of their own (a
picture given as `-module`, with music or without, and a tune alone): about 1.8 KB, placed by the tool, which fills in the
song (byte 13) and the picture's background colour (byte 15, $FF for
none). A Koala picture is three parts loaded before it starts, with the
screen off (or, made to, it draws in: below): the screen to $CC00, the bitmap to $E000 and the colours
straight into colour RAM at $D800 (a block the tool doesn't mark as
stores under I/O, so the core writes it with I/O in). `init` puts VIC
bank 3 on ($D018 $38, multicolour bitmap) in the vertical blank and
starts the song; `frame` waits for a new frame, steps the music (5 in 6
on NTSC), keeps the border black (red on a tape error; with music alone,
lightening as it loads) and says "go on" as soon as the program is in.

With a picture the screen is on, so the tool treats it like any other
module: the jitter in byte 12 (48) is added to the margin and the
shortest pulse is 208 cycles. Music alone keeps the screen off:
screen-off speeds, with the CPU share in byte 14 (85%) leaving the music
its time.

Since 2026-11-06 it has grown (about 1.6 KB, 1.7 claimed with the fade's
scratch), with features borrowed from Tape Master Pro, each a header
byte the tool sets:

- **+28, the ending and hires.** Bit 2: a hires picture ($D016 $08, no
  colour RAM part). Bit 1 (`-wait`): once loaded, `prompt` draws PRESS
  SPACE OR FIRE across row 24: the row's 320 bitmap bytes cleared, each
  letter's eight bytes read from the character ROM ($01 with I/O and the
  ROMs out but the character ROM, interrupts off: the tape is stopped)
  and each pixel doubled (a multicolour pair 11 is colour RAM's colour),
  starting at line 251 so the row changes whole (it takes about 220
  lines: done by line 160 of the next frame on PAL, 206 on NTSC, before
  row 24's 243); then a fresh press of SPACE or fire on port 2
  (`kheld`, `kup`: one held before the prompt doesn't count; `kdbg` for
  tests). Bit 0 (`-fade`): `tick` calls the kit's `fade` instead of the
  play routine, after the key if there is one, and `ending` returns
  carry only when it has set `exitreq`.
- **+29 to +75, the loading sprites.** $D015, positions, $D010,
  multicolour, expansion, $D025/$D026, the lines they cover, and a flash
  table (up to 32 colours, frames a step), all as the tool works them
  out; their bytes at the picture's bank + $3F40 (pointers $FD, $FE: the
  192 bytes after the bitmap, free in every bank). The pointers
  themselves (screen + $3F8, $3F9: bank + $0FF8) are in the screen's
  part, which is 1,024 bytes with sprites and 1,000 without
  (`slopload.py`'s `SPRITE_TAIL`, PICTURE-LM's `sptail`): the tools'
  claims come from the parts, so a program's bytes there load after the
  show. Until 0.15.1 they were in no claim, and a program that covered
  them wrote over them while the picture showed. `sprinit` still writes
  them, for a module made before. `sprchk`, called from
  the waits for a line or a frame, counts frames and writes the next
  colour only when the beam is outside the sprites' lines, and never
  when there is one colour (a store to a colour register each frame makes
  the 8565's grey dots).
- **+76, colours to copy.** A module file (PICTURE-LM's, `tools/
  picturelm.py`'s) can't load a part into colour RAM: its parts load
  into RAM. So the Koala picture's colours sit in the module's memory
  and `colcopy` puts them into colour RAM before the screen goes on.
- **+27 bit 6 and +28 bit 6, the picture drawn in** (2026-11-13, the
  user: "the bitmap memory to write to is first cleared with 0 ... loads
  up the picture's colour RAM, then afterwards loads up the video RAM
  ... During loading of the bitmap it draws across the screen ... Loads
  main game afterwards"; then "only ever intended to be an option").
  +27 bit 6 is its maker's choice (`-drawin`, PICTURE-LM's line 9); the
  tools set +28 bit 6 when such a picture is the first module, and order
  its blocks so
  (`slopload.py`'s `draw_split`, SlopLoad 64's `drawq`, `dpart`, `drawn`,
  `c64model.plan`): its code, a `.lm`'s colours (in the module's memory),
  the sprites and a tune first, the last of them with `f_gameready`;
  then colour RAM (the PC's own pictures: a block straight into $D800),
  the screen (bank + $0C00-$0FE7, to $0FFF with sprites: their
  pointers come again with it, the same) and the bitmap (bank +
  $2000-$3F3F),
  coded as the program's blocks while a module runs (the screen is on:
  its jitter, its share); then the program. `init` clears the bitmap
  (`pclear`, `pzero`: 31 pages and 64 bytes, about 40,000 cycles, before
  the screen goes on) and a hires picture's screen RAM (its 0 bits'
  colours) too, never the sprite pointers at screen + $3F8. With the
  bitmap 0, a multicolour picture's colour RAM and screen RAM show
  nothing as they load; the bitmap then appears byte by byte as the core
  stores it, a character row at a time down the screen. SlopLoad 64 cuts
  at fixed places ($CC00, $D000, $E000, $FF40: bank 3, as PICTURE-LM
  makes every picture) and adds the pieces it kept back last, the last
  kept first (screen, then bitmap). A tune starts with the module, so
  there is no music-first player for it. The cost: the picture's 9-10 KB
  at the screen-on pace, about 6 s more at speed 0 than loaded whole.
- **SlopLoad 64's copy stops at `drawcode`.** Everything only a picture
  uses (`colcopy`, `sprinit`, the `-wait` prompt and `kheld`, `pclear`,
  `pzero`) sits after the variables, from `drawcode` to `codeend`.
  SlopLoad 64's own show module (a tune alone, or the music first's
  player) never has a picture, so it keeps only the bytes before
  `drawcode` (1,204 of 1,773; 197 address bytes to move of 260, under
  `prshow`'s 255) and claims the whole module as before (the fade's
  scratch past `codeend` stays where it is). Only `init`'s picture
  branch and `ending`'s `-wait` path call past it. `c64model.show_module`
  does the same.

The core's `-cycle` is the core's, not the module's: three bytes at
`cycle` in `b_data`, on the page crossing (the interrupt's worst path),
`BNE` past themselves when off (3 cycles: 167 of the 168 the shortest
pulse allows) and `INC $D020` when on (the tool adds 3 cycles to the
shortest pulse). It runs whatever the phase, so with a module or show it
needs the border to be the loader's all through (`-showstripes`).

### Novaload's screech in PETSCII-Load

Novaload (as on Spy Hunter's Kixx tape) sets SID voice 1 to a sawtooth
($D404 $21) with sustain 15 ($D406 $F0), frequency low $F0 and the
volume at 15, and in its byte loop stores each byte it loads into
memory and into $D401 as well (`STA ($A5),Y : STA $D401`): the pitch
jumps with the data. SlopLoad's core stores a byte through a
self-modified `STA $FFFF` whose place differs between the cores
($0615-$061C), so a module can't watch it there; and the core has no
bytes to spare for a store of its own (nor should every tape's tune
lose voice 1 to it). What every core does keep, in the same zero page,
is the block's running sum (`ld_chk`, $07, for the check byte) and the
bytes left (`ld_cnt`, $08): when `ld_cnt` has moved since the module
last looked, `ld_chk` less the value it last saw and 1 is the byte just
stored (two at once if it looked too late: their sum). PETSCII-Load's frame
spends most of its time in two waits, for the vertical blank and for
the scroller's split lines, so `screech` is called in their loops: 18
cycles when off, about 40 when a byte came, many times a byte (one
arrives every 1,500-2,500 cycles). Measured in VICE: 99% of the bytes
exactly, PAL, NTSC and a C128; the split still lands in its rows. In a
pilot or a header the last pitch holds, as Novaload's does; once
`ld_state` bit 7 is set the gate goes off, and `stop` sets the volume
to 0. The module's settings byte (+35) has bit 2 for it (`petscii.py
-screech`, PETSCII-LM's line 8). It owns the SID: `init` doesn't start a
tune, and stops one already playing (+28 bit 4: the music first's or a
chain's) with the kit's `mstop`; the PC tool then cues a tune to a
second module (`-musicstart second`).

### Chains: two modules on one tape

`-module A -then B` (2026-11-06): A runs while B's parts load, then B
while the program loads. The user's case was a PETSCII screen with a
scroller and counter while a picture loads, then the picture. The
loader core didn't change; the core has 2 to 23 bytes free in its four
pages, too few for anything (none in its effects build since 1.0-rc28).

- **The switch is a module to the core.** The tool assembles
  `src/chain.asm` (112 bytes then; 136 at $0378 since it copies a staged
  screen: "A module that moves", below) for A and B's entry points and
  loads it with A's parts. The tape buffer is free once the core runs:
  stage 1's header part ran there, and the core's exit stub, copied to
  $0334-$0373, goes there only after the modules have stopped. The
  core's `pt_init` is A's init, `pt_frame` and `pt_stop` the switch's.
- **The signal is a block flag.** The core ORs every good block's flags
  into `ld_ev`, and bit 2 was spare: B's last block carries `f_chain`
  ($04). The switch's frame tests it each frame and calls A's frame
  until it is set. Then it writes B's frame into the core's `pt_frame`,
  so from the next frame the core calls B directly and the switch isn't
  run again. It writes the program's step into `pt_step` and 0 into
  `ld_progress`; the program's first block comes 0.08 s later with its
  own progress byte. In the vertical blank it makes the screen black and
  puts the sprite registers and `$D016` back to the KERNAL's values. It
  calls B's init, then B's frame. (Black by `$D011` = `$7B`, extended
  colour and bitmap mode together, since 1.0-rc28: up to then the screen
  went off, and with `-showstripes` the loader's lines, which a screen
  that is off lets show all over, crossed the window for the one to five
  frames of B's init. A module's init leaves `$D011` alone for the same
  reason, and has no sprite on yet.) Its `stop` is B's, or A's if the program is in before
  the switch (it never is: the tool refuses a chain where none of the
  program loads while B runs).
- **Progress.** While A runs, the core's step is B's parts' (`pt_step`
  for 512 bytes fewer than they are) and their blocks' progress bytes
  are scaled to match, so `ld_progress` is full ($FF, the core's cap)
  for the last two pages. A's header +26 is B's blocks, and PETSCII-Load
  shows 000 at $FF. Without that its counter would end at 001: blocks −
  ⌊blocks × 255 / 256⌋ is 1 for any number of blocks, and the 000 it
  shows once the program is in never comes for A. In a 48-block picture
  000 shows for about 45 frames.
- **The tune.** One tune for both. Its fields go into both headers, and
  B gets +28 bit 4: the kit's `sidinit` leaves the SID as it is and
  `musicgo` sets `musicon` without the tune's init; the show module
  skips its `sidclr` and init the same way. Measured (`tests/
  chaincheck.py`): the tune's init runs once; B's first play call comes
  a frame after the screen goes off for a picture, and three for
  Flappy-Load, whose init draws its screens.
- **Memory.** B loads while A runs: they can't overlap, and the tune
  must miss both (`SS.game_ok` against each, the tune placed clear of
  both). To 0.17.0 a PETSCII screen for a chain was a second build at
  $A000 (`petscii.py -chain`, PETSCII-LM's line 8); now either module
  moves a VIC bank down where they would overlap ("A module that moves",
  below). The program's live blocks come
  after the switch, so only B's claims and the tune's push its bytes to
  after the module; A's memory is the program's once B runs.
- **Speeds.** B's blocks load at A's margin (A's jitter) and A's share
  of the CPU; the program's at B's.
- **The switch's addresses in a table.** Its six (A's frame and stop,
  B's init, frame and stop, the program's step) are 12 bytes at its end,
  used through `jmp ()`, so a copy can be filled in without assembling:
  SlopLoad 64's payload carries it (`pl_sw`) and patches those bytes.
- **SlopLoad 64** chains too. Its module lives in the 12 KB under the
  I/O and the KERNAL, and a PETSCII screen with a picture is about
  16 KB, so it never holds B. Line 4 reads B with the same `ldgame` as A
  (A's 45 bytes of fields set aside with `gswap` and put back), keeps
  B's fields, its first 32 bytes and its claims, and leaves the high pool
  to be read again for A. When the tape is written, B's blocks come from
  B's file (a block's source 3: `readb`, channel 5), as the program's
  blocks come from the program's file. The motor is stopped while each
  block is read, so the disk has the time. The header bytes the tape
  needs (+4 to +31: B's, moved if it moved) are written over its first
  block as it is read.
  B's blocks are in its file's order, at A's jitter and share (the block's
  set byte's bit 1 picks `mdjit+1` and `mdshr+1`), and the program's at
  B's. To stay small it treats A's memory as the program's after-the-
  module memory too (the PC tool loads those bytes while B runs).
  `tools/c64model.py` (`then=`) is the reference, and SlopLoad 64's tapes
  match it byte for byte, to a cassette, a .tap and from an REU.
- **Room for it: SlopLoad 64's messages packed.** SlopLoad 64 had about
  700 bytes before its music pool ($8D00 on, 17 pages) would pass $9FFF;
  the chain took about 1,500. Its 2.6 KB of messages now go through a
  table of 64 pieces chosen at the build (`tools/c64words.py`: greedy, by
  the bytes each saves, pieces of 2 to 14 characters, two halves of
  under 256 bytes). In a packed text the bytes $C0-$FF (unused: no text
  has capitals) are pieces, and `print`'s character routine (`prch`,
  `c64/words.asm`) prints them. That freed 855 bytes. A text is packed
  only when everything that uses it prints it: a label used at an
  offset (`tx_with+2`, an empty string at its end), read a byte at a time
  or given to `setnam` is left as it is, and the build checks each
  packed text decodes to its source. The other C64 tools set
  `prch = chrout`. 91 bytes were left; when pictures became modules
  (PICTURE-LM's, on line 3) SlopLoad 64's own picture reading and its
  bank search went, and about 1,240 are left (the second module's own
  line, 4, took some back).
- **PETSCII-LM** writes A at $A000 when its line 8 says so: the two
  builds differ in 149 bytes, all addresses' high bytes $40 apart, so it
  flips them (EOR $40) in its copy around the writing; the table is
  `tools/c64build.py`'s, from the two builds.

### The music first: a stage before the module

Asked to "play music first before anything else loads" and that "when
music is playing, it should continue playing throughout the load" (the
user, 2026-11-13), the tools make it the default with a tune and a
module. The core had no room for a player of its own (core_fx fills its
1,024 bytes), but it calls the module through vectors, as a chain's
switch shows, so a stage can go first without touching it:

- **The stage is the show module** (the tune alone's), placed clear of
  the tune and the modules, its parts the boot's last: the tune, then
  it, the screen off. The core starts it as its module (pt_init, frame,
  stop); it plays the tune, its pacing by raster lines as always.
- **The module's parts load while it plays**, at the boot's speed and
  the tune's CPU share (SlopLoad 64: block set 5).
- **The hand-over** is the stage's: when `ld_seq` (good blocks) reaches
  its header's +78, it copies the module's frame, stop and progress step
  (+81 to +86) to the core's vectors, which sit side by side in the same
  order, zeroes the progress, then jumps to the module's init (+79),
  whose `rts` goes back to the core. (It used to call it and go on to
  the module's frame: but the program can load over the show module once
  that has handed over, and with an init of a fifth of a second it had.) No new block flag: `f_chain` stays the switch's,
  so a chain after the stage works unchanged (the stage hands over to
  the switch's frame).
- **The module plays the tune on**: +28 bit 4, as a chain's second.
  Its init drew for 2-4 frames with no play call, a stumble the user
  would hear; the kit's `gk_keep` (in long init loops) plays the tune at
  each new frame meanwhile, `gk_kend` (init's last call) lines the next
  call up a frame on, and `gk_exit` bridges to the module's own first.
  Measured: play calls 0.27-1.31 frames apart on PAL through the
  hand-over and a chain's switch.
- **SlopLoad 64** builds the stage in its high pool at $F800, beside
  module A's parts (from $D000), so it needs A's file under 10 KB: every
  demo module, not a picture module (which plays the tune itself, after
  its picture). Its mkcore gives the stage the core's vectors and keeps
  the module's in the stage's header. 22 bytes were left.

### SID tunes

Tunes written for two or three SID chips are refused (the header says
so, or the tune keeps writing above $D41F as it plays: on one chip those
writes land on its mirrors). An init that clears $D400-$D47F through the
mirrors is fine. Workspace a tune writes as it plays may be in
$0200-$03FF, which stage 1 has finished with by then.

`tools/sidstrip.py` (also run by `-sid`) runs the chosen song in
`tests/sim6502.py`, with plausible answers for the raster, oscillator 3
and the CIA timers, for 15,000 frames (5 minutes). Stores the loader can't allow ($00/$01,
the VIC, colour RAM, the CIAs, $DE00-$DFFF, $0400-$07FF, the CPU
vectors) become `NOP #imm` (plus `NOP` for three-byte ones): no memory
read, so a dummy read of a CIA's interrupt register can't take the
tape's interrupt. An `SEI` becomes a `NOP`: the tape's edges come by
interrupts, and a tune that has them off as an edge comes loses it. So
does an absolute read of `$DC0D` or a mirror of it (`NOP #imm` and
`NOP`): it clears the register, and the edge that came just before with
it. The same goes for `$DD0D`, where the core finds that the tape was
stopped (section 5). The undocumented three-byte `NOP`s (`$0C`, `$1C` ...)
read their operand's address, and count as reads. The patched tune is then run in full and looked at like the first
run (with the `SEI` out, a tune that looks at the interrupt flag goes
another way), and must write exactly the same to the SID, frame by frame.

Refused, in either run: interrupts off all the same (by `PLP` or `RTI`);
decimal mode at any time (the core's interrupt adds without a `CLD`,
which would be two cycles an edge; none of 5,167 HVSC tunes uses it); a
read of `$DC0D` or `$DD0D` that can't be patched (indexed, its page-crossing dummy
read too, through a pointer, or in code the tune built); `TXS` to
anywhere but the stack the call was given (an interrupt puts three bytes
at the stack pointer, wherever it is: a tune that reads its data by `PLA`
loses some; two of the 5,167 do). A call ends only by the `RTS` it is
owed: a jump to `$FFFE`, where the simulator's return goes, is code
outside the tune. Last, a tune that read the I/O as it played plays on
with the I/O hidden, as in the fade-out (`fadekit.asm`'s `fsid`). What it
reads there is the memory under it, the program's own data: every byte in
turn, a call each, the same all over, then again with the address's low
byte added (1,024 calls at most). One that waits for the raster or a timer
never comes back there, and the program would never start: 0 and $FF alone
(to 1.0-rc25) passed one that waits while the raster is on line $55, and
it hung on a program with $55 there. What else it does there counts as in
the runs before: refused for the same, and the memory it writes is
claimed as its own. A store to the loader's last bytes that only came with
the I/O hidden went unseen to 1.0-rc25.

A tune is tried as it is called: X and Y 0, A the song (0 for play), Z
and N from A, C clear, interrupts on. The kit and the show module call it
so. About one HVSC tune in 150 goes by what it finds there (mostly X at
init), and to 1.0-rc22 those found what the module had left.

Zero page and workspace are taken from
the patched run. A last look: 3,000 calls again with the memory round
the tune at random. If the SID's bytes differ, the tune reads memory it
never sets, and the tool says so. A CIA-timed tune's timer latch (or the KERNAL's
$4025) gives its rate; the period between calls is kept in 1/64 raster
lines for PAL and NTSC, so the show module calls it at the right line
and a PAL tune keeps its tempo on NTSC (five calls in six frames). The
next call's place is a sum of 16 bits, a frame being 19,968 of the
65,536: a period of more than about 2.3 frames (under 22 calls a second)
can carry out of it, and the frame taken off then puts it right (a carry
that was dropped up to 1.0-rc27: 16 calls a second came out as 20 on PAL
and 71 on NTSC).

`tools/sidreloc.py` traces which bytes are high bytes of addresses inside
the tune: absolute operands (and operands the tune writes itself, back to
the immediate or table byte they came from), the high byte of zero-page
pointers (through loads, stores, transfers, the stack, and arithmetic,
where the input that looks like an address in the tune is the one
followed), and addresses pushed for an RTS. A move by whole pages adds
to those bytes; the moved tune, alone at its new place, must write the
same to the SID as the original, for 5 minutes of play. Code the run
never reaches is found too: from every branch, JMP and JSR it ran, the
ways not taken are decoded until they end, and their absolute operands
inside the tune move as well (a way that runs into a byte that starts
no instruction is taken for data and left alone). The SlopLoad tune has
a branch that first runs about 110 seconds in: moved by the trace alone
(then one minute), it jumped back to its old address in the middle of
Battle Royale's code. In another sample of 200 HVSC tunes (187 PSID),
159 move with and without the static pass, and in 149 of them it moves
code that a minute of play never ran. Of 200 random HVSC tunes, 166 move
(90% of the 184 PSID ones; the rest are RSID); the 17 the trace can't
follow play only where they are.

The tool then chooses the tune's place, the picture's VIC bank and the
show module's address together: clear of the loader, I/O and each other,
with the least of the program under them.


### A module that moves

The user's rule (2026-11-20): "once written", a module can "easily be
used as first or second in a chain", and the mastering tools do the
relocation. Every demo module was built for VIC bank 3, so any two of
them overlapped; a PETSCII screen had its own second build at $A000 for
a chain's first, and OZ GOLD (which needs $BC00 for the ROM font, as a
PETSCII screen does) couldn't be second after a game at all.

- **One move: a VIC bank down.** A module runs in bank 3 or, moved, in
  bank 2, $4000 lower. Nothing else moves: a part below $C000 (a screen
  at $BC00 shown with the ROM font, which the VIC sees only in banks 0
  and 2, a font of its own at $B000) stays. So a moved module's bytes
  differ from the built ones only in the high bytes of its own
  addresses, by $40: one list of byte places is the whole relocation,
  with no list of low bytes or of differences.
- **Found by building twice.** Each module's source names its bank's
  base `mb` and writes every address of its own from it. `tools/build.py`
  assembles it with `mb = $c000` and `$8000` and compares; any byte
  that differs by other than $40 stops the build. That found the
  addresses the sources still wrote as numbers ($C400, $E000 in the
  games' screens and tables): all of them were changed to `mb+...`.
  The VIC's bank comes from the module's own address at run time
  (`gk_bank`, in `modinit.asm`, `init`'s only: Crossy-Load's low part
  had no room for it in the kit).
- **The list in the file.** A block after the parts, at address $0000
  (no part can be there), so old readers that stop at the last part
  aren't confused by it and a module without one still reads: per
  part, a byte for each gap (1-254; 255 for 254 with no byte moved; 0
  ends the part), then the header's bank bytes (the show module's +25,
  $DD00's bits: one more a bank down). 73 to 598 bytes for the demo
  modules. +27 bit 7 says it is there.
- **The tools' choice**, the same in all three (`slopload.py`'s
  `chain_fit`, `c64model.py`'s, SlopLoad 64's `chfit`): no move if they
  don't overlap; else the first, if moving it clears them; else the
  second; else refused. Moving the first first keeps the common case (a
  loading screen, then a game or a picture) the same as the old $A000
  PETSCII build. Their claims a bank down follow a rule (each claim at
  $C000 or above $4000 lower, $FFFF or the top $C000), not the moved
  header, so SlopLoad 64 can decide without A in its pool; `build.py`
  checks that each module's header claim moves the same way.
- **Tested by running it moved.** `tests/movecheck.py` masters a chain
  with the module moved whether or not it must be (the PC tool's
  `SLOPLOAD_MOVE` hook), plays it in VICE with a joystick that wanders,
  and stops on any read or write of $C000-$CFFF or $E000-$FFF9 by code
  at $8000-$BFFF: a missed address. All ten demo modules (eight `.lm`,
  a PETSCII screen, a picture) and Hello-Load pass, first and second.
- **SlopLoad 64: A in the pool, B as it is read.** A moved is relocated
  in its pool (`gmove`: the bytes, then the part headers' addresses,
  then parsed again). B moved can't be: B is read from its file block
  by block as the tape is written (above), into a block buffer, while
  the pool holds A. So at line 4 B's relocations are copied out of its
  file's image (by way of $A000) to the pool after A's file, and
  `readb`'s byte reader (`rdbr`) takes $40 off each byte the list names
  as it comes off the disk, a cursor through the list kept with the
  file's place. A's file and B's list must fit the pool together, and
  the music first's show module sits above them ($F800), so it needs
  them under 10 KB.
- **Room: 920 bytes in a program with 274 to spare.** The code is
  about 900 bytes. It came from data moved out of the program into
  memory nothing used: the claim and placement lists after a prepared
  tune's relocations at $C700 (those packed as gaps, a byte each, in
  530 bytes of its 1,024, `mgaps`: a tune's offsets are in order), the
  chain's saved fields after the KERNAL header at $CFC2, a dozen
  variables in the tape buffer's spare bytes ($0334-$033B, $03EE-$03F8,
  SlopLoad 64 writing tapes with its own code), the show module's
  relocations packed as gaps (394 bytes to 198), and the tune's title
  and workspace list; all made 0 at the start. That left 2 bytes.
- **More room: the KERNAL file's repeats.** The KERNAL writes each of
  its two blocks twice, the second copy's nine countdown bytes $09-$01
  where the first's are $89-$81; the data and its check byte are the
  same. A byte is 20 symbols, 4 to a buffer byte, the first skipped, so
  only the first 45 buffer bytes of a copy depend on the countdown.
  Each repeat is now made whole at $A000 (free when the tape is begun),
  its first 45 bytes kept, and written as two sections: those, then the
  first copy's from byte 45 on. The pulses are the same (every C64 case
  matches the model's tape byte for byte); the buffers are 1,297 bytes
  smaller, two sections more (93 of the list's 96 at most).
- **Two screens at $BC00: the second staged** (the user, 2026-11-20:
  "if chaining one petscii to another petscii, the overwriting on the
  screen should only happen once the second module has loaded"). The
  bank move leaves a module's parts below $C000 where they are: a
  screen shown with the C64's font must stay in bank 2, and moving it
  within the bank would mean relocating its address in the code and in
  `$D018` too. So after the other choices fail, where only the second's
  parts below $C000 (not its main part) are in the first's memory, the
  span of them in whole pages loads at the highest free page (claimed
  as the second's, so the tune and the program keep out) and the switch
  copies it into place, between the screen going off and the second's
  init: 24 bytes more in `src/chain.asm`, which moved from $0380 to
  $0378 to fit (136 bytes, to $03FF). SlopLoad 64 patches the three
  bytes (pages, from, to) as it does the switch's vectors; its blocks
  for those parts get the staging place's page. Last in the order, so
  every pair that chained before chains the same way.
- **A file longer than the pool.** A picture's module is 12,080 bytes;
  with its 268 bytes of relocations it passed SlopLoad 64's 12,282.
  Rather than drop pictures' lists, `fload` reads a module to the pool's
  end and the parser takes a list cut short as none: such a module
  loads as before and doesn't move (the other one does). The model has
  the same rule (`HP_MAX`). That left a picture's partner with nowhere
  for its list (the picture's file fills the pool), and a picture drawn
  in before a PETSCII screen, which 0.17.0 could chain, was refused: so
  where the list doesn't fit after the first's file it goes to a buffer
  of its own, 512 bytes below $A000 (`blbuf`, past the music pool:
  `BL_MAX` in the model), enough for every demo module's list but
  Crossy-Load's (610).

### OZ GOLD as a PETSCII screen

OZ GOLD was the first loading screen: a module of its own code (5.6
KB), written before PETSCII-Load, with its screen as a second part at
$BC00, its own counter, TAPE ERROR and PRESS SPACE on a row of the
screen, and its medley built in. PETSCII-Load then made the same thing
general, and the two kept apart only by history. The user, 2026-11-20:
OZ GOLD "is in itself supposed to be a PETSCII-LM", then "rebuild OZGOLD
so that it conforms as a PETSCII-LM".

- **Its source is a screen and one option.** `mkscreen.py` writes
  `ozgold.pet` (the design, byte for byte the old one but for the
  counter's placeholder digits) and `ozgold.opt` holds `-counter 24,24`.
  `tools/build.py` makes PETSCII-Load with them (`build_screens`: any
  `modules/NAME/NAME.pet` without a `NAME.asm`), after the assembled
  modules, since it needs PETSCII-Load built.
- **The same files as before**: `ozgold.lm`, and `ozgold.prg` with its
  screen's part and parts file, so nothing that names them changed. Its
  labels for the tests are PETSCII-Load's.
- **What went with the code.** The medley is no longer in the module:
  it is `music/build/ozgold.sid`, chosen like any tune (the modules
  brought no music of their own already, but for this one). A tape
  error shows in the border (red), as on any PETSCII screen, not as
  words on row 21, and `-wait` holds at 000 with no PRESS SPACE.
- **Checked as a PETSCII screen**: `tests/petsciicheck.py --module
  build/modules/ozgold.lm` (the old `ozgoldcheck.py` is gone, its
  cut-off check now in `petsciicheck.py`), and `tests/petsciilm.py`
  makes it on the C64 from the disk's `ozgold.pet` and compares it with
  the build's, byte for byte.

### A module from any assembler: PRG-LM

The user, 2026-11-20: "is it possible for someone to use a C64 without
a PC to assemble a loader module", "just assemble using CBM Prg Studio?
or any of the C64 assemblers? if they need extra code, can that be
printed out so that they can add it to their own creations?"

A module never needed SlopLoad's build to be assembled: it calls
nothing of the loader's and includes nothing (Hello-Load is one file).
What the build added was the file: the part's length after its address,
and the relocations, found by assembling twice. On a PC the mastering
tool took a module's `.prg` already; on a C64 nothing made a `.lm`.

- **A converter, not a change to SlopLoad 64.** SlopLoad 64 could have
  been taught to read a `.prg` (it has 234 bytes spare), but a `.prg`
  can't carry relocations, so a module made that way could never move,
  and the reader is used in the pool, in the second's stream and in
  the model. A separate program touches none of it.
- **Two builds compared, as `tools/build.py` does.** Writing a
  relocation list by hand is 73 gap bytes for Hello-Load. Any
  assembler can assemble twice with one line changed, so
  `tools/prglm.py` and PRG-LM take both programs and apply the build's
  own checks (every difference $40, a part below $C000 the same, the
  claim moving with it). `tests/prglmtest.py` holds them to the build's
  `.lm` for every demo module.
- **PRG-LM is BASIC, so it can be printed.** It is 105 lines of 80
  characters or fewer, typed in as listed; `LMGUIDE.md` prints it and a
  test keeps the print the same as `c64/prglm.bas`. The price is time:
  `GET#` a byte at a time, each part read twice (once to count and
  compare, once to copy: the length goes before the bytes), about four
  minutes for 2.6 KB on a 1541. A machine-code tool like the others
  would take seconds; it would not be a listing.
- **It asks the drive before it reads.** The first version read a file
  straight after opening it. With a name that isn't on the disk, about
  one run in 25 in VICE (a C64 or a C128, a true-drive 1541) the drive
  never took the bus and the KERNAL waited for it for ever (at $EDD6:
  no time limit there), the C64 dead until a reset. The full suite
  caught it on the C128. PRG-LM now opens the drive's command channel
  first, reads its answer after each OPEN ("62, FILE NOT FOUND") and
  never reads a file that didn't open; it closes the files before the
  command channels, since closing a command channel closes every file
  on its drive. 500 runs of the missing-file case since, none hung.
- **Its look.** Questions in the other tools' words (a default in
  brackets before the question mark, `$` for the disk's files, each
  file on a drive of its own, no row to column 40), but no numbered
  menu, and no version in its title: the printed listing then stays the
  same from release to release.
- **On the B side.** It is 18 blocks and the 1541 disk has 20 left,
  which the disk tests write into, so 0.19.0 had it on the 1581 disk
  only. It is now on a second 1541 disk with the other things a
  module's writer needs ("The B side", below).
- **The least module** (`LMGUIDE.md`) is the answer to "extra code":
  the header and three routines, 87 bytes, with no local labels so that
  it goes into any assembler. The test assembles it out of the guide's
  text and loads it four ways.

- **Tried with Turbo Macro Pro v1.2** (the user: "Yes, try it"; its
  disk from Style's own site, run only in VICE). What a listing in prg
  Studio's spelling needs there turned out to be more than `.byte` for
  `byte`: sums are worked out left to right (Hello-Load's `bitmap+3*320`
  must be `bitmap+(3*320)`), a line is one row of the screen (Hello-Load's
  address tables, five to a line, come out as "bad line" until split),
  `_` is C= and @, the assembler sits at $8000-$CFFF so the module is
  assembled to disk, and BASIC needs `NEW` before PRG-LM will load. The
  guide says each. `tests/tmproute.py` respells the two sources by
  those rules, has Turbo Macro Pro read them in as text files and
  assemble them, and compares: the same bytes as `tools/asm6502.py`, and
  PRG-LM's `.lm` the same as the build's. It is not in the suite (it
  needs the downloaded disk).

### The B side: NOTES, and what a module's writer needs

(As it was from 0.19.0 to 0.20.0. Since 0.21.0 the disks are sorted by
kind and have other names, `build/slopload64-tools.d64`, `-docs.d64` and
`-assets.d64`: section 18.)

The user, 2026-11-20, on PRG-LM being on the 1581 disk only: "I would
just make a second d64 with the development tools, including the demo.
Also maybe you could make a simple SEQ-file reader noter program that
contains instructions for the suite on the B side. You will probably
have to break the documents into SEQ files."

- **What is on it.** `build/slopload64-b.d64`: NOTES and its chapters,
  PRG-LM, `hello-load.lm` (the demo), and the two sources the guide
  goes through as text files spelt for Turbo Macro Pro (`least.s`,
  `hello.s`: `tools/tmpsrc.py`, the respelling `tests/tmproute.py` had
  Turbo Macro Pro assemble to the build's bytes). 578 of the side's 664
  blocks. The .d81 has both sides. The A side is as it was. (From
  0.21.0 the disks are by what is on them, not by side: section 18.)
- **Which documents.** The side holds about 160 KB and the documents
  are 460 KB, so: the manual's C64 part (SlopLoad 64 and every tool on
  the disks, and "Tape errors"), LMGUIDE.md and LMFORMAT.md, 121 KB as
  the C64 has them. Not the PC tool's part of the manual, MODULES.md
  (the kit's sources aren't on the disk), DESIGN.md or the release
  notes.
- **Made from the documents at every build** (`tools/c64docs.py`), not
  written apart, so they can't fall behind: a chapter for each heading
  (48), a line 39 columns at most so that none reaches column 40 and a
  page is a count of lines, each line starting with its colour. A
  table's row becomes its first cell with the others under it; a
  listing's comment goes on the line after its instruction. PRG-LM's
  listing is left out (80-column BASIC lines; the program is on the
  disk).
- **NOTES is machine code** (`c64/notes.asm`, 1.5 KB), where PRG-LM is
  BASIC: BASIC's `GET#` shows a page in half a minute. It prints a
  file's bytes as they come, with quote mode switched off after every
  one (a quotation mark in the text would otherwise turn the next
  line's colour into a reversed letter). It asks the drive whether a
  file opened before reading it, as PRG-LM learnt to. RETURN alone
  reads the next chapter, so the whole of it reads with one key.
- **The menu's look** is the other tools': a black border and
  background (the user, after 0.19.1: "can we make the programs on the
  Bside have black background and border like the other programs?";
  PRG-LM the same), the title with the version, the grey line, numbered
  choices, `WHICH [n]?`, no row to column 40.
  The list is in the upper case set as their menus are; a chapter is in
  the lower and upper case set, since it is prose.
- `tests/notescheck.py` reads four chapters through in VICE and holds
  every line on the screen to the file, on PAL, NTSC and a C128, and
  holds the disks to what the tools make.

### Chute-Load: what flies is characters, a hit is the VIC's

Asked for as "a simple parachute lander game loader module where the
player has to jump out of a plane and exactly on the target, catering to
changing wind and wind speeds while dodging birds".

- **One sprite, so the tape keeps its margin.** A jumper, a plane and
  five gulls as sprites would put two on a raster line whenever he
  passed a gull's lane: 64 cycles of jitter, the most the tools allow,
  and 16 cycles of a real deck's margin gone at speed 0. With the jumper
  alone a sprite it is 56, as Squeeze-Load and Rubble-Load.
- **What flies moves with nothing redrawn.** The plane, the gulls and
  the clouds only ever move along a row, so each is characters: 12
  multicolour pixels by 8 lines in four cells, and each 2-pixel step
  (four to a cell) of each heading and frame is a set of glyphs of its
  own. That is 9 pictures of 16 cells; `mkdata.py` keeps glyphs that
  come out alike once (a blank cell is the space), 128 in all, which is
  why the module has all 256 characters where the other games have 128.
  The tick works out each one's column and its place in a table of
  codes; the vertical blank writes four codes where it moved. Redrawing
  glyphs each frame, as Squeeze-Load does for its girders, would have
  cost a few hundred cycles a lane in NTSC's short blank; this costs
  about a hundred, and rows are written from the top down, ahead of the
  beam (the work is over by line 281 on PAL: the beam reaches the
  plane's row at 67).
- **A hit is a touch on screen.** Boxes round a gull and a canopy hit
  where nothing touches, which the user ruled out for an enemy's hits in
  another game ("hit by bullets that would otherwise whizz past me"). So
  the game reads the VIC's sprite-to-background collision register,
  `$D01F`, once each vertical blank (reading clears it; no interrupt is
  enabled). The VIC counts the multicolour pairs 10 and 11 as foreground
  and 00 and 01 as background, so a gull is drawn in 10 and 11 only and
  a cloud in 01 only: he flies through clouds and into gulls. Nothing
  else he can overlap is foreground: falling free only his body shows,
  below the plane's row, and the canopy opens 12 lines under it; his
  feet stop on the line above the ground; the windsock is outside the
  pixels he keeps to. The touch is seen a frame after it shows and the
  tumble a frame after that, so the player sees it before it counts.
- **Landing to the pixel.** His feet's middle is 11.5 pixels from the
  sprite's left edge and the pad's 3.5 into its middle cell, so the
  distance between them is a whole number: 1 or less is the 4-pixel
  mark, 11 or less the middle three cells, 19 or less all five. A score
  is the cell the eye sees his feet on.
- **The wind.** Seven settings (three each way and calm). Each step is
  2/16 of a pixel a tick and the stick 4/16, so the stick holds two
  steps of wind and loses to the third: at full wind the jump has to be
  made upwind, and sinking (the stick down, 20/16 of a line a tick
  against 8/16) trades time in the wind for less of a look at the gulls.
  The stick up brakes to 4/16: a way to wait above a gull's lane, at the
  price of more drift.
  It changes by a step at a time, more often on later levels.
- **The test's model.** `tests/chutecheck.py` has the rules again in
  Python and checks every tick of the jumper's against them, with the
  stick and the wind as the module had them. A gull's hit can't be
  modelled from the tables, so it is checked against the picture: a
  frame that shows his sprite's pixels on a gull's is a tumble within
  three frames, and a tumble has such a frame in the three before it.

### Pages: instructions to read while it loads

The user had not thought of a "noter-loader" and wanted one, with a tool
to make it.

- **In PETSCII-Load, not a module of its own.** A page of instructions
  wants the C64's own lower and upper case font, which the VIC sees only
  in banks 0 and 2: the screen at $BC00, as PETSCII-Load has it. So
  pages are a fourth thing PETSCII-Load can do (the flags' bit 3), and
  everything a PETSCII screen already has comes with them: the counter,
  the endings, the chain's staging of a screen at $BC00, the tools.
- **A page is a screen, not a text.** The module stores codes and
  colours and knows nothing of words, so a picture can be a page. The
  tools turn text into screens (`.txt`: wrapped, headings; `.seq`: a C64
  text file taken a line a row), and only the `.seq`'s rules have to be
  the same on a C64.
- **Packed a row at a time.** A page raw is 2,000 bytes; text packs to
  about 400. Tokens stop at the end of a row's codes and of its colours,
  so the module can unpack one row, stop, and go on later, which the
  drawing needs.
- **Drawn behind the beam.** There is one colour memory, so a page
  can't be built aside and switched in. Each row is written only with
  the beam clear of it: not in the row, and not within 60 lines above
  it. The first two rows are written in the vertical blank, then the
  beam overtakes the writer and the rest follow it down, a few each
  frame. A row is begun only up to line 179, so it is done before the
  next vertical blank and the music's tick is never late.
- **What was left out.** Not with a scroller (its split is timed, and a
  page being drawn would have to work round it) nor a font of its own
  (cut to the characters shown: every page would have to be counted
  in). Both could come later.

### Mix-Load: a desk for any tune, with no change to a player

The idea was Thalamus's Mix-E-Load, where the player remixes the
loading tune. The first plan needed each tune's writes to the sound chip
sent through a copy the desk could alter, which only some tunes allow.
What was built needs nothing from the tune:

- **The desk owns four registers.** `$D415`-`$D418`: the filter's
  cutoff, its resonance and which voices go through it, its kind and the
  volume. SlopLoad's own player writes them once, as a song starts.
  Another tune may write them every step, so the desk writes its own
  straight after the play call: for all but a few cycles a frame the
  chip holds the desk's.
- **Muting with the filter.** A voice sent to the filter while no
  filter kind is switched on makes no sound: the SID's own behaviour.
  So FLT at OFF is a mute for every voice routed to it, with no player
  to ask.
- **Voice 3 properly off**, where the player allows: SlopLoad's leaves
  voice 3 out when its flags say so (it is how a game gets a voice for
  effects). The desk sets that flag and closes the voice's gate.
- **Hands off until asked.** A tune that works its own filter would
  sound wrong the moment the module started. Nothing is written until
  the stick first moves.
- **What the tests found.** With a tune on the tape the stick read as
  held down from the first tick: the kit's scan for the S key had left a
  keyboard row selected in `$DC00`. And with no tune the module cleared
  a flag at $C009, where no player was. Both were caught by checks
  written for something else: the desk writing nothing before the stick
  moves, and a moved module reaching into its old bank.

### PAGES-LM, and a C side

- **A program of its own, not a line in PETSCII-LM.** PETSCII-LM has
  669 bytes left under its font buffer at $3800, and the first disk 14
  blocks. Pages needed a text reader, a packer and a list of files.
- **It builds on a module from the disk.** PETSCII-LM carries
  PETSCII-Load inside it (3.9 KB). PAGES-LM reads it from a file
  instead: any PETSCII screen's module will do (`PETSCII.LM`, or one
  PETSCII-LM made, so the screech can be chosen there). It keeps the
  code and the relocations and replaces the screen, the colours, the
  settings and the message. A byte after PETSCII-Load's settings ("P",
  +1044) says the module can show pages: an older one is refused, where
  it would have written a module that silently showed one page.
- **The same file as the PC's.** The text file's rules and the packing
  are simple enough to be written twice: a line a row, nothing wrapped;
  a run is three or more alike. `tests/pageslm.py` compares what it
  writes with `tools/petscii.py`'s.
- **A third side.** With DECK-CHECK on it the B side had 10 blocks
  free, the A side 14. Rather than drop a demo, what is new goes on a C
  side (`build/slopload64-c.d64`): PAGES-LM, the module it builds on, a
  text file to try and its module, and Chute-Load, which moved there
  from the B side to leave the notes room to grow. They grew: with 5
  blocks left DECK-CHECK moved to the C side as well (0.20.0), and the B
  side is the notes and what a module's writer needs. The .d81 has all
  three. (From 0.21.0 the three are a tools disk, a documents disk and
  an assets disk: section 18.)

### The time still to load

- **Seconds in the header, not a clock in the module.** A module could
  time the load itself and estimate what is left from the rate so far,
  with nothing from the tool. But such a count jumps about, and jumps up
  when the player stops the tape to play on. The tool knows the tape, so
  it says how long the part beside the module lasts (header +26, in
  place of the blocks; +28 bit 7), and the module shows that less the
  share loaded: the same sum as the blocks' count, with another number.
  It only ever goes down, and stops with the tape.
- **The header comes before what it measures.** The module is on the
  tape before the program, and the program's blocks get their coding as
  they are written. So `master()` runs itself first with no file to
  learn each phase's seconds, then again with them, and once more if a
  second changed (a chain's first counts the second's blocks, whose own
  header is among them).
- **By bytes, so not quite even.** The progress is the program's bytes
  loaded, and blocks differ in how many pulses a byte takes. Against the
  tape's own pulses the count is within 1.6 seconds at every block's
  start on the test tapes, and meets it at 0:00.
- **A byte.** 255 seconds at most. Beside a module the pulses are at
  their longest already (h = 124), and 63 KB of the worst data is about
  160 seconds, so a byte is enough; the tool says so if a load is ever
  longer. A word would have needed a 16-bit sum in every module's kit,
  and Crossy-Load and Flappy-Load had no room even for these 35 bytes
  where they were.
- **A screen's counter shows seconds, not 2:31.** A PETSCII screen's
  counter is three cells in the author's picture. The same three digits
  count seconds, with no change to PETSCII-Load or PETSCII-LM; the label
  beside them is the author's.
- **Not on SlopLoad 64 yet.** Writing a cassette a block at a time, it
  codes each block as it goes: the module's header is on the tape before
  the program's blocks are coded. It would have to read the program
  twice, as it does for a .tap file, or guess.

## 9. Real tapes, CD and MP3

VICE plays pulses with perfect timing, so any speed works there.

**A real deck** adds speed error (absorbed by the per-block pilot
measurement), wow (tracked), flutter (eats margin directly) and peak
shift (a pulse's neighbours move its edges). `-calibrate`, `-analyse`
and `-precomp` measure the last three on the user's deck and correct the
peak shift.

**Sound** (`tools/audio.py`): a CD, an MP3 player or a PC, through a
cassette adapter or a lead. Each pulse becomes one period of a square
wave, its falling edge at the pulse's start, box-filtered so an edge
keeps its time between samples. Read back, falling zero crossings with
hysteresis, interpolated between samples. Through LAME and back (a
63 KB program at speed 13), the worst edge moved:

| | worst edge error |
|---|---|
| WAV, 44.1 kHz | 3.8 cycles |
| MP3 320 kbit/s | 4.6 |
| MP3 256 | 4.7 |
| MP3 192 | 6.7 |
| MP3 160 | 11.5 |
| MP3 128 | 21 |
| MP3 96 | extra edges: unreadable |

The tool reads every .wav or .mp3 it writes back and refuses one that
moves an edge by half the block's margin or more. In VICE, through a
one-pole 12 kHz low-pass and 20 Hz high-pass for the player and adapter,
these load with a module running: CD and MP3 192 kbit/s at speed 13
(PAL, and the whole 250-block program with `-nomotor`), MP3 160 kbit/s
at speed 13 on NTSC, MP3 128 kbit/s at speed 5.

The polarity matters: inverted, every falling edge moves to mid-pulse
and nothing loads, not even the KERNAL part. `-invert` writes it the
other way round.

## 10. Tape sides

`slopload.py -tapeside` puts many programs on one tape: each is its own
SlopLoad file (KERNAL header and stage 1, core, blocks, trailer), built
by `master()` with `-show none` and checked by decoding it again, then
the files are put end to end. Each starts with the KERNAL's standard
10-second leader, which is also what a deck needs to come up to speed
when the next `LOAD` starts the motor, so nothing else goes between
them. With a side's length (`-tape C60`, `-side MM:SS`, less `-margin`),
each program goes on the first side with room for it: first-fit in the
given order, which keeps the order wherever the sides allow it and fills
each side about as well as any packing would for a handful of programs.
Slushload's `-mixtape` was the model (every .prg in a folder, alphabetical
or shuffled, its run length reported); the length limit and the sides
are SlopLoad's.

**No trailer between files.** A tape ends with 200 short pulses after its
last block (the last data pulse is only measured at the next edge). The
core stops the motor right after that block, so on a tape with another
file after it the next `LOAD` starts reading inside those pulses: 304
cycles at speed 0, shorter than any the KERNAL writes. Its tape interrupt
re-enables interrupts inside itself (`JMP $FF43` with a return address
pushed), and on such pulses it nested until an `RTI` took a return
address off a clobbered stack: in VICE, three of four second loads
crashed during SEARCHING, in the first program's data at $2528. Without
them, the next file's KERNAL leader ends the last pulse, and every load
passed. Tape sides and `tools/speedtest.py`'s tapes keep the trailer only
after their last file.

### The inlay (`tools/inlay.py`)

- **From the tape, not from a list.** The card's lists come from
  decoding the tapes it is given (`rom_decode` and `decode_turbo`, as
  `-info`), so a card can't disagree with its cassette, and a tape that
  doesn't decode gets no card. A side's programs are found four KERNAL
  blocks at a time; each one's turbo blocks are decoded up to the one
  flagged last, and the next program starts where that ends (a side has
  no trailer between programs), which gives each its start and its
  loading time to the pulse.
- **`-info` reads a damaged tape; the inlay and a side don't.** A dump
  of a real cassette has dropouts and seldom starts at the tape's first
  pulse, so its KERNAL blocks can't be counted off in fours: a block
  with a dropout decodes as two pieces, a late capture has lost one.
  `taplib.rom_files` groups them by what a KERNAL file is: blocks in
  the order header, its repeat, data, its repeat, each told by its sync
  countdown ($89 down or $09 down) and its length, whole only if its
  check and every byte's parity hold, with leader and nothing else
  between them. What isn't leader between two pieces is noise or a
  turbo part, and the count tells which: up to 2,000 pulses is noise,
  in a block or in the leader (leader being eight short pulses or more
  in a row, so a few bad ones in it don't count the rest); a turbo part
  has some 4,000 at the least, a one-byte program's, and
  `tests/mastercheck.py` holds it to one and a half times the noise
  allowed. A longer burst still joins the file where a piece of the
  block it hit is left: what it took and what is left can't come to
  more than the block, whose length is known (a header's 192 bytes, the
  loader's from its header), so a turbo part doesn't fit. 1.0-rc2
  allowed 256 pulses and split a file at any longer burst; 1.0-rc3
  allowed a header's length, 4,040, wherever a block was broken, more
  than the turbo part after a program of 450 bytes or less, and took
  the next program's damaged header for the small one's. A data block
  that isn't as long as its header says is left out, its check right or
  not: a header copy that lost two equal bytes passes its own. So a
  dropout or a burst costs a copy, not the program, and the listing
  says which. Counting in fours stays where a tape must be
  whole to be used (`tape_programs`: the inlay). A .tap's size field is
  not trusted either way: captures leave it wrong, and VICE takes the
  file's length too.
- **A picture of the page, and a PDF round it.** The pages are drawn as
  pictures with Pillow, which was here already, at 600 dots an inch, and
  the PDF is written by hand: each picture stored whole (deflated, not
  JPEG, which Pillow's own PDF writer would use and which smears pixel
  art) and placed at its real size in the page's middle. So the PNG and
  the PDF are the same dots, the card's measures are whole dots, and a
  C64 picture's pixels are each a whole number of them (4 at 600 dpi:
  54 mm of the front's 65). Ghostscript draws the PDF back dot for dot;
  the test checks that.
- **The inside is the mirror.** Its panels are the outside's mirrored
  across the sheet, and the card sits in the middle of the page, so the
  two faces line up printed back to back. The lists are on the back of
  the front: the flap is 16 mm wide and holds four lines.
- **Two fonts.** Titles are in the modules' own 8 x 8 font, each font
  pixel a whole number of dots (no smaller than 1.5 mm: a longer title
  is refused); small text is a TrueType font found on the computer,
  because that font has capitals and little punctuation, and falls back
  to it (missing characters shown as `?`, and said) when there is none.
- **The counter is an estimate, and optional.** A counter driven by the
  take-up reel reads k x (sqrt(r0^2 + v d t / pi) - r0) / d: the reel's
  turns for hub radius r0 (11 mm), tape speed v (47.6 mm/s) and
  thickness d (18, 12 or 9 micrometres by the cassette's length). One
  reading fixes k; more are fitted by least squares. Without a reading
  there is no column: a made-up scale would be worse than none.
- **No default publisher.** The card says who it is from only when told.

## 11. SlopLoad 64: the mastering tool on a C64

`c64/slopload64.asm` (with `writer.asm`, `coding.asm`, `plan.asm`,
`xmem.asm`, `io.asm`, `ui.asm`, `files.asm`, `setup.asm`, `math.asm`;
`tools/c64build.py` puts the loader, the show module and per-speed
tables into `payload.asm`). Two more programs share its disk and some
of its files: PETSCII-LM (`petsciilm.asm`, with `wfile.asm`) and SID-SLM
(`sidslm.asm`, with `sidread.asm`, `trial.asm` and `wfile.asm`). `tools/c64model.py` is the same tool in
Python, and `tests/c64tool.py` runs SlopLoad 64 in VICE, works its menu,
and compares its output with the model's, byte for byte (.tap) or edge
for edge (a cassette recording).

**The menu** (`ui.asm`) is drawn whole on a cleared screen each time:
the title, the machine (`machine.asm`: the CPU, PAL or NTSC from the
raster's last line, the expansion memory), lines 1-9 one a row. A
number clears the screen, writes that line's number and name at its
top and asks its questions under it; the menu is drawn again after
them (after "press any key", where something was said). Answers are read key by key with GETIN (`io.asm`'s
`readline`, with a cursor of its own and DEL): the KERNAL's screen
editor would read the whole screen line, and anything an earlier message
left on it came back as part of the answer. The name on tape is read by
`readname`, which keeps control keys (the tape's FOUND prints them: a
CLR and a colour before the name), and `prsafe` shows them as quote mode
does, reversed, so that drawing the menu doesn't act on them.

**Loading lines in a style** (the PC tool's `-stripes`) need
`core_stripes`, the core with a colour lookup in its interrupt. A second
core would cost 1 KB SlopLoad 64 doesn't have. It is the core with two
insertions (`lda stab,x` before the border's store; the 12-byte colour
table) and 101 bytes that differ by +3, +15 or -1 (addresses past an
insertion, an opcode). `tools/c64build.py` asserts that and writes the
pairs (gap, delta), 205 bytes copied to $C610 at the start; `plan.asm`'s
`corestr` moves coreb's two tails up, writes the lookup and adds the
deltas, `corestd` takes them off and moves the tails back. (The pairs
are packed a byte each, a 6-bit gap and a 2-bit delta code, and with the
styles' colour lists they are 181 bytes in the cassette buffer, $033C:
SlopLoad 64 never calls the KERNAL's tape routines, the only users of
it on the mastering machine. In case a cartridge or a wedge writes
there, `prepare` checks them against their bytes xored before a styled
tape.) `mkcore`
patches its fields in the core's own layout first (none of them is one
of the 101), so they move with it. With a module or a picture showing,
every pulse is then 212 cycles or more (`coding.asm`'s second row of
first h: 108, 72, 56).

**No stripes** (block, one colour) need `core_flat`, which has
the core's layout: its 33 differing bytes go in `payload.asm` as
(offset, xor) lists. `corefl` xors them into coreb and `corefd`, at the
start of every `mkcore`, xors them back, the same list both ways; so
that it can, `corefd` first puts `bflat` back as built (`ldx ld_seq`),
since one colour writes `ldx #colour` over it (`tests/c64modes.py`
makes the core in one mode after another and checks each). Stage 1
gets the PC tool's two patches.

**Colours and effect: two lines, one mode.** Line 7 picks the colours
(`opt_pal`: a style, rainbow to candy, or your own, `ownl`: a count and
1-12 colours, typed as `6,14,3` and parsed by `ownin`), line 8 the
effect (`opt_eff`, its number in the list: 0 none, 1 classic, 2 sloppy,
3-8 the other six of `slopload.py`'s FX, 9 block; sloppy, SlopLoad's
own stripes, is what it starts with).
`lnset` turns the two into the one mode the plan and the coder read
(`opt_lines`, with `opt_fcol`, `opt_fx`, `opt_fxb`), as
`c64model.lines_for()` does: none is `st_one` with the colours' first
(`stcol` of timer value 0: a style's, your own's, rainbow's black), so
a plain border needs no list of one colour, and no black palette (the
PC tool's `black` is left out of SlopLoad 64's styles, `c64model.STYLES`:
every use of it was rainbow with no effect, or rainbow under an
effect); sloppy draws a style's own number,
your own of one colour `st_one`, of more `st_own` (a
table style whose list is `ownl`: `stcol` reads it there instead of
from the cassette buffer); an effect starts from the colours' first
(rainbow's: 0, the PC tool's default); block is `st_block`. It also
switches the cycle off where it can't go (`cycok`: it goes with a plain
border, and with the effects it shows under, `fxcyc`: thin, eor and
line; the others change the border with every pulse), so the two
lines can be set in either order.

**The effect's 10 bytes.** `line` (`LDA #N : STA $D020 : LDA #B : STA
$D020`) needs two loads and two stores in the interrupt, where only A is
free: X holds the pulse's timer reading for the decoder, and Y is the
module's. So the slot where the core has `STX $D020` grew from 8 bytes
to 10, the 8-byte effects ending with `CMP #$00`; core_fx fills its
1,024 bytes to $07FF, and SlopLoad 64 makes it from the core by moving
the bytes past the effect up 7, not 5 (`cfxlong`). Each effect says
where its value goes (`fxval`: line's at its byte 1, and/ora/eor's at
4) and line where its border's colour goes too (`fxcof`, byte 6). Its
`-cycle` is a block's: stron, which every good block's end calls, has
its `LDA #colour : STA $D020` (5 bytes) made `INC` that byte : `CMP
#$00`, instead of the page crossing's `INC $D020`.

**Room.** The music pool's 17 pages must end by $9FFF, and the tool's
code and buffers come before it. The pool ends at $9DFF, two pages
short of that, with 28 bytes to spare before it moves up a page
(`tools/c64build.py` says both). What runs once at the start (`startup`:
the core to coreb, the patch to $033C, the NMI's rti, `detect`, and
`dibsum`, each byte's bit pairs summed, built in the page at $C600 that
the REU's sizing borrows first) sits after the payload, in what becomes
the buffers. The @ line (`adisk`, `dirshow`: the directory and the
command channel, through `dstat`'s) fitted in what that freed. So did
line 8's colours (`effsw`: each effect's run of colours from line 7's
first, `effn` a table of their lengths, sloppy's by `prswatch`, and,
ora, eor and line's by the value; `pcell` a cell, black a dark grey
check) when `detect` and its parts moved there too: `machdet.asm`,
split from `machine.asm`, after `startup` in SlopLoad 64 (about 440
bytes; the TAP writer and SID-SLM keep it after `machine.asm`).
Nothing the tool needs after its start may be there (from `bss`, the
core's place in the payload, on): the first tape fills those buffers.
From 0.14.0 to 0.15.2 the menu's title was (`tx_head`, made by the
build with the release's number and put last in `payload.asm`), in
what becomes the KERNAL header's second copy, `romh2`: once a tape had
been made the menu printed that block's pulses for its title, to the
next zero byte, control codes among them. `tools/c64build.py` puts it
before the core and stops the build if any label but the start's own
and the buffers' is at `bss` or after; `tests/c64tool.py` wants the
menu after every tape as it was before it.

**Drives.** Every file can be on a drive of its own. A drive's status
is read on its command channel, and closing that channel closes every
file open on the drive, so `dstat` (`io.asm`) opens a drive's once and
leaves it open: three files (13, 14, 15), each with its drive. A drive
asked again uses the one it has; a new drive takes one that is given
up, never the program's drive's nor the drive's a .tap is being written
on (`cmdkeep`, set by `tapopen` and cleared by `tapclose`). Three files
are open at once at most, a block at a time to a .tap: the program, the
.tap and a chain's second module. Until 0.15.1 there were two (15 for
the program's drive, 14 for "the other"): with those three on three
drives, the second module's status closed the .tap's drive's channel,
and the tape came out cut short with nothing said
(`tests/c64suite.py`: chain-three-drives). The module tools ask one
drive at a time; `wfile.asm`'s scratch sends its command on whichever
file `dstat` gave (`t6`).

**Modules, tunes and pictures from disk.** Nothing module- or tune-specific
is built in (the user's rule: others must be able to add their own). The
menu (`ui.asm`) reads a file when it is chosen (`files.asm`: a whole
file into memory, a drive's files listed by their ending):

| what | where it is kept |
|---|---|
| a module (`.lm`) | the RAM under the I/O and the KERNAL, $D000-$FFF9 (12 KB); read again if the show module was put over it |
| a tune's file (a `.slm`), as read | $A000 (then its bytes to the music pool; its relocations, if it has them, to $C700) |
| the tune | the music pool, 17 pages below $A000, at the same offset in its page as where it plays |
| the show module, moved to its place | made at $BC00, then to $F800 (past a picture in the high pool) |

`setup.asm`'s `prepare` turns the menu's choices into what goes on the
tape, as `c64model.setup()` does, rule for rule and in the same order:
the tune's checks (out of the loader's memory and I/O, its workspace
out of the loader's; its play routine in its bytes, its workspace or the
zero page it lists), beside a module its zero page, rate and longest
call, and its place (where it is, or for a `.slm` that can move the
highest page that works); for the tune alone, the show module's place
(the PC tool's `place_show` with no picture: the least of the program
under it), the module moved by its list of
address high bytes, and the loader's share from the tune's longest call
(integer arithmetic, so the model and the C64 agree to the byte). The
header bytes are patched in place: the module's in the high pool (its
music fields put back from the file's when the next tape has no music),
the show module's in its copy. The planner then takes the parts in tape
order (the tune, then the module's parts with the main one last, or the
show module for a tune alone) and the claims (24 ranges at most) that
decide which of the program loads while the show runs.

**A `.sid`'s trial run** (`trial.asm`, in SID-SLM; SlopLoad 64 itself
takes only `.slm` files; a PRG tune's too, read by `prghdr` from its load
address and called as SID-SLM's menu lines 3-6 say, its play times from
`sidstrip.py`'s `prg_rates` as tables `tools/c64build.py` writes into
`c64/slmgen.asm`): a 6502 emulated in 6502, with
the tune's memory virtual (its pages read where they sit in the music
pool, at $5B00 in SID-SLM, copied on a write; other RAM made on first write; I/O reads
answered as the PC's simulator does), so a tune at $1000 can run on top
of the program's own code. SID-SLM then writes the `.slm` (version 2,
the format `tools/sidstrip.py` writes) with what it found and no
relocations; `tests/sidslm.py` compares each with the PC's check of the
same 3,000 calls, field by field. It notes the zero page and workspace written,
the stores the loader can't allow (then taken out and the tune run
again: the same SID writes, or it is refused), calls outside the tune,
and the longest play call in real cycles, as `tools/sidstrip.py` does
on the PC. It is about 4.3 KB (dispatch and decode tables built in its
scratch at $A000-$BFFF each run), about 35 host cycles an emulated
one: 3,000 calls of the SlopLoad tune take 117 seconds on a C64.
`tests/trialtest.py` runs it in `tests/sim6502.py` and in VICE against
`sidstrip.strip()` (lockstep: every instruction's registers, flags and
clock compared) on the project's tunes, 30 from the HVSC and synthetic
ones for each refusal: the same results, but for two things it does
differently. It refuses the undocumented opcodes other than lax, sax and
most of the NOPs (the PC runs slo, dcp and the rest too; about one tune
in 400 uses any), and a store that hits both I/O and memory, or one whose
opcode the tune rewrites, is caught by the patched second run instead
(refused for playing differently, not for its own reason).
`tools/sidfile.py`'s simulator counts real cycles too (`play_clk`,
which is what `.slm` files hold since version 2); it used to count
instructions, about 3.4 times fewer.

**What it writes.** The PC tool's format; the coding chosen the same way
(`choose()` in the model): every pulse set from the block's least h up
to 124, m from 2 to 4, every pulse 208 cycles or more; 2 bits a pulse
with each bit pair's best key, or the prefix code with the key that gives
more 1 bits; the quickest first, and with a module running the first that
keeps the loader within the module's share of the CPU in every frame's
worth of tape (integer windows of 19,656 cycles). On the C64: `anablk`
counts the bit pairs and the bits, codes the block both ways to get each
one's length, and walks six lists (2 bits or prefix, m 2-4, each by h)
merged by length; the share check slides a window over the body's bytes
(2 bits) or pulses (prefix) with per-element tables of cycles and cost.

**Two layouts.**

| | written a block at a time | in one go |
|---|---|---|
| when | to a cassette, no expansion memory | a .tap file; a cassette from an REU or SuperRAM |
| pilot | 0.5 s (the motor restarting), 2.0 s after the module stops | 0.25 s for the first block, then 0.08 s (the PC tool's); 2.0 s after the module stops |
| after a block | a 0.1 s trailer (class 0 pulses of its set): the motor's stop falls after the data | the bridge, a byte $0F in its set; only the last block has a trailer |
| 63 KB, Crossy-Load, speed 0 | 188 s | 178 s (the PC tool: 171) |

**The writer** (`writer.asm`). CIA 2's timer A runs continuously; the
latch takes each half pulse. At each underflow the line on $01 bit 3
toggles: at a pulse's start the handler (`hcall`) gives the next pulse's
half, at its middle the latch takes it and the bookkeeping (`house`)
runs for the pulse just taken. Only the pulse's start edges are timed
(the read side measures start to start), so a handler may run past the
middle, but handler and bookkeeping together must end within the pulse.
The shortest pulse is 208 cycles (104 a half), which is why PMIN is 208.

The tape is a list of 8-byte sections: runs (a pilot and its sync, the
KERNAL's leaders: a count, a half, the last pulse's half) and dibits
(bytes, 2 bits a pulse, through a table of 4 halves; one switch to a
second table after a given number of bytes, for a header in set 4 and a
body in the block's set). Switching sections costs up to about 180
cycles, so a switch must happen during a long pulse: a run hands over in
its last pulse (a sync, 10h; or the KERNAL's L); a dibits section ends at
the tape's end, on the KERNAL's short pulses, or on the bridge, whose
third pulse (class 3) is where the switch to the next pilot happens.
Tables are made as needed, one per quantum and pulse set on the tape (64
at most), so a whole tape's sections can be listed at once.

**From expansion memory.** Each block is laid out (header, body, bridge)
and put in a stream: an REU stash checked with its verify, or SuperRAM
written a byte at a time with long addressing (`sta [xp],y`). Its
sections say "the stream's next n bytes" (type 3). Writing, an REU is
read a byte a DMA, the C64 address held (`$df0a` = $80): the next byte
is fetched half way through the one before, so taking it costs a load.
Every REU command is followed by an I/O read (`bit $d020`), which a
SuperCPU needs before the transfer happens. SuperRAM is the free area in
CMD's variables at `$d27c`-`$d27f`; an REU is sized by writing each of
16 banks' first bytes (their old contents put back).

**Accelerators** (`detect`, `fast`, `slow`). A SuperCPU (opcode $3a,
then `$d0bc` bit 7) runs at 20 MHz with every write mirrored; an
Ultimate whose `$d031` answers gets `$0f` there while coding; a C128
(`$d030` bit 0 follows writes) gets 2 MHz from a raster interrupt at
line 251 to one at line 44, the picture at 1 MHz. `slow` before every
disk access and before the tape: the serial bus fails at 2 MHz. A
SuperCPU can't drive the datasette (the tape lines are the 6510's own
port, which it replaces; VICE's SuperCPU has no tape port either), so it
writes .tap files only.

**Memory.** The tool and what it writes to tape (the loader's core and
stage 1, the show module) from $0801 (about 23 KB); its buffers after
them (the KERNAL file's symbols, a block of 4,300 bytes, the block
table), then the music pool (17 pages), below $A000; a tune's file as
read, the trial's scratch, or a block in the prefix code at $A000-$C0FF
under the BASIC ROM (switched out); the section list and the pulse
tables at $C100-$C5FF; the show module moved to $CB00; and the module
or the picture read from disk into the RAM under the I/O and the
KERNAL, $D000-$FFF9.

## 12. The TAP writer

`c64/tapwriter.asm`, on the SlopLoad 64 disk: any .tap to a cassette from
a C64 with an REU of 512 KB or more (`machine.asm` sizes it, up to 16 MB).
A tape needs a byte every few hundred cycles, and the KERNAL's serial bus
gives one every few thousand, so the whole file goes into the REU first,
a page at a time. On the way in, a version 1 long count that fits a byte
(under 2,044 cycles, which is every pulse of a `-hires` tape) becomes
that byte, rounded to 8 cycles; true pauses stay as 0 and three bytes. So
the REU never needs more than the file's size, and the writer's common
path is one byte a pulse.

**Writing.** CIA 2's timer A runs continuously; each pulse is two equal
halves, so the latch is written once a pulse. At a pulse's start (an
underflow) the write line goes high and the byte two pulses on is
fetched (one byte's REU DMA into a held address); at its middle the line
goes low and the next pulse's half goes into the latch from two
256-byte tables (4n - 1 for a byte n). That is about 35 cycles in each
half, so pulses down to about 100 cycles are written on time; SlopLoad's
shortest is 168. VICE records a pulse at each rise of the line, which is
where each pulse starts here.

A 0 (a long count, or a version 0 overflow, 2,048 cycles): the pulse
starts with a 512-cycle chunk while the three bytes are fetched and its
halves worked out (2,048 cycles at least; the low half c/2, or 32,768
from 131,072 on), then the rest of its high half in chunks of up to
32,768 cycles with the line left high, then its low half. A 3-second
pause is about 90 chunks.

## 13. PETSCII-ED

A PETSCII screen editor (`c64/petsciied.asm`, with the tools' shared
`io.asm`, `disk.asm` and `wfile.asm`; its title line `peted.asm`, made
by `tools/c64build.py`), for the `.pet` files PETSCII-LM takes.

**Memory.** The program from $0801 (6 KB), a `.pet` read into a buffer
after it first (2,000 bytes: a file that is refused leaves the screen
as it was), the font at $3800-$3FFF (`$D018` $1E in VIC bank 0, as
PETSCII-LM's), the screen's codes at $4000 and colours at $4400. The
build stops if the buffer reaches the font.

**The editor** draws the screen on the C64's own ($0400, colour RAM)
and takes it back when it goes to the menu or to the characters (F1),
so the menu and the 256 characters can use the screen between. Keys are
read with GETIN, never through the screen editor: the KERNAL's cursor
is off (`$CC` not 0) and C= with SHIFT doesn't change the case (`$0291`
$80; set back on quitting), and the cursor is the editor's own: the
cell's character reversed in the pen's colour, by turns with the cell
as it is, every 16 frames of the jiffy clock. Before any key is acted on
the cell is put back (`curoff`), so what is read back or written is
never the cursor. A key is one of the editor's (a table of 18 codes and
their actions), a colour key (CTRL or C= with 1-8, the sixteen codes
PETSCII-LM's colour editor knows), or a character ($20-$7F, $A0-$FF,
made a screen code as PETSCII-LM's `p2s` does, $80 added with reverse
on). The 256 characters fill rows 4-19, columns 12-27; the rest of the
screen is spaces in the background's colour, so nothing else shows
whatever the font's space is, and the one chosen blinks between its
colour and the background's. No text is drawn there: in a font of its
own it couldn't be read.

**Files.** A `.pet` is read as PETSCII-LM reads one (40 x 25, a case of
0 or 1, the colours' low four bits) and written as the PC's
`tools/petscii.py` reads one: 40, 25, border, background, case, the
codes, the colours. The drive asked for a file becomes the screen's (or
the font's) only once the file is read or written, so RETURN alone at
a name keeps both. A font is read as PETSCII-LM reads one, so the editor
shows what the module will.

## 14. The tests' emulator: the clock at a stop

The tests stop VICE at checkpoints through its binary monitor
(`tests/vicemon.py`), and some of them need the instruction that ran
last before a stop, or the emulated clock at its start: the frames
between two play calls, which store wrote the border. VICE gives both
only through its CPU history (the monitor's command $86), and VICE 3.10
has a fault there (`tests/vicefault.md`): the command never answers when
the history's write position is on the buffer's last entry, one position
in 50,701, and the emulator spins from then on. A test that asked at
every frame of a long load stalled in about one run in ten, and nothing
in the test said why: it looked like a machine too busy.

No form of the command is safe at that position, and a client can't read
the position. It can set it: any set of the resource `MonitorChisLines`
puts it at 0 (to the resource's own value, the entries are kept; to
another, they are cleared). So a test that will ask says so
(`TestVice(..., clock=True)`), and its runs are tracked:

- the buffer is made 1,000,001 entries (`RING`), cleared once;
- `run()` lets the machine go in legs of at most 60,000 of the
  computer's instructions (`LEG`, the monitor's command $71), the
  position set to 0 before each. A leg that runs out with no checkpoint
  hit isn't the caller's stop: the next leg follows. So at every stop
  the position is at most one leg's entries: its 60,000 and what the
  drives' CPUs ran meanwhile, which share the buffer. To reach the end
  they would have to run more than 15 instructions for each of the
  computer's through a whole leg; a 1541 and a 1581 together run at most
  1.5 a cycle, and the computer's instructions take 3 to 4 cycles:
  about 6. An REU's transfer is one instruction of up to 131,072 cycles
  (64 KB swapped): that many entries again with a 1581, still inside;
- setting the position loses VICE's own note of which entry is the
  newest until an instruction has run, and a stop can come before one
  has (a checkpoint on the very instruction a leg ended at). So the
  newest entry is read and kept before each set (the base), and an
  answer no newer than the base is the base;
- a checkpoint that stops a leg leaves the rest of its count pending in
  the monitor: a plain resume would stop by itself when it ran out.
  `resume()` and `reset()` cancel it (a leg of 0 instructions runs
  free); after them the position isn't known, the history is cleared at
  the next `run()`, and `last()` and `clock()` refuse in between;
- the history command gets 30 seconds of its own. If it ever goes
  unanswered the test stops there with the fault's name, where it used
  to wait out its whole timeout.

What the machine does is the same in legs as in one run: a leg's end is
a stop like any checkpoint's, between two instructions.
`tests/trackcheck.py` checks it on the KERNAL's interrupt at the READY
prompt: the clock from stop to stop is the timer's period with legs of
60,000 instructions, of 100 and of 7; the last instruction is the right
one with legs of 1, where every stop comes before anything has run in
its leg; and, in a second VICE with a buffer of 50,706 and no true
drive, legs of 50,704 answer and legs of 50,705 are caught as the fault.
A tracked run costs two or three more monitor commands a leg, about
0.6 ms each: a few percent of a long load. Tests that never ask (most of
them, and all of SlopLoad 64's suite) run as they always did, in one
plain resume.

## 15. DECK-CHECK: a deck measured on the C64

`c64/deckcheck.asm` (with `dcread.asm`, `dcshow.asm`, `dcblock.asm`; its
tables from `tools/deckgen.py`), on the tools disk. The PC measures a deck
from a dump of a calibration tape (`tools/realtape.py`); a C64 has only
its own interrupt on the cassette's read line to time pulses with, and a
megahertz to do the sums in. `tools/deckmodel.py` is the whole of it in
Python, in the same whole numbers, and the tests compare the two.

**The test tape** is realtape's calibration tape in its form (a pilot of
4h pulses, a 10h sync, a marker of 12 known pulses, 6,144 more, a
trailer), so `realtape.analyse` reads it too. Three things differ:

- **The sets** are SlopLoad 64's, 19 of them: its writer's shortest pulse
  is 208 cycles with the screen off too, so (52..68, 4), (72..100, 3) and
  (104..124, 2) are every set a speed of its can use. The PC's 26 include
  shorter ones it never writes, and lack four it does.
- **The known pulses** come from a 16-bit shift register (taps $B400)
  the C64 runs at its start, not from Python's generator.
- **Which set a section is** is said by the tape, not worked out from
  its speed: sets are 3.3% apart at the top, and a deck's wow moves a
  pilot more than half of that (the first version took the nearest
  quantum against the leader's speed, and put sections one set out on a
  modelled deck with 1.8% of wow). Each section ends on two pulses four
  times a pilot pulse long, which begin a new run of pilot pulses
  wherever the search is, and the pilot after them is 2,000 pulses and
  16 more for each set before it: the run's length at the sync is the
  set, give or take 7 pulses, checked against the m its marker fits.
  (Twice a pilot pulse was not enough: a new run's first bounds are a
  half either way of its first pulse, and the next pilot fitted them.)

**Timing a pulse.** CIA 2's timer A runs free from $FFFF; each edge's
interrupt reads it. Three things were learnt the hard way:

- **Two bytes of a running clock:** the high byte is read before the low
  one and after it; where the two differ, the low byte says which side
  of its wrap the stamp is. Counting the cycles between two reads and
  correcting when the low byte was under that count was one out at the
  boundary in VICE: one pulse in a few thousand came out 256 cycles
  long and the next 256 short, which restarts the pilot search.
- **Acknowledge first:** read at the interrupt's end, CIA 1's register
  also cleared an edge that had come meanwhile, and the paths that ran
  past a 208-cycle pilot pulse each lost a pulse, so the pilot's length
  came out short and named the wrong set.
- **The 6510 ends its instruction first** (and after a taken branch the
  next one too): an edge is stamped up to 6 cycles late, 9 at the worst
  seen, so a pulse is timed to within that. On a real deck's flutter it
  adds a fraction of a cycle to the worst pulse; on a perfect tape the
  margins read about 6 cycles under the quantum. It leans to the safe
  side.

**Two interrupts.** A pilot pulse every 208 cycles leaves the foreground
too little to judge each one, so `hpilot` does the pilot search itself
(126 cycles a pulse): the pulse against its bounds, a count, and every
32nd pulse a half block: at a block's middle it takes the bounds the
foreground made from the block before, at its end it leaves the clock's
stamp for the foreground, which makes the block's sum from two stamps
(no sum in the interrupt) and the next bounds from its mean. Bounds from
one pulse threw good pulses out on a deck with 3% of flutter; bounds
written by the foreground could be half written when a sync came. S, the
pilot's measure, is the last 16 blocks' sums: 1,024 pulses, as realtape
takes about the last 1,000. After the sync `hdata` (70 cycles) only puts
each edge's stamp into a queue of 256, and the foreground works a pulse
out in 205 cycles: its class and pair from a table a byte a pulse (four
classes packed in a byte cost 38 cycles a pulse to unpack, and the
quickest set has 364), how far it is from its place, the worst of each
kind, the square of its difference from the last pulse of the same pair.
The queue's most in the tests is 18. The first pulse after the sync goes
the same way, the sync taken as class 3 before it. (It was timed but not
judged up to 1.0-rc20, on the PC too: a deck that misread that one in
every set was told its top speed was safe.)

**What is measured, and how it differs from the PC's.** The margin is
realtape's, in whole cycles (a pulse's place rounded to a cycle). Wow is
the most and least of the 48 windows of 128 pulses (each window's time
is two stamps; the PC slides a window, which a slow wow reads the same).
Flutter is the root of half the mean squared difference between a pulse
and the last one of the same class after the same class: such a pair
shares the slow drift and the neighbour's shift that the PC takes out
with a moving mean and a table, and needs no second pass. On eleven
modelled decks the margins are within 2 cycles of the PC's, flutter
within 6%, and the speeds named the same or a set is within 3 cycles of
the rule's limit.

**The speed** is realtape's `safe_at`, cross-multiplied so that nothing
is divided (margin x h x 320 >= (20 x extra + 3h) x S), for the one
speed SlopLoad 64 has: its sets with the screen off (extra 8) and, with
a module, its sets with the jitter added as well.

**Checking a tape's blocks** is `src/core.asm`'s interrupt copied (its
pilot's measure, sync, both decoders with their speed vote, header and
check), with the store taken out and a line kept for each block. The
tape's first turbo block is the loader's own, which has no header: a
first block whose nine bytes are no header is taken as that, 4 pages.

**VICE's datasette** plays a tape +-0.5% off at 3 Hz by default
(`-dstapewobbleamp 0` stops it). The first read-back run measured
exactly that as wow, on a tape that had none.

**Watching a tape's pulses** (`dcwatch.asm`) is for a head's screw, and
the test tape is no use for that: a tape written and read on one deck
carries that head's tilt both ways, so a deck reads its own tapes best
wherever its head sits. The reference is a commercially duplicated
original, so the view knows nothing of what the pulses should be: of
each 128 it finds the commonest length (the fullest of 256 bins of 8
cycles, then the mean of the pulses within 40 of it) and shows how the
pulses lie about it, 2 cycles a column, with the spread of those in the
picture and the count of those outside. On a leader that is the tone;
on data, the commonest class. The screen has to be on, and a bad line
holds an edge's interrupt up by 40 cycles: a pulse is kept only if both
its edges were taken in the border (the raster at lines 252 to 48),
which is a third of them on PAL. The interrupt comes through the
KERNAL's vector (its 29 cycles are the same for every edge), the
foreground waits in short instructions and keeps nothing while it draws:
the pulses kept are within 4 cycles of the tape's.

**Not in it:** saving a cassette as a .tap: that is the TAP reader (section 16), which needs an REU.
**Room:** the A side has 14 blocks free and DECK-CHECK is 42; it was on
the B side until the notes there needed the room, then on the C side,
and since 0.21.0 on the tools disk.

## 16. An alignment section, a level loader, and the time on a C64

**The alignment section** (`-align`, `src/align.asm`). A deck can't show
its own head's tilt from a tape it wrote, but a tape can carry the means
to set any deck to itself, as some commercial tapes did. The chicken and
egg is the program: it has to load on the deck it is there to set. So it
is an ordinary SlopLoad program at speed -12, whose pulses are 248
cycles apart (the KERNAL's own are 144 to 160 apart), and the tape's
real program follows as a second tape with a KERNAL part of its own. A
second KERNAL part costs twenty seconds and buys the plainest hand-over
there is: the program leaves through BASIC's cold start with LOAD in the
keyboard buffer, and the second load is the one every tape has always
had.

*What the signal is.* A steady tone would say little: a tilted head
dulls it, but its edges stay where they are until it is gone. What a
tilt does to data is move each edge by what the pulses beside it are, so
the signal is data: the four lengths of the tape's tightest pulse set in
every order of three, 64 pulses, over and over. The tightest set is the
one with the shortest pulse (a tilt takes the treble first), not the
least h. The 64 are ordered so that any dozen in a row hold about as
many of each: the program keeps only pulses in the border, twenty at a
time, and with the lexicographic order of a de Bruijn sequence its four
peaks stood 48, 25, 28 and 27 high.

*What is measured.* The interrupt and the border rule are DECK-CHECK's
live view (section 15). The deck's speed has to come out, as the loader
takes it from a pilot, and a signal of data has no pilot: but edges
moved by their neighbours leave the sum of the pulses alone, so the sum
of the kept pulses against the sum of their places as the tape has them
scales the places, each picture from the one before. With fewer than
half the pulses within the picture the places go back to the tape's. An
NTSC machine counts 3.8% more cycles a pulse, taken in at the start
(1/32 + 1/128). The margin is (h - the worst pulse's distance from its
place) / h: what the loader's own thresholds, halfway between two
places, would have left. Moved by realtape's peak shift of 0.05 it shows
66 against the 70 that leaves; the 4 are the C64's own timing.

*The picture.* A cell a pulse was too slow to draw in one pass: 390
cells at 48 cycles took most of a frame, and the last rows were written
as the beam reached them. The picture is made in a buffer and copied to
the screen from line 190, ten lines of the beam's a row from the top, so
the beam is never in a row as it changes; the numbers follow at once.
The cassette's interrupt is off meanwhile. tests/aligncheck.py --beam
holds every changed cell to that.

*Leaving.* A LOAD typed while the signal still plays could put its
168-cycle pulses into the KERNAL's tape interrupt, which nests and
crashes on pulses shorter than its own (the lesson of the tape sides'
trailer). So the program leaves only on silence: nothing heard for a
second and more with the deck's button down, after a good picture (or a
key); the tape has four seconds of it. A written sound file needs the
pause to be silence too: tools/audio.py now writes any pulse of 20 ms or
more as an edge, silence, and a short half before the next edge.

**The level loader** (`-levels`, `src/level.asm`) is stage 1 again:
polled, the screen off, CIA 2's two timers as quantum and count, the
pilot measured. What a resident loader adds is a header (a number, an
address, a length, a key) and manners: no zero page, `$01`, `$D011`,
`$D015`, `$D020` and the interrupt flag put back, CIA 1's timer A and
mask not touched (a write of `$7F` to `$DC0D`, as stage 1 does, would
take a game's interrupt away for good: the mask can't be read back). The
ROMs stay as the game has them and only the I/O and the motor are
switched: with them out, RESTORE's NMI went through whatever RAM has at
`$FFFA` (a crash with the KERNAL in the game, up to 1.0-rc27), and CIA
2's interrupts, off by the same `$7F`, never come. It
is assembled where the game wants it, at mastering, as the show module
is. Its nine header bytes xor to `$96` where a block's of the main load
xor to `$69` (`$5A` and `$A5` up to 1.0-rc29): neither loader can take the other's header, and the tool's
own check of the main load stops where the files begin (a run of one
dibit in a level's data would otherwise look like a pilot to it one time
in 256). Data that looks like a pilot can fool the level loader into
reading nine bytes, never into loading: the magic byte and the check
must both be right. A file past the one asked for turns the border red,
which a damaged header never does, since its number can't be trusted.
The motor: the KERNAL's interrupt starts it when PLAY is down and `$C0`
is zero; `$C0` is still set from the KERNAL's own load when a SlopLoad
tape has loaded, so the tape stands still under a game on that interrupt
(tests/levelcheck.py waits three seconds before every call to hold it to
that). The loader leaves `$C0` alone: it may be a game's own byte.

**The time on SlopLoad 64.** The PC tool builds the tape twice to learn
a phase's seconds. SlopLoad 64 has 24 bytes left, so its count as time
is a pass of what it already has: before anything is written, each block
that loads while the module runs is read and its coding chosen once
more, and the chosen coding's cycles (which `choose` works out anyway)
are added up with a round figure for what a block has besides (0.6
seconds written a block at a time, 0.1 in one go). Nothing circular
comes of it: the header that takes the seconds is a module's block, not
one of those counted. The sum / 65536 / 15 is within a second or two of
the tape (tests/timeleft.py). A chain's first module gets none of the
tool's options on a C64, so only the second counts. The room came from
one subroutine for the four places a block loop starts.

**The TAP reader** (`c64/tapreader.asm`) is the TAP writer turned round:
a cassette's pulses into an REU, then to a disk, since no drive keeps up
with a tape. The whole of it is one loop, and what the loop may cost is
set by the shortest pulse it should take (168 cycles): polled, since an
interrupt's entry alone is a quarter of that. Three things came out of
measuring it against the tape it read. (1) The clock is read before
anything else at an edge. A first version looked at the clock's own
turn flag first, five cycles on the rare path, and every edge after a
turn was stamped late: one pulse in a thousand 16 cycles out, always
where the clock had just gone round. Read after the stamp, the flag
says which side of the stamp the turn fell by where the clock now is
(near its top: before; near 0: just after, the next pulse's). (2) A
turn of the clock is not a pause: with one turn and a borrow in the
subtraction the pulse is a short one, and it goes the fast way; taken
as a pause (four bytes, 200 cycles) it made the next edge late, every
200 pulses. (3) Cycles / 8 is two table reads (the low byte's part, and
the high byte's x 32), not three 16-bit shifts. (4) The clock's two
bytes are read high, low, high, and when the high byte went down in
between, the low byte says which high byte it goes with (read small:
the first; large: the second). A shortcut there (the new high byte with
a low byte of $FF) was up to 5 cycles out, and with the polling's 11
that made one pulse in a hundred thousand 16 cycles out, more on some
tapes than others: for a day it looked like the emulated C128's doing,
until a trace of the loop's rare paths showed the edge that had come
exactly as the clock turned. Every pulse now comes out within one byte
of the tape's, on VICE's C64 and its C128, two in three or more exact.


## 17. The screen on in the loader's own parts: `-screenon`

The request: the screen on when the loading lines first appear, a black
screen in a black border, the lines in that border; then the module.
Three facts shaped it.

- **A shown screen delays tape edges.** On every eighth line of the
  picture the VIC holds the CPU for 40 to 43 cycles (a bad line), and an
  edge that comes just then is seen that much late: the pulse before it
  reads long and the one after short. That is why the loader's own parts
  have the screen off. With it on they need what a module's parts get:
  the measured worst is 46 cycles for the core's interrupt under its
  idle loop and 49 for stage 1's polled reading (its wait loop is 7
  cycles round), on PAL, NTSC and the C128 alike, so the tool allows 48
  and 52. At speed 0 the pulses are then at the longest the pilot
  window takes (h 124), and stage 1's part has ±72 left for the deck.
- **No bytes to spare where the code would go.** Stage 1's header part
  fills the tape header's 171 bytes; the effects core has none of its 1,024
  left.
  And SlopLoad 64 makes its cores from the one it carries by changing
  bytes in place, so a core that grew would move everything it knows.
  So the loader's code is not changed at all. Black costs nothing: with
  the extended colour and bitmap bits both set the VIC shows black
  whatever is in memory, so `$D011` = `$7B` in place of `$0B` is the
  whole of it for stage 1 and the core's final phase, two bytes the tool
  changes on the tape it makes. A tape made without the option is the
  same as before, to the byte (25 kinds of tape mastered before and
  after: identical).
- **A module is promised the screen off at its init.** So something has
  to switch it off, and that is new code: `src/scron.asm`, assembled
  for each tape and loaded with the module into the two places that are
  free from the core's start to the program's ($0334-$0377, where stage
  1 ran, and $02A7-$02C0, where its low part starts: it has finished by
  then), reached through the three
  vectors the tool already sets (the core's init, frame and stop, or
  the hand-over's with the music first).

What that code has to get right, each found by `tests/screenon.py`
looking at every frame:

- **Off at the bottom of a frame only.** Switched off in mid-picture,
  the rest of that frame is drawn in the ordinary text mode: the
  background colour, and to the end of the row whatever the screen
  memory holds (the core's own code). It waits for line 251.
- **The lines stop over an init, where they go on through the module.**
  A screen that is off shows the border all over; the lines would cross
  the whole picture for the init's frames. The core already stops them
  and blacks the border when they don't go on; with `-showstripes` the
  code does the same, and `-cycle`'s step too.
- **They come back only when a screen is up.** Back straight after the
  init, they crossed the picture for the frame before the module's
  first. Back with the black screen put up again for that frame, a
  module that scrolls (38 columns, set at its status split before its
  own screen is on) narrowed the black window's foot for one frame. So
  the module's first frame goes through the code once, and the lines
  come back after it. A tune alone never turns the screen on: there the
  black screen goes up again after its init, then the lines.
- **40 columns again at the end.** After a module that scrolled, the
  final phase's black window was 16 pixels narrower than the start's.
  The stop goes through the code: the screen off at the frame's bottom
  (the module's last picture whole), then `$D016` = `$C8`: in
  mid-picture that store can keep the border shut for a line.

Looked at and left: the border open with no bad lines at all (the
screen switched on only between lines 49 and 51 of each frame, off
again before line 48: no bad line ever starts, and the black window
still opens). It would keep the full speed. But that is a 189-cycle
slot every frame, the core's interrupt can hold the foreground for 300
cycles and more when a block's header comes in, and a missed slot is a
frame with the lines across the window; a raster interrupt to do it
would delay edges as much as the bad lines it saves.

The test's own fault, found in the full run before 0.21.0: it lined
its record of edges up with the tape by the rule it finds the tape's
sync pulse with (a pulse over 2.2 times the one before, the three
before that alike). In a record, a bad line that holds one of the
pilot's last edges 30 cycles or more makes two intervals unlike enough
to fail that; the next place in the data that passes was taken (22
pulses on, in the core at speed 13) and every interval after was
compared with the wrong pulse: "a timing error of 615 cycles" on a
tape that loaded, once in 15 cases. Shown by delaying one edge in a
kept record: the same count and the same 615. The record is now
matched to the tape's own pulses round the sync (three before, eight
after, each to a third of the step from pilot to sync); an edge 120
cycles late in the data is still reported as one.

The tune's own screen (off, one colour that lightens as the tape
loads) is left as it is, at its own speed; with `-showstripes` the
border is the lines', so the screen stays on and black through it.
SlopLoad 64 doesn't have the option: 24 bytes are left in it.

## 18. The C64's disks by what is on them

The three 1541 disks had grown a side at a time, each new thing going
where there was room: SlopLoad 64 with half the demos on the first,
the notes with PRG-LM and a module's sources on the second, PAGES-LM,
DECK-CHECK, the TAP reader and two more demos on the third. The user,
2026-12-07: "organise all the slushload tools onto a disk and all the
documents onto a disk. Then keep all the assets on their own disk",
"for the C64 build that is".

- **The tools** (`build/slopload64-tools.d64`): every program, SlopLoad
  64 first so that `LOAD"*",8` gets it. 429 of 664 blocks.
- **The documents** (`build/slopload64-docs.d64`): NOTES and the
  chapters it reads. NOTES is a program, but it is the documents'
  reader and reads them from the disk it came from, so it goes with
  them and the disk is whole on its own. 555 blocks, 109 left for the
  notes to grow.
- **The assets** (`build/slopload64-assets.d64`): what the tools work
  on. The modules, the PETSCII screens, the pages' text file, the
  picture and its sprite, the tunes both ways, and the two sources the
  guide goes through (`least.s`, `hello.s`): text an assembler reads,
  so assets, not documents. 456 blocks.
- **The 1581's disk** has all three, as it had the three sides.
- **With one drive** the disks are changed as files are asked for. That
  works because a program, once running, opens only the files it is
  told to (NOTES its own chapters), and SlopLoad 64 keeps the module
  and the tune in memory from the moment they are chosen. The test for
  it uses the disks as made, the tools in drive 8 and the assets in a
  drive of their own, and takes the assets' drive away before the tape
  is written: the tape comes out the same. A chain's second module is
  read as the tape is written, as the program is, so that one needs
  its disk still.
- **The tests' own disk is as it was.** The C64 tests copied "the
  first disk", stripped what they didn't use and added their files.
  They now ask the build for a work disk (`work_disk`): SlopLoad 64 and
  five tools with the old demos beside them, the first disk of 0.20.0
  to the byte (made with that version's name on it, the two compared
  equal). So nothing they test has moved; what is new is
  tested by itself: `tests/diskcheck.py` holds each disk to its list
  and each file to its source, and five cases run SlopLoad 64 from the
  disks as made.
- **The old file names are gone**, not kept as copies: a script or a
  habit that still asks for `slopload64.d64` gets "no such file", not a
  disk with half of what it expects.

