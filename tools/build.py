#!/usr/bin/env python3
"""Build the SlopLoad loader parts and modules.

    python3 tools/build.py            # stage 1, core, every module in modules/

Each source is assembled with tools/asm6502.py (CBM prg Studio syntax).
`incasm "file"` lines are expanded here first (the verifier skips them),
so the sources stay loadable in prg Studio.

Writes to build/:
    stage1.bin / core.bin        raw bytes from the origin
    <name>.sym.json              every label -> address
    <name>.lst                   listing
    <name>.labels                VICE monitor labels (x64sc -moncommands)
    modules/<module>.prg         a module, as a PRG (and .lm)
"""
import json
import struct
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import asm6502  # noqa: E402
import lmreloc as lr  # noqa: E402

BUILD = os.path.join(ROOT, 'build')
INC = re.compile(r'^\s+incasm\s+"([^"]+)"', re.I)


def expand(path, seen=None):
    """Source text with incasm lines replaced by the included file."""
    seen = seen or set()
    path = os.path.abspath(path)
    if path in seen:
        raise SystemExit(f"include loop at {path}")
    seen = seen | {path}
    out = []
    for line in open(path).read().splitlines():
        m = INC.match(line)
        if m:
            name = m.group(1)
            cands = [os.path.join(os.path.dirname(path), name),
                     os.path.join(ROOT, 'src', name)]
            inc = next((c for c in cands if os.path.exists(c)), None)
            if inc is None:
                raise SystemExit(f"{path}: cannot find include {name}")
            out.append(f"; ---- incasm {name}")
            out.extend(expand(inc, seen).splitlines())
            out.append(f"; ---- end {name}")
        else:
            out.append(line)
    return '\n'.join(out) + '\n'


def assemble(path, name=None, subst=None, transform=None):
    """Assemble one source. Returns (origin, data, labels).
    Omit name to assemble in memory, without writing build files.
    subst: {equate name: value} replaces `name = ...` lines; transform:
    a function of the expanded source's text, applied first
    (tools/c64build.py's message packing)"""
    src = expand(path)
    if transform:
        src = transform(src)
    for k, v in (subst or {}).items():
        src, n = re.subn(rf'(?m)^{k}\s*=.*$', f'{k} = ${v:04x}', src)
        if n != 1:
            raise SystemExit(f"{path}: expected one '{k} =' line, found {n}")
    try:
        origin, data, labels, listing = asm6502.assemble(src)
    except asm6502.AsmError as ex:
        if name is None:
            raise SystemExit(f"{path}: {ex}")
        os.makedirs(BUILD, exist_ok=True)
        # line numbers refer to the expanded text: show it
        dump = os.path.join(BUILD, name + '.expanded.asm')
        open(dump, 'w').write(src)
        raise SystemExit(f"{path}: {ex}\n(expanded source: {dump})")
    if name is None:
        return origin, data, labels
    os.makedirs(BUILD, exist_ok=True)
    with open(os.path.join(BUILD, name + '.lst'), 'w') as f:
        for n, pc, code, raw in listing:
            addr = f"{pc:04X}" if pc is not None else '    '
            hx = ' '.join(f"{b:02X}" for b in code[:6]) + (' ..' if len(code) > 6 else '')
            f.write(f"{addr}  {hx:<20} {raw.rstrip()}\n")
    json.dump({k: v for k, v in labels.items()},
              open(os.path.join(BUILD, name + '.sym.json'), 'w'), indent=0, sort_keys=True)
    with open(os.path.join(BUILD, name + '.labels'), 'w') as f:
        for k, v in sorted(labels.items(), key=lambda kv: kv[1]):
            if '@' not in k:
                f.write(f"al {v:04x} .{k}\n")
    return origin, data, labels


def build_loader():
    # stage 1: the low part (KERNAL data block) is moved up so that it
    # ends at $02ff, right before the BASIC vectors it also carries
    src = os.path.join(ROOT, 'src', 'stage1.asm')
    o, d, lab = assemble(src, 'stage1')
    low = lab['s1lowend'] - lab['s1lo']
    o, d, lab = assemble(src, 'stage1', {'s1lo': 0x0300 - low})
    if lab['s1rel'] != lab['s1ioi']:
        raise SystemExit(f"stage1: s1rel must be at abi.asm's s1ioi, is ${lab['s1rel']:04X}")
    if lab['s1lowend'] != 0x0300 or o < 0x02a7:
        raise SystemExit(f"stage1 low part must fit $02a7-$02ff ({low} bytes)")
    end = o + len(d)
    if end > 0x03fc:
        raise SystemExit(f"stage1 header part must end by $03fb, ends ${end - 1:04X}")
    mem = bytearray(0x10000)
    mem[o:end] = d
    open(os.path.join(BUILD, 'stage1_block.bin'), 'wb').write(mem[o:0x0304])
    open(os.path.join(BUILD, 'stage1_header.bin'), 'wb').write(mem[0x0351:end])
    print(f"stage1  data block ${o:04X}-$0303 {0x0304 - o:3d} bytes,"
          f" header part $0351-${end - 1:04X} {end - 0x0351:3d} bytes ({0x03fc - end} spare)")

    build_core('core', False)
    build_core('core_measure', True)            # tests: timestamps every edge
    # tests: no tracking (clv: b_data reads v as "this block stores under i/o")
    build_core('core_nopll', False, edits=[('        bvc pd_dibit', '        clv\n        jmp pd_dibit'),
                                           ('        bvc pd_pfx', '        clv\n        jmp pd_pfx')])
    # border stripes in a style (slopload.py -stripes): the colour from a
    # table the tool fills, 4 cycles more in the interrupt
    build_core('core_stripes', False, blocks=STRIPE_EDITS)
    # loading line effects (slopload.py -stripes classic, thin, and:N,
    # ora:N, eor:N, mixed): 8 bytes of the tool's code at the stripe
    build_core('core_fx', False, blocks=FX_EDITS)
    # no stripes, the border one colour (slopload.py -stripes black, 6,
    # block): the per-pulse store off, the colour kept by the main loop
    build_core('core_flat', False, blocks=FLAT_EDITS)
    flat_check()
    for name in ('core', 'core_measure', 'core_nopll', 'core_stripes', 'core_flat', 'core_fx'):
        lb = json.load(open(os.path.join(BUILD, name + '.sym.json')))   # (pmode: its low byte only is set)
        if len({lb[k] >> 8 for k in ('pl_dib', 'pl_pfx', 'pl_pilot')}) != 1:
            raise SystemExit(f"{name}: pl_dib, pl_pfx and pl_pilot must start in one page")
    for name in ('core', 'core_stripes', 'core_flat', 'core_fx'):      # (setm: low bytes only)
        lb = json.load(open(os.path.join(BUILD, name + '.sym.json')))
        for t in ('cbase', 'pbase'):
            if (lb[t] & 0xff) + 14 > 0x100:
                raise SystemExit(f"{name}: {t} crosses a page (setm sets its low byte only)")
    lb = json.load(open(os.path.join(BUILD, 'core_fx.sym.json')))
    if (lb['stripe'] & 0xff) + FX_LEN > 0x100:
        raise SystemExit("core_fx: the effect crosses a page (the tool sets its stores' low bytes)")
    lab = json.load(open(os.path.join(BUILD, 'core_stripes.sym.json')))
    if (lab['stab'] & 0xff) > 0x100 - 12:
        raise SystemExit("core_stripes: the colour table crosses a page (a cycle more)")


# the stripes variant: whole-text replacements, each found exactly once
STRIPE_EDITS = [
    ("stripe  stx $d020               ; border stripes ($2c: bit, when off)",
     "stripe  lda stab,x              ; the style's colour (slopload.py -stripes)\n"
     "stripe3 sta $d020               ; border stripes ($2c: bit, when off)"),
    ("fstr    lda #$8e\n        sta stripe              ; stx: stripes on",
     "fstr    lda #$8d\n        sta stripe3             ; sta: stripes on"),
    ("@ok     lda #$8e                ; stx $d020\n        sta stripe\n",
     "@ok     lda #$8d                ; sta $d020\n        sta stripe3\n"),
    ("stroff  lda #$2c                ; bit $d020\n        sta stripe\n",
     "stroff  lda #$2c                ; bit $d020\n        sta stripe3\n"),
    ("g_init  jmp (pt_init)",
     "stab    byte 0,1,2,3,4,5,6,7,8,9,10,11   ; colour by timer b value (the tool)\n"
     "g_init  jmp (pt_init)"),
]


# the effects variant (slopload.py -stripes classic, thin, and:N, ora:N,
# eor:N, mixed): where the core has stx $d020, the effect's 8 bytes (the
# tool's, as classic loaders did it). Its stores (one or two) are turned
# off by stroff (bit $d020) and on by stron, which also puts the border
# back to the effect's own colour (after a tape error's red); the tool
# sets their opcodes and places (fxs: the stores' low bytes, the effect
# within a page). Made so that SlopLoad 64 can make it from the core in
# place (c64build.py fx_patch): the effect's 7 more bytes the only thing
# inserted, fstr, errshow's way back and stroff changed at their own
# length, and stron after everything. 10 bytes: line's two loads and
# stores (lda #A : sta $d020 : lda #B : sta $d020); the 8-byte ones end
# with cmp #$00 (2 cycles: the core then fills its 1,024 bytes)
FX_LEN = 10
FX_EDITS = [
    ("stripe  stx $d020               ; border stripes ($2c: bit, when off)",
     "stripe  lda $d020               ; the effect, 10 bytes (the tool's)\n"
     "        eor #$00\n"
     "        inc $d020\n"
     "        cmp #$00"),
    ("fstr    lda #$8e\n        sta stripe              ; stx: stripes on",
     "fstr    jsr stron               ; stripes on\n"
     "        nop\n"
     "        nop"),
    ("@ok     lda #$8e                ; stx $d020\n        sta stripe\n        rts\n",
     "@ok     jmp stron\n        nop\n        nop\n        nop\n"),
    ("stroff  lda #$2c                ; bit $d020\n        sta stripe\n        rts\n",
     "stroff                          ; off: the stores bit $d020 (uses a, x)\n"
     "fxa0    lda #$ad                ; (opcodes: the tool's)\n"
     "fxb0    ldx #$2c\n"
     "        bne fxs                 ; (always)\n"),
    ("\nxstubend\n",
     "\nxstubend\n"
     "stron                           ; on: the border the effect's colour,\n"
     "fxbc    lda #0                  ; (the tool's)\n"
     "        sta $d020\n"
     "fxa1    lda #$ad                ; and its stores (opcodes: the tool's)\n"
     "fxb1    ldx #$ee\n"
     "fxs     sta stripe              ; (their places: the tool's)\n"
     "fxs2    stx stripe+5\n"
     "        rts\n"),
]


# the flat border variant (slopload.py -stripes black, 6, block; SlopLoad
# 64's styles black, block, one colour): the core with a few bytes
# changed and its layout kept, so SlopLoad 64 makes it from the core it
# has by flipping them (c64build.py, flat_patch). No stripes (the
# per-pulse store and the final phase's are bit $d020); errshow, the
# main loop's, keeps the border's colour (bflat: ldx ld_seq, a colour a
# block, or the tool's ldx #colour; red on a tape error, or pink when
# that colour is red itself: a border of solid red is the user's to
# choose, and the error must still show) through bset,
# after the exit stub, which writes it only when it changes: on a newer
# VIC-II (8565) every write to a colour register leaves a grey dot, and
# the main loop runs this all the time. errshow keeps its length (its 19
# bytes all used: bset is in a branch's reach).
FLAT_EDITS = [
    ("stripe  stx $d020               ; border stripes ($2c: bit, when off)",
     "stripe  bit $d020               ; (core_flat: no stripes)"),
    ("fstr    lda #$8e\n        sta stripe              ; stx: stripes on",
     "fstr    lda #$2c\n        sta stripe              ; (core_flat: no stripes)"),
    ("errshow bit ld_state\n        bvc @ok\n        jsr stroff\n        lda #2\n        sta $d020\n        rts\n"
     "@ok     lda #$8e                ; stx $d020\n        sta stripe\n        rts\nersend",
     "errshow\n"
     "bflat   ldx ld_seq              ; the border's colour: the block's (or ldx #colour)\n"
     "        bit ld_state\n"
     "        bvc bset\n"
     "        txa                     ; a tape error: red, or pink when the\n"
     "        and #15                 ; border is red already (the colour\n"
     "        ldx #10                 ; chosen, or this block's)\n"
     "        cmp #2\n"
     "        beq bset\n"
     "        ldx #2\n"
     "        bne bset                ; (always; errshow's own length, to the byte)\n"
     "ersend"),
    ("\nxstubend\n",
     "\nxstubend\n"
     "bset    txa                     ; the border to colour x, when it differs\n"
     "        eor $d020\n        and #15\n        beq @x\n        stx $d020\n@x      rts\n"),
]


def flat_check():
    """core_flat is the core with bytes changed only where FLAT_EDITS says:
    the two stores' opcodes, errshow (its length kept) and bset after
    everything (SlopLoad 64 flips just those bytes)"""
    a = open(os.path.join(BUILD, 'core.bin'), 'rb').read()
    b = open(os.path.join(BUILD, 'core_flat.bin'), 'rb').read()
    la, lb = (json.load(open(os.path.join(BUILD, n + '.sym.json'))) for n in ('core', 'core_flat'))
    for k in ('errshow', 'ersend', 'stripe', 'fstr', 'xstubend', 'g_init', 'pt_step', 'x_run'):
        if la[k] != lb[k]:
            raise SystemExit(f"core_flat: {k} moved (${la[k]:04X} / ${lb[k]:04X})")
    ok = {la['stripe'] - 0x400, la['fstr'] + 1 - 0x400} | set(range(la['errshow'] - 0x400, la['ersend'] - 0x400))
    diff = [i for i in range(len(b)) if i >= len(a) or a[i] != b[i]]
    bad = [i for i in diff if i not in ok and i < len(a)]
    if bad or lb['bset'] - 0x400 < len(a):
        raise SystemExit(f"core_flat: differs from the core outside its places: {[hex(0x400 + i) for i in bad]}")


def build_core(name, measure, subst=None, edits=(), blocks=()):
    """The core; the measuring build enables the lines marked ;measure,
    edits replace exact source lines (test variants), blocks replace
    exact pieces of text."""
    path = os.path.join(ROOT, 'src', 'core.asm')
    if measure or edits or blocks:
        text = open(path).read()
        if measure:                         # timestamps in, speed tracking out
            text = re.sub(r'(?m)^;measure', '', text)
            text = re.sub(r'(?m)^.*;-measure.*\n', '', text)
        for old, new in edits:
            if text.count(old + '\n') != 1:
                raise SystemExit(f"{name}: expected one line '{old}'")
            text = text.replace(old + '\n', new + '\n')
        for old, new in blocks:
            if text.count(old) != 1:
                raise SystemExit(f"{name}: expected one '{old.splitlines()[0]}'")
            text = text.replace(old, new)
        path = os.path.join(BUILD, name + '.asm')
        os.makedirs(BUILD, exist_ok=True)
        open(path, 'w').write(text.replace('incasm "abi.asm"', f'incasm "{os.path.join(ROOT, "src", "abi.asm")}"'))
    o, d, lab = assemble(path, name, subst)
    end = o + len(d)
    if o != 0x0400 or end > 0x0800:
        raise SystemExit(f"core must fit $0400-$07ff, is ${o:04X}-${end - 1:04X}")
    stub = lab['xstubend'] - lab['xstub']
    if 0x0334 + stub > 0x03fc:
        raise SystemExit(f"exit stub too long for the tape buffer ({stub} bytes)")
    open(os.path.join(BUILD, name + '.bin'), 'wb').write(d)
    print(f"{name:7s} ${o:04X}-${end - 1:04X}  {len(d):4d} bytes  (exit stub {stub} bytes)")


PETSCII_LOWER = 0xa000          # PETSCII-Load a VIC bank lower (its relocations: petbase)


def build_modules():
    gdir = os.path.join(ROOT, 'modules')
    os.makedirs(os.path.join(BUILD, 'modules'), exist_ok=True)
    for g in sorted(os.listdir(gdir)):
        src = os.path.join(gdir, g, g + '.asm')
        if not os.path.exists(src):
            continue
        gen = os.path.join(gdir, g, 'mkdata.py')
        if os.path.exists(gen):          # generated graphics/tables
            r = os.system(f'{sys.executable} "{gen}"')
            if r:
                raise SystemExit(f"{gen} failed")
        o, d, lab = assemble(src, 'module_' + g)
        low = None
        if 'lowpart' in lab:            # a second part, below the main one (lowpart-lowend)
            lo, hi, top = lab['lowpart'], lab['lowend'], lab['mainpart']
            low = (lo, d[lo - o:hi - o])
            if hi > 0xd000 and lo < 0xe000:
                raise SystemExit(f"{g}: its low part ${lo:04X}-${hi - 1:04X} runs into $D000-$DFFF"
                                 " (i/o: the cpu can't run code there)")
            d, o = d[top - o:], top
        end = o + len(d)
        if 'initend' in lab and lab['initend'] > lab['initpart'] - 256 + 1000:
            raise SystemExit(f"{g}: its setting up (boot.asm) runs into screen a's last 24 bytes"
                             f" (by {lab['initend'] - (lab['initpart'] - 256 + 1000)})")
        if 'runend' in lab and 'scra' in lab and lab['runend'] > lab['scra']:
            raise SystemExit(f"{g}: what it uses while it runs ends at ${lab['runend'] - 1:04X}, inside its"
                             f" screen at ${lab['scra']:04X} (by {lab['runend'] - lab['scra']}): its own"
                             " drawing would overwrite it")
        if d[:4] != b'PLG1':
            raise SystemExit(f"{g}: a module must start with the bytes 'PLG1'")
        open(os.path.join(BUILD, 'modules', g + '.prg'), 'wb').write(asm6502.to_prg(o, d))
        print(f"module {g:8s} ${o:04X}-${end - 1:04X}  {len(d):4d} bytes")
        # the module in one file for SlopLoad 64 (MODULES.md): each part's
        # address, length and bytes, the main part (the header's) first
        lm = struct.pack('<HH', o, len(d)) + bytes(d)
        spec = {}
        if low:
            lp = os.path.join(BUILD, 'modules', g + '_low.prg')
            open(lp, 'wb').write(asm6502.to_prg(*low))
            print(f"     {g + ' low':8s} ${low[0]:04X}-${low[0] + len(low[1]) - 1:04X}  {len(low[1]):4d} bytes")
            spec['low'] = {'prg': lp, 'always': True}
            lm += struct.pack('<HH', low[0], len(low[1])) + bytes(low[1])
        # a bank lower (lmreloc.py): assembled again with its bank's base
        # ($8000, not $c000) and compared, the bytes that differ its
        # relocations (each a high byte, $40 apart); written after its parts,
        # and its header's +27 bit 7 set. A part below $c000 (a ROM-font
        # screen at $bc00) stays, assembled lower only to keep the order:
        # under a main part at $8000 too, so at $7c00
        if g != 'show':
            text = open(src).read()
            lower = lower_bases(g, text)
            if lower is None:
                print(f"  {g}: no 'mb =' (its bank's base): it can't be moved for a chain (MODULES.md)")
            else:
                o2, d2, lab2 = assemble(src, f'module_{g}_lower', lower)
                if 'lowpart' in lab2:
                    lo2, hi2, top2 = lab2['lowpart'], lab2['lowend'], lab2['mainpart']
                    b_parts = [(top2, d2[top2 - o2:]), (lo2, d2[lo2 - o2:hi2 - o2])]
                    if low[0] < lr.FIXED:               # (a part that stays: built lower only for order)
                        b_parts[1] = (low[0], b_parts[1][1])
                else:
                    b_parts = [(o2, d2)]
                a_parts = [(o, bytes(d))] + ([(low[0], bytes(low[1]))] if low else [])
                lists, probs = lr.find(a_parts, b_parts)
                if probs:
                    raise SystemExit(f"{g}: it doesn't move a bank down as it should: " + "; ".join(probs)
                                     + " (every address in its bank written as mb+...: MODULES.md)")
                rel = (lists, [])
                d = bytearray(d)
                d[27] |= lr.FLAG                        # (it carries its relocations)
                d = bytes(d)
                a_parts[0] = (o, d)
                if not lr.claim_moves(a_parts, rel):
                    raise SystemExit(f"{g}: its header's claim (+10) doesn't move with it: write it mb+..."
                                     " (MODULES.md)")
                open(os.path.join(BUILD, 'modules', g + '.prg'), 'wb').write(asm6502.to_prg(o, d))
                lm = lr.join(a_parts, rel)
                spec['relocs'] = {'lists': lists, 'bank': []}
                print(f"     {'(moves)':8s} {sum(len(x) for x in lists)} relocations, a bank down"
                      f" ${a_parts[0][0] - lr.MOVE:04X}")
        open(os.path.join(BUILD, 'modules', g + '.lm'), 'wb').write(lm)
        if g == 'show':                 # (the tools build it in: no .lm)
            cs = json.load(open(os.path.join(BUILD, 'core.sym.json')))
            bad = [k for k in ('pt_frame', 'pt_stop', 'pt_step') if lab[k] != cs[k]]
            if cs['pt_stop'] != cs['pt_frame'] + 2 or cs['pt_step'] != cs['pt_frame'] + 4:
                bad.append('pt_frame, pt_stop and pt_step side by side')   # (its hand-over copies them)
            if bad:                     # (its hand-over writes the core's vectors)
                raise SystemExit(f"show: its {', '.join(bad)} aren't the core's (modules/show/show.asm)")
            os.remove(os.path.join(BUILD, 'modules', g + '.lm'))
        parts = os.path.join(gdir, g, 'parts.json')     # extra files a module brings
        built = os.path.join(BUILD, 'modules', g + '.parts.json')
        if not os.path.exists(parts) and not spec and os.path.exists(built):
            os.remove(built)                            # (one from before: nothing now)
        if os.path.exists(parts) or spec:
            spec.update(json.load(open(parts)) if os.path.exists(parts) else {})
            for k, v in spec.items():       # paths: beside the parts file, else from SlopLoad's folder
                if isinstance(v, dict) and 'prg' in v:
                    p = os.path.normpath(os.path.join(gdir, g, v['prg']))
                    if not os.path.exists(p):
                        print(f"  warning: {g} part '{k}' missing: {p}")
                    mods = os.path.join(BUILD, 'modules')
                    v['prg'] = os.path.relpath(p, mods if p.startswith(mods + os.sep) else ROOT)
            json.dump(spec, open(os.path.join(BUILD, 'modules', g + '.parts.json'), 'w'), indent=1)
    build_screens(gdir)


def lower_bases(g, text):
    """what a module's source is assembled with a bank lower, or None (no
    'mb =' in it): its bank's base, and where a screen below $c000 goes so
    that it still comes before the main part"""
    if g == 'petscii':
        return {'petbase': PETSCII_LOWER, 'lowat': PETSCII_LOWER - 0x400}
    if not re.search(r'(?m)^mb\s*=', text):
        return None
    return {'mb': 0x8000, **({'lowat': 0x7c00} if re.search(r'(?m)^lowat\s*=', text) else {})}


def build_screens(gdir):
    """a module that is a PETSCII screen: modules/NAME/NAME.pet (and no
    NAME.asm) is made PETSCII-Load with that screen, as tools/petscii.py
    makes one, with the options in NAME.opt if there is one (petscii.py's:
    -counter ROW,COL, -scroll TEXT ...). OZ GOLD is one. Written as the
    assembled modules are: NAME.lm, and NAME.prg with its other parts and
    their parts file; its labels are PETSCII-Load's (module_NAME.sym.json,
    for the tests)"""
    import shlex
    import shutil
    import petscii as P
    mods = os.path.join(BUILD, 'modules')
    for g in sorted(os.listdir(gdir)):
        pet = os.path.join(gdir, g, g + '.pet')
        if not os.path.exists(pet) or os.path.exists(os.path.join(gdir, g, g + '.asm')):
            continue
        optf = os.path.join(gdir, g, g + '.opt')
        try:
            opt, rest = P.parse(shlex.split(open(optf).read()) if os.path.exists(optf) else [])
        except (P.Bad, ValueError) as ex:           # (ValueError: a quotation left open)
            raise SystemExit(f"{optf}: {ex}")
        if rest:
            raise SystemExit(f"{optf}: {' '.join(rest)}: not an option of tools/petscii.py")
        try:
            scr, parts = P.made(pet, opt)
            rel = P.relocs(parts)
        except (P.Bad, ValueError) as ex:
            raise SystemExit(f"{pet}: {ex}")
        (ma, md), others = parts[0], parts[1:]
        open(os.path.join(mods, g + '.lm'), 'wb').write(P.lm_bytes(parts, rel))
        open(os.path.join(mods, g + '.prg'), 'wb').write(asm6502.to_prg(ma, md))
        spec = {}
        for k, (a, d) in enumerate(others):         # (its screen, a font of its own)
            name = g + ('_low' if k == len(others) - 1 else f'_part{k + 1}') + '.prg'
            open(os.path.join(mods, name), 'wb').write(asm6502.to_prg(a, d))
            spec['low' if k == len(others) - 1 else f'part{k + 1}'] = {'prg': name, 'always': True}
        spec['relocs'] = {'lists': rel[0], 'bank': rel[1]}
        json.dump(spec, open(os.path.join(mods, g + '.parts.json'), 'w'), indent=1)
        shutil.copy(os.path.join(BUILD, 'module_petscii.sym.json'), os.path.join(BUILD, f'module_{g}.sym.json'))
        for stale in (f'module_{g}_lower.sym.json', f'module_{g}.expanded.asm', f'module_{g}_lower.expanded.asm'):
            if os.path.exists(os.path.join(BUILD, stale)):
                os.remove(os.path.join(BUILD, stale))
        print(f"module {g:8s} ${ma:04X}-${ma + len(md) - 1:04X}  {len(md):4d} bytes: PETSCII-Load with {g}.pet"
              + (f" ({open(optf).read().strip()})" if os.path.exists(optf) else ""))
        for a, d in others:
            print(f"     {'':8s} ${a:04X}-${a + len(d) - 1:04X}  {len(d):4d} bytes")
        print(f"     {'(moves)':8s} {sum(len(x) for x in rel[0])} relocations, a bank down ${ma - lr.MOVE:04X}")


def screen_codes(t):
    """a line of text as screen codes (capitals and the signs a C64's
    unshifted set has)"""
    out = []
    for ch in t.upper():
        c = ord(ch)
        if 'A' <= ch <= 'Z':
            c -= 64
        elif not 32 <= c <= 63:
            raise SystemExit(f"screen_codes: {ch!r} in {t!r}")
        out.append(c)
    return out


ALIGN_SAYS = ("this tape's pulses, as your deck reads", "them. turn the head's screw a little:",
              "narrow peaks, the margin at its most.")
ALIGN_MSG = ("the program loads as the signal ends.", "press play on tape")


def build_align():
    """SlopLoad ALIGN (src/align.asm): the program slopload.py -align puts
    first on a tape. Its texts are made here: the top lines as the C64
    tools' (the release: VERSION), the bottom line's messages as screen
    codes"""
    try:
        v = open(os.path.join(ROOT, 'VERSION')).read().strip()
    except OSError:
        v = 'dev'
    t = f"*** align {v} ***"
    sub = "a deck's head set to this tape"
    assert all(len(x) <= 39 for x in ALIGN_SAYS + ALIGN_MSG + (t, sub))
    out = ["; generated by tools/build.py - do not edit",
           "; the screen's words: the top lines (the release), what to do; the rows of",
           "; numbers; the bottom line's messages, as screen codes",
           f'tx_scr  text 147,"{" " * ((40 - len(t)) // 2)}",159,"*** ",5,"align {v}",159," ***",13,151,'
           f'"{" " * ((40 - len(sub)) // 2)}{sub}",13,13,30']
    for x in ALIGN_SAYS:
        out.append(f'        text "{x}",13')
    out.append("        byte 0")
    sp = " " * 10                       # (the numbers' cells: white)
    out.append(f'tx_scr2 text 13,13,13,13,13,13,13,13,13,13,13,13,155,"margin",5,"{sp}",155,"%",13,13,13,'
               f'"best",5,"  {sp}",155,"%",13,"others",5,"{sp}",13,155,"signal",5,"{sp}  ",0')
    for i, m in enumerate(ALIGN_MSG):
        c = screen_codes(m.ljust(39))
        out.append(f"tx_m{i}   byte " + ','.join(f"${x:02x}" for x in c[:20]))
        out.append("        byte " + ','.join(f"${x:02x}" for x in c[20:]))
    open(os.path.join(ROOT, 'src', 'alignhd.asm'), 'w').write('\n'.join(out) + '\n')
    o, d, lab = assemble(os.path.join(ROOT, 'src', 'align.asm'), 'align')
    if o != 0x0801:
        raise SystemExit(f"align: starts at ${o:04X}, not $0801")
    open(os.path.join(BUILD, 'align.prg'), 'wb').write(bytes([o & 255, o >> 8]) + d)
    print(f"align   ${o:04X}-${o + len(d) - 1:04X} {len(d)} bytes, its buffers to ${lab['bssend'] - 1:04X}")


if __name__ == '__main__':
    import fileguard
    fileguard.no_arguments(__doc__)
    build_loader()
    build_align()
    build_modules()
