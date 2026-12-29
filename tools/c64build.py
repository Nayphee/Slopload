#!/usr/bin/env python3
"""Build SlopLoad 64, the C64 mastering tool (c64/slopload64.asm), and
the other C64 programs (the TAP writer and reader, DECK-CHECK,
PETSCII-LM, PETSCII-ED, PAGES-LM, PICTURE-LM, SID-SLM, PRG-LM, NOTES),
and their disks.

    python3 tools/c64build.py         (after tools/build.py)

Writes c64/payload.asm (the loader parts and the show module it writes
to tape, and per-speed tables from tools/c64model.py), assembles the
programs to build/, and with c1541 makes three 1541 disks by what is on
them: the tools (build/slopload64-tools.d64: every program), the
documents (build/slopload64-docs.d64: NOTES and its chapters) and the
assets (build/slopload64-assets.d64: the demo modules, screens,
picture, tunes and sources the tools work on); and build/slopload64.d81,
a 1581 disk with all three.
"""
import os
import functools
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import c64model as M  # noqa: E402
import slopload as S  # noqa: E402
import taplib as T  # noqa: E402
import build as B  # noqa: E402
import c64words as W  # noqa: E402

BUILD = os.path.join(ROOT, 'build')
C64 = os.path.join(ROOT, 'c64')
C1541 = os.environ.get('VICE_C1541', os.path.expanduser('~/Documents/vice-3.10/build-headless/src/c1541'))
# The C64's disks, by what is on them: the tools (every program), the
# documents (NOTES and the chapters it reads) and the assets (what the
# tools work on: modules, screens, a picture, tunes, sources), a 1541
# disk each; and the 1581's, with all three on it.
TOOLS_DISK, DOCS_DISK, ASSETS_DISK, ALL_DISK = ('slopload64-tools.d64', 'slopload64-docs.d64',
                                                'slopload64-assets.d64', 'slopload64.d81')
# the programs on the tools disk: (file in build/, name on the disk), SlopLoad 64 first
TOOLS = [('slopload64.prg', 'slopload64'), ('tapwriter.prg', 'tapwriter'), ('tapreader.prg', 'tapreader'),
         ('deck-check.prg', 'deck-check'), ('petscii-lm.prg', 'petscii-lm'), ('petscii-ed.prg', 'petscii-ed'),
         ('pages-lm.prg', 'pages-lm'), ('picture-lm.prg', 'picture-lm'), ('sid-slm.prg', 'sid-slm'),
         ('prg-lm.prg', 'prg-lm')]
# LMGUIDE.md's module (an asset, as the demos below)
HELLO = [(os.path.join(BUILD, 'modules', 'hello.lm'), 'hello-load.lm')]
# the demo files the tests' work disk has beside SlopLoad 64 (work_disk: what one 1541 disk
# held of them before the tools and the assets had a disk each): (source, name on the disk)
DEMOS = [(os.path.join(BUILD, 'modules', 'flappy.lm'), 'flappy-load.lm'),
         (os.path.join(BUILD, 'modules', 'crossy.lm'), 'crossy-load.lm'),
         (os.path.join(BUILD, 'modules', 'squeeze.lm'), 'squeeze-load.lm'),
         (os.path.join(BUILD, 'modules', 'rubble.lm'), 'rubble-load.lm'),
         (os.path.join(BUILD, 'modules', 'bounce.lm'), 'bounce-load.lm'),
         (os.path.join(BUILD, 'modules', 'ozgold.lm'), 'ozgold.lm'),
         (os.path.join(BUILD, 'modules', 'petscii.lm'), 'petscii.lm'),
         (os.path.join(ROOT, 'modules', 'petscii', 'demo.pet'), 'demo.pet'),
         (os.path.join(ROOT, 'modules', 'petscii', 'serial.pet'), 'serial.pet'),     # (a mock of Novaload's boot screen)
         (os.path.join(ROOT, 'modules', 'ozgold', 'ozgold.pet'), 'ozgold.pet'),       # (OZ GOLD's screen: ozgold.lm is
                                                                                    # PETSCII-LM's module of it, counter 24,24)
         (os.path.join(ROOT, 'pictures', 'slopload.koa'), 'slopload.koa'),
         (os.path.join(ROOT, 'pictures', 'cassette.spr'), 'cassette.spr'),     # (a loading sprite: PICTURE-LM's 2)
         (os.path.join(ROOT, 'music', 'build', 'slopload.sid'), 'slopload.sid'),
         (os.path.join(ROOT, 'music', 'build', 'enigma.sid'), 'enigma.sid'),
         (os.path.join(ROOT, 'music', 'build', 'ozgold.sid'), 'ozgold.sid'),
         (os.path.join(BUILD, 'slopload.slm'), 'slopload.slm'),
         (os.path.join(BUILD, 'enigma.slm'), 'enigma.slm'),
         (os.path.join(BUILD, 'ozgold.slm'), 'ozgold.slm')]
# the demo tunes for SlopLoad 64 (.slm, made here: they can move) and for
# SID-SLM to try (.sid); OZ GOLD's medley both ways too
DEMO_SLM = ('slopload', 'enigma', 'ozgold')


def assets():
    """the assets disk's files, (source, name on the disk): the demo
    modules (the games, the mixing desk, the screens' and the pages'),
    PETSCII screens, pages as a text file, the picture and its loading
    sprite, the tunes ready and as .sid files, and the two sources
    LMGUIDE.md goes through. main() makes the ones that are generated
    (build/assets/)"""
    adir = os.path.join(BUILD, 'assets')
    mod = lambda g: os.path.join(BUILD, 'modules', g + '.lm')
    lm = [n for n in DEMOS if n[1].endswith('.lm')]
    rest = [n for n in DEMOS if not n[1].endswith('.lm')]
    return (lm[:5] + [(mod('chute'), 'chute-load.lm'), (mod('mix'), 'mix-load.lm')] + lm[5:] + HELLO
            + [(os.path.join(adir, 'pages.lm'), 'pages.lm'), (os.path.join(adir, 'pages.seq'), 'pages.seq,s')]
            + rest + [(os.path.join(adir, 'least.s'), 'least.s,s'), (os.path.join(adir, 'hello.s'), 'hello.s,s')])


def work_disk(path, kind='d64'):
    """a disk for the tests to work on: SlopLoad 64, the TAP writer,
    PETSCII-LM, SID-SLM, PICTURE-LM and PETSCII-ED with the demo files
    (DEMOS) beside them, 650 of a 1541 disk's 664 blocks. Not one of the
    disks made here: on those the tools and the assets are apart. A test
    takes off what it doesn't use and puts its own files on"""
    if os.path.exists(path):
        os.remove(path)
    cmd = [C1541, '-format', f'{disk_name()},sl', kind, path]
    for f, name in [t for t in TOOLS if t[1] in ('slopload64', 'tapwriter')] + \
            [t for n in ('petscii-lm', 'sid-slm', 'picture-lm', 'petscii-ed') for t in TOOLS if t[1] == n]:
        cmd += ['-write', os.path.join(BUILD, f), name]
    for src, name in DEMOS:
        cmd += ['-write', src, name]
    subprocess.run(cmd, check=True, capture_output=True)
    return path


def write_disk(path, kind, title, files, room=None):
    """a disk image with files, (source, name on the disk) in order;
    room: the blocks a disk of this kind has (refused when they won't
    fit). Returns the blocks used"""
    blocks = sum(-(-os.path.getsize(src) // 254) for src, _ in files)
    if room is not None and blocks > room:
        raise SystemExit(f"{os.path.basename(path)}: {blocks} blocks, {room} on the disk")
    # made beside the one there is and put in its place whole: what goes
    # wrong leaves that one as it was
    made = path + '.new'
    cmd = [C1541, '-format', title, kind, made]
    for src, name in files:
        cmd += ['-write', src, name]
    try:
        if os.path.exists(made):
            os.remove(made)
        r = subprocess.run(cmd, capture_output=True, text=True, errors='replace')
        if r.returncode or not os.path.exists(made):
            raise SystemExit(f"{os.path.basename(path)}: c1541 failed: {(r.stderr or r.stdout).strip()[-300:]}")
        os.replace(made, path)
    finally:
        if os.path.exists(made):
            os.remove(made)
    return blocks


def demo_slm():
    """build/<tune>.slm from music/build/<tune>.sid, by tools/sidstrip.py
    (half a minute each: made again only when the .sid or the tools that
    strip it change, their SHA-256 kept beside it)"""
    import hashlib
    import sidstrip as SS
    for t in DEMO_SLM:
        sid = os.path.join(ROOT, 'music', 'build', t + '.sid')
        slm = os.path.join(BUILD, t + '.slm')
        tag = slm + '.sha256'
        h = hashlib.sha256(open(sid, 'rb').read())
        for src in SS.tool_sources():
            h.update(open(src, 'rb').read())
        sha = h.hexdigest()
        if os.path.exists(slm) and os.path.exists(tag) and open(tag).read().strip() == sha:
            continue
        SS.write_slm(slm, SS.strip(sid))
        open(tag, 'w').write(sha + '\n')
        print(f"  {t}.slm from {t}.sid")


def asm_bytes(label, data, per=16):
    out = [label] if label else []
    for i in range(0, len(data), per):
        out.append("        byte " + ','.join(f"${b:02x}" for b in data[i:i + per]))
    if not data:
        out.append("        ; (none)")
    return out


# SlopLoad 64's effect list: a few words on each (26 characters at most; kept short: room)


# SlopLoad 64's effect list: a few words on each (26 characters at most; kept short: room)
EFF_SAYS = {'no effect': "line 7's first colour", 'sloppy': "line 7's colours", 'classic': "colour +1 a pulse",
            'thin': "thin lines", 'mixed': "classic and thin",
            'and': "colour and value", 'ora': "colour or value",
            'eor': "colour eor value", 'line': "lines of one colour",
            'block': "a colour a block"}
assert max(len(t) for t in EFF_SAYS.values()) <= 26


def head_line(name, sub, colour):
    """a C64 tool's top lines: "*** name 0.13.0 ***" centred (the release:
    VERSION), then its line of what it does (grey) and the colour after"""
    t = f"*** {name} {version()} ***"
    return (f'tx_head text "{" " * ((40 - len(t)) // 2)}",159,"*** ",5,"{name} {version()}",159," ***",13,151,'
            f'"{" " * ((40 - len(sub)) // 2)}{sub}",{colour},0')


def version():
    """the release (VERSION): in the tools' title lines and, through
    disk_name(), on the disks"""
    try:
        v = open(os.path.join(ROOT, 'VERSION')).read().strip()
    except OSError:
        v = 'dev'
    return v


def disk_name():
    """the tools disks' name: "slopload 0.10.0". A disk's name holds 16
    characters, and "slopload 1.0-rc10" was the first with 17: a release
    that doesn't fit goes on without its hyphens ("slopload 1.0rc10")"""
    name = 'slopload ' + version()
    if len(name) > 16:
        name = 'slopload ' + version().replace('-', '')
    assert len(name) <= 16, name
    return name


def payload():
    out = ["; generated by tools/c64build.py - do not edit", ""]
    cs = S.sym('core')
    core = open(os.path.join(BUILD, 'core.bin'), 'rb').read()
    pages = (len(core) + 255) // 256
    assert pages == 4, pages
    for lab, at in (('pt_game', 0), ('pt_auto', 0), ('pt_init', 0), ('pt_frame', 0), ('pt_stop', 0),
                    ('pt_step', 0), ('pt_strs', 0), ('x_run', 1), ('x_jmp', 1), ('x_port', 1), ('x_irq', 0),
                    ('x_vt1', 1), ('x_vt2', 1)):
        out.append(f"c{lab} = {cs[lab] - 0x400 + at}")
    ss = S.sym('stage1')
    blk = open(os.path.join(BUILD, 'stage1_block.bin'), 'rb').read()
    hpart = open(os.path.join(BUILD, 'stage1_header.bin'), 'rb').read()
    out += [f"s1lo = ${ss['s1lo']:04x}", f"s1pages = {ss['s1_pages'] - ss['s1lo']}",
            f"s1blklen = {len(blk)}", f"s1hdrlen = {len(hpart)}", f"corelen = {len(core)}", ""]
    rom_total = (27136 + 2 * (20 * 202 + 4) + 77 + 77 + 5376 + 2 * (20 * (len(blk) + 10) + 4) + 77 + 76)
    rom_check = len(T.rom_file(bytes(192), bytes(len(blk))))
    assert rom_total == rom_check, (rom_total, rom_check)
    out += [f"romtotal = {rom_total}", ""]
    # the show module (pictures and music, no other module): its bytes at
    # SHOW_BASE and the offsets of its address high bytes, to move it
    sm = M.show_module()
    out += asm_bytes("pl_show", sm['data'])
    assert len(sm['data']) <= 0xc000 - 0xb000, "the show module outgrows SlopLoad 64's showtmp ($b000-$bfff)"
    gaps = [b - a for a, b in zip([-1] + sorted(sm['relocs']), sorted(sm['relocs']))]
    assert all(1 <= g <= 255 for g in gaps) and len(gaps) < 256, \
        "the show module's relocations: a gap over 255, or more than prshow's loop takes"
    out += [f"showlen = {len(sm['data'])}", f"showclaim = {sm['claim']}", f"showbase = ${M.SHOW_BASE:04x}"]
    out += asm_bytes("showrel", gaps + [0])     # (each a gap from the last: setup.asm's prshow)
    # per speed: the boot set
    # (indexed by opt_speed: the speed + spneg, -12 to 13)
    boot = [M.best_set(max(S.H_MIN_BOOT, S.speed_h(s)), M.PMIN) for s in S.SPEEDS]
    out += asm_bytes("bootsh", [h for h, m in boot])     # (their pulse sets: nothing reads them)
    # phase 2: each block's least h at boot (a module's: from its jitter)
    out += asm_bytes("hminb", [max(S.H_MIN_BOOT, S.speed_h(s)) for s in S.SPEEDS])
    out += asm_bytes("spdh", [S.speed_h(s) for s in S.SPEEDS])
    out += [f"spneg = {-S.SPEED_MIN}                       ; opt_speed: the speed + spneg (0: {S.SPEED_MIN})",
            f"nspeed = {len(S.SPEEDS)}"]
    out += ["", "; each byte's 2-bit pairs summed (a 2-bit body's pulse lengths): made at",
            "; the start (slopload64.asm), in the page the REU's sizing borrows",
            "dibsum = $c600"]
    st, c2data = stripes_patch(cs)
    out += st
    out += flat_patch(cs)
    out += fx_patch(cs)
    # a chain's switch (src/chain.asm, slopload.py -then): assembled with no
    # addresses; SlopLoad 64 writes the modules' and the step into its 12
    # bytes at swvec, and puts it on tape as the first module's last part
    sw = S.chain_shim(dict(frame=0, stop=0), dict(init=0, frame=0, stop=0), 0, cs)
    cl = sw['labs']
    assert sw['data'][cl['cafr'] - sw['addr']:] == bytes(12) and cl['cpst'] == cl['cafr'] + 10
    assert sw['data'][cl['cst'] + 1 - sw['addr']] == 0 and sw['data'][cl['csl'] + 2 - sw['addr']] == 0xc0
    out += ["", "; a chain's switch (src/chain.asm): its 12 bytes at swvec filled in, and",
            "; the second's staged pages: how many (swst), from (swsrc), to (swdst)",
            f"chainat = ${sw['addr']:04x}", f"swlen = {len(sw['data'])}", f"swvec = {cl['cafr'] - sw['addr']}",
            f"swst = {cl['cst'] + 1 - sw['addr']}", f"swsrc = {cl['csl'] + 2 - sw['addr']}",
            f"swdst = {cl['css'] + 2 - sw['addr']}",
            f"swframe = ${sw['cframe']:04x}", f"swstop = ${sw['cstop']:04x}"]
    out += asm_bytes("pl_sw", sw['data'])
    # (here, before the core: from pl_core on the buffers go, and what is
    # there is gone once a tape has been made. It was after pl_c2 from
    # 0.14.0 to 0.15.2: the menu came back with the KERNAL header's
    # symbols printed for its title)
    t = f"*** slopload {version()} ***"             # the menu's top line, centred
    out += ["", "; the menu's top line: the release (VERSION)",
            f'tx_head text 147,5,"{" " * ((40 - len(t)) // 2)}",159,"*** ",5,"slopload {version()}",159,'
            '" ***",13,152,0']
    out += ["", "; stage 1's data block, its header part, the core"]
    out += asm_bytes("pl_s1blk", blk) + asm_bytes("pl_s1hdr", hpart) + asm_bytes("pl_core", core)
    out += ["", "; core_stripes' patch: copied to c2ins at the start (after the core,",
            "; where the buffers go)"]
    out += asm_bytes("pl_c2", c2data) + [f"c2n = {len(c2data)}"]
    open(os.path.join(C64, 'payload.asm'), 'w').write('\n'.join(out) + '\n')


def stripes_patch(cs):
    """the loading lines in a style (slopload.py -stripes): core_stripes
    made from the core in place. It is the core with two insertions (the
    colour lookup before the border's store, 3 bytes at c2p1; the colour
    table, 12 at c2p2 + 3) and 101 bytes that differ by a delta (addresses
    moved 3 or 15, an opcode): kept as (gap, delta) pairs at core_stripes'
    offsets, so that adding them makes it and subtracting them goes back.
    Then the styles: names and colour lists, rainbow first (the core as
    it is)."""
    a = open(os.path.join(BUILD, 'core.bin'), 'rb').read()
    b = open(os.path.join(BUILD, 'core_stripes.bin'), 'rb').read()
    sb = S.sym('core_stripes')
    p1, p2 = cs['stripe'] - 0x400, cs['g_init'] - 0x400
    assert sb['stripe'] - 0x400 == p1 and sb['g_init'] - 0x400 == p2 + 15 and len(b) == len(a) + 15
    assert sb['stab'] - 0x400 == p2 + 3

    def src(i):                                 # core_stripes offset -> core's (None: inserted)
        if i < p1:
            return i
        if i < p1 + 3:
            return None
        if i < p2 + 3:
            return i - 3
        if i < p2 + 15:
            return None
        return i - 15
    diffs = [(i, (b[i] - a[src(i)]) & 255) for i in range(len(b)) if src(i) is not None and a[src(i)] != b[i]]
    fields = {(sb[f] - 0x400 + at + k) for f, at, n in
              (('pt_game', 0, 1), ('pt_auto', 0, 1), ('pt_init', 0, 2), ('pt_frame', 0, 2), ('pt_stop', 0, 2),
               ('pt_step', 0, 2), ('pt_strs', 0, 1), ('x_run', 1, 1), ('x_jmp', 1, 2), ('x_port', 1, 1), ('x_irq', 0, 1),
               ('x_vt1', 1, 1), ('x_vt2', 1, 1)) for k in range(n)}
    assert not fields & {i for i, _ in diffs}, "core_stripes: a patched field moves by a delta"
    # one byte each: the gap from the last (6 bits) and the delta's code
    # (2 bits: +3, +15, -1, or 0, a hop for a gap over 63)
    codes = {3: 0, 15: 1, 255: 2}
    packed, last = [], 0
    for i, d in diffs:
        g = i - last
        assert g > 0 and d in codes
        while g > 63:
            packed.append(63 << 2 | 3)
            g -= 63
        packed.append(g << 2 | codes[d])
        last = i
    names = list(M.STYLES)                  # (SlopLoad 64's: the PC tool's but black)
    assert names[0] == 'rainbow' and S.STRIPES['rainbow'] is None
    # then the styles' colour lists (count, colours; rainbow none: the
    # timer value itself) and their addresses, in the same block
    lists = bytearray()
    at = []
    base = 0x033c + 3 + len(packed)
    for n in names:
        c = S.STRIPES[n] or []
        at.append(base + len(lists))
        lists += bytes([len(c)] + c)
    stab_at = base + len(lists)
    data = (bytes(b[p1:p1 + 3]) + bytes(packed) + bytes(lists) + bytes(a_ & 255 for a_ in at)
            + bytes(a_ >> 8 for a_ in at))
    assert len(data) <= 0x3fc - 0x33c, len(data)
    out = ["", "; the loading lines' styles: core_stripes from the core (tools/c64build.py stripes_patch)",
           f"c2p1 = {p1}", f"c2p2 = {p2}", f"c2len = {len(b)}", f"cstab = {p2 + 3}", f"nc2b = {len(packed)}",
           f"c2x = {functools.reduce(lambda x, y: x ^ y, data)}           ; (its bytes xored: checked before use)",
           "c2ins = $033c                   ; (the cassette buffer: its lookup, then the packed",
           "c2d = c2ins + 3                 ; deltas, from pl_c2 at the start)",
           f"stclo = ${stab_at:04x}                   ; (the styles' colour lists' addresses)",
           f"stchi = ${stab_at + len(names):04x}"]
    # after the table's styles, those with no stripes (core_flat): a
    # colour a block, one colour (your own, of one, or no effect: the
    # colours' first), then an effect, and your own colours (a list in ownl)
    assert all(S.stripe_mode(n)[0] == 'table' for n in names[1:])
    # the palettes on SlopLoad 64's colours line (stn: their names): the
    # styles, then your own
    pals = names + ['your own']
    out += [f"nstyles = {len(names)}                    ; (with a colour list: rainbow to candy)",
            f"st_block = {len(names)}", f"st_one = {len(names) + 1}",
            f"st_fx = {len(names) + 2}                     ; (an effect: opt_fx, core_fx)",
            f"st_own = {len(names) + 3}                    ; (your own colours: ownl)",
            f"npal = {len(pals)}                       ; (the palettes: the styles, your own)"]
    for k, n in enumerate(pals):
        out.append(f"stn{k} text \"{n}\",0")
    out.append("stnlo byte " + ','.join(f"<stn{k}" for k in range(len(pals))))
    out.append("stnhi byte " + ','.join(f">stn{k}" for k in range(len(pals))))
    return out, data


def flat_patch(cs):
    """core_flat (no stripes, the border one colour or a colour a block)
    from the core, in place: the bytes that differ, as (offset, xor), so
    the same list flips the core to core_flat and back (plan.asm corefl);
    then the colour's instruction (bflat) and stage 1's places"""
    a = open(os.path.join(BUILD, 'core.bin'), 'rb').read()
    b = open(os.path.join(BUILD, 'core_flat.bin'), 'rb').read()
    sf = S.sym('core_flat')
    a = a + bytes(len(b) - len(a))
    diff = [(i, a[i] ^ b[i]) for i in range(len(b)) if a[i] != b[i]]
    fields = {(cs[f] - 0x400 + at + k) for f, at, n in
              (('pt_game', 0, 1), ('pt_auto', 0, 1), ('pt_init', 0, 2), ('pt_frame', 0, 2), ('pt_stop', 0, 2),
               ('pt_step', 0, 2), ('pt_strs', 0, 1), ('x_run', 1, 1), ('x_jmp', 1, 2), ('x_port', 1, 1), ('x_irq', 0, 1),
               ('x_vt1', 1, 1), ('x_vt2', 1, 1)) for k in range(n)}
    assert not fields & {i for i, _ in diff}, "core_flat: a patched field is one it changes"
    assert len(b) <= 1024 and len(diff) < 256
    ss = S.sym('stage1')
    s1h = open(os.path.join(BUILD, 'stage1_header.bin'), 'rb').read()
    assert s1h[ss['s1bad'] - 0x0351:ss['s1bad'] - 0x0351 + 2] == bytes([0xa9, 2]), "stage 1's s1bad: lda #2"
    return (["", "; core_flat from the core: its differing bytes (offset low, high; xor)",
             f"nfl = {len(diff)}", f"cbflat = {sf['bflat'] - 0x400}             ; ldx ld_seq, or ldx #colour",
             f"cldseq = ${sf['ld_seq']:02x}              ; (the loader's ld_seq: the block's number)",
             f"cs1str = {ss['s1str'] - ss['s1lo']}             ; stage 1: its border store (in its block),",
             f"cs1bc = {ss['s1bc'] + 1 - 0x0351}               ; its border's colour (in the header part)",
             f"cs1er = {ss['s1bad'] + 1 - 0x0351}              ; its tape error's colour (2; 10 on red)"]
            + asm_bytes('flo', [i & 255 for i, _ in diff]) + asm_bytes('fhi', [i >> 8 for i, _ in diff])
            + asm_bytes('fxr', [x for _, x in diff]))


FX_FIELDS = (('pt_game', 0, 1), ('pt_auto', 0, 1), ('pt_init', 0, 2), ('pt_frame', 0, 2), ('pt_stop', 0, 2),
             ('pt_step', 0, 2), ('pt_strs', 0, 1), ('x_run', 1, 1), ('x_jmp', 1, 2), ('x_port', 1, 1),
             ('x_irq', 0, 1), ('x_vt1', 1, 1), ('x_vt2', 1, 1))


def fx_patch(cs):
    """core_fx (the loading line effects, slopload.py -stripes classic,
    thin, mixed, and:N, ora:N, eor:N) from the core, in place: its bytes
    from the effect's 4th on moved up 7 (the effect grows from stx's 3 to
    10), then the bytes that differ from that, as (gap, xor) pairs: the
    same list after the move makes core_fx, and before moving back makes
    the core again (plan.asm corefx, corefxd). Then where each setting
    goes: the effect's 10 bytes, its colour, its stores' opcodes on and
    off and their places; and the effects' names and costs."""
    a = open(os.path.join(BUILD, 'core.bin'), 'rb').read()
    b = open(os.path.join(BUILD, 'core_fx.bin'), 'rb').read()
    sf = S.sym('core_fx')
    p1 = cs['stripe'] - 0x400
    assert sf['stripe'] - 0x400 == p1
    grow = S.FX_LEN - 3
    moved = a[:p1 + 3] + bytes(grow) + a[p1 + 3:]
    assert len(b) >= len(moved) and len(b) <= 1024, (len(a), len(b))
    moved += bytes(len(b) - len(moved))
    diff = [(i, moved[i] ^ b[i]) for i in range(len(b)) if moved[i] != b[i]]
    fields = {(sf[f] - 0x400 + at + k) for f, at, n in FX_FIELDS for k in range(n)}
    assert not fields & {i for i, _ in diff}, "core_fx: a patched field is one it changes"
    for f, at, n in FX_FIELDS:                  # (the fields where the move takes them)
        o = cs[f] - 0x400 + at
        assert sf[f] - 0x400 + at == (o if o < p1 + 3 else o + grow), f
    packed, last = [], 0
    for i, x in diff:
        g = i - last
        while g > 255:
            packed += [255, 0]
            g -= 255
        packed += [g, x]
        last = i
    out = ["", f"; core_fx from the core (tools/c64build.py fx_patch): from cfxp + 3 moved up {grow},",
           "; then (gap, xor) pairs; where each setting goes",
           f"cfxp = {p1}", f"cfxlen = {len(b)}", f"nfx2 = {len(packed)}", f"cfxlong = {S.FX_LEN}",
           f"cfxshi = {(0x400 + p1) >> 8}             ; (the effect's first byte's high byte)"]
    for lab in ('fxbc', 'fxa1', 'fxb1', 'fxa0', 'fxb0', 'fxs', 'fxs2'):
        out.append(f"c{lab} = {sf[lab] + 1 - 0x400}")
    out.append(f"cfxcyc = {sf['cycle'] - 0x400}             ; -cycle: inc $d020 here (3 bytes)")
    out += asm_bytes('fxd', packed)
    # the effects, in SlopLoad 64's list after the styles (stn: their
    # names, nfxn: how many; each one's place in slopload.py's FX)
    names = list(S.FX)
    fxs = [S.stripe_fx(n + (':0' if n in S.FX_VALUE else '')) for n in names]
    assert all(f['code'][f['vat']] == 0 for f in fxs if f['name'] in S.FX_VALUE)    # (the value: its byte)
    assert all(f['code'][f['cat']] == 0 for f in fxs if f['cat'])       # (line's border: its byte)
    assert ((0x400 + p1) & 255) + S.FX_LEN <= 256    # (the stores' places: their low bytes)
    # after them (not listed): the plain one, one colour with -cycle
    fxs.append(S.plain_fx(0))
    out += [f"nfxs = {len(names)}", f"fxplain = {len(names)}             ; (one colour, -cycle: no lines)",
            f"cfxslo = {(0x400 + p1) & 255}             ; (the effect's first byte's low byte)"]
    out += asm_bytes('fxcost', [S.FX[n] for n in names] + [0])
    out += asm_bytes('fxval', [f['vat'] for f in fxs])     # (the value's byte; 0: none)
    out += asm_bytes('fxcyc', [int(n in M.CYCLE_FX) for n in names])   # (1: the cycle shows under it)
    out += asm_bytes('fxcof', [f['cat'] for f in fxs])     # (line: its border's colour's byte; 0: none)
    out += asm_bytes('fxtpl', [b for f in fxs for b in f['code']])      # (10 a piece)
    out += asm_bytes('fxpa', [f['pa'] for f in fxs]) + asm_bytes('fxpb', [f['pb'] for f in fxs])
    out += asm_bytes('fxa1v', [f['a'][0] for f in fxs]) + asm_bytes('fxb1v', [f['b'][0] for f in fxs])
    out += asm_bytes('fxa0v', [f['a'][1] for f in fxs]) + asm_bytes('fxb0v', [f['b'][1] for f in fxs])
    # SlopLoad 64's effect line (effn: their names, each its number in
    # the list): none (a plain border), classic, sloppy (the colours as
    # stripes: SlopLoad's own), the other effects, then a colour a block.
    # (ui.asm takes an effect's value from its number less 2: sloppy's
    # is then classic's place, which must have none)
    assert names[0] == 'classic' and fxs[0]['vat'] == 0 and fxs[0]['cat'] == 0
    effs = ['no effect', names[0], 'sloppy'] + names[1:] + ['block']
    out.append(f"neff = {len(effs)}")
    for k, n in enumerate(effs):
        out.append(f"effn{k} text \"{n}\",0")
    out.append("effnlo byte " + ','.join(f"<effn{k}" for k in range(len(effs))))
    out.append("effnhi byte " + ','.join(f">effn{k}" for k in range(len(effs))))
    # ... and a few words on each, beside it in the list (grey; its colours
    # on the row under them)
    for k, n in enumerate(effs):
        out.append(f"effd{k} text 155,\"{EFF_SAYS[n]}\",5,0")
    out.append("effdlo byte " + ','.join(f"<effd{k}" for k in range(len(effs))))
    out.append("effdhi byte " + ','.join(f">effd{k}" for k in range(len(effs))))
    return out


def words():
    """c64/words.asm for SlopLoad 64's messages (tools/c64words.py): the
    pieces chosen from its texts; returns them"""
    wpath = os.path.join(C64, 'words.asm')
    if not os.path.exists(wpath):
        open(wpath, 'w').write(W.words_asm([]))         # (none yet: the texts don't depend on it)
    lines = B.expand(os.path.join(C64, 'slopload64.asm')).split('\n')
    texts, ok = W.analyse(lines)
    ws = W.choose(W.strings(lines, texts, ok))
    text = W.words_asm(ws)
    if not os.path.exists(wpath) or open(wpath).read() != text:
        open(wpath, 'w').write(text)
    return ws


def main():
    import shutil
    if not shutil.which(C1541):                 # (asked first: it used to go as far as taking a disk away)
        raise SystemExit(f"c64build: no c1541 at {C1541}: it is VICE's disk tool, and makes the disks. Set"
                         " VICE_C1541 to where it is. Nothing was built")
    payload()
    ws = words()
    org, data, labs = B.assemble(os.path.join(C64, 'slopload64.asm'), 'slopload64', {},
                                 transform=lambda s: W.pack(s, ws))
    assert org == 0x0801, hex(org)
    prg = os.path.join(BUILD, 'slopload64.prg')
    open(prg, 'wb').write(bytes([1, 8]) + bytes(data))
    end = org + len(data)
    print(f"slopload64  ${org:04X}-${end - 1:04X}  {len(data)} bytes; buffers to ${labs['bssend']:04X},"
          f" the music pool to ${labs['mpoolend'] - 1:04X}")
    # from bss on the program's own bytes are the buffers' once it has
    # started: only what the start alone uses may be there
    once = {'bss', 'pl_core', 'pl_c2', 'startup', 'rtivs', 'detect', 'srdet', 'reudet', 'reu1'}   # (machdet.asm's)
    bufs = {'romh1', 'romh2', 'romd1', 'romd2', 'blkb', 'btab', 'bal', 'bah', 'bll', 'blh', 'bsrc', 'bpl', 'bph',
            'bfl', 'bset', 'bprog', 'bh', 'bm', 'bpf', 'bk', 'bssend'}
    lost = sorted(k for k, v in labs.items() if isinstance(v, int) and labs['bss'] <= v < end
                  and k not in once | bufs and k.split('@')[0] not in once)
    if lost:
        raise SystemExit(f"slopload64: {', '.join(lost)} where the buffers go (from bss, ${labs['bss']:04X}):"
                         " gone once a tape has been made")
    if labs['mpoolend'] > labs['blbuf']:    # (then blbuf, a moved second's relocations: chain.asm)
        raise SystemExit(f"slopload64: the music pool runs past ${labs['blbuf'] - 1:04x} (by"
                         f" {labs['mpoolend'] - labs['blbuf']} bytes)")
    assert labs['blbuf'] + labs['blmax'] == 0xa000 and labs['blhi'] < 0x0400
    assert labs['bsave'] + labs['gorig'] + 9 - labs['gnp'] <= 0xd000, "chain.asm: bsave (gnp-gorig's size) past $cfff"
    assert labs['bufsend'] <= labs['coreb'], "setup.asm: its lists run into the core at $cb00"
    assert labs['gself'] < 0xd000, "chain.asm: its buffers past $cfff"
    assert labs['mok'] < 0x033c and 0x03ee <= labs['mnrel'] and labs['blhi'] < 0x0400, \
        "SlopLoad 64: its variables in the tape buffer's spare bytes run into c2ins ($033c-$03ed) or past $03ff"
    print(f"            {labs['blbuf'] - 0x1100 - labs['bssend']} bytes to spare before the music pool moves past"
          f" ${labs['blbuf'] - 1:04X}")
    # the TAP writer (a .tap to a cassette, with an REU)
    org, data, labs = B.assemble(os.path.join(C64, 'tapwriter.asm'), 'tapwriter', {})
    assert org == 0x0801, hex(org)
    tw = os.path.join(BUILD, 'tapwriter.prg')
    open(tw, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"tapwriter   ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; buffers to ${labs['bssend']:04X}")
    # the TAP reader (a cassette to a .tap, with an REU)
    open(os.path.join(C64, 'tapreadhd.asm'), 'w').write(
        "; generated by tools/c64build.py - do not edit\n; the top lines: the release\n"
        + head_line('tap reader', 'a cassette to a .tap file', 30) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'tapreader.asm'), 'tapreader', {})
    assert org == 0x0801, hex(org)
    tr = os.path.join(BUILD, 'tapreader.prg')
    open(tr, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"tapreader   ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; buffers to ${labs['bssend']:04X}")
    # PETSCII-LM (a .pet screen to a PETSCII-Load module), with that
    # module's .lm in it: the places it writes the screen into
    import lmreloc as LR
    import petscii as PS
    (ma, main_), (la, low) = PS.read_lm(os.path.join(BUILD, 'modules', 'petscii.lm'))
    ml = len(main_)
    assert main_[:4] == b'PLG1' and len(low) == 1000 and main_[27] & LR.FLAG
    code = ml - (main_[PS.EXT_AT + 4] | main_[PS.EXT_AT + 5] << 8)     # (the demo's message off)
    prel = PS.relocs([(ma, main_), (la, low)])[0][0]                   # (its relocations, the message's off)
    gaps = LR.encode([prel])[4:-1]                                      # (the main part's list and its 0)
    out = ["; generated by tools/c64build.py from build/modules/petscii.lm - do not edit",
           "; PETSCII-Load's module: its main part less the demo's message, and its",
           "; second part. PETSCII-LM writes a screen and its settings into them",
           f"lmmaddr = ${ma:04x}               ; the main part's address",
           f"lmmlen = {code}                 ; ... its length before the message",
           f"lmladdr = ${la:04x}               ; the second part's (the screen codes)",
           f"lmset = lmmain+{PS.SET_AT}            ; border, background, $d018, flags",
           f"lmcol = lmmain+{PS.COL_AT}            ; the colours",
           f"lmext = lmmain+{PS.EXT_AT}          ; scroller row, speed, counter (word), message length (word),",
           "                               ; the space's code, the digit 0's",
           "lmclaim = lmmain+10            ; the header's claim (word)",
           "lmshare = lmmain+14            ; ... and cpu share",
           f"shscr = {PS.SHARE[True]}                     ; (with a scroller, without)",
           f"shnone = {PS.SHARE[False]}",
           f"msgmax = 200                   ; (the PC tool's: {PS.MSG_MAX})"]
    out += asm_bytes('lmmain', main_[:code], 20)
    out += ["", "; the second part, the screen codes: read or made into here (the demo's",
            "; aren't kept: nothing is written until a screen is chosen)",
            "lmscr = $c100                  ; (1000: to $c4e7; msgbuf at $c000)",
            "", "; the top lines: the release",
            head_line('petscii-lm', 'a petscii screen to a loader module', 30)]
    # its relocations (lmreloc.py): the main part's list, each a gap from
    # the last, and its 0 (the font's and the screen's: none)
    assert 11 in prel, "PETSCII-Load: its claim (+10) isn't relocated"
    out += ["", "; its relocations: the main part's (MODULES.md, \"A module that moves\")",
            f"lmreln = {len(gaps)}"]
    out += asm_bytes('lmrel', gaps, 20)
    open(os.path.join(C64, 'petlm.asm'), 'w').write("\n".join(out) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'petsciilm.asm'), 'petsciilm', {})
    assert org == 0x0801, hex(org)
    if labs['bssend'] > labs['fontbuf']:          # (its message's buffer after it)
        raise SystemExit(f"petscii-lm: runs to ${labs['bssend'] - 1:04X}, into its font at ${labs['fontbuf']:04X}")
    pl = os.path.join(BUILD, 'petscii-lm.prg')
    open(pl, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"petscii-lm  ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; buffers to ${labs['bssend']:04X},"
          f" its font ${labs['fontbuf']:04X}")
    # SID-SLM (a .sid or a PRG tune tried out and written as a .slm, for
    # SlopLoad 64): its top lines and a PRG tune's play times (sidstrip.py's
    # prg_rates: 1-8 calls a frame, made for PAL, then for NTSC)
    import sidstrip as SS
    rt = [SS.prg_rates(n, ntsc) for ntsc in (False, True) for n in range(1, 9)]
    out = ["; generated by tools/c64build.py - do not edit",
           "; the top lines: the release",
           head_line('sid-slm', 'a tune made ready for slopload 64', 30),
           "; a PRG tune's times between play calls (1/64 raster lines): 1-8 calls",
           "; a frame made for PAL, then 1-8 made for NTSC (sidstrip.py's prg_rates)"]
    out += asm_bytes('prtpal', [b for pp, pn in rt for b in (pp & 255, pp >> 8)])
    out += asm_bytes('prtnt', [b for pp, pn in rt for b in (pn & 255, pn >> 8)])
    open(os.path.join(C64, 'slmgen.asm'), 'w').write("\n".join(out) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'sidslm.asm'), 'sidslm', {})
    assert org == 0x0801, hex(org)
    stage = labs['stage']                   # (the music pool after the program, the file after it)
    if labs['bssend'] > labs['mpool'] or stage + 0x1e00 > 0xa000:
        raise SystemExit(f"sid-slm: runs to ${labs['bssend']:04X}; its file area from ${stage:04X} is"
                         f" {0xa000 - stage} bytes, under the 7,680 a tune of 4 KB may need")
    ss = os.path.join(BUILD, 'sid-slm.prg')
    open(ss, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"sid-slm     ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; music pool"
          f" ${labs['mpool']:04X}, the file ${stage:04X}-$9FFF ({0xa000 - stage} bytes)")
    # PICTURE-LM (a picture, its sprites and its ending to a show module
    # .lm), with the show module assembled at $c000 in it
    import picturelm as PL
    mdata, mlabs = PL.module_at(PL.LM_BASE)
    out = ["; generated by tools/c64build.py from modules/show/show.asm - do not edit",
           "; the show module at $c000, as tools/picturelm.py puts it in a .lm:",
           "; PICTURE-LM patches its header and writes it, then the picture",
           f"lmlen = {len(mdata)}                 ; its bytes",
           f"lmclaim = ${mlabs['modend']:04x}              ; the end of what it claims (its scratch after them)"]
    out += asm_bytes('pl_lm', mdata, 20)
    # its relocations (picturelm.py's relocs: lmreloc.py), with the colours'
    # place (+77) and without: the same but where the gaps meet +77
    import lmreloc as LR
    lists = PL.relocs([(PL.LM_BASE, mdata + bytes(0xcc00 - PL.LM_BASE - len(mdata))), (0xe000, b'')])
    base = [o for o in lists[0][0] if o != 77]
    enc = [LR.encode([sorted(base + c), []], lists[1])[4:] for c in ([], [77])]
    pre = next(i for i in range(min(map(len, enc))) if enc[0][i] != enc[1][i])
    suf = next(i for i in range(1, min(map(len, enc))) if enc[0][-i] != enc[1][-i]) - 1
    assert 77 not in base and lists[1] == [25] and pre > 0 and suf > 0
    out += ["", "; its relocations (MODULES.md, \"A module that moves\"): the same with",
            "; the colours' place (+77) and without, but for the gaps around it",
            f"pmlen0 = {len(enc[0])}", f"pmlen1 = {len(enc[1])}"]
    out += asm_bytes('pmrp', enc[0][:pre], 20) + [f"pmrpn = {pre}"]
    out += asm_bytes('pmo', enc[0][pre:len(enc[0]) - suf], 20) + [f"pmon = {len(enc[0]) - suf - pre}"]
    out += asm_bytes('pmw', enc[1][pre:len(enc[1]) - suf], 20) + [f"pmwn = {len(enc[1]) - suf - pre}"]
    out += asm_bytes('pmrs', enc[0][len(enc[0]) - suf:], 20) + [f"pmrsn = {suf}"]
    out += ["", "; the top lines: the release", head_line('picture-lm', 'a picture to a loader module', 30)]
    # the picture formats (picturelm.py's FORMATS): lengths, load address
    # (0 any, $ff a bitmap's, else its high byte), kind (bit 0 hires, bit 1
    # one colour for all), and where the bitmap, screen, colours and the
    # background are ($ffff: none)
    fm = PL.FORMATS
    la = lambda l: 0 if l is None else 0xff if l == 'bm' else 0xfe if l == 'dd' else l >> 8
    off = lambda v: 0xffff if v is None else abs(v)
    out += [f"nfmt = {len(fm)}"]
    for lab, vals in (('fmll', [f[1][0] & 255 for f in fm]), ('fmlh', [f[1][0] >> 8 for f in fm]),
                      ('fmhl', [f[1][1] & 255 for f in fm]), ('fmhh', [f[1][1] >> 8 for f in fm]),
                      ('fmla', [la(f[2]) for f in fm]),
                      ('fmk', [(1 if f[3] else 0) | (2 if f[6] is not None and f[6] < 0 else 0) for f in fm]),
                      ('fmbl', [f[4] & 255 for f in fm]), ('fmbh', [f[4] >> 8 for f in fm]),
                      ('fmsl', [f[5] & 255 for f in fm]), ('fmsh', [f[5] >> 8 for f in fm]),
                      ('fmcl', [off(f[6]) & 255 for f in fm]), ('fmch', [off(f[6]) >> 8 for f in fm]),
                      ('fmgl', [off(f[7]) & 255 for f in fm]), ('fmgh', [off(f[7]) >> 8 for f in fm])):
        out += asm_bytes(lab, vals)
    assert all(f[2] in (None, 'bm', 'dd') or f[2] & 255 == 0 for f in fm)     # (on a page's start)
    assert PL.DD_LOADS == (0x1c00, 0x5c00) and PL.BM_LOADS == (0x2000, 0x4000, 0x6000, 0xa000, 0xe000)
    for k, f in enumerate(fm):
        out.append(f"fmn{k} text \"{f[0]}\",0")
    out.append("fmnlo byte " + ','.join(f"<fmn{k}" for k in range(len(fm))))
    out.append("fmnhi byte " + ','.join(f">fmn{k}" for k in range(len(fm))))
    open(os.path.join(C64, 'piclm.asm'), 'w').write("\n".join(out) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'picturelm.asm'), 'picturelm', {})
    assert org == 0x0801, hex(org)
    if labs['bssend'] > labs['zeros']:
        raise SystemExit(f"picture-lm: runs to ${labs['bssend'] - 1:04X}, into its zeros at ${labs['zeros']:04X}")
    pm = os.path.join(BUILD, 'picture-lm.prg')
    open(pm, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"picture-lm  ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes")
    # PETSCII-ED (a PETSCII screen editor: .pet files, a font to try)
    open(os.path.join(C64, 'peted.asm'), 'w').write(
        "; generated by tools/c64build.py - do not edit\n; the top lines: the release\n"
        + head_line('petscii-ed', 'a petscii screen editor', 30) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'petsciied.asm'), 'petsciied', {})
    assert org == 0x0801, hex(org)
    if labs['bssend'] > labs['fontbuf']:
        raise SystemExit(f"petscii-ed: runs to ${labs['bssend'] - 1:04X}, into its font at ${labs['fontbuf']:04X}")
    pe = os.path.join(BUILD, 'petscii-ed.prg')
    open(pe, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"petscii-ed  ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; buffers to ${labs['bssend']:04X},"
          f" its font ${labs['fontbuf']:04X}")
    # NOTES (the suite's instructions read on the C64: tools/c64docs.py's chapters)
    open(os.path.join(C64, 'noteshd.asm'), 'w').write(
        "; generated by tools/c64build.py - do not edit\n; the top lines: the release\n"
        + head_line('notes', "the suite's instructions, on the disk", 30) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'notes.asm'), 'notes', {})
    assert org == 0x0801, hex(org)
    pn = os.path.join(BUILD, 'notes.prg')
    open(pn, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"notes       ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; its list to ${labs['idxend'] - 1:04X}")
    # PRG-LM (BASIC: a module's .lm from the programs an assembler wrote;
    # LMGUIDE.md prints its listing, for typing in)
    import bastok
    bas = bastok.tokenise(open(os.path.join(C64, 'prglm.bas')).read())
    pb = os.path.join(BUILD, 'prg-lm.prg')
    open(pb, 'wb').write(bas)
    print(f"prg-lm      BASIC, {len(bas) - 2} bytes ({-(-len(bas) // 254)} blocks)")
    # PAGES-LM (pages to read while a program loads: text files and screens made into a module)
    open(os.path.join(C64, 'pageshd.asm'), 'w').write(
        "; generated by tools/c64build.py - do not edit\n; the top lines: the release\n"
        + head_line('pages-lm', 'pages to read while it loads', 30) + "\n")
    org, data, labs = B.assemble(os.path.join(C64, 'pageslm.asm'), 'pageslm', {})
    assert org == 0x0801, hex(org)
    if labs['codeend'] > labs['mbuf']:
        raise SystemExit(f"pages-lm: runs to ${labs['codeend'] - 1:04X}, into its buffers at ${labs['mbuf']:04X}")
    pg = os.path.join(BUILD, 'pages-lm.prg')
    open(pg, 'wb').write(bytes([1, 8]) + bytes(data))
    print(f"pages-lm    ${org:04X}-${org + len(data) - 1:04X}  {len(data)} bytes; its buffers ${labs['mbuf']:04X}-"
          f"${labs['pbend'] - 1:04X}")
    # DECK-CHECK (which speed a deck can take, found on the C64: tools/deckgen.py makes it, its
    # tables from tools/deckmodel.py)
    import deckgen
    dk, _ = deckgen.build()
    # the documents: NOTES and its chapters (the documents as the C64 reads them: tools/c64docs.py)
    import c64docs
    import tmpsrc
    ddir, adir = os.path.join(BUILD, 'docs'), os.path.join(BUILD, 'assets')
    for d in (ddir, adir):
        os.makedirs(d, exist_ok=True)
        for old in os.listdir(d):
            os.remove(os.path.join(d, old))
    chapters, index = c64docs.chapters()
    DOCS = [(pn, 'notes')]
    for name, data in [('notes.idx', index)] + [(c['file'], c['data']) for c in chapters]:
        open(os.path.join(ddir, name), 'wb').write(data)
        DOCS.append((os.path.join(ddir, name), name + ',s'))
    # the assets that are made here: the two sources LMGUIDE.md goes through, spelt for an
    # assembler on the C64 and written as the text files it reads; a text file of pages to try
    # (modules/petscii/pages.txt, as a C64 text file) and the module PAGES-LM makes of it
    import petscii as P
    least = c64docs.listing(open(os.path.join(ROOT, 'LMGUIDE.md')).read(), 'least.asm')
    hello = open(os.path.join(ROOT, 'modules', 'hello', 'hello.asm')).read()
    open(os.path.join(adir, 'least.s'), 'wb').write(tmpsrc.seq(tmpsrc.respell(least)))
    open(os.path.join(adir, 'hello.s'), 'wb').write(tmpsrc.seq(tmpsrc.respell(hello)))
    pages = P.read_all(os.path.join(ROOT, 'modules', 'petscii', 'pages.txt'))
    open(os.path.join(adir, 'pages.seq'), 'wb').write(P.to_seq(pages))
    parts = P.module(pages[0], counter=(0, 36), pages=pages[1:])
    open(os.path.join(adir, 'pages.lm'), 'wb').write(P.lm_bytes(parts, P.relocs(parts)))
    demo_slm()
    tools = [(os.path.join(BUILD, f), n) for f, n in TOOLS]
    ASSETS = assets()
    name = disk_name()
    bt = write_disk(os.path.join(BUILD, TOOLS_DISK), 'd64', f'{name},sl', tools, 664)
    bd = write_disk(os.path.join(BUILD, DOCS_DISK), 'd64', 'slopload docs,sd', DOCS, 664)
    ba = write_disk(os.path.join(BUILD, ASSETS_DISK), 'd64', 'slopload assets,sa', ASSETS, 664)
    write_disk(os.path.join(BUILD, ALL_DISK), 'd81', f'{name},sl', tools + ASSETS + DOCS, 3160)
    for gone in ('slopload64.d64', 'slopload64-b.d64', 'slopload64-c.d64'):     # (the disks as they were to
        if os.path.exists(os.path.join(BUILD, gone)):                          # 0.20.0: by side, not by kind)
            os.remove(os.path.join(BUILD, gone))
    for gone in ('bside', 'cside'):
        d = os.path.join(BUILD, gone)
        if os.path.isdir(d):
            for old in os.listdir(d):
                os.remove(os.path.join(d, old))
            os.rmdir(d)
    print(f"the tools disk      build/{TOOLS_DISK}: {', '.join(n for _, n in TOOLS)}: {bt} of 664 blocks")
    print(f"the documents disk  build/{DOCS_DISK}: notes and {len(chapters)} chapters"
          f" ({sum(len(c['data']) for c in chapters)} bytes): {bd} of 664 blocks")
    print(f"the assets disk     build/{ASSETS_DISK}: {', '.join(n.split(',')[0] for _, n in ASSETS)}: {ba} of 664"
          " blocks")
    print(f"the 1581 disk       build/{ALL_DISK}: all three: {bt + ba + bd} of 3160 blocks")


if __name__ == '__main__':
    import fileguard
    fileguard.no_arguments(__doc__)
    main()
