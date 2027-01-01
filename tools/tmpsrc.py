#!/usr/bin/env python3
"""tmpsrc.py - a module's source respelt for an assembler on a C64, and
written as the text file such an assembler reads (a SEQ file).

    tmpsrc.py SOURCE.asm OUT.seq

The sources here are in CBM prg Studio's spelling. Turbo Macro Pro (and
the Turbo Assemblers it comes from) wants, as LMGUIDE.md says ("In
another assembler"):

  - .byte, .word and .text for byte, word and text
  - a name of its own for every @label (the scope's name and the
    label's, 15 characters at most)
  - brackets round each product in a sum, inside brackets too: it works
    a sum out from left to right, * no sooner than +
  - a line that fits one row of the screen: a list of bytes or words
    split to fit, and no comments
  - _ as C= and @ (PETSCII $A4)

The source is one file: a line with incasm is refused (put that file's
lines in its place).

tools/c64build.py puts LMGUIDE.md's least module and Hello-Load on
SlopLoad 64's assets disk this way (least.s, hello.s); tests/tmproute.py has
Turbo Macro Pro assemble them, to the bytes tools/asm6502.py makes.
"""
import os
import re
import sys

MNEMONICS = set('adc and asl bcc bcs beq bit bmi bne bpl brk bvc bvs clc cld cli clv cmp cpx cpy dec dex dey eor'
                ' inc inx iny jmp jsr lda ldx ldy lsr nop ora pha php pla plp rol ror rti rts sbc sec sed sei'
                ' sta stx sty tax tay tsx txa txs tya'.split())
TAB, WIDTH = 9, 39              # Turbo Macro Pro's column for the instruction; a line's last column


def pieces(s):
    """a line as [(in quotes, text)]: a ; or a comma in quotes is text"""
    return [(q[:1] in ('"', "'") and len(q) > 1, q) for q in re.findall(r'"[^"]*"|\'[^\']*\'|[^"\']+|["\']', s)]


def respell(src):
    """prg Studio's source as Turbo Macro Pro reads it: [lines]"""
    out, scope, names, used = [], '', {}, set()

    def bare(s):                                # a line without its comment
        done = ''
        for quoted, q in pieces(s):
            if not quoted and ';' in q:
                return done + q.split(';')[0]
            done += q
        return done

    def commas(s):
        parts = ['']
        for quoted, q in pieces(s):
            first, *more = [q] if quoted else q.split(',')
            parts[-1] += first
            parts += more
        return parts
    lines = [bare(ln).rstrip() for ln in src.splitlines()]
    lines = [ln for ln in lines if ln.strip()]
    for ln in lines:                            # (every full label, so a new name can't be one)
        m = re.match(r'^([a-z_][a-z0-9_]*)', ln)
        if m:
            used.add(m.group(1))

    def local(sc, name):
        if (sc, name) not in names:
            first = '' if sc or not name[1].isdigit() else 'l'  # (@3 before any label: a name starts with a letter)
            new, n = (first + sc + name[1:])[:15], 0
            while new in used or new in MNEMONICS:
                n += 1
                new = f"{(first + sc + name[1:])[:12]}{n}"
            used.add(new)
            names[(sc, name)] = new
        return names[(sc, name)]

    def inside(e):                              # what is in brackets: a sum of its own
        out, depth, start = '', 0, 0
        for i, c in enumerate(e):
            depth += (c == '(') - (c == ')')
            if c == '(' and depth == 1:
                out, start = out + e[start:i + 1], i + 1
            elif c == ')' and not depth:
                out, start = out + expr(e[start:i]), i
        return out + e[start:]

    def expr(e):                                # a product inside a sum: in brackets
        if any(quoted for quoted, _ in pieces(e)) or not re.search(r'[+-]', e):
            return e
        if e.count('(') != e.count(')'):        # (half of an operand with a comma in its brackets: (ptr+2,x))
            if re.search(r'[*/]', e):
                raise SystemExit(f"tmpsrc: a product in a sum here: give it a name of its own (= above): {e!r}")
            return e
        e = inside(e)
        lead = re.match(r'#?[<>]?', e).group(0)
        # the sum's terms: cut at each + and - outside brackets
        terms, depth, start = [], 0, len(lead)
        for i in range(start, len(e) + 1):
            c = e[i] if i < len(e) else '+'
            depth += (c == '(') - (c == ')')
            if c in '+-' and not depth and (i == len(e) or i > start):
                terms.append((e[start - 1] if terms else '', e[start:i]))
                start = i + 1
        if len(terms) < 2:
            return e

        def product(t):
            depth = 0
            for i, c in enumerate(t.strip()):
                depth += (c == '(') - (c == ')')
                if c in '*/' and not depth and 0 < i < len(t.strip()) - 1:
                    return True
            return False
        return lead + ''.join(sign + (f"({t.strip()})" if product(t) else t) for sign, t in terms)
    for ln in lines:
        m = re.match(r'^(@[a-z0-9_]+|[a-z_][a-z0-9_]*)?(\s+(.*))?$', ln)
        if ln.startswith('*='):
            out.append(' *= ' + ln[2:].strip())
            continue
        if m is None:                           # (a capital, a label that starts with a digit)
            raise SystemExit(f"tmpsrc: a label is small letters, digits and _, a letter or _ first: {ln!r}")
        label, rest = m.group(1) or '', (m.group(3) or '').strip()
        if label and not label.startswith('@') and not rest.startswith('='):
            scope = label
        if label.startswith('@'):
            label = local(scope, label)
        rest = ''.join(q if quoted else re.sub(r'@[a-z0-9_]+', lambda m: local(scope, m.group(0)), q)
                       for quoted, q in pieces(rest))
        if rest.startswith('='):
            out.append(f"{label} = {expr(rest[1:].strip())}")
            continue
        op, _, arg = rest.partition(' ')
        if op in ('incasm', 'incbin') or label in ('incasm', 'incbin'):
            raise SystemExit("tmpsrc: a source in one file is wanted, with each incasm's lines in its place:"
                             f" {ln.strip()!r}")
        op = {'byte': '.byte', 'word': '.word', 'text': '.text'}.get(op, op)
        args = [expr(x) for x in commas(arg.strip())] if arg.strip() else []
        if op in ('.byte', '.word'):            # a line is one row of the screen: a list split to fit
            room = WIDTH - max(TAB, len(label) + 1) - len(op) - 1
            while args:
                n = 1
                while n < len(args) and len(','.join(args[:n + 1])) <= room:
                    n += 1
                out.append(f"{label} {op} {','.join(args[:n])}")
                label, args = '', args[n:]
            continue
        out.append(f"{label} {op} {','.join(args)}".rstrip())

    def cols(ln):                               # as the editor lays the line out
        lab, _, rest = ln.partition(' ')
        return len(ln) if rest.startswith('=') or not rest else max(TAB, len(lab) + 1) + len(rest)
    wide = [ln for ln in out if cols(ln) > WIDTH]
    if wide:
        raise SystemExit(f"tmpsrc: a line too long for Turbo Macro Pro's 40 columns: {wide[0]!r}")
    return out


def seq(lines):
    """a text file as the C64 has it: unshifted letters ($D020 too), the
    capitals of a text in quotes shifted, _ as C= and @, a RETURN after
    each line"""
    out = bytearray()
    for ln in lines:
        for quoted, q in pieces(ln):
            for c in q if quoted else q.lower():
                o = ord(c)
                if not 32 <= o < 96 and not 97 <= o <= 122:
                    raise SystemExit(f"tmpsrc: a character the C64 hasn't: {c!r} in {ln!r}")
                out.append(o - 32 if 97 <= o <= 122 else o + 128 if 65 <= o <= 90 else 0xa4 if c == '_' else o)
        out.append(13)
    return bytes(out)


def tool(argv):
    if not argv:
        print(__doc__)
        return 1
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import fileguard as G
    try:
        given, files = G.arguments(argv, least=2, most=2, usage='tmpsrc.py SOURCE.asm OUT.seq')
        if 'h' in given:
            print(__doc__)
            return 0
        src, out = files
        G.output(out, [src])
        G.write(out, seq(respell(G.read(src, text=True))))
    except G.Refused as ex:
        print(f"tmpsrc: {ex}", file=sys.stderr)
        return 1
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
