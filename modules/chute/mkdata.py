#!/usr/bin/env python3
"""Chute-Load's graphics, tables and texts.

Writes (next to this file):
    chars.asm    characters 4-255 at mb+$2020 (0-3 hold the module header)
    sprites.asm  the jumper's sprite frames
    tables.asm   the character codes, the lane objects' cells (which
                 characters show an object at each 2-pixel step), the
                 game's numbers
    texts.asm    texts in screen codes
Run by tools/build.py before the module is assembled.

Text uses plain ASCII codes (the shared font's letters at 65-90, digits
at 48-57); the status bar's characters are at 96-106.

What flies across the sky is characters, not sprites: the plane, the
gulls and the clouds are each 12 multicolour pixels by 8 lines, shown in
four cells of one row. Every 2-pixel step of every one of them is in the
character set already (four steps a cell), so moving one is writing four
screen codes, and nothing is redrawn. Glyphs that come out the same are
kept once (a blank cell is the space).

Multicolour characters: pairs '.' 00 the sky ($d021), 'a' 01 $d022
(white: the clouds, the plane's trim, the target's rings), 'd' 10 $d023
(black), 'h' 11 the cell's colour ram. The VIC counts 00 and 01 as
background: the jumper's sprite collides with 'd' and 'h' only, so a
gull's every pixel is one of those and a cloud's none (the game reads
the VIC's sprite-to-background collisions: a hit is a touch on screen).

The jumper: one multicolour sprite, pairs 'y' 01 $d025 (yellow), 'r' 10
its own colour (red), 'w' 11 $d026 (white); his feet are at its bottom
line, their middle between its pixels 11 and 12.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', '..', 'src'))
from modfont import FONT  # noqa: E402

C_SPACE = 32
C_BAR = 96                    # 96-104: 0-8 pixels filled (hi-res)
C_BARL, C_BARR = 105, 106

PAIR = {'.': 0, 'a': 1, 'd': 2, 'h': 3}

# ---- the game's numbers (tables.asm has them as names; tests read them
# from the module's symbols) ----
NUM = dict(
    xbias=32,                 # a lane object's x is its screen pixel + 32 (it comes in from -32)
    xend=384,                 # ... and it is gone at this (screen pixel 352)
    jx0=24, jx1=296,          # the jumper's sprite, left edge: the screen pixels it keeps to
    jtop=11,                  # ... its top line as he leaves the plane (his body under row 2)
    jclear=24,                # ... from this top line on, a gull can hit him (clear of the plane)
    jland=155,                # ... on the ground (his feet on line 175, above row 22)
    vfree=24,                 # falling free: 1/16 lines a tick
    vopen=8,                  # under the canopy
    vsink=20,                 # ... the stick down
    vslow=4,                  # ... the stick up
    vtumble=32,               # after a gull
    freet=16,                 # ticks of falling free before the canopy opens
    steer=4,                  # the stick left or right: 1/16 pixels a tick
    windv=2,                  # ... and each step of the wind (1-3)
)

# ---- lane objects: 12 multicolour pixels by 8 lines, flying right ----
PLANE = [
    "d...........",
    "hd...hhhhh..",
    "hhd.hhaahhh.",
    "hhhhhhhhhhh.",
    "aaaaaaaaahh.",
    "...hhhhhh...",
    "....d..d....",
    "...dd..dd...",
]
PROP = ["dddd", ".dd."]          # the propeller (column 11, lines 2-5), frames 0 and 1
GULL = [
    ["....dh......",             # wings up
     "....hhd.....",
     ".....hhd....",
     "d....hhh.hh.",
     "hhhhhhhhhhhd",
     ".hhhhhhhhh..",
     "...hhhhh....",
     "............"],
    ["............",             # wings down
     "............",
     "d........hh.",
     "hhhhhhhhhhhd",
     ".hhhhhhhhh..",
     "...hhhh.....",
     "....hhd.....",
     "....hd......"],
]
CLOUD = [
    "....aaaa....",
    "..aaaaaaaa..",
    ".aaaaaaaaaa.",
    "aaaaaaaaaaaa",
    "aaaaaaaaaaaa",
    ".aaaaaaaaaa.",
    "............",
    "............",
]

# ---- the ground (rows 22 and 23), the target's pad, the windsock ----
GRASS = ["h..h", "hh.h", "hhhh", "hhhh", "hdhh", "hhhh", "hhhd", "hhhh"]
EARTH = ["hhhh", "hhdh", "hhhh", "dhhh", "hhhh", "hhhd", "hhhh", "hdhh"]
PAD_OUT = ["hhhh", "hhhh", "hhhh", "hhhh", "dddd", "dddd", "dddd", "dddd"]     # red
PAD_IN = ["aaaa", "aaaa", "aaaa", "aaaa", "dddd", "dddd", "dddd", "dddd"]      # white
PAD_MID = ["hddh", "hddh", "hddh", "hddh", "dddd", "dddd", "dddd", "dddd"]     # red, the mark black
POLE = ["..d.", "..d.", "..d.", "..d.", "..d.", "..d.", "..d.", "..d."]
POLE_TOP = ["....", "..d.", "..d.", "..d.", "..d.", "..d.", "..d.", "..d."]
SOCK_FULL = ["....", "hhaa", "hhaa", "hhaa", "hha.", "....", "....", "...."]   # blowing right, from the pole
SOCK_DROOP = ["....", "hh..", "hha.", ".haa", "..aa", "...a", "....", "...."]
SOCK_LIMP = ["....", "h...", "h...", "a...", "a...", "h...", "....", "...."]   # hanging by the pole

# hi-res: the wind's arrows on the score line
ARROW_R = ["........", ".##.....", "..##....", "...##...", "..##....", ".##.....", "........", "........"]


def mc(rows):
    """8 rows of 4 multicolour pixels -> 8 bytes"""
    out = []
    for r in rows:
        assert len(r) == 4, r
        b = 0
        for ch in r:
            b = b << 2 | PAIR[ch]
        out.append(b)
    return tuple(out)


def mirror(rows):
    return [r[::-1] for r in rows]


def plane_rows(f):
    rows = list(PLANE)
    for i, p in enumerate(PROP[f]):
        rows[2 + i] = rows[2 + i][:11] + p
    return rows


def arts():
    """the lane objects' pictures, in the order of the cells table: the
    plane right (propeller 0, 1) and left, the gull right (wings up,
    down) and left, the cloud"""
    out = [plane_rows(0), plane_rows(1), mirror(plane_rows(0)), mirror(plane_rows(1)),
           GULL[0], GULL[1], mirror(GULL[0]), mirror(GULL[1]), CLOUD]
    for a in out:
        assert len(a) == 8 and all(len(r) == 12 for r in a), a
    for a in out[4:8]:
        assert not any('a' in r for r in a), "a gull is 'd' and 'h' only: every pixel of it hits"
    assert not any(ch in r for r in CLOUD for ch in 'dh'), "a cloud is 'a' only: nothing hits it"
    return out


# ---- the jumper's sprite: 12 multicolour pixels by 21 lines ----
BODY = [
    ".....rr.....",           # 13 his helmet
    ".....ww.....",
    "...wwwwww...",           # his arms up to the lines
    "....wwww....",
    "....wrrw....",
    "....wwww....",
    "....w..w....",
    "....r..r....",           # 20 his boots
]
CANOPY = [
    "....yyyy....",           # 0
    "..rryyyyrr..",
    ".rrryyyyrrr.",
    "rrrryyyyrrrr",
    "rrrryyyyrrrr",
    "rrrryyyyrrrr",
    "r..ry..yr..r",
    "w...w..w...w",           # 7 the lines
    ".w..w..w..w.",
    ".w...ww...w.",
    "..w..ww..w..",
    "...w.ww.w...",
    "....wwww....",           # 12
]
PINCHED = [
    "....yyyy....",
    "...ryyyyr...",
    "..rryyyyrr..",
    "..rryyyyrr..",
    "..rryyyyrr..",
    "..rryyyyrr..",
    "..r.y..y.r..",
    "..w.w..w.w..",
    "...w.ww.w...",
    "...w.ww.w...",
    "....wwww....",
    "....wwww....",
    "....wwww....",
]
FREE = [
    "............",           # 13
    ".....rr.....",
    ".....ww.....",
    "..wwwwwwww..",           # arms out
    "....wrrw....",
    "....wwww....",
    "...ww..ww...",
    "...r....r...",           # 20
]
CHEER = [
    "..w......w..",           # 12
    "..w..rr..w..",
    "...w.ww.w...",
    "....wwww....",
    "....wwww....",
    "....wrrw....",
    "....wwww....",
    "....w..w....",
    "....r..r....",           # 20
]
SLUMP = [
    ".....rr.....",           # 16
    ".....ww.....",
    "....wwww....",
    "...wwwwww...",
    "..rwwwwwwr..",           # 20
]
TUMBLE = [
    ".....r......",           # 0 the canopy, a streamer
    "....y.......",
    ".....r......",
    "......y.....",
    ".....r......",
    "....y.......",
    ".....r......",
    "......y.....",
    ".....w......",
    "....w.......",
    ".....w......",
    "......w.....",
    ".....w......",           # 12
    "..w..rr.....",           # 13 him, flailing
    "...w.ww..w..",
    "....wwwww...",
    "....wwww....",
    "....wrrw....",
    "...wwwww....",
    "..ww...w....",
    "..r.....r...",           # 20
]


def shifted(rows, d):
    """rows moved d multicolour pixels right (left: negative), cut at the edges"""
    out = []
    for r in rows:
        if d > 0:
            r = '.' * d + r[:-d]
        elif d < 0:
            r = r[-d:] + '.' * -d
        out.append(r)
    return out


def frames():
    """the sprite's frames: 0 falling free, 1 under the canopy, 2 steering
    left, 3 right, 4 sinking, 5 landed on the pad, 6 off it, 7 and 8
    tumbling"""
    blank = ["............"]
    lean_l = shifted(CANOPY[:7], -1) + shifted(CANOPY[7:10], -1) + CANOPY[10:]
    lean_r = shifted(CANOPY[:7], 1) + shifted(CANOPY[7:10], 1) + CANOPY[10:]
    out = [blank * 13 + FREE,
           CANOPY + BODY,
           lean_l + BODY,
           lean_r + BODY,
           PINCHED + BODY,
           blank * 12 + CHEER,
           blank * 16 + SLUMP,
           TUMBLE,
           mirror(TUMBLE)]
    for f in out:
        assert len(f) == 21 and all(len(r) == 12 for r in f), f
    for f in out[:6]:
        boots = [i for i, ch in enumerate(f[20]) if ch != '.']
        assert boots and boots[0] + boots[-1] == 11, "his feet's middle: between pixels 11 and 12"
    return out


def sprite(rows):
    sp = {'.': 0, 'y': 1, 'r': 2, 'w': 3}
    out = []
    for r in rows:
        v = 0
        for ch in r:
            v = v << 2 | sp[ch]
        out += [v >> 16 & 255, v >> 8 & 255, v & 255]
    return out + [0]


TEXTS = {
    'tx_title': "CHUTE-LOAD",
    'tx_t1': "FIRE JUMPS. LEFT AND RIGHT STEER,",
    'tx_t2': "UP SLOWS THE FALL, DOWN SINKS FAST.",
    'tx_t3': "MIND THE WIND AND THE GULLS,",
    'tx_t4': "AND LAND ON THE TARGET",
    'tx_t5': "FIRE TO PLAY",
    'tx_over': "GAME OVER - FIRE TO PLAY AGAIN",
    'tx_go': "FIRE TO JUMP",
    'tx_bull': "BULLSEYE! 500",
    'tx_in': "ON TARGET: 200",
    'tx_out': "ON THE PAD: 100",
    'tx_miss': "MISSED THE PAD",
    'tx_bird': "A GULL! DOWN HE GOES",
    'tx_level': "HIGHER WINDS, MORE GULLS",
    'tx_score': "SCORE",
    'tx_wind': "WIND",
    'tx_men': "MEN",
    'tx_best': "BEST",
    # the standard status texts (src/modkit.asm)
    'tx_loading': "LOADING",
    'tx_error': "TAPE ERROR: REWIND A BIT, PRESS PLAY",
    'tx_loaded': "LOADED! PRESS SPACE TO START THE GAME",
}


def asm_bytes(label, data, per=16):
    out = [label] if label else []
    for i in range(0, len(data), per):
        out.append("        byte " + ','.join(f"${b:02x}" for b in data[i:i + per]))
    return out


def build():
    """the character set (256 glyphs), the names' codes, the cells table"""
    cs = [(0,) * 8 for _ in range(256)]
    taken = set(range(4)) | {C_SPACE} | set(range(C_BAR, C_BARR + 1))
    for ch, rows in FONT.items():
        cs[ord(ch)] = tuple(int(r.replace('#', '1').replace('.', '0'), 2) for r in rows + ["........"])
        taken.add(ord(ch))
    for k in range(9):
        fill = (0xff << (8 - k)) & 0xff
        cs[C_BAR + k] = (0, 0xff, fill, fill, fill, fill, 0xff, 0)
    cs[C_BARL] = (0, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0)
    cs[C_BARR] = (0, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0)
    free = [c for c in range(4, 256) if c not in taken]
    known = {(0,) * 8: C_SPACE}

    def glyph(g):
        if g not in known:
            known[g] = free.pop(0)
            cs[known[g]] = g
        return known[g]
    codes = {}
    for name, rows in (('c_grass', GRASS), ('c_earth', EARTH), ('c_padout', PAD_OUT), ('c_padin', PAD_IN),
                       ('c_padmid', PAD_MID), ('c_pole', POLE), ('c_poletop', POLE_TOP),
                       ('c_sockr', SOCK_FULL), ('c_sockrd', SOCK_DROOP), ('c_sockl', mirror(SOCK_FULL)),
                       ('c_sockld', mirror(SOCK_DROOP)), ('c_limp', SOCK_LIMP)):
        codes[name] = glyph(mc(rows))
    arrow = tuple(int(r.replace('#', '1').replace('.', '0'), 2) for r in ARROW_R)
    codes['c_arrr'] = glyph(arrow)
    codes['c_arrl'] = glyph(tuple(int(f"{b:08b}"[::-1], 2) for b in arrow))
    cells = []
    for art in arts():
        for s in range(4):                      # 2 pixels a step
            wide = ['.' * s + r + '.' * (4 - s) for r in art]
            cells += [glyph(mc([r[4 * c:4 * c + 4] for r in wide])) for c in range(4)]
    return cs, codes, cells, len(known)


def main():
    cs, codes, cells, n = build()
    assert not any(any(cs[i]) for i in range(4)), "characters 0-3 hold the header"
    for ch in ''.join(TEXTS.values()):
        assert ch in FONT or ch == ' ', f"no '{ch}' in the font"
    for v in TEXTS.values():
        assert len(v) <= 38, v
    t = ["; generated by mkdata.py - do not edit", "",
         f"c_space = {C_SPACE}", f"c_bar = {C_BAR}", f"c_barl = {C_BARL}", f"c_barr = {C_BARR}",
         f"c_digit0 = {ord('0')}", f"c_pct = {ord('%')}", f"c_colon = {ord(':')}", f"c_dash = {ord('-')}"]
    t += [f"{k} = {v}" for k, v in codes.items()]
    t += [f"{k} = {v}" for k, v in NUM.items()]
    t += ["", "; the lane objects' cells: 16 codes a picture (4 steps of 2 pixels by 4 cells): the",
          "; plane right (propeller 0, 1) and left, the gull right (wings up, down) and left, the cloud"]
    t += asm_bytes("cells", cells)
    open(os.path.join(HERE, 'tables.asm'), 'w').write('\n'.join(t) + '\n')
    x = ["; generated by mkdata.py - do not edit", "; texts: a length, then screen codes", ""]
    for k, v in TEXTS.items():
        x += asm_bytes(k, [len(v)] + [ord(c) for c in v])
    open(os.path.join(HERE, 'texts.asm'), 'w').write('\n'.join(x) + '\n')
    g = ["; generated by mkdata.py - do not edit",
         f"; characters 4-255 (0-3 hold the module header, at mb+$2000); {n} drawn glyphs beside the font", "",
         "*=mb+$2020"]
    g += asm_bytes(None, [b for c in cs[4:256] for b in c])
    open(os.path.join(HERE, 'chars.asm'), 'w').write('\n'.join(g) + '\n')
    s = ["; generated by mkdata.py - do not edit",
         "; the jumper: 0 falling free, 1 under the canopy, 2 steering left, 3 right, 4 sinking,",
         "; 5 landed on the pad, 6 off it, 7 and 8 tumbling; 64 bytes each", ""]
    s += asm_bytes("sprites", [b for fr in frames() for b in sprite(fr)])
    open(os.path.join(HERE, 'sprites.asm'), 'w').write('\n'.join(s) + '\n')


if __name__ == '__main__':
    main()
