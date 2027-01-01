#!/usr/bin/env python3
"""DECK-CHECK (c64/deckcheck.asm) in Python: its test tape, and what it
makes of that tape read back, in the whole numbers the C64 uses. The
tests compare the two number for number.

    deckmodel.py -write test.tap        the test tape, as DECK-CHECK writes it
    deckmodel.py -read dump.tap [-jitter N]
                                        what DECK-CHECK says of that tape read back
                                        (-jitter N: a module's, 0 to 64 cycles)

The tape is tools/realtape.py's calibration tape in its form (a leader,
then a section for each pulse set: a pilot, a sync, a marker of 12 known
pulses, 6,144 more, 400 pilot pulses), with the pulse sets SlopLoad 64
writes (SETS: its shortest pulse is 208 cycles, screen off too) and a
sequence a C64 can make itself (symbols(): a 16-bit shift register).
Two things say which section is which without knowing the deck's speed
(sets are 3% apart, less than a deck's wow moves a pilot): each ends on
two pulses four times a pilot pulse's length, which no pilot holds (nor
half or twice the next pilot's: a new run's first bounds), and the
pilot after them is 2,000 pulses and 16 more for each set before it.
realtape.analyse(pulses, SETS, seq=SEQ) reads the tape on a PC.

What DECK-CHECK measures, each pulse timed by its own interrupt to
within a few cycles (read(): a list of pulse lengths in, its numbers
out):

- for each section the quantum h as realtape.analyse takes it, from the
  pilot (S: its last 1,024 pulses in whole blocks of 64, h = S / 4096);
  which set it is from its pilot's length, checked against its marker
  (the m it fits best);
- over its 6,156 known pulses: how far the worst one of each kind fell
  from its place (the margin left, as realtape.analyse's), the pulses
  that would be misread, the slow drift over each 128 pulses (wow), and
  the scatter between a pulse and the last one before it of the same
  kind after the same neighbour (flutter: realtape's, less the drift and
  the neighbour's shift, which such a pair shares).

And what it then says: the fastest speed of SlopLoad 64's whose pulse
sets all keep 15% of h after the loader's own timing (8 cycles with the
screen off, a module's jitter with one running): realtape.safe_at's
rule, for the one speed SlopLoad 64 has (recommend()).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import taplib as T  # noqa: E402
import realtape as R  # noqa: E402
import slopload as S  # noqa: E402

PMIN = 208                      # SlopLoad 64's shortest pulse (tools/c64model.py's PMIN)
SETS = [(h, 4 if h < 72 else 3 if h < 104 else 2) for h in range(52, 128, 4)]
MARKER = R.CAL_MARKER
NSYM = R.CAL_SYMBOLS            # 6,144 after the marker
LEADER = 256                    # the leader's pulse (realtape's: T.pulse(0, 64))
LEADER_N = int(5 * T.PAL_HZ / 256)
PILOT_N, PILOT_STEP, TRAILER_N, END_N = 2000, 16, 400, 2000
GAP_N = 2                       # after a trailer: pulses of 16h
LFSR_SEED, LFSR_TAPS = 0xace1, 0xb400
JITTER = 48                     # a module's, unless said (slopload.py's GAME_JITTER_DEFAULT)
SPEEDS = list(S.SPEEDS)

RING = 1024                     # pilot pulses summed (the last ones before the sync)
WINDOW = 128                    # pulses a wow window


def symbols(n=NSYM, seed=LFSR_SEED):
    """the known classes after the marker: a 16-bit shift register (taps
    $b400, the longest cycle), two steps a symbol, the first bit out the
    high one"""
    s, out = seed, []
    for _ in range(n):
        k = 0
        for _ in range(2):
            bit = s & 1
            s >>= 1
            if bit:
                s ^= LFSR_TAPS
            k = k << 1 | bit
        out.append(k)
    return out


SEQ = symbols()
WANT = MARKER + SEQ


def packed(classes):
    """four classes a byte, the first in bits 7-6 (the writer's bytes)"""
    assert len(classes) % 4 == 0
    return bytes(classes[i] << 6 | classes[i + 1] << 4 | classes[i + 2] << 2 | classes[i + 3]
                 for i in range(0, len(classes), 4))


def psets(hmin):
    """the pulse sets SlopLoad 64 may write with a quantum of hmin or more
    (slopload.py's pulse_sets, every pulse PMIN or longer): for each m the
    least h; a set with the same h and a bigger m is left out"""
    return S.pulse_sets(hmin, PMIN)


def boot_sets(n):
    return psets(S.boot_hmin(n))


def live_sets(n, jit=JITTER):
    return psets(S.game_hmin(n, jit))


assert all(hm in SETS for n in SPEEDS for j in (0, 48, 56, 64) for hm in boot_sets(n) + live_sets(n, j))
assert all(any(hm in boot_sets(n) + live_sets(n, 0) for n in SPEEDS) for hm in SETS)


def tape():
    """the test tape's pulses (cycles), as DECK-CHECK writes them"""
    p = [LEADER] * LEADER_N
    for j, (h, m) in enumerate(SETS):
        p += [4 * h] * (PILOT_N + PILOT_STEP * j) + [10 * h]
        p += [(m + 2 * k) * h for k in WANT]
        p += [4 * h] * TRAILER_N + [16 * h] * GAP_N
    p += [LEADER] * END_N
    return p


def steps():
    """the writer's steps: (pulses, a run's half-pulse latch or None for
    the known classes, the set's number)"""
    out = [(LEADER_N, LEADER // 2 - 1, 0)]
    for i, (h, m) in enumerate(SETS):
        out += [(PILOT_N + PILOT_STEP * i, 2 * h - 1, i), (1, 5 * h - 1, i), (len(WANT), None, i),
                (TRAILER_N, 2 * h - 1, i), (GAP_N, 8 * h - 1, i)]
    out.append((END_N, LEADER // 2 - 1, 0))
    return out


# ---------------------------------------------------------------- the reader

def isqrt(v):
    r = 0
    bit = 1 << 30
    while bit > v:
        bit >>= 2
    while bit:
        if v >= r + bit:
            v -= r + bit
            r = (r >> 1) + bit
        else:
            r >>= 1
        bit >>= 2
    return r


def clamp8(v):
    return -128 if v < -128 else 127 if v > 127 else v


class Reader:
    """DECK-CHECK's reading of a test tape: feed() it pulse lengths
    (cycles, as its interrupt timed them)."""

    def __init__(self):
        self.res = [None] * len(SETS)
        self.found = 0              # sections with a sync
        self.unknown = 0            # ... that fitted no set
        self.log = []               # (set, S, its 6,156 pulses): for the tests
        self._pilot()

    # ---- looking for a pilot (the C64 does this part in its interrupt)
    def _pilot(self):
        self.state = 'pilot'
        self.run = 0                # pilot pulses in a row (two bytes, as the C64 counts)
        self.rejrun = 0             # the run at the last pulse out of bounds
        self.lo, self.hi, self.slo, self.shi = 0xffff, 0, 0xffff, 0     # (no pulse fits)
        self.acc = 0                # the block's time so far
        self.an, self.half = 32, 0  # pulses the half block still takes
        self.pend1 = self.pend2 = None      # the bounds from the last block's mean, waiting
        self.blocks = []            # the last 16 blocks' sums

    def feed(self, p):
        p &= 0xffff
        if self.state == 'pilot':
            if self.lo <= p <= self.hi:
                # a pilot pulse. Blocks of 64: a block's time is the clock
                # at its end less the clock at its start (a pulse passed
                # over inside it is in that); its mean sets the bounds for
                # a pilot pulse from the next block's middle on and for a
                # sync from its end on (one pulse alone is the deck's
                # flutter off: bounds from it threw good pulses out)
                self.acc += p
                self.run = (self.run + 1) & 0xffff
                self.an -= 1
                if self.an == 0:
                    self.an = 32
                    self.half ^= 1
                    if self.half:
                        if self.pend1:
                            self.lo, self.hi = self.pend1
                            self.pend1 = None
                    else:
                        if self.pend2:
                            self.slo, self.shi = self.pend2
                            self.pend2 = None
                        blk = self.acc & 0xffff
                        self.blocks = (self.blocks + [blk])[-RING // 64:]
                        v = blk >> 6
                        self.pend1 = (v - (v >> 3) - (v >> 5), v + (v >> 3) + (v >> 5))
                        self.pend2 = (2 * v + (v >> 3), 3 * v - (v >> 3))
                        self.acc = 0
            elif self.run >= RING and self.slo <= p < self.shi:
                self.found += 1
                self.s = sum(self.blocks)       # the last 1,024 pulses in whole blocks
                self.state = 'marker'
                self.mk = []
            elif self.run != self.rejrun:
                self.rejrun = self.run          # one out of place: passed over
                self.acc += p
            else:
                # the second with no pilot pulse between: a new run after
                # it, a half either way of it until a block is in
                slo, shi = self.slo, self.shi
                self._pilot()
                self.rejrun = 0xffff
                self.slo, self.shi = slo, shi   # (not looked at before 1,024 pulses)
                self.lo, self.hi = p - (p >> 1), p + (p >> 1)
        elif self.state == 'marker':
            self.mk.append(p)
            if len(self.mk) == len(MARKER):
                self._identify()
        else:
            self._stat(p)
            if self.i == len(WANT):
                self._finish()

    def _identify(self):
        s = self.s
        best = None
        for m in (2, 3, 4):
            nom = [((m + 2 * k) * s + 2048) >> 12 for k in range(4)]
            fit = min(65535, sum(abs(p - nom[k]) for p, k in zip(self.mk, MARKER)))
            if best is None or fit < best[0]:
                best = (fit, m)
        fit, m = best
        # which set: its pilot's pulses (the run began after the second, the
        # two long ones before it; a few may have dropped out, or been doubled)
        j = (self.run + 2 - PILOT_N + PILOT_STEP // 2) // PILOT_STEP if self.run + 2 >= PILOT_N - PILOT_STEP // 2 else -1
        if not (0 <= j < len(SETS)) or SETS[j][1] != m or fit >= (3 * s) >> 11:
            self.unknown += 1               # (the marker: a mean of half a quantum off isn't one)
            self._pilot()
            return
        self.j, self.m = j, m
        self.nom = [((m + 2 * k) * s + 2048) >> 12 for k in range(4)]
        self.elo = [(((m + 2 * k - 1) if k else 1) * s + 4095) >> 12 for k in range(4)]
        self.ehi = [(((m + 2 * k + 1) if k < 3 else 12) * s + 4095) >> 12 for k in range(4)]
        self.maxpos, self.minneg, self.mindev0, self.maxdev3 = -128, 127, 127, -128
        self.errors = self.sumsq = self.ne = 0
        self.last = [0] * 16        # (each pair's last pulse: as if in its place, to begin)
        self.g = self.u = self.wc = self.nwin = 0
        self.wmax, self.wmin = -32768, 32767
        self.i = 0
        self.prev = 3               # (the sync: the first known pulse counts as the rest do)
        self.pulses = []
        self.state = 'data'
        for p in self.mk:
            self._stat(p)

    def _stat(self, p):
        k = WANT[self.i]
        self.pulses.append(p)
        dev = ((p - self.nom[k] + 32768) & 0xffff) - 32768      # (16 bits, as the C64's)
        d = clamp8(dev)
        if p < self.elo[k] or p >= self.ehi[k]:
            if self.errors < 65535:
                self.errors += 1
        self.g += p
        self.u += self.m + 2 * k
        self.wc += 1
        if self.wc == WINDOW:
            e = (self.u * self.s + 2048) >> 12
            diff = ((self.g - e + 32768) & 0xffff) - 32768      # (16 bits, as the C64's clock gives it)
            q = min(32767, (abs(diff) << 16) // e)
            q = q if diff >= 0 else -q
            self.wmax = max(self.wmax, q)
            self.wmin = min(self.wmin, q)
            self.nwin += 1
            self.g = self.u = self.wc = 0
        if k < 3:
            self.maxpos = max(self.maxpos, d)
        if k:
            self.minneg = min(self.minneg, d)
        if k == 0:
            self.mindev0 = min(self.mindev0, d)
        if k == 3:
            self.maxdev3 = max(self.maxdev3, d)
        pair = self.prev * 4 + k
        e = abs(d - self.last[pair])
        self.sumsq += e * e
        self.ne += 1
        self.last[pair] = d
        self.prev = k
        self.i += 1

    def _finish(self):
        self.res[self.j] = dict(s=self.s, maxpos=self.maxpos, minneg=self.minneg, mindev0=self.mindev0,
                                maxdev3=self.maxdev3, errors=self.errors, wmax=self.wmax, wmin=self.wmin,
                                nwin=self.nwin, sumsq=self.sumsq, ne=self.ne)
        self.log.append((self.j, self.s, self.pulses))
        self._pilot()


def read(pulses):
    r = Reader()
    for p in pulses:
        r.feed(int(p))
    return r


# ---------------------------------------------------------------- what it shows

def margin256(j, r):
    """the margin left in the section's worst pulse, in 1/256 of a cycle
    as the machine counted them (below 0: misread)"""
    m = SETS[j][1]
    hfix = r['s'] >> 4
    return min(hfix - 256 * r['maxpos'], hfix + 256 * r['minneg'],
               (m - 1) * hfix + 256 * r['mindev0'], (6 - m) * hfix - 256 * r['maxdev3'])


def safe(j, r, extra):
    """realtape.safe_at: the margin, as cycles of the set's own quantum,
    less extra, is 15% of the quantum or more"""
    if r is None:
        return False
    h = SETS[j][0]
    m256 = margin256(j, r)
    return m256 >= 0 and m256 * h * 320 >= (20 * extra + 3 * h) * r['s']


def shown(j, r):
    """a set's line: its speed (0.1%), wow (0.01%, +-), flutter and margin
    (tenths of a cycle of its own quantum), pulses misread"""
    h = SETS[j][0]
    s = r['s']
    m256 = margin256(j, r)
    mn = abs(m256) * h * 160 // s
    v = 50 * (r['sumsq'] // r['ne']) + 50 * (r['sumsq'] % r['ne']) // r['ne'] if r['ne'] else 0
    return dict(speed=(h * 4096000 + s // 2) // s,
                wow=((r['wmax'] - r['wmin']) * 10000) >> 17 if r['nwin'] else 0,
                flutter=(isqrt(v) * h * 4096 + s // 2) // s,
                margin=mn if m256 >= 0 else -mn, errors=r['errors'])


def recommend(res, jit=JITTER):
    """(with a module, screen off): SlopLoad 64's fastest speed whose
    pulse sets are all safe on this deck; None: none is"""
    def ok(sets, extra):
        return all(safe(SETS.index(hm), res[SETS.index(hm)], extra) for hm in sets)
    off = [n for n in SPEEDS if ok(boot_sets(n), 8)]
    mod = [n for n in off if ok(live_sets(n, jit), jit)]
    return (max(mod) if mod else None, max(off) if off else None)


def section(j, s, pulses):
    """a section's record from its S and its 6,156 pulses (the tests: the
    pulses as DECK-CHECK timed them)"""
    r = Reader()
    r.state, r.s, r.run = 'marker', s, PILOT_N + PILOT_STEP * j - 2
    r.mk = []
    for p in pulses:
        r.feed(p)
    return r.res[j]


def summary(rd, jit=JITTER):
    """the first screen's numbers (rd: a Reader, or its list of records)"""
    res = rd.res if isinstance(rd, Reader) else rd
    rows = [(j, shown(j, r)) for j, r in enumerate(res) if r]
    sp = (sum(s['speed'] for _, s in rows) + len(rows) // 2) // len(rows) if rows else 0
    mod, off = recommend(res, jit)
    return dict(sets=len(rows), speed=sp, wow=max((s['wow'] for _, s in rows), default=0),
                flutter=max((s['flutter'] for _, s in rows), default=0),
                errors=min(65535, sum(s['errors'] for _, s in rows)), module=mod, off=off)


def tenth(v):
    return f"{'-' if v < 0 else ''}{abs(v) // 10}.{abs(v) % 10}"


def report(rd, jit=JITTER):
    sm = summary(rd, jit)
    out = [f"sets read   {sm['sets']} of {len(SETS)}",
           f"tape speed  {tenth(sm['speed'])}%",
           f"wow         +-{sm['wow'] // 100}.{sm['wow'] % 100:02d}%",
           f"flutter     {tenth(sm['flutter'])} cycles",
           f"misread     {sm['errors']}",
           f"with a module (jitter {jit}): speed {sm['module'] if sm['module'] is not None else 'none safe'}",
           f"screen off: speed {sm['off'] if sm['off'] is not None else 'none safe'}",
           "  h m  speed   wow   flut  margin  bad"]
    for j, r in enumerate(rd.res):
        h, m = SETS[j]
        if r is None:
            out.append(f"{h:3d} {m}  not read")
            continue
        s = shown(j, r)
        out.append(f"{h:3d} {m} {tenth(s['speed']):>6s} {s['wow'] // 100}.{s['wow'] % 100:02d} {tenth(s['flutter']):>6s}"
                   f" {tenth(s['margin']):>7s} {s['errors']:4d}")
    return out


def screens(res, jit=JITTER):
    """DECK-CHECK's two screens' rows under their title, from a list of
    records: the first screen, then every set's line"""
    sm = summary(res, jit)

    def spd(n):
        return 'none' if n is None else str(n)
    first = [f"sets read   {sm['sets']} of {len(SETS)}",
             f"tape speed  {tenth(sm['speed'])}%",
             f"wow         +-{sm['wow'] // 100}.{sm['wow'] % 100:02d}%",
             f"flutter     {tenth(sm['flutter'])} cycles",
             f"misread     {sm['errors']} pulses",
             "",
             "slopload 64's speed (line 6) for tapes",
             "written and loaded on this deck:",
             "",
             f"with a module {spd(sm['module'])} (its jitter {jit})",
             f"screen off    {spd(sm['off'])}"]
    if sm['sets'] < len(SETS):
        first += ["", "(a set not read counts as not safe)"]
    table = ["  h m  speed   wow  flut margin  bad"]
    for j, r in enumerate(res):
        h, m = SETS[j]
        if r is None:
            table.append(f"{h:3d} {m}  not read")
            continue
        s = shown(j, r)
        wow = f"{s['wow'] // 100}.{s['wow'] % 100:02d}"
        table.append(f"{h:3d} {m}{tenth(s['speed']):>7s}{wow:>6s}{tenth(s['flutter']):>6s}"
                     f"{tenth(s['margin']):>7s}{s['errors']:5d}")
    return first, table


WATCH_N = 128                   # pulses a picture of the live view
BARS = (0x20, 0x64, 0x6f, 0x79, 0x62, 0xf8, 0xf7, 0xe3, 0xa0)     # a cell filled from the bottom, in eighths


def watch(batch):
    """DECK-CHECK's live view of a batch of pulse lengths (any tape's):
    the commonest length to 8 cycles, the mean of the pulses within 40 of
    it (the centre), and the 39 columns of 2 cycles about that; the
    spread of the pulses in them, and how many lie outside"""
    hist = [0] * 256
    for p in batch:
        hist[min(p >> 3, 255)] += 1
    c0 = hist.index(max(hist)) * 8 + 4
    near = [p for p in batch if abs(p - c0) <= 40]
    centre = (sum(near) + len(near) // 2) // len(near)
    inw = [p for p in batch if abs(p - centre) <= 38]
    cols = [0] * 39
    for p in inw:
        cols[(p - centre + 38) >> 1] += 1
    return dict(n=len(batch), centre=centre, spread=max(inw) - min(inw) if inw else 0,
                others=len(batch) - len(inw), cols=cols)


def watch_screen(w):
    """its numbers' rows, and the picture's 10 rows of 39 screen codes"""
    rows = [f"pulse       {w['centre']:4d} cycles", f"spread      {w['spread']:4d} cycles",
            f"others      {w['others']:4d} of {w['n']:3d}"]
    pic = []
    for r in range(9, -1, -1):              # the top row first
        pic.append([BARS[max(0, min(8, min(2 * c, 80) - 8 * r))] for c in w['cols']])
    return rows, pic


def pc_view(pulses, jit=JITTER):
    """the same tape as tools/realtape.py judges it: its analysis, and
    (with a module, screen off) by its safe_at"""
    res = R.analyse(pulses, SETS, seq=SEQ)

    def ok(sets, extra):
        return all(R.safe_at(res, h, m, extra, False) for h, m in sets)
    off = [n for n in SPEEDS if ok(boot_sets(n), 8)]
    mod = [n for n in off if ok(live_sets(n, jit), jit)]
    return res, (max(mod) if mod else None, max(off) if off else None)


def tool():
    import fileguard as G
    a = sys.argv[1:]
    if not a or any(x.lower() in ('-h', '-help', '--help') for x in a):
        print(__doc__)
        return 0 if a else 1
    try:
        given, _ = G.arguments(a, values=('write', 'read', 'jitter'), most=0,
                               usage='deckmodel.py -write test.tap, or deckmodel.py -read copy.tap [-jitter N]')
        if ('write' in given) == ('read' in given):
            raise G.Refused("-write TEST.tap or -read COPY.tap: one of them")
        for name in ('write', 'read'):
            if given.get(name, '').startswith('-'):
                raise G.Refused(f"-{name} needs a file's name, not {given[name]}")
        jit = JITTER
        if 'jitter' in given and 'write' in given:
            raise G.Refused("-jitter goes with -read: the test tape is the same for every module")
        if 'jitter' in given:
            try:
                jit = G.whole(given['jitter'])
            except ValueError:
                jit = -1
            if not 0 <= jit <= 64:              # (as DECK-CHECK's line 5 takes it)
                raise G.Refused("-jitter needs a number, 0 to 64 (cycles)")
        if 'write' in given:
            out = given['write']
            G.output(out)
            with G.saving(out) as staged:
                T.tap_write(staged, tape())
            print(f"{out}: the test tape, {len(SETS)} pulse sets, {sum(tape()) / T.PAL_HZ:.0f} seconds")
        else:
            print('\n'.join(report(read(T.tap_either(given['read'])), jit)))
    except (G.Refused, OSError, ValueError) as ex:  # (a place it can't write, no such file, not a .tap)
        print(f"deckmodel: {G.said(ex)}", file=sys.stderr)
        return 1
    return 0


def main():
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool()


if __name__ == '__main__':
    sys.exit(main())
