#!/usr/bin/env python3
"""How a deck took SlopLoad 64's motor stops: for a cassette written a
block at a time (the motor stopped while each block is read and coded)
and dumped back to a .tap, each seam's spin-up: from the gap where the
motor stopped to where the pilot's pulses settle at their full length,
and how much steady pilot was left before the block's sync. The loader
needs about 80 steady pilot pulses (it measures 64, after 16).

    seamcheck.py dump.tap

A seam is a gap of 20,000 cycles or more followed by a pilot (pulses all
alike, then a sync about 2.5 times as long). Settled: from where the
average of every 16 pulses on stays within 1.5% of the last 64's median
(single pulses jitter; dumps are in 8-cycle steps). A seam whose pilot is
too short or never settles is listed with what is left of it, one with
none to be made out as lost. The slow start is the time on tape from the gap to there: shorter
than the motor's own spin-up, as the tape moved slowly while it ran.
"""
import os
import statistics
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import taplib as T  # noqa: E402

GAP = 20000


def seams(pu):
    """(gap index, first settled pulse, sync index, pilot length) for each
    seam; the last two None where no pilot and sync can be made out
    before the next gap (all of it lost, or never steady)"""
    out = []
    n = len(pu)
    gaps = [i for i in range(n) if pu[i] >= GAP]
    for g, nxt in zip(gaps, gaps[1:] + [n]):
        j = g + 1                               # a gap: the pilot's sync after it, before the next?
        end = min(nxt, j + 20000)
        if end - j < 300:                       # (two gaps together, or the tape's end)
            continue
        sync = None
        for k in range(j + 16, end):            # a pulse ~2.5 times the 16 before it, those alike
            last = pu[k - 16:k]
            ref = sorted(last)[8]
            if 2.2 * ref < pu[k] < 2.8 * ref and all(abs(x - ref) < 0.15 * ref for x in last):
                sync = k
                break
        if sync is None:
            tail = pu[max(j, end - 1000):end]
            mid = sorted(tail)[len(tail) // 2]
            if sum(abs(x - mid) < 0.15 * mid for x in tail) > 0.9 * len(tail):
                continue                        # (a KERNAL file's leader, or a trailer: no block's pilot)
            out.append((g, None, None, 0))
            continue
        ref = statistics.median(pu[max(j, sync - 64):sync])
        s = sync
        while s - 16 >= j and abs(sum(pu[s - 16:s]) / 16 - ref) <= 0.015 * ref \
                and all(abs(x - ref) < 0.15 * ref for x in pu[s - 16:s]):
            s -= 1
        out.append((g, s - 15 if s < sync else sync, sync, ref))      # (the first steady 16's first)
    return out


def main(argv):
    import fileguard
    fileguard.printable()
    if len(argv) != 1 or argv[0].lower() in ('-h', '-help', '--help'):
        print(__doc__)
        return 0 if argv and argv[0].lower() in ('-h', '-help', '--help') else 1
    if not os.path.isfile(argv[0]):
        print(f"seamcheck: no file {argv[0]}", file=sys.stderr)
        return 1
    try:
        pu = T.tap_either(argv[0])
    except (OSError, ValueError) as ex:         # not a .tap, or one that can't be read
        print(f"seamcheck: {fileguard.said(ex)}", file=sys.stderr)
        return 1
    found = seams(pu)
    if not found:
        print(f"{argv[0]}: no seams found (written in one go, or not SlopLoad 64's)")
        return 1
    print(f"{os.path.basename(argv[0])}: {len(found)} seams")
    print("  seam  pilot pulse  slow start  steady pilot left")
    worst = None
    for idx, (g, s, k, ref) in enumerate(found):
        if k is None:
            print(f"  {idx + 1:4d}  lost: no steady pilot and sync after the gap")
            worst = 0
            continue
        up = sum(pu[g + 1:s]) / T.PAL_HZ             # from the gap's end to settled
        left = k - s
        print(f"  {idx + 1:4d}  {ref:6.0f} cyc   {up * 1000:5.0f} ms    {left:5d} pulses"
              f" ({sum(pu[s:k]) / T.PAL_HZ * 1000:4.0f} ms)")
        if worst is None or left < worst:
            worst = left
    verdict = 'plenty' if worst >= 300 else 'enough' if worst >= 100 else 'TOO LITTLE: a longer pilot is needed'
    print(f"  least steady pilot left: {worst} pulses ({verdict}; the loader needs about 80)")
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
