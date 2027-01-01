#!/usr/bin/env python3
"""sidstrip.py - a SID tune made ready for SlopLoad.

    sidstrip.py tune.sid [out.slm] [-song N] [-frames N] [-cut]
    sidstrip.py tune.prg [out.slm] [-init [$]HHHH] [-inita [$]HH] [-play [$]HHHH]
                         [-calls N] [-clock pal|ntsc] [-frames N] [-cut]

Reads a PSID file, or a C64 PRG tune (any file that isn't a PSID or
RSID: a music editor's, such as DMC, EMS or Future Composer, its load
address its first two bytes), runs the chosen song in the 6502 simulator
(tools/sidfile.py) and makes it safe to play beside the loader. A PRG
tune is called as given: init with A (-init 1000 -inita 00: lda #$00,
jsr $1000), play (-play 1003: jsr $1003) -calls times a frame (1-8) on
the machine it was made for (-clock); the defaults are init at the load
address with A = 0, play three past it, once a frame, PAL, as most
editors' players are. Its name in the .slm is the file's. In short:

  - stores the loader can't allow are turned into no-ops of the same
    length (NOP #imm, and a NOP after it for three-byte ones: no memory
    read, so a dummy read of a CIA's interrupt register can't eat the
    tape's interrupt). They are writes to the processor port $00/$01
    (bit 5 is the tape motor: many tunes set $36 for a moment), the
    VIC, colour RAM, the CIAs (the loader owns them; a CIA-timed tune's
    timer latch is kept as its play rate), I/O expansion, the loader's
    $0400-$07FF and the CPU's vectors;
  - an SEI, and a read of a CIA's interrupt register ($DC0D, $DD0D), are taken
    out the same way: the tape's edges come by that interrupt;
  - then the patched tune is run again: it must touch none of those,
    do nothing a tune is refused for (below), and its SID register writes
    must be exactly the original's;
  - last, a tune that reads the I/O as it plays goes on for up to 1,024
    calls with the I/O hidden, as it is while the music fades out, every
    byte there in turn: it must come back from each call, and do nothing
    there that a tune is refused for.

-cut keeps only the chosen song's part of the tune. In a tune with many
songs they share one player, but each song uses only some of the
memory: -cut keeps the pages the song uses in its play calls (-frames:
five minutes), and the code its branches could reach, packs them
together, moves every address in them with its page, and plays the cut
tune beside the whole one (the same SID writes). It is how a song of a
tune over 4 KB can fit SlopLoad 64's 4,096 bytes. What the song does
only after five minutes isn't seen: -frames 30000 looks at ten. If that
cut is still over 4,096 bytes, or can't be made, the tune is cut again
as its init leaves it (a tune whose init copies its song somewhere, as
The Last Ninja's does, then keeps only the copy): its memory then, with
a short init of its own that sets again what the tune's init set (the
zero page it wrote, its SID writes, the CIA's timer), checked to play
as the whole tune does.

Refused, with the reason: a tune that crashes in the simulator (a BRK,
or a call that never comes back), tunes for two or three SID chips, RSID tunes
(they take the interrupts), tunes
with no play routine, a tune that banks I/O out (the loader's interrupt
could come while it is), one that stores into those places through a
pointer (that can't be patched), one that calls into the ROMs (they are
out while the loader runs), one that uses the loader's zero page
$02-$0F, one that uses decimal mode at any time (the loader's interrupt
adds in binary), one that moves the stack pointer to memory of its
own (the loader's interrupts come on the stack), and one that waits for
the raster or a timer as it plays.

The .slm file (SlopLoad music), all words little-endian:
   0  "SLM2" (SLM1, before October 2026: byte 18 counted instructions)
   4  load address, length                     (words)
   8  init, play                               (words)
  12  song for init (A, 0-based)               (byte)
  13  flags: 1 made for PAL, 2 for NTSC, 4 CIA-timed, 8 can be moved
  14  time between play calls, PAL, 1/64 raster lines   (word)
  16  the same on NTSC                         (word)
  18  longest play call, cycles, the JSR and RTS included   (word)
  20  zero page used: 32 bytes, a bit per address
  52  workspace: count, then that many (from, to) word pairs
      bytes to move it (tools/sidreloc.py): a word count, then that many
      word offsets into the tune, each a high byte to add the move to
      name, author, released: 32 bytes each, then the tune's bytes
"""
import json
import os
import random
import struct
import sys
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sidfile as F  # noqa: E402

PAL_HZ, NTSC_HZ = 985248, 1022727
PAL_FPS, NTSC_FPS = PAL_HZ / (63 * 312), NTSC_HZ / (65 * 263)
DEFAULT_LATCH = 0x4025          # the KERNAL's 60 Hz timer: a CIA tune's rate if init sets none
DEFAULT_LATCH_NTSC = 0x4295     # ... an NTSC machine's KERNAL (a tune made for NTSC: with
                                # $4025 it came out 62.3 a second, 3.8% fast)
GAME_PLAY_MAX = 3700            # cycles a play call may take beside a module (c64model's;
                                # the heaviest tried, 3,695, with Crossy-Load on NTSC; the
                                # built-in tune: 2,251)
TUNE_MAX = 4096                 # SlopLoad 64's limit (c64model.TUNE_MAX)
GAME_ZP = (0x10, 0x90)          # a module's zero page (MODULES.md) ...
MUSIC_ZP = (0x70, 0x80)         # ... less the music player's, which a tune may use
SCRATCH = (0x0200, 0x0259)      # a module's scratch memory (MODULES.md): not claimed, any module may use it

# stores the loader can't allow
def harmful(a):
    return (a < 2 or 0x0400 <= a < 0x0800 or 0xd000 <= a < 0xd400 or 0xd800 <= a < 0xe000
            or a >= 0xfffa)


import sim6502  # noqa: E402  (tests/, on the path through sidfile)

MODE_LEN = {'imp': 1, 'acc': 1, 'imm': 2, 'zp': 2, 'zpx': 2, 'zpy': 2, 'izx': 2, 'izy': 2,
            'rel': 2, 'abs': 3, 'abx': 3, 'aby': 3, 'ind': 3}
LEN = {op: MODE_LEN[mode] for op, (mn, mode) in sim6502.DECODE.items()}   # opcode -> length
INDIRECT = {0x81, 0x91}          # sta (zp,x), sta (zp),y


class Stop(Exception):
    """the run ends here: it has done what no tune beside the loader can
    (StripSim's decimal, moved, acks: breaks() says it)"""


class StripSim(F.TuneSim):
    """the tune in the simulator, noting each store's instruction"""
    def __init__(self, t):
        super().__init__(t)
        self.stores = {}         # pc -> set of addresses it stored to
        self.port_values = set()
        self.sid_log = []        # (frame, register, value)
        self.frame = 0
        self.stack_data = set()  # direct stores into $0100-$01ff
        self.mirror_play = set() # play-time stores above $d41f (a second chip)
        self.masked = False      # it had the interrupts off (sei, or plp or rti)
        self.seis = set()        # the pcs of its seis
        self.decimal = None      # the pc that turned decimal mode on (sed, plp or rti): the
                                 # loader's interrupt adds, and doesn't clear it
        self.moved = None        # the pc of a txs that put the stack pointer anywhere but back up
                                 # over its own calls: the loader's interrupt comes on the stack,
                                 # and wrote over what the tune kept there (or its caller's return)
        self.reads = {}          # the pcs that read a CIA's interrupt register: which one (icr).
        self.acks = None         # acks: one that can't be taken out (by an index or a pointer), or
                                 # in a patched tune
        self.second = False      # (a patched tune)
        self.looks = False       # it read the I/O as it played
        self.other = None        # (faded(): what the I/O reads then)

    def step(self):
        self.cur = self.pc
        return super().step()

    def setflags(self, p):
        # (sim6502's sei, sed, plp and rti)
        super().setflags(p)
        if p & 8:
            self.decimal = self.cur
            raise Stop
        if p & 4:
            self.masked = True
            if self.mem[self.cur] == 0x78:
                self.seis.add(self.cur)

    def setsp(self, v):
        if not self.sp <= v <= self.sp0 - 2:
            self.moved = self.cur
            raise Stop
        super().setsp(v)

    def icr(self, a):
        """the CIA's interrupt register a read of a reads, or None. $DC0D
        comes again every 16 bytes to $DCFF, $DD0D to $DDFF, and an index
        that takes an address on into the next page reads in the page
        before on its way. Reading one clears it: CIA 1's, and a tape's
        edge that came just then never gets to the loader; CIA 2's, and the
        loader doesn't know that the tape was stopped"""
        if a & 0xfe0f == 0xdc0d:
            return a & 0xff0f
        if a & 0xff0f == 0xde0d:
            mode = sim6502.DECODE[self.mem[self.cur]][1]
            if (self.x if mode == 'abx' else self.y if mode in ('aby', 'izy') else 0) > a & 0xff:
                return 0xdd0d
        return None

    def io(self, a):
        reg = self.icr(a)
        if reg:
            self.reads[self.cur] = reg
            if self.second or self.other or sim6502.DECODE[self.mem[self.cur]][1] != 'abs':
                self.acks = self.cur
                raise Stop
        if 0xd000 <= a < 0xe000:
            if self.other:
                return self.other(a)
            if self.frame:
                self.looks = True
        return super().io(a)

    def _wh(self, a, v):
        self.stores.setdefault(self.cur, set()).add(a)
        if a < 2:
            if a == 1:
                self.port_values.add(v)
        elif 0xd400 <= a < 0xd800:
            self.sid_log.append((self.frame, a & 0x1f, v))
            if a >= 0xd420 and self.frame:
                self.mirror_play.add(a)
        elif 0x100 <= a < 0x200:
            self.stack_data.add(a)
        super()._wh(a, v)


def run(t, song, frames, data=None, enough=None):
    """a tune's init and frames play calls (enough(cycles): no more after
    a call it is true of; nor after what the loader can't have at any time:
    Stop). What stops it has the run so far (ex.sim)"""
    tt = dict(t)
    if data is not None:
        tt['data'] = data
    s = StripSim(tt)
    s.second = data is not None
    try:
        return _run(s, t, song, frames, enough)
    except Stop:
        return s
    except Exception as ex:
        ex.sim = s
        raise


def _run(s, t, song, frames, enough):
    s.worst = s.worst_clk = s.latch = 0
    s.call(t['init'], a=song - 1, limit=5_000_000)
    s.latch = s.mem[0xdc04] | s.mem[0xdc05] << 8    # (CIA 1 timer A's, as init leaves it)
    worst = worst_clk = 0
    for f in range(frames):
        s.frame = f + 1
        c0, k0 = s.cycles, s.clk
        s.call(t['play'], limit=200_000)
        worst = max(worst, s.cycles - c0)
        worst_clk = max(worst_clk, s.clk - k0)
        if enough and enough(s.clk - k0 + 6):
            break
        s.cycles = c0 + F.PAL_FRAME
        s.clk = k0 + F.PAL_FRAME            # the next call a PAL frame on (real cycles)
    s.worst = worst                         # instructions
    s.worst_clk = worst_clk + 6 if frames else 0    # real cycles, the JSR (and RTS) included
    return s


HIDDEN = ("waits for the raster or a timer as it plays: when the music fades out at the end, the I/O is hidden from it"
          " (that is how its volume is turned down), and it would never come back")
OTHER = " where the I/O reads other bytes than it did (all through the fade-out at the end, when it is hidden from the tune)"
OTHER_CALLS = 1024


def fade(s):
    """play the tune on, as run() left it, with the I/O out of its sight,
    as the fade-out plays it (fadekit.asm's fsid). What it reads there is
    the memory under the I/O, with whatever the program has loaded there:
    every byte in turn, the same all over it, and then again a byte that
    goes with the address. (0 and $FF alone let one through that waited
    while the raster read $55, and the program had $55 there.) What it does
    is noted in s with what it did before; returns what stopped it, or
    None"""
    byte = step = 0
    read = False
    logged = len(s.sid_log)

    def other(a):
        nonlocal read
        read = True
        return byte + (a & 255) * step & 255
    s.other = other
    try:
        for _ in range(OTHER_CALLS):
            read = False
            s.call(s.t['play'], limit=200_000)
            if read:
                byte += 1
                if byte == 256:
                    byte, step = 0, step + 1
                    if step == 2:
                        break
    except Exception as ex:
        return ex
    finally:
        s.other = None
        del s.sid_log[logged:]
    return None


def faded(s):
    """what is wrong with a tune (s, run()'s) in the fade-out, in words that
    go after its name, or None: it never comes back, or does what the
    loader can't have. (One stored in the loader's last bytes when $D011
    read as anything but the loader's own, and the program never started.)
    One that never looked at the I/O as it played plays the same there"""
    ex = fade(s) if s.looks else None
    if ex and not isinstance(ex, Stop):
        return calls_out(s) or (HIDDEN if 'cycle limit' in str(ex) else f"doesn't run in the simulator ({ex})" + OTHER)
    left = sorted(a for a in s.writes if harmful(a))
    why = breaks(s) or (f"writes ${left[0]:04X}, the loader's," if left else MASKED + "," if s.masked else None)
    return why and why + OTHER


def unset(t, song, frames, data, log):
    """does the tune (its bytes data) play by memory it never set? Its run
    had zeros all round it; here is another with bytes of any kind, as the
    loader and BASIC leave there ($FE and $FF are 0: stage 1 clears them,
    what most such tunes read). log: the first run's SID writes"""
    s = StripSim(dict(t, data=data))
    m = s.mem
    fill = random.Random(64).getrandbits(8 * 65536).to_bytes(65536, "little")
    for lo, hi in ((0x02, 0xfe), (0x200, min(t['load'], 0xd000)), (t['end'], 0xd000), (0xe000, t['load']),
                   (max(t['end'], 0xe000), 0xfffa)):        # (not the I/O)
        if lo < hi:
            m[lo:hi] = fill[lo:hi]
    m[t['load']:t['end']] = data
    n = min(frames, UNSET_FRAMES)
    try:
        _run(s, t, song, n, None)
    except Exception:
        return True
    return s.sid_log != [w for w in log if w[0] <= n]


UNSET = "it reads memory it never sets: where that isn't 0 it may sound different on a C64 than in a SID player"
UNSET_FRAMES = 3000             # (a minute: a tune that does it does it as it starts)


class Refused(Exception):
    pass


def io_out(v):
    """does processor port value v bank I/O out?"""
    return (v & 4) == 0 or (v & 3) == 0


def cut_song(t, song, frames, name, after=None, whole=None):
    """cut_pages, then the cut tune played beside the whole one: its SID
    writes must be the same, frame by frame. after: t is after_init's
    tune (its stub's bytes, floating; whole: the whole tune's SID writes,
    which its own must be as well). Returns (the cut tune, the whole
    tune's SID writes, what was cut)."""
    tc, log, _, info = cut_pages(t, song, frames, name, after)
    if whole is not None and log != whole:
        raise Refused(f"{name}: as its init leaves it, song {song} plays differently: it can't be"
                      " cut after its init")
    plays_as(tc, log, song, frames, name)
    return tc, log, info


def plays_as(tc, log, song, frames, name):
    """the cut tune tc plays as log says (the whole tune's SID writes), or
    Refused"""
    import sidreloc as R
    try:
        s2 = R.play_run(R.HearSim(tc), tc, song, frames)
        same = s2.sid_log == log
    except Exception:
        s2, same = None, False
    if not same:
        b_ = s2.sid_log if s2 else []
        k = next((i for i, (x, y) in enumerate(zip(log, b_)) if x != y), min(len(log), len(b_)))
        fr = log[k][0] if k < len(log) else '?'
        raise Refused(f"{name}: cut to song {song}, it plays differently from frame {fr} (an address"
                      " in it is made in a way the cut can't follow): this tune can't be cut")


def cut_best(t, song, frames, name):
    """-cut: the plain cut (cut_pages); if that is over TUNE_MAX, the cut
    of the tune as its init leaves it (after_init), taken if it fits and
    plays as the whole tune; else the plain one, which must play as the
    whole tune too (as SID-SLM decides: the second try only for a cut
    over 4,096 bytes, before trying it out). Returns (the cut tune, what
    was cut)."""
    tc, whole, _, info = cut_pages(t, song, frames, name)
    if len(tc['data']) > TUNE_MAX:
        try:
            t2, ai = after_init(t, song, name)
            tc2, _, info2 = cut_song(t2, song, frames, name, after=ai['stub'], whole=whole)
            if len(tc2['data']) <= TUNE_MAX:
                return tc2, dict(info2, after=ai, of=len(t['data']),
                                 of_pages=((t['end'] - 1) >> 8) - (t['load'] >> 8) + 1)
        except Refused:
            pass
    plays_as(tc, whole, song, frames, name)
    return tc, info


STUB_MAX = 255                  # after_init's stub: within a page (SID-SLM's length a byte)


def after_init(t, song, name, sim=None):
    """The tune as its init leaves it, a tune of its own (cut_best's
    second try): from the lower of its first page and the lowest page
    init wrote ($0200 on, I/O left out) to the higher of its last page
    and the highest init wrote; then on the page after that a stub, its
    init: each zero page byte init wrote (2-255) put back as it left it
    (lda #v : sta zp), init's SID writes in their order (lda #v : sta
    $d4rr) and CIA 1's timer A latch if it isn't 0 then, then rts. Play
    is the tune's. Refused if the stub is over a page, or the tune would
    reach $D000-$DFFF or past $FFFF. sim: the simulator's class (the
    tests': trial.asm's model). Returns (the tune, dict(stub=(its first
    byte, past its last), its parts' counts))."""
    lo, hi = t['load'], t['end']
    s = (sim or StripSim)(t)
    try:
        s.call(t['init'], a=song - 1, limit=5_000_000)
    except Exception as ex:
        raise Refused(f"{name}: its init doesn't run in the simulator ({ex})")
    wrote = set(s.writes)                   # (outside the tune, the stack left out)
    pages = {a >> 8 for a in wrote if a >= 0x200 and not 0xd000 <= a < 0xe000}
    t2lo = min(pages | {lo >> 8})
    sp = max(pages | {(hi - 1) >> 8}) + 1   # the stub's page
    if sp > 0xff or (t2lo <= 0xdf and sp >= 0xd0):
        raise Refused(f"{name}: as its init leaves it, it would reach "
                      + ("past $FFFF" if sp > 0xff else "$D000-$DFFF") + ": it can't be cut after its init")
    zp = sorted(a for a in wrote if 2 <= a < 0x100)
    stub = bytearray()
    for a in zp:
        stub += bytes([0xa9, s.mem[a], 0x85, a])
    for _, r, v in s.sid_log:
        stub += bytes([0xa9, v, 0x8d, r, 0xd4])
    cia = bool(s.mem[0xdc04] | s.mem[0xdc05])     # (as trial.asm sees it: the latch not 0)
    if cia:
        stub += bytes([0xa9, s.mem[0xdc04], 0x8d, 0x04, 0xdc, 0xa9, s.mem[0xdc05], 0x8d, 0x05, 0xdc])
    stub += b'\x60'
    if len(stub) > STUB_MAX:
        raise Refused(f"{name}: what its init sets up takes {len(stub)} bytes to set again, over a page:"
                      " it can't be cut after its init")
    load = lo if t2lo == lo >> 8 else t2lo << 8
    sa = sp << 8
    mem = bytearray(s.mem)
    mem[sa:sa + len(stub)] = stub
    t2 = dict(t, load=load, end=sa + len(stub), data=bytes(mem[load:sa + len(stub)]), init=sa)
    return t2, dict(stub=(sa, sa + len(stub)), zp=len(zp), sid=len(s.sid_log), cia=cia,
                    pages=sorted(p for p in pages if not lo >> 8 <= p <= (hi - 1) >> 8))


def pack(keep, anchor):
    """the kept pages' new pages, in their order and together: from the
    first's (anchor False), or round the longest run of pages that follow
    one another, whose first keeps its place"""
    j, best, i = 0, 0, 0
    while anchor and i < len(keep):
        k = i
        while k + 1 < len(keep) and keep[k + 1] == keep[k] + 1:
            k += 1
        if k - i + 1 > best:
            j, best = i, k - i + 1
        i = k + 1
    return {p: keep[j] + n - j for n, p in enumerate(keep)}


def cut_pages(t, song, frames, name, after=None):
    """The tune cut down to one song (-cut): the pages of it the song
    runs, reads or writes in frames play calls, and the pages of the code
    its branches could reach (sidreloc.static_walk), packed together in
    their order from the first; within them, from the first such byte to
    the last. Every address byte into the tune (sidreloc's trace and
    static marks, and the page a compare names: sidreloc.cmp_marks)
    moves with its page; one whose page went, but whose next page stayed
    (a table's base just below what is used of it), goes to the page
    before the next one's, and a compare's page past a kept one (a copy
    loop's end) to the page after that one's. Where an address is made by
    adding pages to such a byte, every page from the byte's own to the one
    reached is kept, so the sum lands on the same data. Then the cut tune is played beside
    the whole one (cut_song). after: (first, past the last) of after_init's
    stub: its page left out, the pages packed round their longest run
    (pack), the stub put just after the last byte kept (its address bytes
    moved as the rest), and init there. Returns (the cut tune, the whole
    one's SID writes, the pages' map (old page: new), what was cut)."""
    import sidreloc as R
    lo, hi = t['load'], t['end']

    class CutSim(R.TraceSim):
        """the trace, noting each byte of the tune used"""
        def __init__(self, t):
            super().__init__(t)
            self.used = set()
            self.hook_from = 0              # (every read: the tune's own too)
            self.read_hook = self.rd

        def rd(self, a):
            if lo <= a < hi:
                self.used.add(a)
            return self.io(a) if a >= 0xd000 else None

        def _wh(self, a, v):
            if lo <= a < hi:
                self.used.add(a)
            super()._wh(a, v)

        def step(self):
            pc, m = self.pc, self.mem
            if lo <= pc < hi:
                op = m[pc]
                self.used.update(range(pc, pc + LEN.get(op, 1)))
                if op == 0x6c:              # jmp (vector): its two bytes
                    p = m[(pc + 1) & 0xffff] | m[(pc + 2) & 0xffff] << 8
                    self.used.update((p, (p & 0xff00) | ((p + 1) & 0xff)))
            return super().step()
    try:
        s = R.play_run(CutSim(t), t, song, frames)
    except Exception as ex:
        raise Refused(f"{name}: it doesn't run in the simulator ({ex})")
    outside = sorted(a for a in s.outside if a not in s.writes)
    if outside:
        raise Refused(f"{name} calls code outside itself (${outside[0]:04X}...): the KERNAL or BASIC"
                      " ROM, which are out while the loader runs")
    smarks, scode = R.static_walk(t, s.code)
    used = set(s.used)
    for a in scode:
        used.update(range(a, a + LEN.get(t['data'][a - lo], 1)))
    used = {a for a in used if lo <= a < hi}
    pages = set(range(lo >> 8, ((hi - 1) >> 8) + 1))
    if after:                               # (the stub: floating, not a page of its own)
        used = {a for a in used if a >> 8 != after[0] >> 8}
        pages.discard(after[0] >> 8)
    keep = {a >> 8 for a in used}
    for o, p in s.spans:                    # an address made from a byte by adding pages
        v = t['data'][o - lo]               # to it (lda tab,x : adc #2): every page from
        if v in pages and v != p:           # the byte's own to the one reached stays
            keep |= set(range(min(v, p), max(v, p) + 1)) & pages
    keep = sorted(keep)
    first, last = min(used), max(used)
    nstub = after[1] - after[0] if after else 0

    def fits(pm):
        """every page $02-$FF, none $D0-$DF; the stub too"""
        if any(not 2 <= v <= 0xff or 0xd0 <= v <= 0xdf for v in pm.values()):
            return False
        e = (pm[last >> 8] << 8 | (last & 0xff)) + 1    # (the stub's first byte)
        return e + nstub <= 0x10000 and not (e < 0xe000 and e + nstub > 0xd000)
    pmap = pack(keep, bool(after))
    if after and not fits(pmap):
        pmap = pack(keep, False)
        if not fits(pmap):
            raise Refused(f"{name}: cut after its init, it would reach $D000-$DFFF or past $FFFF")
    new = lambda a: pmap[a >> 8] << 8 | (a & 0xff)
    nf = new(first)
    data = bytearray(new(last) + 1 - nf + nstub)
    for p in keep:
        a0, a1 = max(p << 8, first), min((p + 1) << 8, last + 1)
        data[new(a0) - nf:new(a0) - nf + a1 - a0] = t['data'][a0 - lo:a1 - lo]
    if after:                               # the stub, just after the last byte kept
        data[new(last) + 1 - nf:] = t['data'][after[0] - lo:after[1] - lo]
        stubat = lambda a: new(last) + 1 + a - after[0]
    marks = s.marks | smarks
    ends = R.cmp_marks(t, s.cmps, marks)    # a compare's page: an end, past a kept page
    for a in marks | ends:
        if first <= a <= last and a >> 8 in pmap:
            i = new(a) - nf
        elif after and after[0] <= a < after[1]:
            i = stubat(a) - nf
        else:
            continue
        v = data[i]
        if v in pmap:
            data[i] = pmap[v]
        elif a in ends and v - 1 in pmap:
            data[i] = pmap[v - 1] + 1
        elif v + 1 in pmap:
            data[i] = pmap[v + 1] - 1
    out = lambda a: (stubat(a) if after and after[0] <= a < after[1] else
                     new(a) if lo <= a < hi else a)     # (a play routine init built elsewhere stays)
    tc = dict(t, load=nf, end=nf + len(data), data=bytes(data), init=out(t['init']),
              play=out(t['play']))
    return tc, s.sid_log, pmap, dict(of=len(t['data']), pages=len(keep),
                                     of_pages=((hi - 1) >> 8) - (lo >> 8) + 1, frames=frames)


def prg_rates(calls, ntsc=False):
    """(per_pal, per_ntsc), the .slm's times between play calls, for a
    PRG tune called `calls` times a frame on the machine it was made for
    (strip's rule; SID-SLM has them as tables, tools/c64build.py)"""
    hz = (NTSC_FPS if ntsc else PAL_FPS) * calls
    return round(312 * 64 * PAL_FPS / hz), round(263 * 64 * NTSC_FPS / hz)


def prg_opts(init=None, inita=None, play=None, calls=None, clock=None):
    """read_prg's keywords from the tools' options: -init, -inita, -play
    in hex ($ or 0x before it, or not), -calls 1-8, -clock pal or ntsc; Refused for one
    that isn't right"""
    def hx(v, what, top):
        try:
            digits = str(v).strip().lower()
            digits = digits[1:] if digits[:1] == '$' else digits[2:] if digits[:2] == '0x' else digits
            if not digits or any(c not in '0123456789abcdefABCDEF' for c in digits):
                raise ValueError            # (int() reads +ff, f_f and blanks too)
            n = int(digits, 16)
        except ValueError:
            raise Refused(f"{what} {v}: not a hex number") from None
        if not 0 <= n <= top:
            raise Refused(f"{what} {v}: ${top:X} at most")
        return n
    out = {}
    if init is not None:
        out['init'] = hx(init, '-init', 0xffff)
    if inita is not None:
        out['a'] = hx(inita, '-inita', 0xff)
    if play is not None:
        out['play'] = hx(play, '-play', 0xffff)
        if not out['play']:
            raise Refused("-play 0: a tune needs a play routine")
    if calls is not None:
        try:
            import fileguard
            out['calls'] = fileguard.whole(calls)
        except ValueError:
            raise Refused(f"-calls {calls}: a number, 1 to 8") from None
        if not 1 <= out['calls'] <= 8:
            raise Refused(f"-calls {calls}: 1 to 8 play calls a frame")
    if clock is not None:
        if str(clock).lower() not in ('pal', 'ntsc'):
            raise Refused(f"-clock {clock}: pal or ntsc")
        out['ntsc'] = str(clock).lower() == 'ntsc'
    return out


def calls_out(s):
    """the first of breaks()' reasons, which goes before how a run ended:
    with the ROMs out, a call into one ran into a BRK there, and that was
    given as the reason"""
    outside = sorted(a for a in s.outside if a not in s.writes)
    if not outside:
        return None
    a = outside[0]
    return f"calls code outside itself (${a:04X}...): " + (
        "the KERNAL or BASIC ROM, which are out while the loader runs" if 0xa000 <= a < 0xc000 or a >= 0xe000 else
        "it has put none there")


MASKED = "turns interrupts off, and the loader reads the tape by them"


def reads_icr(s, pc):
    """a tune's (s, run()'s) read of a CIA's interrupt register, at pc"""
    if s.reads[pc] == 0xdc0d:
        return f"reads CIA 1's interrupt register ($DC0D, at ${pc:04X}): that takes the tape's interrupts from the loader"
    return (f"reads CIA 2's interrupt register ($DD0D, at ${pc:04X}): the loader finds there that the tape was stopped"
            " in a block, and the read takes that from it")


def breaks(s, second=0):
    """what a tune did in the simulator (s, run()'s) that the loader can't
    have, in words that go after the tune's name, or None. second: the page
    of a second SID chip its header has (0: none)"""
    out = calls_out(s)
    if out:
        return out
    if s.decimal is not None:
        return f"uses decimal mode (SED, at ${s.decimal:04X}), and the loader's interrupt adds in binary"
    if s.moved is not None:
        return (f"moves the stack pointer (TXS, at ${s.moved:04X}): the loader's interrupts come on the"
                " stack, and would write over what it has there")
    if s.acks is not None:
        return reads_icr(s, s.acks)
    bad_port = sorted(v for v in s.port_values if io_out(v))
    if bad_port:
        return (f"banks I/O out (it writes ${bad_port[0]:02X} to $01); the loader's"
                " interrupt could come while it is")
    # (an init that clears $d400-$d47f through the mirrors is harmless)
    if second or s.mirror_play:
        extra = min(s.mirror_play) if s.mirror_play else second << 4 | 0xd000
        return (f"is for more than one SID chip (it plays ${extra:04X} as well); a C64"
                " has one, and those writes would reach it too")
    clash = sorted(a for a in s.writes if 2 <= a < 0x10)
    if clash:
        return f"uses the loader's zero page (${clash[0]:02X}; the loader has $02-$0F)"
    if any(a >= 0x180 for a in s.stack_data):
        return f"stores into the stack page (${max(s.stack_data):04X})"
    return None


SONG_MAX = 128                  # init's a is 0-$7F: a module's header has $80 up for no music (+13)
FRAMES = 15000                  # play calls a tune is tried for (5 minutes of one that plays once a frame)


def strip(path, song=None, frames=FRAMES, cut=False, prg=None):
    """the tune at path (a .sid; with prg, read_prg's keywords, a PRG
    tune) made ready: its .slm's fields, or Refused"""
    if frames < 1:
        raise Refused("-frames must be positive")
    t = F.read_prg(path, **prg) if prg is not None else F.read(path)
    name = os.path.basename(path)
    if t['rsid']:
        raise Refused(f"{name} is an RSID tune: it sets up its own interrupts, which the loader"
                      " owns while it runs")
    if not t['play']:
        raise Refused(f"{name} has no play routine: its init sets up its own interrupt")
    song = t['start'] if song is None else song
    if not 1 <= song <= max(1, t['songs']):
        raise Refused(f"{name}: no song {song} (it has {t['songs']})")
    if song > SONG_MAX:
        raise Refused(f"{name}: song {song}: the loader and the modules can start songs 1 to {SONG_MAX}"
                      if prg is None else
                      f"{name}: -inita ${song - 1:02X}: ${SONG_MAX - 1:02X} at most (the loader and the modules"
                      " take a higher one for no music)")
    cutinfo = None
    if cut:
        t, cutinfo = cut_best(t, song, frames, name)
    try:
        s = run(t, song, frames)
    except Exception as ex:
        out = calls_out(ex.sim)
        raise Refused(f"{name} {out}" if out else f"{name}: it doesn't run in the simulator ({ex})")
    why = breaks(s, t['sid2'] or t['sid3'])
    if why:
        raise Refused(f"{name} {why}")
    # the stores to patch, and its SEIs (an init that turned interrupts off
    # and left them so stopped the load for good, one that did it for a
    # while lost the block then loading: the loader's interrupt is the tape),
    # and its reads of $DC0D (a play routine made from an interrupt's: one a
    # frame lost an edge every few seconds) and of $DD0D (a stop of the tape
    # it hid from the loader)
    data = bytearray(t['data'])
    patched = []
    for pc in sorted(set(s.stores) | s.seis | set(s.reads)):
        if pc in s.seis:
            if not t['load'] <= pc < t['end'] or data[pc - t['load']] != 0x78:
                raise Refused(f"{name}: it turns interrupts off in code it built, at ${pc:04X}:"
                              " it can't be patched, and the loader reads the tape by them")
            data[pc - t['load']] = 0xea
            patched.append((pc, None, None))
            continue
        if pc in s.reads:                   # (what it read isn't kept: played differently, refused)
            if not t['load'] <= pc < t['end'] or sim6502.DECODE.get(data[pc - t['load']], ('', ''))[1] != 'abs':
                raise Refused(f"{name}: in code it built, it " + reads_icr(s, pc))
            data[pc - t['load']], data[pc - t['load'] + 2] = 0x80, 0xea
            patched.append((pc, None, s.reads[pc]))
            continue
        addrs = s.stores[pc]
        hit = [a for a in addrs if harmful(a)]
        if not hit:
            continue
        if any(not harmful(a) for a in addrs):
            raise Refused(f"{name}: the store at ${pc:04X} writes both ${hit[0]:04X} and memory it"
                          " needs; it can't be taken out")
        if not t['load'] <= pc < t['end']:
            raise Refused(f"{name}: a store to ${hit[0]:04X} from code it built at ${pc:04X};"
                          " it can't be patched")
        op = data[pc - t['load']]
        if op in INDIRECT:
            raise Refused(f"{name} stores to ${hit[0]:04X} through a pointer (at ${pc:04X})")
        n = LEN.get(op, 0)
        if n not in (2, 3):
            raise Refused(f"{name}: an odd store at ${pc:04X} (opcode ${op:02X})")
        i = pc - t['load']
        data[i] = 0x80                      # nop #imm: no read, no flags
        if n == 3:
            data[i + 2] = 0xea              # and a nop
        patched.append((pc, min(hit), max(hit)))
    # the patched tune: none of those stores, the same SID writes, and all
    # the first run was looked at for (with its SEI out, a tune that looks at
    # the interrupt flag goes another way: what it does there counts)
    s2 = s
    if patched:
        try:
            s2 = run(t, song, frames, bytes(data))
        except Exception as ex:
            out = calls_out(ex.sim)
            raise Refused(f"{name}: patched, it " + (out or f"no longer runs ({ex})"))
        why = breaks(s2)
        if why:
            raise Refused(f"{name}: patched, it {why}")
    left = sorted(a for a in s2.writes if harmful(a))
    if left:
        raise Refused(f"{name}: still writes ${left[0]:04X} once patched")
    if s2.masked:
        raise Refused(f"{name} {MASKED}")
    if s2.sid_log != s.sid_log:
        raise Refused(f"{name}: patched, it plays differently (it needed what was taken out)")
    why = faded(s2)                         # (before what it writes is listed: that may show more)
    if why:
        raise Refused(f"{name} {why}")
    # its rate: once a frame, or CIA 1 timer A; a PRG tune's as given
    cia = F.cia_timed(t, song)
    ntsc_tune = t['clock'] == 'NTSC'
    if t.get('calls'):
        cia, latch = t['calls'] > 1, None
        hz = (NTSC_FPS if ntsc_tune else PAL_FPS) * t['calls']
    elif cia:
        # as init sets it; one set only as it plays, as its last call left it
        # (the loader plays at one rate: a tune that slows down at its end
        # was played at that speed all through)
        latch = s.latch or (s.mem[0xdc04] | s.mem[0xdc05] << 8
                            if (0xdc04 in s.writes or 0xdc05 in s.writes) else 0)
        latch = latch or (DEFAULT_LATCH_NTSC if ntsc_tune else DEFAULT_LATCH)
        hz = (NTSC_HZ if ntsc_tune else PAL_HZ) / (latch + 1)
    else:
        latch = None
        hz = NTSC_FPS if ntsc_tune else PAL_FPS
    per_pal = round(312 * 64 * PAL_FPS / hz)
    per_ntsc = round(263 * 64 * NTSC_FPS / hz)
    if per_pal < 312 * 64 // 8:
        raise Refused(f"{name} plays {hz:.0f} times a second: more than 8 a frame")
    if max(per_pal, per_ntsc) > 0xffff:
        raise Refused(f"{name} plays {hz:.1f} times a second: 16 at least (its timer is too slow)")
    # (what the patched one writes: a store taken out needs no memory)
    zp = sorted(a for a in s2.writes if 2 <= a < 0x100)
    ws = [r for r in F.ranges(sorted(a for a in s2.writes if 0x200 <= a < 0xd000 or a >= 0xe000))
          if not (t['load'] <= r[0] and r[1] <= t['end'])]
    # can it move? (the patched tune: trace it, try a move, keep the bytes)
    import sidreloc as R
    tp = dict(t, data=bytes(data))
    relocs, reloc_why = None, None
    try:
        traced = R.trace(tp, song, frames, player=slp_player(t['load'], tp['data'], t['init'], t['play']))
        to = R.test_target(tp, traced[1])
        if to is None:
            raise R.Unmovable("there is no room to try a move")
        R.relocate(tp, to, song, frames, traced)
        relocs = sorted(a - t['load'] for a in traced[0])
    except R.Unmovable as ex:
        reloc_why = str(ex)
    return dict(path=path, name=t['name'], author=t['author'], released=t['released'],
                load=t['load'], data=bytes(data), init=t['init'], play=t['play'], song=song,
                songs=t['songs'], clock=t['clock'], cia=cia, latch=latch, hz=hz,
                per_pal=per_pal, per_ntsc=per_ntsc, play_cycles=s2.worst, play_clk=s2.worst_clk,
                zp=zp, workspace=ws,
                patched=patched, frames=frames, relocs=relocs, reloc_why=reloc_why, cut=cutinfo,
                unset=unset(t, song, frames, bytes(data), s2.sid_log),
                prg=t.get('prg'),
                flags=(1 if not ntsc_tune else 0) | (2 if t['clock'] in ('NTSC', 'PAL/NTSC') else 0)
                | (4 if cia else 0) | (8 if relocs is not None else 0))


def game_ok(m, claims=((0xe000, 0xfc00),), name='the module'):
    """can it play beside a module? (None, or why not; a tune that
    can move is moved out of its way). claims: the module's memory, [lo, hi)
    ranges; zero page by the standard (MODULES.md): the module's $10-$8F, of
    which $70-$7F is the music player's and a tune's to use"""
    z = [a for a in m['zp'] if GAME_ZP[0] <= a < GAME_ZP[1] and not MUSIC_ZP[0] <= a < MUSIC_ZP[1]]
    if z:
        return (f"it uses zero page ${z[0]:02X}, the module's (a tune may use ${MUSIC_ZP[0]:02X}-"
                f"${MUSIC_ZP[1] - 1:02X} of its $10-$8F)")
    end = m['load'] + len(m['data'])
    if m.get('relocs') is None:
        for lo, hi, what in LOADER_AT:
            if m['load'] < hi and end > lo:
                return f"it sits in {what} and can't be moved"
    for lo, hi in m['workspace']:
        if lo < SCRATCH[1] and hi > SCRATCH[0]:
            return f"it writes ${lo:04X}-${hi - 1:04X}, a module's scratch memory (${SCRATCH[0]:04X}-${SCRATCH[1] - 1:04X})"
    for lo, hi in ([] if m.get('relocs') is not None else [(m['load'], end)]) + m['workspace']:
        for clo, chi in claims:
            if lo < chi and hi > clo:
                return f"it sits in {name}'s memory (${clo:04X}-${chi - 1:04X})"
    if abs(m['per_pal'] - 312 * 64) > 312 * 64 // 50:
        return f"it plays {m['hz']:.0f} times a second; a module plays music once a frame"
    if m['play_clk'] > GAME_PLAY_MAX:
        return (f"its play call takes up to {m['play_clk']} cycles; a module's frame has"
                f" room for {GAME_PLAY_MAX}")
    return None


# memory of the loader's own while a tune plays (the C64's: plan.asm's
# tunechk): a tune's workspace keeps out of it
LOADER_WS = [(0, 0x200, 'zero page and the stack'),
             (0x2f9, 0x300, "the loader's exit ($02F9-$02FF: stage 1's last bytes, run at the end)"),
             (0x400, 0x800, 'the core'), (0xfffa, 0x10000, "the CPU's vectors")]
# ... and its own bytes out of this, where they are if it can't be moved
LOADER_AT = [(0, 0x800, 'the memory the loader works in ($0000-$07FF)'),
             (0xd000, 0xe000, 'the I/O ($D000-$DFFF)'), (0xfffa, 0x10000, "the CPU's vectors")]


def share(per_pal, per_ntsc, clk, pic=False):
    """what the loader may take of the CPU beside a tune's play calls (%),
    and its play calls a frame x 256 (the most of PAL's and NTSC's), in
    integers as SlopLoad 64 works it out (c64model.show_share): the calls
    x the longest x 1.3, plus 900, out of an NTSC frame (less a
    picture's bad lines). Under 25 is too little to load beside it"""
    calls256 = max(312 * 64 * 256 // per_pal, 263 * 64 * 256 // per_ntsc)
    avail = 263 * 65 - (1000 if pic else 0)
    need = clk * calls256 * 13 // 2560 + 900
    return min(85, 100 * (avail - need) // avail if need < avail else 0), calls256


def show_ok(m, pic=True):
    """can it play while the program loads, alone or with a picture
    (pic)? None, or why not"""
    end = m['load'] + len(m['data'])
    if m.get('relocs') is None:
        for lo, hi, what in LOADER_AT:
            if m['load'] < hi and end > lo:
                return f"it sits in {what} and can't be moved"
    for lo, hi in m['workspace']:
        for llo, lhi, what in LOADER_WS:
            if lo < lhi and hi > llo:
                return f"it writes ${lo:04X}-${hi - 1:04X}, which overlaps {what}"
    if share(m['per_pal'], m['per_ntsc'], m['play_clk'], pic)[0] < 25:
        return (f"it needs {m['play_clk']} cycles {share(m['per_pal'], m['per_ntsc'], m['play_clk'])[1] / 256:.1f}"
                " times a frame: too much to load beside")
    return None


def slp_player(load, data, init, play):
    """True for a tune in SlopLoad's own player (music/player.asm): its
    jump table at the start of a page (init, play, stop, then the flags
    byte), init and play its first two jumps, "SLP1" after the flags. At
    $C000 a module's kit finds its stop and flags where it looks ($C006,
    $C009): voice 3 for the module's effects, the NTSC pitch table"""
    return (load & 255 == 0 and init == load and play == load + 3 and len(data) >= 14
            and data[0] == data[3] == data[6] == 0x4c and bytes(data[10:14]) == b'SLP1')


# memory that something else has while a tune plays, each a reason a tune
# is refused or kept from its place: the loader's, a module's scratch,
# -screenon's code and the chain's switch (slopload.py's SCREEN_AT2 to the
# exit, SCREEN_AT to CHAIN_AT, CHAIN_AT to $03FF), the I/O, and the banks a
# module or a picture is in most often
TAKEN = [(0x200, SCRATCH[1]), (0x2a7, 0x2f9), (0x334, 0x378), (0x378, 0x400), (0xc000, 0xd000), (0xd000, 0xe000),
         (0xe000, 0xfffa)] + [(lo, hi) for lo, hi, _ in LOADER_WS]


def fewer(ws, taken=TAKEN, most=16):
    """a workspace's runs, most at the most (what a .slm's readers take):
    those nearest each other made one, so it names the bytes between
    them too. Never over memory of taken's that the tune keeps clear of
    while others are left to join: a tune with a run below $0400 and one
    at $0800 was given the loader's core as well, and refused as a .slm
    where the .sid played (1.0-rc19 and before)"""
    ws = [tuple(r) for r in sorted(ws)]
    meets = lambda a, b: a[0] < b[1] and b[0] < a[1]
    clear = [t for t in taken if not any(meets(t, r) for r in ws)]
    while len(ws) > most:
        gaps = [(ws[k][1], ws[k + 1][0]) for k in range(len(ws) - 1)]
        i = min(range(len(gaps)), key=lambda k: (any(meets(gaps[k], t) for t in clear), gaps[k][1] - gaps[k][0]))
        ws[i:i + 2] = [(ws[i][0], ws[i + 1][1])]
    return ws


def write_slm(path, m):
    m = dict(m, workspace=fewer(m['workspace'], TAKEN + [(m['load'], m['load'] + len(m['data']))]))
    zp = bytearray(32)
    for a in m['zp']:
        zp[a >> 3] |= 1 << (a & 7)
    txt = lambda s: s.encode('latin-1', 'replace')[:32].ljust(32, b'\0')
    out = (b'SLM2' + struct.pack('<HHHHBBHHH', m['load'], len(m['data']), m['init'], m['play'],
                                  m['song'] - 1, m['flags'], m['per_pal'], m['per_ntsc'],
                                  min(65535, m['play_clk']))
           + bytes(zp) + bytes([len(m['workspace'])])
           + b''.join(struct.pack('<HH', lo, min(hi, 0xffff)) for lo, hi in m['workspace'])
           + struct.pack('<H', len(m['relocs'] or [])) + b''.join(struct.pack('<H', r) for r in m['relocs'] or [])
           + txt(m['name']) + txt(m['author']) + txt(m['released']) + m['data'])
    import fileguard as G
    G.write(path, out)


def slm_wrong(load, n, init, play, per_pal, per_ntsc, ws, relocs, count, zp, song=1):
    """what no .slm written here or by SID-SLM holds, or None: a damaged
    file (n: its tune's bytes; count: the bytes to move it lists; relocs:
    those, None when it can't move). SlopLoad 64 asks the same (ldslm)"""
    end = load + n
    if not n:
        return "no tune in it"
    if song > SONG_MAX:
        return f"song {song}: {SONG_MAX} is the last the loader can start"
    if end > 0x10000:
        return f"its tune, {n} bytes at ${load:04X}, runs past $FFFF"
    if not (per_pal and per_ntsc):
        return "no time between its play calls"
    if not load <= init < end:
        return f"its init, ${init:04X}, is outside its tune (${load:04X}-${end - 1:04X})"
    # (some tunes' init builds their play routine elsewhere: in the workspace)
    if not (load <= play < end or any(lo <= play < hi for lo, hi in ws) or play in zp):
        return f"its play routine, ${play:04X}, is outside its tune (${load:04X}-${end - 1:04X}) and workspace"
    if count > n:
        return f"{count} bytes to move, in a tune of {n}"
    if relocs and max(relocs) >= n:
        return f"a byte to move at {max(relocs)}, past its tune's {n}"
    if relocs and any(b <= a for a, b in zip(relocs, relocs[1:])):
        return "its bytes to move are out of order"
    return None


def slm_rates(per_pal, per_ntsc):
    """do a .slm's two times between play calls go together? They are one
    rate, on a PAL C64 and on an NTSC one (SID-SLM works them out in whole
    numbers: one or two off)"""
    return abs(per_pal * (263 * 64 * NTSC_FPS) / (312 * 64 * PAL_FPS) - per_ntsc) <= 4


def slm_trial(t):
    """a .slm's tune tried as long as a .sid's, for what the file can't be
    trusted to say: a damaged one's init or play can be an address in the
    tune and not the right one, and a store in it can go anywhere (a tape
    was made of one that wrote $02FF on its second call, and its program
    never started: 1.0-rc20 tried 300 calls, and looked at the first's
    stores only). Returns (what is wrong with it, or None; whether its
    first call shows it: a damaged file; what the trial found that the file
    doesn't list, as read_slm takes it: SID-SLM tries a tune for 3,000
    calls, -frames for as many as it is given)"""
    tt = dict(t, end=t['load'] + len(t['data']))
    listed = lambda a: a in t['zp'] if a < 0x100 else any(lo <= a < hi for lo, hi in t['workspace'])
    kept = lambda s: sorted(a for a in s.writes if not 0xd400 <= a < 0xd800)      # (the SID's aside)
    first = True
    try:
        for a in kept(run(tt, t['song'], 1)):       # init and one call: any .slm lists these
            if harmful(a):
                return f"its tune writes ${a:04X}, the loader's", True, None
            if not listed(a):
                return f"its tune writes ${a:04X}, which it doesn't list", True, None
        first = False
        # (a call too long to load beside: whoever reads it refuses it for that, and the rest could take hours)
        s = run(tt, t['song'], FRAMES, enough=lambda c: share(t['per_pal'], t['per_ntsc'], c)[0] < 25)
    except Exception as ex:
        return f"its tune doesn't run in the simulator: {ex}", first, None
    why = breaks(s) or (MASKED if s.masked else reads_icr(s, min(s.reads)) if s.reads else None)
    if why:
        return "its tune " + why, False, None
    bad = [a for a in kept(s) if harmful(a)]
    if bad:
        return f"its tune writes ${bad[0]:04X}, the loader's", False, None
    why = faded(s)
    if why:
        return "its tune " + why, False, None
    more = [a for a in kept(s) if not listed(a)]
    return None, False, dict(zp=[a for a in more if a < 0x100], workspace=F.ranges([a for a in more if a >= 0x200]),
                             play_clk=s.worst_clk)


_tried = {}                     # (a .slm's bytes: slm_trial()'s; a tape side reads one for each program)


def slm_tried(path, d, t):
    """slm_trial(), or what it said of these bytes before (kept with the
    stripped tunes, below; a refusal isn't)"""
    if d in _tried:
        return _tried[d]
    name = cache_name(path, 'slm')
    try:
        c = json.loads(Path(name).read_text())
        c = dict(zp=[int(a) for a in c['zp']], workspace=[(int(lo), int(hi)) for lo, hi in c['workspace']],
                 play_clk=int(c['play_clk']))
        _tried[d] = None, False, c
    except (OSError, ValueError, KeyError, TypeError, OverflowError):
        _tried[d] = slm_trial(t)
        if _tried[d][0] is None:
            cache_write(name, _tried[d][2])
    return _tried[d]


def read_slm(path):
    d = Path(path).read_bytes()
    if d[:4] not in (b'SLM1', b'SLM2'):
        raise Refused(f"{path}: not a .slm file")
    try:
        t = _read_slm(path, d)
    except (struct.error, IndexError):
        t = None
    if t is None or len(t['data']) != t['n']:
        raise Refused(f"{path}: a .slm cut short")
    n, count = t.pop('n'), t.pop('count')
    wrong = slm_wrong(t['load'], n, t['init'], t['play'], t['per_pal'], t['per_ntsc'], t['workspace'],
                      t['relocs'], count, t['zp'], t['song'])
    if wrong is None and not slm_rates(t['per_pal'], t['per_ntsc']):
        wrong = "its times between play calls on PAL and on NTSC aren't one rate"
    if wrong:
        raise Refused(f"{path}: a damaged .slm ({wrong})")
    wrong, first, more = slm_tried(path, d, t)
    if wrong:
        raise Refused(f"{path}: a damaged .slm ({wrong})" if first else
                      f"{path}: {wrong} (tried for {FRAMES} play calls: a damaged .slm, or one made with a shorter"
                      " trial or by an older SlopLoad: make it again with tools/sidstrip.py)")
    # (what it says of itself, and what it did beside that)
    return dict(t, zp=sorted(set(t['zp']) | set(more['zp'])), workspace=sorted(t['workspace'] + more['workspace']),
                play_clk=max(t['play_clk'], more['play_clk']))


def _read_slm(path, d):
    load, n, init, play, song, flags, pp, pn, pc = struct.unpack('<HHHHBBHHH', d[4:20])
    if d[:4] == b'SLM1':                # (instructions then: about 3.4 cycles each, so 4)
        pc = min(65535, pc * 4)
    zp = [a for a in range(256) if d[20 + (a >> 3)] >> (a & 7) & 1]
    k = d[52]
    ws = [struct.unpack('<HH', d[53 + 4 * i:57 + 4 * i]) for i in range(k)]
    o = 53 + 4 * k
    nr = struct.unpack('<H', d[o:o + 2])[0]
    relocs = list(struct.unpack(f'<{nr}H', d[o + 2:o + 2 + 2 * nr])) if flags & 8 else None
    o += 2 + 2 * nr
    txt = lambda b: b.split(b'\0')[0].decode('latin-1')
    return dict(path=path, name=txt(d[o:o + 32]), author=txt(d[o + 32:o + 64]), n=n, count=nr,
                released=txt(d[o + 64:o + 96]), load=load, data=d[o + 96:o + 96 + n], init=init,
                play=play, song=song + 1, flags=flags, per_pal=pp, per_ntsc=pn, play_clk=pc,
                play_cycles=None,
                zp=zp, workspace=[tuple(w) for w in ws], cia=bool(flags & 4), relocs=relocs,
                reloc_why=None if relocs is not None else "stripped without moving",
                hz=PAL_FPS * 312 * 64 / pp if pp else 0.0, patched=[], clock=('NTSC' if not flags & 1 else 'PAL'))


def load_music(path, song=None, prg=None):
    """a .sid (stripped now, or found stripped in the cache), a .slm
    (stripped before) or, with prg (read_prg's keywords), a PRG tune"""
    if path.lower().endswith('.slm'):
        return read_slm(path)
    hit = cache_get(path, song, prg)
    if hit:
        if prg is not None:                 # (a PRG tune's name is its file's, not
            hit['name'] = F.read_prg(path, **prg)['name']     # its bytes')
        return hit
    m = strip(path, song, prg=prg)
    cache_put(path, song, m, prg)
    return m


# Stripping a .sid runs its tune for 15,000 frames, three times over
# (about 20 seconds); what comes of it depends only on the file, the song
# and this code. So it is kept in ~/.cache/slopload/sid (XDG_CACHE_HOME),
# by the file's SHA-256, the song and the code's, and found there the next
# time (what a .slm's trial found too: 5 seconds). A refusal isn't kept
# (it is quick to find again); a cache that can't be written is no cache.
def cache_name(path, song, prg=None):
    import hashlib
    h = hashlib.sha256(Path(path).read_bytes())
    if prg is not None:                     # (a PRG tune: how it is called)
        h.update(json.dumps(sorted(prg.items())).encode())
    for src in tool_sources():
        h.update(Path(src).read_bytes())
    base = os.environ.get('XDG_CACHE_HOME') or os.path.join(os.path.expanduser('~'), '.cache')
    return os.path.join(base, 'slopload', 'sid', f"{h.hexdigest()[:40]}-{song if song is not None else 'default'}.json")


def tool_sources():
    """the files a stripped tune comes out of: every cache of one is keyed
    by them (this one, tools/c64build.py's demo .slm files, OZ GOLD's
    music.asm): the simulator and its opcode tables too"""
    return ([os.path.join(HERE, f) for f in ('sidstrip.py', 'sidfile.py', 'sidreloc.py', 'asm6502.py')]
            + [os.path.join(os.path.dirname(HERE), 'tests', 'sim6502.py')])


def cache_get(path, song, prg=None):
    try:
        c = json.load(open(cache_name(path, song, prg)))
    except (OSError, ValueError):
        return None
    try:
        c['data'] = bytes.fromhex(c['data'])
        c['workspace'] = [tuple(w) for w in c['workspace']]
        c['patched'] = [tuple(p) for p in c['patched']]
        c['path'] = path
    except (KeyError, TypeError, ValueError):
        return None
    return c


def cache_put(path, song, m, prg=None):
    try:
        name = cache_name(path, song, prg)
    except OSError:
        return
    cache_write(name, dict(m, data=bytes(m['data']).hex()))


def cache_write(name, c):
    import tempfile
    try:
        os.makedirs(os.path.dirname(name), exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(name), suffix='.tmp')
        with os.fdopen(fd, 'w') as fh:
            json.dump(c, fh)
        os.replace(tmp, name)
    except (OSError, TypeError, ValueError):
        pass


def report(m):
    end = m['load'] + len(m['data'])
    p = m.get('prg')
    if p:
        print(f"{m['name']}: a PRG tune, made for {'NTSC' if p['ntsc'] else 'PAL'}")
        print(f"  ${m['load']:04X}-${end - 1:04X} ({len(m['data'])} bytes), init lda #${p['a']:02X}"
              f" : jsr ${m['init']:04X}, play jsr ${m['play']:04X}")
    else:
        print(f"{m['name']} / {m['author']} / {m['released']}")
        print(f"  song {m['song']} of {m.get('songs', '?')}, ${m['load']:04X}-${end - 1:04X}"
              f" ({len(m['data'])} bytes), init ${m['init']:04X}, play ${m['play']:04X}")
    c = m.get('cut')
    if c and c.get('after'):
        a = c['after']
        print(f"  cut to this song as its init leaves it: {len(m['data'])} of the tune's {c['of']} bytes,"
              f" the {c['pages']} pages the song uses in {c['frames']} play calls (and its code could"
              f" reach), packed together, and an init of {a['stub'][1] - a['stub'][0]} bytes that sets"
              f" again what the tune's init set ({a['zp']} zero page bytes, {a['sid']} SID writes"
              + (", the CIA's timer" if a['cia'] else "") + "); plays the same")
    elif c:
        print(f"  cut to this song: {len(m['data'])} of the tune's {c['of']} bytes, the {c['pages']}"
              f" of its {c['of_pages']} pages the song uses in {c['frames']} play calls (and its code"
              " could reach), packed together; plays the same")
    if len(m['data']) > TUNE_MAX:
        more = (": -cut keeps only this song's part" if not c and (m.get('songs') or 1) > 1 else "")
        print(f"  over {TUNE_MAX} bytes: SlopLoad 64 takes {TUNE_MAX} at most{more}")
    rate = (f"{p['calls']} times a frame ({m['hz']:.1f} a second)" if p and p['calls'] > 1 else
            f"CIA timed ({m['hz']:.1f} a second)" if m['cia'] else
            f"once a frame ({m['hz']:.1f} a second)")
    clk = f"{m['play_clk']} cycles (jsr+rts included)" + (
        f", {m['play_cycles']} instructions" if m.get('play_cycles') is not None else "")
    print(f"  plays {rate}; every {m['per_pal'] / 64:.1f} raster lines on PAL,"
          f" {m['per_ntsc'] / 64:.1f} on NTSC; longest play call {clk}")
    print(f"  zero page: {' '.join(f'${a:02X}' for a in m['zp']) or 'none'}")
    if m['workspace']:
        print(f"  workspace: {', '.join(f'${a:04X}-${b - 1:04X}' for a, b in m['workspace'])}")
    for pc, lo, hi in m['patched']:
        if lo is None:
            print(f"  taken out: the {f'read of ${hi:04X}' if hi else 'SEI'} at ${pc:04X} (the loader "
                  + ("finds there that the tape was stopped)" if hi == 0xdd0d else "reads the tape by interrupts)"))
            continue
        what = f"${lo:04X}" + (f"-${hi:04X}" if hi != lo else "")
        print(f"  taken out: the store at ${pc:04X} (to {what})")
    if m['relocs'] is not None:
        print(f"  can be moved: {len(m['relocs'])} address bytes (a test move plays the same)")
    else:
        print(f"  plays only where it is: {m['reloc_why']}")
    if m.get('unset'):
        print(f"  note: {UNSET}")
    alone, beside = show_ok(m), game_ok(m)
    if alone:
        beside = alone                              # (the loader's memory is its own beside a module too)
    print(f"  alone or with a picture: {'yes' if not alone else 'no, ' + alone};"
          f" with a module: {'yes' if not beside else 'no' if alone else 'no, ' + beside}")


def tool(argv):
    if not argv or any(a.lower() in ('-h', '-help', '--help') for a in argv):
        print(__doc__)
        return 0 if argv else 1
    valued = ('-song', '-frames', '-init', '-inita', '-play', '-calls', '-clock')
    import fileguard as G
    pos, opts = [], {}
    args = iter(argv)
    for arg in args:
        if arg in opts:
            print(f"sidstrip: duplicate option {arg}", file=sys.stderr)
            return 1
        if arg in valued:
            value = next(args, None)
            if value is None or not value.strip():
                print(f"sidstrip: {arg} needs a value", file=sys.stderr)
                return 1
            opts[arg] = value
        elif arg == '-cut':
            opts[arg] = True
        elif arg.startswith('-'):
            print(f"sidstrip: unknown option {arg}", file=sys.stderr)
            return 1
        else:
            pos.append(arg)
    if len(pos) not in (1, 2):
        print("sidstrip: expected a tune and optionally one output file", file=sys.stderr)
        return 1
    if pos[0].lower().endswith('.slm'):         # (read as a PRG tune, it was called a crash)
        print(f"sidstrip: {pos[0]} is a .slm already: nothing to strip", file=sys.stderr)
        return 1
    try:
        song = G.whole(opts['-song']) if '-song' in opts else None
        frames = G.whole(opts.get('-frames', 15000))
    except ValueError:
        print("sidstrip: -song and -frames need a number", file=sys.stderr)
        return 1
    given = {k[1:]: opts[k] for k in valued[2:] if k in opts}
    try:
        if len(pos) > 1:                        # asked before the work: not over the tune it reads
            G.output(pos[1], [pos[0]])
        prg = None
        if not F.is_sid(pos[0]):                # a PRG tune: called as given
            if song is not None:
                raise Refused("-song is a .sid's: a PRG tune's song is init's A (-inita)")
            prg = prg_opts(**given)
        elif given:
            raise Refused(f"-{sorted(given)[0]} is for a PRG tune: a .sid says it itself")
        m = strip(pos[0], song, frames, cut='-cut' in opts, prg=prg)
    except (Refused, F.Bad, G.Refused) as ex:
        print(f"sidstrip: {ex}", file=sys.stderr)
        return 1
    except OSError as ex:
        print(f"sidstrip: {G.said(ex)}", file=sys.stderr)
        return 1
    report(m)
    if len(pos) > 1:
        try:
            write_slm(pos[1], m)
        except (OSError, G.Refused) as ex:
            print(f"sidstrip: {G.said(ex)}", file=sys.stderr)
            return 1
        print(f"  wrote {pos[1]}")
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
