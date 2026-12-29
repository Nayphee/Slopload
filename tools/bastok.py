#!/usr/bin/env python3
"""bastok.py - a BASIC V2 listing (text) as a C64 program (.prg at $0801).

    bastok.py LISTING.bas OUT.prg

The listing is as it is typed on a C64, in lowercase: a line number, then
the line. In strings, a lowercase letter is the unshifted key (what the
C64 shows as a capital) and {name} a control code: {clr} {home} {down}
{up} {left} {right} {rvon} {rvof} and the colours {blk} {wht} {red}
{cyn} {pur} {grn} {blu} {yel} {orng} {brn} {lred} {gry1} {gry2} {lgrn}
{lblu} {gry3}. ? is print, as on a C64. Lines that start with ; and blank
lines are skipped.
tools/c64build.py uses it for PRG-LM (c64/prglm.bas).
"""
import os
import re
import struct
import sys

TOKENS = ['end', 'for', 'next', 'data', 'input#', 'input', 'dim', 'read', 'let', 'goto', 'run', 'if', 'restore',
          'gosub', 'return', 'rem', 'stop', 'on', 'wait', 'load', 'save', 'verify', 'def', 'poke', 'print#',
          'print', 'cont', 'list', 'clr', 'cmd', 'sys', 'open', 'close', 'get', 'new', 'tab(', 'to', 'fn',
          'spc(', 'then', 'not', 'step', '+', '-', '*', '/', '^', 'and', 'or', '>', '=', '<', 'sgn', 'int',
          'abs', 'usr', 'fre', 'pos', 'sqr', 'rnd', 'log', 'exp', 'cos', 'sin', 'tan', 'atn', 'peek', 'len',
          'str$', 'val', 'asc', 'chr$', 'left$', 'right$', 'mid$', 'go']
ORDER = sorted(TOKENS, key=len, reverse=True)       # (input# before input)
CTRL = {'clr': 147, 'home': 19, 'down': 17, 'up': 145, 'left': 157, 'right': 29, 'rvon': 18, 'rvof': 146,
        'blk': 144, 'wht': 5, 'red': 28, 'cyn': 159, 'pur': 156, 'grn': 30, 'blu': 31, 'yel': 158,
        'orng': 129, 'brn': 149, 'lred': 150, 'gry1': 151, 'gry2': 152, 'lgrn': 153, 'lblu': 154, 'gry3': 155}


def petscii(ch):
    o = ord(ch)
    if 97 <= o <= 122:
        return o - 32
    if 65 <= o <= 90:
        return o + 128
    if not 32 <= o < 96:
        raise ValueError(f"a character the C64 hasn't: {ch!r}")
    return o


def line(body):
    out, i, quote, rest = bytearray(), 0, False, None      # (rest: rem, or data to its colon)
    while i < len(body):
        c = body[i]
        if rest == 'data' and not quote and c == ':':
            rest = None
        if quote or rest:
            if c == '{' and quote:
                j = body.find('}', i)
                if j < 0:
                    raise ValueError(f"a {{ with no }} after it: {body!r}")
                if body[i + 1:j] not in CTRL:
                    raise ValueError(f"no control code {{{body[i + 1:j]}}}: {body!r}")
                out.append(CTRL[body[i + 1:j]])
                i = j + 1
                continue
            quote = quote != (c == '"') if rest != 'rem' else False
            out.append(petscii(c))
            i += 1
            continue
        if c == '"':
            quote = True
            out.append(34)
            i += 1
            continue
        if c == '?':
            out.append(0x80 + TOKENS.index('print'))
            i += 1
            continue
        for t in ORDER:
            if body.startswith(t, i):
                out.append(0x80 + TOKENS.index(t))
                i += len(t)
                rest = t if t in ('rem', 'data') else None      # (to the line's end, as it is; data: to a colon)
                break
        else:
            out.append(petscii(c))
            i += 1
    return bytes(out)


def tokenise(text, at=0x0801):
    """the program's bytes, its load address first"""
    out, last = bytearray(), -1
    for raw in text.splitlines():
        if not raw.strip() or raw.lstrip().startswith(';'):
            continue
        m = re.match(r'\s*([0-9]{1,5})(?![0-9])\s?(.*)$', raw)
        if not m or not last < int(m.group(1)) < 64000:
            raise ValueError(f"not a numbered line, or out of order: {raw!r}")
        last, body = int(m.group(1)), line(m.group(2).rstrip())
        if len(re.sub(r'\{\w+\}', '*', m.group(0).rstrip())) > 80:      # (a {name} is one key)
            raise ValueError(f"line {last} is over 80 characters: it can't be typed in")
        nxt = at + len(out) + 4 + len(body) + 1
        if nxt + 2 > 0xa000:
            raise ValueError(f"line {last} runs past $9FFF, where BASIC's memory ends")
        out += struct.pack('<HH', nxt, last) + body + b'\x00'
    return struct.pack('<H', at) + bytes(out) + b'\x00\x00'


def tool(argv):
    if not argv:
        print(__doc__)
        return 1
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import fileguard as G
    try:
        given, files = G.arguments(argv, least=2, most=2, usage='bastok.py LISTING.bas OUT.prg')
        if 'h' in given:
            print(__doc__)
            return 0
        src, out = files
        G.output(out, [src])
        G.write(out, tokenise(G.read(src, text=True)))
    except G.Refused as ex:
        print(f"bastok: {ex}", file=sys.stderr)
        return 1
    except ValueError as ex:            # (a line that isn't one, a {name} this doesn't know)
        print(f"bastok: {src}: {ex}", file=sys.stderr)
        return 1
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
