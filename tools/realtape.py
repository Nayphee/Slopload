"""Real cassette support: a calibration tape, the analysis of a dump of it
read back from a real deck, and precompensation.

The workflow (the same idea as slushload's -calibrate / -wptable_create):

  1. slopload.py -calibrate cal.tap         a tape with every speed on it
  2. record cal.tap to a cassette, then dump that cassette back to a .tap
     with the same deck (TAPuino, DC2N, Ultimate's tape capture ...)
  3. slopload.py -analyse dump.tap [-out deck.json]
        per speed: how far each pulse class spreads, the slow speed drift
        (wow), the fast scatter (flutter), how much a pulse's neighbour
        shifts it (peak shift), the margin left, and which speeds this
        deck can carry with a module running and with the screen off.
        It writes deck.json for step 4.
  4. slopload.py game.prg game.tap -precomp deck.json ...
        writes each pulse shorter or longer by what the deck was measured
        to do to it after the pulse before.

Lengths are kept relative to the quantum h, since the loader measures h
again on every block's pilot: a deck that runs 3% fast just looks like
a slightly different h.
"""
import math
import random

import taplib as T

CAL_SEED = 0x1d872b41
CAL_SYMBOLS = 6144          # per speed
CAL_MARKER = [3, 0, 3, 3, 0, 0, 3, 1, 2, 3, 2, 1]   # after the sync pulse


def cal_symbols(seed=CAL_SEED, n=CAL_SYMBOLS):
    """The known class sequence: every pair of neighbours many times."""
    r = random.Random(seed)
    return [r.randrange(4) for _ in range(n)]


def calibration_tap(path, sets, seq=None):
    """sets: list of (h, m) pulse sets, as the tool will use them. Each
    section: a 4h pilot, a 10h sync, then the known classes in pulse set
    m (seq: another sequence than cal_symbols(), as DECK-CHECK's on a
    C64: tools/deckmodel.py). Returns the pulse list written."""
    p = [T.pulse(0, 64)] * int(5 * T.PAL_HZ / 256)        # 5 s: deck up to speed
    seq = cal_symbols() if seq is None else seq
    for h, m in sets:
        p += [T.pulse(0, h)] * 2000
        p += [T.pulse(3, h)]
        p += [T.pulse(k, h, m) for k in CAL_MARKER]
        p += [T.pulse(k, h, m) for k in seq]
        p += [T.pulse(0, h)] * 400
    p += [T.pulse(0, 64)] * 2000
    T.tap_write(path, p)
    return p


def find_sections(pulses):
    """Where calibration sections may be: a class-3 sync pulse after 1000
    near-equal pilot pulses (within 15%: a deck's flutter and a .tap's
    8-cycle steps spread them). Returns (start of data, pilot pulse length:
    the mean of the middle 80%, finer than the steps). Every such place:
    two pulses run together by a dropout in a pilot look like a sync, with
    the real one still to come; checked() says which are sections."""
    out = []
    n = len(pulses)
    for j in range(1000, n):
        # (a pulse of no length: a damaged capture's, and no pilot's neighbour)
        if pulses[j - 1] > 0 and 2.1 < pulses[j] / pulses[j - 1] < 2.9:
            run = sorted(pulses[j - 1000:j])
            mid = run[500]
            if run[10] > 0.85 * mid and run[989] < 1.15 * mid:
                out.append((j + 1, sum(run[100:900]) / 800))
    return out


def bounds(k, m):
    """the lengths, in units of h, read as class k in pulse set m: from the
    first up to the second (k = 0 also down to 1, k = 3 up to 12)"""
    return m + 2 * k - 1 if k else 1, m + 2 * k + 1 if k < 3 else 12


def fits(g, nominal):
    """is a pulse near enough what was written to measure a deck by: no
    less than half of it and no more than twice? Others (a dropout's, a
    pause's, two run together) are misread pulses, counted as such, and
    say nothing of the deck's speed: one of 200,000 cycles moved a whole
    section's by 3%, and the section matched no set (1.0-rc20)"""
    return nominal <= 2 * g and g <= 2 * nominal


def checked(pulses, places, want):
    """find_sections' places, each tried as a section in every pulse set:
    ([(start, pilot pulse, m, h over all of its pulses that fit, pulses misread)],
    how many places are none). Where fewer than half its pulses are the
    known ones it is no section: a pilot and a sync, and nothing like the
    symbols after them, three in four misread as by chance (a program's
    block, a recording turned over, a section with a hole in it). An
    ordinary game's tape gave two "sections" of nonsense, and a deck
    profile. One the tape ends in is left out."""
    good, none, last = [], 0, None
    for start, p0 in places:
        got = pulses[start:start + len(want)]
        if len(got) < len(want):
            continue

        def off(m):
            """how far the pulses' h is from the pilot's, taken as m's: a
            steady capture fits two values of m without a pulse misread,
            and only its own gives the pilot's h"""
            near = [(g, m + 2 * k) for g, k in zip(got, want) if fits(g, (m + 2 * k) * p0 / 4)]
            return abs(sum(g for g, _ in near) / (sum(u for _, u in near) * p0 / 4) - 1) if near else 1
        errors, _, m = min((sum(not lo <= g < hi for g, (lo, hi) in zip(got, lims)), off(m), m) for m, lims in
                           ((m, [[b * p0 / 4 for b in bounds(k, m)] for k in want]) for m in (2, 3, 4)))
        if errors * 2 <= len(want):
            near = [(g, m + 2 * k) for g, k in zip(got, want) if fits(g, (m + 2 * k) * p0 / 4)]
            good.append((start, p0, m, sum(g for g, _ in near) / sum(u for _, u in near), errors))
            last = start
        elif last is None or start > last + 1000:       # (a few pulses into one just found: not a place of its own)
            none += 1
    return good, none


def match(sections, sets):
    """checked()'s sections, each with the set it is: [(start, p0, (h,
    m))], a set once, in the order of sets. Sections come in that order,
    some may be missing; the deck's speed is the same for all, so try
    speeds and keep the one that matches most (each section's m, its h
    within 3%). A set can be on the tape more than once, a damaged copy
    before a good one (a capture begun again): the copy with the fewest
    misread pulses is the one measured. The first copy took the set, and
    the good one matched nothing, up to 1.0-rc19."""
    copies = []                                 # (sets with the same m are 3.2% apart at least)
    for s in sections:
        if copies and copies[-1][0][2] == s[2] and abs(s[3] / copies[-1][0][3] - 1) < 0.016:
            copies[-1].append(s)
        else:
            copies.append([s])
    info = [min(c, key=lambda s: s[4]) for c in copies]
    best = None
    for i in range(201):
        sp = 0.80 + i * 0.002
        j, got, err = 0, {}, 0.0
        for s in info:
            k = j
            while k < len(sets) and not (sets[k][1] == s[2] and abs(s[3] / (sets[k][0] * sp) - 1) < 0.03):
                k += 1
            if k == len(sets):
                continue
            got[k] = s
            err += abs(s[3] / (sets[k][0] * sp) - 1)
            j = k + 1
        key = (len(got), -err)
        if best is None or key > best[0]:
            best = (key, got, sp)
    if best is None:
        return []
    _, got, sp = best
    for s in info:                              # (out of their order: the tape played again from further back)
        if s not in got.values():
            off, k = min((abs(s[3] / (h * sp) - 1), k) for k, (h, m) in enumerate(sets) if m == s[2]) if any(
                m == s[2] for _, m in sets) else (1, None)
            if off < 0.016 and (k not in got or s[4] < got[k][4]):
                got[k] = s
    return [(s[0], s[1], sets[k]) for k, s in sorted(got.items())]


def analyse(pulses, sets, seq=None):
    """Measure every calibration section found in a dump. sets and seq as
    for calibration_tap. Returns a dict for the report and -precomp."""
    want = CAL_MARKER + (cal_symbols() if seq is None else seq)
    good, none = checked(pulses, find_sections(pulses), want)
    sections = match(good, sets)
    res = {'sections': [], 'found': len(good) + none, 'nonsense': none}
    for start, p0, (h_nom, m) in sections:
        got = pulses[start:start + len(want)]
        h = p0 / 4.0                                     # as the loader measures it
        # slow speed: each pulse against its nominal length, over 128 pulses
        # (of those that fit: one long pulse was wow for the 128 round it,
        # and in the shifts -precomp writes by)
        nominal = [(m + 2 * k) for k in want]
        fit = [fits(g, n * h) for g, n in zip(got, nominal)]
        win = 128
        pre, num = [0.0], [0]                            # moving average
        for g, n, ok in zip(got, nominal, fit):
            pre.append(pre[-1] + (g / (n * h) if ok else 0.0))
            num.append(num[-1] + ok)
        slow = []
        for i in range(len(want)):
            lo, hi = max(0, i - win // 2), min(len(want), i + win // 2)
            if num[hi] > num[lo]:
                slow.append((pre[hi] - pre[lo]) / (num[hi] - num[lo]))
            else:                                        # (none that fits: as the one before)
                slow.append(slow[-1] if slow else 1.0)
        wow = (max(slow) - min(slow)) / 2                # +- share
        # what is left after the slow drift: by (previous class, class)
        dev = [[[] for _ in range(4)] for _ in range(4)]   # in units of h
        flat = []
        for i in range(1, len(want)):
            if not fit[i]:
                continue
            d = got[i] / (slow[i] * h) - nominal[i]
            dev[want[i - 1]][want[i]].append(d)
            flat.append((want[i - 1], want[i], d))
        shift = [[(sum(v) / len(v) if v else 0.0) for v in row] for row in dev]
        resid = [d - shift[a][b] for a, b, d in flat]
        flutter = math.sqrt(sum(x * x for x in resid) / len(resid))
        # margin: the decoder reads class k for 2k+3 <= L/h < 2k+5 (k=0
        # also down to 1, k=3 up to 12); worst use of it, raw and with
        # the neighbour shift taken out (precompensated): every pulse, the
        # first too, which has the sync before it (left out, a tape with
        # that one misread in every set was good for any speed: 1.0-rc20)
        def worst(precomp):
            least = 9.0
            for i, k in enumerate(want):
                L = got[i] / h
                if precomp:
                    L -= shift[want[i - 1] if i else 3][k]
                lo, hi = bounds(k, m)
                least = min(least, L - lo, hi - L)
            return least
        errors = sum(not lo <= g / h < hi for g, (lo, hi) in zip(got, (bounds(k, m) for k in want)))
        res['sections'].append(dict(
            m=m, h_nominal=h_nom, h_measured=round(h, 2),
            deck_speed=round(h_nom / h, 4), wow=round(wow, 4), flutter_h=round(flutter, 4),
            shift_h=[[round(x, 4) for x in row] for row in shift],
            margin_h=round(worst(False), 3), margin_precomp_h=round(worst(True), 3),
            errors=errors))
    return res


def safe_at(res, h, m, extra, precomp, reserve=0.15):
    """Does the deck's worst pulse at quantum h (pulse set m) still leave
    reserve x h after extra cycles of the loader's own timing jitter?"""
    s = next((s for s in res['sections'] if s['h_nominal'] == h and s['m'] == m), None)
    if s is None:
        return None
    m = (s['margin_precomp_h'] if precomp else s['margin_h']) * h
    return m - extra >= reserve * h


def recommend(res, speeds, set_of_module, set_of_boot, module_jitter):
    """Fastest speed N (slushload numbering, below 0 for more margin) safe
    on this deck, of speeds: with a module running (its jitter on top of
    the tape's) and with the screen off.
    set_of_*(n) -> the (h, m) pulse sets that speed may use: all of
    them must be safe."""
    out = {}
    for pre in (False, True):
        for mode in ('module', 'screen_off'):
            ok = []
            for n in speeds:
                sets = set_of_module(n) if mode == 'module' else set_of_boot(n)
                extra = module_jitter if mode == 'module' else 8
                if all(safe_at(res, h, m, extra, pre) for h, m in sets):
                    ok.append(n)
            out[(mode, pre)] = max(ok) if ok else None
    return out


def precomp_table(res):
    """{"h:m": 4x4 shifts in units of h} for -precomp."""
    return {f"{s['h_nominal']}:{s['m']}": s['shift_h'] for s in res['sections']}


def apply_precomp(pulses_classes, h, table, m=4, prev=0):
    """Pulse lengths for a list of classes at quantum h in pulse set m,
    each moved against the shift measured after the class before it."""
    if not table:
        return [T.pulse(k, h, m) for k in pulses_classes]
    def dist(k):
        kh, km = (int(v) for v in k.split(':'))
        return (km != m, abs(kh - h))
    shift = table[min(table, key=dist)]
    out = []
    for k in pulses_classes:
        out.append(max(8, T.pulse(k, h, m) - shift[prev][k] * h))
        prev = k
    return out


# ---------------------------------------------------------------- a channel model

def distort(pulses, speed=1.0, wow=0.0, wow_hz=0.7, flutter=0.0, shift=0.0, seed=1):
    """What a (modelled) deck might do to the pulses: a speed error, wow
    (a slow sine, +- share), flutter (random, share of each pulse) and
    peak shift (a pulse after a longer one comes out longer by shift x
    the difference). For testing the analysis and the decoder's margins,
    not a substitute for a real deck."""
    r = random.Random(seed)
    t = 0.0
    out = []
    prev = pulses[0]
    for p in pulses:
        s = speed * (1 + wow * math.sin(2 * math.pi * wow_hz * t / T.PAL_HZ))
        q = p + shift * (prev - p) if p < 2000 and prev < 2000 else p
        q = q / s * (1 + r.gauss(0, flutter))
        out.append(max(8, q))
        t += p
        prev = p
    return out
