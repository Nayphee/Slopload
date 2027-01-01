#!/usr/bin/env python3
"""prglm.py - a module's .lm from the programs (.prg) any assembler wrote.

    prglm.py OUT.lm MAIN.prg [PART.prg ...] [-lower MAIN.prg [PART.prg ...]]

A module assembled without tools/build.py (in CBM prg Studio, in an
assembler on a C64, anywhere) is a .prg: its load address, then its
bytes, the header ("PLG1") first. This writes them as a .lm, each part's
address, length and bytes (LMFORMAT.md), the main part first.

-lower: the same parts assembled a VIC bank lower (the source's
`mb = $8000` in place of `mb = $c000`), in the same order. The bytes
that differ are the module's relocations (each must be $40 less: the
high byte of an address of its own); they go after the parts, and the
header's +27 bit 7 is set: the tools can then move the module for a
chain. A part below $C000 stays where it is: leave it out of -lower's
list from the end, or give the same file.

PRG-LM on SlopLoad 64's disks (c64/prglm.bas) does the same on a C64,
and writes the same file.
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lmreloc as LR  # noqa: E402


VECTORS = 0xfffa                # the 6510's: a module's memory ends before them


class Fail(Exception):
    pass


def load(path):
    try:
        d = open(path, 'rb').read()
    except OSError as ex:
        raise Fail(f"{path}: {ex.strerror}")
    if len(d) < 3:
        raise Fail(f"{path}: not a program (a load address, then bytes)")
    return struct.unpack('<H', d[:2])[0], d[2:]


def make(mains, lowers=()):
    """(the .lm's bytes, its parts, relocations or None) from the parts'
    (address, bytes) and, to make it move, the same a bank lower"""
    parts = [(a, bytes(d)) for a, d in mains]
    a, d = parts[0]
    if d[:4] != b'PLG1':
        raise Fail("the first program isn't a module: no 'PLG1' at its start")
    if len(d) < 32:
        raise Fail(f"the first program isn't a module: its header is 32 bytes, this is {len(d)}")
    # what a .lm can't hold (LMFORMAT.md), or no tool would take: a part at
    # $0000 reads as the relocations' start, and was lost without a word
    for k, (at, body) in enumerate(parts):
        if not at:
            raise Fail(f"program {k + 1} loads at $0000: not a module's part")
        if at + len(body) > 0x10000:
            raise Fail(f"program {k + 1} runs past $FFFF (${at:04X}, {len(body)} bytes)")
        for j, (other, o) in enumerate(parts[:k]):
            if at < other + len(o) and other < at + len(body):
                raise Fail(f"programs {j + 1} and {k + 1} are in the same memory (${max(at, other):04X})")
    # (no mastering tool takes a module that has the vectors, $FFFA on)
    if not 0 < struct.unpack_from('<H', d, 10)[0] <= VECTORS or a + len(d) > VECTORS:
        raise Fail("its header's +10, the end of what it uses, is $FFFA at most (LMFORMAT.md), and it ends there")
    if not lowers:
        return LR.join(parts), parts, None
    lowers = list(lowers)
    if len(lowers) > len(parts):
        raise Fail(f"{len(parts)} parts, {len(lowers)} a bank lower")
    for k in range(len(lowers), len(parts)):    # (parts that stay: the same a bank lower)
        if parts[k][0] >= LR.FIXED:
            raise Fail(f"the part at ${parts[k][0]:04X} moves with the module: give its build a bank lower too")
        lowers.append(parts[k])
    lists, probs = LR.find(parts, lowers)
    if probs:
        raise Fail("it doesn't move a bank down as it should: " + "; ".join(probs)
                   + " (every address in its bank written from mb: LMFORMAT.md)")
    rel = (lists, [])
    d = bytearray(d)
    d[27] |= LR.FLAG
    parts[0] = (a, bytes(d))
    if not LR.claim_moves(parts, rel):
        raise Fail("its header's claim (+10) doesn't move with it: write it mb+... (LMFORMAT.md)")
    return LR.join(parts, rel), parts, rel


def tool(argv):
    asked = any(a.lower() in ('-h', '-help', '--help') for a in argv)
    odd = [a for a in argv if a.startswith('-') and a != '-lower']
    if asked or len(argv) < 2 and not odd:
        print(__doc__)
        return 0 if asked else 1
    out, rest = argv[0], argv[1:]
    if odd or argv.count('-lower') > 1 or out == '-lower' or rest[0] == '-lower':
        print("prglm: " + (f"unknown option {odd[0]}" if odd else "OUT.lm and MAIN.prg first, then -lower once"),
              file=sys.stderr)
        return 1
    lower = []
    if '-lower' in rest:
        i = rest.index('-lower')
        rest, lower = rest[:i], rest[i + 1:]
        if not lower:
            print("prglm: -lower takes the programs assembled a bank lower", file=sys.stderr)
            return 1
    import fileguard as G
    try:
        G.output(out, rest + lower)             # asked before the work: not over a program it reads
        lm, parts, rel = make([load(p) for p in rest], [load(p) for p in lower])
        G.write(out, lm)
    except (Fail, LR.Bad, G.Refused) as ex:
        print(f"prglm: {ex}", file=sys.stderr)
        return 1
    for a, d in parts:
        print(f"  ${a:04X}-${a + len(d) - 1:04X}  {len(d)} bytes")
    if rel:
        print(f"  {sum(len(x) for x in rel[0])} relocations: the tools can move it a VIC bank down")
    else:
        print("  no relocations (no -lower): it can't move for a chain")
    print(f"{out}: {len(lm)} bytes")
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
