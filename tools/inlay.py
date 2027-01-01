#!/usr/bin/env python3
"""inlay.py - a cassette's inlay (its J-card) and labels for a SlopLoad tape

  inlay.py OUT SIDE-A.tap [SIDE-B.tap] [options]

Reads the tapes (each file a side: a tape made by slopload.py, one
program or a whole -tapeside), and writes the card to print, cut and
fold, at its real size:

  OUT.pdf            the outside, the inside, and with -labels the labels:
                     a page each, to print at 100% (no "fit to page")
  OUT.png            the outside: the back flap, the spine and the front,
                     side by side, with crop marks and fold marks outside
                     the card
  OUT-inside.png     the inside (its other face, mirrored so that the two
                     line up printed back to back): what is on each side
  OUT-labels.png     with -labels: the cassette's two labels

The card is the standard one: 101.6 mm tall, its front 65 mm wide, its
spine 12.7 mm, its back flap 16 mm (-flap MM for another). The front has
the picture and the title; the spine the title (and who it is from); the
flap your lines of text; the inside a list for each side: every
program's name, where it starts on the side (minutes:seconds from the
tape's start) and how long it takes to load, read from the tape itself
(every block of it decoded, as slopload.py -info does).

Options:
  -title "TEXT"      the cassette's title (a tape of one program: its
                     name on tape, unless you give one)
  -publisher "TEXT"  who it is from: a second line on the front and the
                     spine (none unless you give one)
  -picture FILE      the front's picture: a C64 picture in any format
                     picturelm.py reads (Koala, Advanced Art Studio,
                     Doodle, Art Studio and the rest), in its own pixels
                     and the C64's colours; or a .png or .jpg
  -text "LINE"       a line for the back flap; several -text, several
                     lines (four fit). Without any: how to load a tape on
                     a C64. -text "" for an empty flap
  -counter M:SS=N    your deck's counter read N at M:SS from the tape's
                     start: adds an estimated counter reading for each
                     program (several -counter: fitted to them all). An
                     estimate only: a model of the reel the counter
                     turns with, the counter at 000 where the tape starts
  -tape C60          the cassette's length, for the counter's estimate
                     (default C60: longer tapes are thinner)
  -labels            the cassette's two labels too (89 x 42 mm each)
  -colours P,I       the card's colour and its ink's, C64 colour numbers
                     0-15 (default 6,14: blue, light blue)
  -font FILE|none    the small text's font: a TrueType file; none: the
                     project's own 8 x 8 font for everything (default: a
                     TrueType font found on this computer, else none)
  -paper a4|letter|card
                     the PDF's page (default a4); card: the card with
                     its marks and nothing round it
  -dpi N             300 to 1200 (default 600)
  -flap MM           the back flap's width, 10 to 30 (default 16)

It refuses what it can't do: a file that isn't a SlopLoad tape (or one
that doesn't decode), more than two sides (an inlay is one cassette's),
several programs with no -title, more lines or programs than the card
holds, a picture it can't read.
"""
import math
import os
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, 'src'))
import slopload as S  # noqa: E402
import fileguard as G  # noqa: E402
import taplib as T  # noqa: E402
from modfont import FONT  # noqa: E402

Fail = S.Fail

# the C64's colours (the palette the project's pictures are judged in)
C64 = [(0, 0, 0), (255, 255, 255), (104, 55, 43), (112, 164, 178), (111, 61, 134),
       (88, 141, 67), (53, 40, 121), (184, 199, 111), (111, 79, 37), (67, 57, 0),
       (154, 103, 89), (68, 68, 68), (108, 108, 108), (154, 210, 132), (108, 94, 181),
       (149, 149, 149)]
RAINBOW = (2, 8, 7, 13, 5, 3, 14, 6, 4, 10)     # (the front's bars with no picture)

# millimetres
CARD_H = 101.6
FRONT_W = 65.0
SPINE_W = 12.7
FLAP_W = 16.0
MARGIN = 12.0           # round the card, for its marks
BLEED = 1.5             # the card's colour past its edges
LABEL_W, LABEL_H = 89.0, 42.0
PAPERS = {'a4': (210.0, 297.0), 'letter': (215.9, 279.4)}
LEAST_MM = 1.5          # a title's letters are no smaller than this
PIX_GAP = 2             # font pixels between letters of the project's font (its wide letters fill
PIX_ADV = 8 + PIX_GAP   # their 8 columns, and run together drawn edge to edge): a letter's advance
DEFAULT_TEXT = ["TO LOAD: HOLD SHIFT AND PRESS RUN STOP,", "THEN PRESS PLAY ON TAPE."]

# a cassette's reels: the hub's radius, the tape's speed, its thickness by
# the cassette's length (minutes), all mm and seconds
HUB_R = 11.0
TAPE_V = 47.6
THICK = ((64, 0.018), (94, 0.012), (9999, 0.009))

FONT_NAMES = ('DejaVuSans.ttf', 'LiberationSans-Regular.ttf', 'Arial.ttf', 'arial.ttf', 'Helvetica.ttc',
              'Verdana.ttf', 'verdana.ttf', 'NotoSans-Regular.ttf', 'Ubuntu-R.ttf', 'FreeSans.ttf')
FONT_DIRS = ('/usr/share/fonts', '/usr/local/share/fonts', '~/.fonts', '~/.local/share/fonts', '/Library/Fonts',
             '/System/Library/Fonts', '~/Library/Fonts', 'C:\\Windows\\Fonts')


# ---------------------------------------------------------------- the tapes

def shown(name):
    """a tape's name (16 PETSCII codes) as text, as slopload.py's reports
    show it: its letters, digits and signs; control codes (a colour, a
    clear screen) show nothing"""
    out = ''
    for c in name:
        if 0xc1 <= c <= 0xda:           # (shifted letters)
            c -= 0x80
        if 0x20 <= c <= 0x5f:
            out += chr(c)
    return out.strip() or '(NO NAME)'


def mmss(s):
    s = int(round(s))
    return f"{s // 60}:{s % 60:02d}"


def programs(path):
    """what is on a tape (a side): a list of dict(name, start, seconds,
    blocks, good) in order, start and seconds in seconds; and the side's
    whole length. Every program's blocks are decoded as slopload.py -info
    decodes them: one that doesn't decode is refused"""
    p = S.read_pulses(path)
    rom = T.rom_decode(p)
    if not rom:
        raise Fail(f"{path}: no KERNAL file on it: not a tape slopload.py made")
    out = []
    at = 0                                          # the pulse a program's leader starts at
    for hdr, found in S.tape_programs(path, p, rom):
        name = shown(hdr[5:21])
        last = next((k for k, g in enumerate(found) if g['kind'] == 'block' and g['flags'] & T.F_LAST), None)
        if last is None or not found or found[0]['kind'] != 'core':
            raise Fail(f"{path}: \"{name}\" has no SlopLoad blocks after its KERNAL file (or stops before"
                       " its last): not a tape slopload.py made, or one cut short")
        bad = [g for g in found[:last + 1] if not g['ok']]
        if bad:
            what = 'the loader' if bad[0]['kind'] == 'core' else f"block {bad[0]['seq']}"
            raise Fail(f"{path}: \"{name}\" doesn't decode ({what} fails its check): the tape is damaged")
        end = found[last]['pulse']
        out.append(dict(name=name, start=sum(p[:at]) / T.PAL_HZ, seconds=sum(p[at:end]) / T.PAL_HZ,
                        blocks=last, good=True, align=False))
        at = end
        # ALIGN continues with a test signal and a pause after its last
        # data block. Find the following leader on the recorded tape.
        if 4 * len(out) < len(rom):
            at = rom[4 * len(out)][0]
            while at > end and 0x24 <= p[at - 1] // 8 <= 0x36:
                at -= 1
            out[-1]['align'] = name == 'ALIGN' and sum(p[end:at]) / T.PAL_HZ > S.ALIGN_GAP
    return out, sum(p) / T.PAL_HZ


def games(side):
    """a side's programs without SlopLoad's own ALIGN (-align's), which the
    list shows, since the player loads it, and the numbers leave out"""
    return [p for p in side['programs'] if not p.get('align')]


# ---------------------------------------------------------------- the counter

def thickness(tape):
    t = str(tape).upper().lstrip('C')
    # (isdecimal: what int() reads. isdigit also passes "²", which it doesn't)
    minutes = S.decimal_value(t)
    if minutes is None or not 2 <= minutes <= 180:
        raise Fail(f"-tape {tape}: a cassette's length, such as C60 or C90")
    return next(d for most, d in THICK if minutes <= most)


def turns(t, d):
    """the turns the take-up reel has made t seconds into a tape of
    thickness d, the reel empty at its start"""
    return ((HUB_R * HUB_R + TAPE_V * d * t / 3.141592653589793) ** 0.5 - HUB_R) / d


def counter_fit(specs, tape):
    """-counter M:SS=N readings -> a function of seconds giving the
    counter's estimate (least squares through the readings)"""
    d = thickness(tape)
    pts = []
    for spec in specs:
        try:
            when, n = spec.split('=')
            parts = [S.decimal(x) for x in when.split(':')]
            t = parts[0] * 60 + parts[1] if len(parts) == 2 else parts[0] if len(parts) == 1 else None
            n = S.decimal(n)
        except ValueError:
            t = None
        if (t is None or not math.isfinite(t) or not math.isfinite(n) or t <= 0 or n <= 0
                or any(x < 0 for x in parts) or len(parts) == 2 and parts[1] >= 60):
            raise Fail(f"-counter {spec}: a time and what the counter read then, such as 5:00=120")
        pts.append((turns(t, d), n))
    scale = sum(a * a for a, _ in pts)
    if not scale or not math.isfinite(scale):
        raise Fail("-counter: time out of range")
    k = sum(a * n for a, n in pts) / scale
    if not math.isfinite(k):
        raise Fail("-counter: reading out of range")
    def reading(t):
        value = k * turns(t, d)
        if not math.isfinite(value):
            raise Fail("-counter: reading out of range")
        return value

    return reading


# ---------------------------------------------------------------- pictures

def c64_picture(pic):
    """a picturelm.py picture as an image, 320 x 200, in the C64's colours"""
    from PIL import Image
    im = Image.new('RGB', (320, 200))
    px = im.load()
    hires = pic['colour'] is None
    for cell in range(1000):
        cx, cy = cell % 40 * 8, cell // 40 * 8
        s = pic['screen'][cell]
        cols = ((s & 15, s >> 4) if hires else (pic['bg'], s >> 4, s & 15, pic['colour'][cell] & 15))
        for row in range(8):
            b = pic['bitmap'][cell * 8 + row]
            for x in range(8):
                v = b >> (7 - x) & 1 if hires else b >> (6 - (x & 6)) & 3
                px[cx + x, cy + row] = C64[cols[v]]
    return im


def read_cover(path):
    """-picture: (image, True if its pixels are to be kept whole)"""
    from PIL import Image
    import picturelm as PL
    if not os.path.isfile(path):
        raise Fail(f"-picture {path}: no such file")
    if path.lower().endswith(('.png', '.jpg', '.jpeg', '.gif', '.bmp')):
        try:
            im = Image.open(path).convert('RGB')
        except Exception as ex:
            raise Fail(f"-picture {path}: can't read it ({ex})")
        return im, im.width <= 640
    try:
        return c64_picture(PL.read_picture(path)), True
    except PL.Bad as ex:
        raise Fail(f"-picture {ex} (or a .png or .jpg)")


# ---------------------------------------------------------------- text

def find_font(spec):
    """-font: the TrueType file to use for small text, or None"""
    from PIL import ImageFont
    if spec is not None and str(spec).lower() == 'none':
        return None
    if spec:
        try:
            ImageFont.truetype(spec, 20)
        except Exception as ex:
            raise Fail(f"-font {spec}: not a font this can use ({ex})")
        return spec
    for name in FONT_NAMES:
        for d in FONT_DIRS:
            for dirpath, _, files in os.walk(os.path.expanduser(d)):
                if name in files:
                    path = os.path.join(dirpath, name)
                    try:
                        ImageFont.truetype(path, 20)
                        return path
                    except Exception:
                        pass
    return None


def pix_ok(text):
    """the characters of text the project's font has no glyph for"""
    return sorted({ch for ch in text.upper() if ch != ' ' and ch not in FONT})


def pix_cols(n):
    """the font pixels n letters of the project's font take across: 8
    each and PIX_GAP between them"""
    return max(1, PIX_ADV * n - PIX_GAP)


def pix_mask(text, scale):
    """text in the project's font (upper case), each of its pixels scale
    dots: an 'L' image, 7 x scale tall, a letter every PIX_ADV pixels"""
    from PIL import Image, ImageDraw
    text = text.upper()
    im = Image.new('L', (pix_cols(len(text)) * scale, 7 * scale), 0)
    dr = ImageDraw.Draw(im)
    for i, ch in enumerate(text):
        rows = FONT.get(ch if ch in FONT else '?' if ch != ' ' else ' ')
        for y, row in enumerate(rows or ()):
            for x, bit in enumerate(row):
                if bit == '#':
                    dr.rectangle([(i * PIX_ADV + x) * scale, y * scale, (i * PIX_ADV + x + 1) * scale - 1,
                                  (y + 1) * scale - 1], fill=255)
    return im


class Sheet:
    """a page being drawn: its image, and a record of what was put where"""

    def __init__(self, page, size, dpi, ttf):
        from PIL import Image
        self.page, self.dpi, self.ttf = page, dpi, ttf
        self.im = Image.new('RGB', size, (255, 255, 255))
        self.placed = []
        self._fonts = {}

    def px(self, mm):
        return int(round(mm * self.dpi / 25.4))

    def least(self):
        """the smallest the project's font is drawn for a title: dots a font pixel"""
        return -(-self.px(LEAST_MM) // 7)

    def rect(self, box, colour):
        from PIL import ImageDraw
        ImageDraw.Draw(self.im).rectangle([box[0], box[1], box[2] - 1, box[3] - 1], fill=colour)

    def mask(self, text, mm, small):
        """text's mask: cap height about mm; small text in the TrueType
        font when there is one, the rest in the project's"""
        from PIL import Image, ImageDraw, ImageFont
        if small and self.ttf:
            size = max(6, self.px(mm * 1.38))           # (an em for that cap height)
            f = self._fonts.get(size) or self._fonts.setdefault(size, ImageFont.truetype(self.ttf, size))
            l, t, r, b = f.getbbox(text or ' ')
            asc, desc = f.getmetrics()
            im = Image.new('L', (max(1, r - min(l, 0)) + 2, asc + desc), 0)
            ImageDraw.Draw(im).text((1 - min(l, 0), 0), text, font=f, fill=255)
            return im, 'ttf'
        return pix_mask(text, max(1, self.px(mm) // 7)), 'pix'

    def put(self, kind, text, mm, x, y, colour, small=False, rot=False, align='l', side=None):
        """text at x, y (pixels: its top left; align 'r': its top right,
        'c': its top middle). rot: turned to read down the page (its top
        to the right), x, y its top right corner then. Returns its box"""
        m, font = self.mask(text, mm, small)
        if rot:
            m = m.rotate(270, expand=True)
            x -= m.width
            if align == 'c':
                y -= m.height // 2
            elif align == 'r':
                y -= m.height
        elif align == 'c':
            x -= m.width // 2
        elif align == 'r':
            x -= m.width
        self.im.paste(colour, (x, y), m)
        box = (x, y, x + m.width, y + m.height)
        self.placed.append(dict(page=self.page, kind=kind, text=text, box=box, font=font, mm=mm, rot=rot,
                                colour=colour, side=side))
        return box

    def width(self, text, mm, small=False):
        return self.mask(text, mm, small)[0].width

    def height(self, text, mm, small=False):
        return self.mask(text, mm, small)[0].height


def fit_title(sheet, title, max_w, max_mm, max_lines=3):
    """the title in one to three lines, as tall as the width allows (up
    to max_mm of cap height): (lines, mm)"""
    words = title.split()
    best = None
    for n in range(1, min(max_lines, len(words)) + 1):
        lines, per = [], len(title) / n
        cur = ''
        for w in words:
            if cur and len(cur) + 1 + len(w) > per + 2 and len(lines) < n - 1:
                lines.append(cur)
                cur = w
            else:
                cur = (cur + ' ' + w).strip()
        lines.append(cur)
        scale = min(max_w // pix_cols(max(len(x) for x in lines)), sheet.px(max_mm) // 7)
        if scale >= sheet.least() and (best is None or scale > best[1]):
            best = (lines, scale)
    if best is None:
        raise Fail(f"-title \"{title}\": too long for the card's front (letters under {LEAST_MM} mm)")
    return best[0], best[1] * 7 * 25.4 / sheet.dpi + 1e-6


# ---------------------------------------------------------------- the pages

def marks(sheet, card, folds):
    """crop marks at the card's corners and fold marks at its folds, all
    outside it"""
    x0, y0, x1, y1 = card
    a, b, w = sheet.px(BLEED + 1.0), sheet.px(BLEED + 5.0), max(1, sheet.px(0.12))
    grey = (150, 150, 150)
    for x in (x0, x1):
        sheet.rect((x - w // 2, y0 - b, x - w // 2 + w, y0 - a), grey)
        sheet.rect((x - w // 2, y1 + a, x - w // 2 + w, y1 + b), grey)
    for y in (y0, y1):
        sheet.rect((x0 - b, y - w // 2, x0 - a, y - w // 2 + w), grey)
        sheet.rect((x1 + a, y - w // 2, x1 + b, y - w // 2 + w), grey)
    for x in folds:                         # (a fold: a dashed mark)
        for k in range(0, b - a, 2 * w + 2):
            for ya in (y0 - b + k, y1 + a + k):
                sheet.rect((x - w // 2, ya, x - w // 2 + w, min(ya + w + 1, ya + b - a)), grey)


def geometry(dpi, flap):
    """the card's panels in pixels on its sheet (card and margins): the
    outside's, left to right the flap, the spine, the front; the inside's
    are the mirror of them"""
    px = lambda mm: int(round(mm * dpi / 25.4))
    xs = [px(MARGIN), px(MARGIN + flap), px(MARGIN + flap + SPINE_W), px(MARGIN + flap + SPINE_W + FRONT_W)]
    y0, y1 = px(MARGIN), px(MARGIN + CARD_H)
    w = px(2 * MARGIN + flap + SPINE_W + FRONT_W)
    return dict(sheet=(w, px(2 * MARGIN + CARD_H)), card=(xs[0], y0, xs[3], y1),
                flap=(xs[0], y0, xs[1], y1), spine=(xs[1], y0, xs[2], y1), front=(xs[2], y0, xs[3], y1),
                inside_front=(w - xs[3], y0, w - xs[2], y1), inside_spine=(w - xs[2], y0, w - xs[1], y1),
                inside_flap=(w - xs[1], y0, w - xs[0], y1), mm=dict(flap=flap, spine=SPINE_W, front=FRONT_W,
                                                                   height=CARD_H))


def outside(g, o, title, cover, ttf):
    sheet = Sheet('outside', g['sheet'], o['dpi'], ttf)
    panel, ink = C64[o['colours'][0]], C64[o['colours'][1]]
    px = sheet.px
    x0, y0, x1, y1 = g['card']
    bl = px(BLEED)
    sheet.rect((x0 - bl, y0 - bl, x1 + bl, y1 + bl), panel)
    marks(sheet, g['card'], (g['spine'][0], g['spine'][2]))
    # ---- the front: the picture (or bars), the title, who it is from
    fx0, _, fx1, _ = g['front']
    pad = px(4.0)
    inner = fx1 - fx0 - 2 * pad
    top = y0 + px(6.0)
    if cover:
        im, whole = cover
        box_h = px(48.0)
        if whole:
            k = max(1, min(inner // im.width, box_h // im.height))
            from PIL import Image
            big = im.resize((im.width * k, im.height * k), Image.NEAREST)
        else:
            from PIL import Image
            k = min(inner / im.width, box_h / im.height)
            big = im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)
            k = None
        cx = fx0 + (fx1 - fx0 - big.width) // 2
        fr = max(2, px(0.4))
        sheet.rect((cx - fr, top - fr, cx + big.width + fr, top + big.height + fr), ink)
        sheet.im.paste(big, (cx, top))
        sheet.placed.append(dict(page='outside', kind='cover', text='', box=(cx, top, cx + big.width, top + big.height),
                                 scale=k, font=None, rot=False, side=None))
        below = top + big.height + fr
    else:
        bar = px(2.6)
        for k in range(14):
            sheet.rect((fx0 + pad, top + k * bar, fx1 - pad, top + (k + 1) * bar), C64[RAINBOW[k % len(RAINBOW)]])
        below = top + 14 * bar
    foot = y1 - px(5.0)
    if o.get('publisher'):
        if sheet.width(o['publisher'], 2.2, small=True) > inner:
            raise Fail(f"-publisher \"{o['publisher']}\": too long for the front of the card")
        b = sheet.put('publisher', o['publisher'], 2.2, (fx0 + fx1) // 2, y1 - px(8.0), ink, small=True, align='c')
        foot = b[1] - px(2.0)
    lines, mm = fit_title(sheet, title, inner, 9.0)
    lh = px(mm) + px(mm * 0.45)
    ty = below + max(px(3.0), (foot - below - lh * len(lines)) // 2)
    if ty + lh * len(lines) > foot + px(1.0):
        raise Fail(f"-title \"{title}\": no room for it under the picture")
    for i, ln in enumerate(lines):
        sheet.put('title', ln, mm, (fx0 + fx1) // 2, ty + i * lh, ink, align='c')
    # ---- the spine: the title down it, who it is from at its foot
    sx0, _, sx1, _ = g['spine']
    mid = (sx0 + sx1) // 2
    room = y1 - y0 - 2 * px(4.0)
    if o.get('publisher'):
        pw = sheet.width(o['publisher'], 2.0, small=True)
        if min(room // pix_cols(len(title)), px(6.0) // 7) >= sheet.least() > (room - pw - px(4.0)) // pix_cols(len(title)):
            raise Fail(f"-publisher \"{o['publisher']}\": too long for the spine with the title on it")
        sheet.put('spine-publisher', o['publisher'], 2.0, mid + sheet.height(o['publisher'], 2.0, small=True) // 2,
                  y1 - px(4.0), ink, small=True, rot=True, align='r')
        room -= pw + px(4.0)
    scale = min(room // pix_cols(len(title)), px(6.0) // 7)
    if scale < sheet.least():
        raise Fail(f"-title \"{title}\": too long for the spine (letters under {LEAST_MM} mm)")
    smm = scale * 7 * 25.4 / o['dpi'] + 1e-6
    sheet.put('spine-title', title, smm, mid + (7 * scale + 1) // 2, y0 + px(4.0), ink, rot=True)
    # ---- the flap: your lines, down it
    lx0, _, lx1, _ = g['flap']
    text = [t for t in o['text'] if t.strip()]
    if text:
        if px(2.0 * 1.75) * len(text) > lx1 - lx0 - px(2.0):
            raise Fail(f"-text: {len(text)} lines, and the flap holds {(lx1 - lx0 - px(2.0)) // px(2.0 * 1.75)}")
        for mm in (2.0, 1.8, 1.6, 1.4, 1.2):            # the largest text its longest line fits in
            if max(sheet.width(t, mm, small=True) for t in text) <= y1 - y0 - 2 * px(3.0):
                break
        else:
            raise Fail(f"-text: a line of {max(len(t) for t in text)} characters is longer than the flap"
                       f" ({CARD_H:.0f} mm), at the smallest text")
        pitch = px(mm * 1.75)
        block = pitch * len(text)
        right = (lx0 + lx1) // 2 + block // 2       # (the first line nearest the spine)
        for i, t in enumerate(text):
            sheet.put('text', t, mm, right - i * pitch, y0 + px(3.0), ink, small=True, rot=True)
    return sheet


def inside(g, o, sides, counter, ttf):
    """the card's other face: each side's programs. Mirrored: the front's
    back is on the left"""
    sheet = Sheet('inside', g['sheet'], o['dpi'], ttf)
    px = sheet.px
    w = g['sheet'][0]
    x0, y0, x1, y1 = g['card']
    line = max(1, px(0.12))
    grey, black = (170, 170, 170), (0, 0, 0)
    for box in (g['inside_front'], g['inside_spine'], g['inside_flap']):       # the card's outline, lightly
        bx0, by0, bx1, by1 = box
        sheet.rect((bx0, by0, bx1, by0 + line), grey)
        sheet.rect((bx0, by1 - line, bx1, by1), grey)
        sheet.rect((bx0, by0, bx0 + line, by1), grey)
        sheet.rect((bx1 - line, by0, bx1, by1), grey)
    marks(sheet, g['card'], (w - g['spine'][0], w - g['spine'][2]))
    fx0, _, fx1, _ = g['inside_front']
    pad = px(4.0)
    rows = sum(len(s['programs']) for s in sides)
    names = [p['name'] for s in sides for p in s['programs']]
    note = ("counter: an estimate,", "000 at the tape's start") if counter else ()
    for mm in (2.3, 2.0, 1.7, 1.5):                     # the largest text the list fits in
        pitch, head = px(mm * 1.5), px(mm * 1.5) + px(3.0 + mm)
        need = len(sides) * head + rows * pitch + (len(sides) - 1) * px(3.0) + len(note) * pitch
        c_at = fx0 + pad + sheet.width('00:00', mm, small=True)
        c_name = c_at + px(mm * 0.9)
        wc = max(sheet.width('counter', mm - 0.3, small=True), sheet.width('000', mm, small=True)) if counter else 0
        c_time = fx1 - pad - (wc + px(mm * 1.2) if counter else 0)
        wt = max(sheet.width('loads in', mm - 0.3, small=True), sheet.width('00:00', mm, small=True))
        wide = max(sheet.width(n, mm, small=True) for n in names)
        top = max(sheet.width(f"SIDE {s['side']}", mm + 0.4) + px(2.0)
                  + sheet.width(f"{len(games(s))} programs, {mmss(s['seconds'])}", mm, small=True) for s in sides)
        if need <= y1 - y0 - 2 * pad and c_name + wide + px(mm * 0.8) <= c_time - wt and top <= fx1 - fx0 - 2 * pad:
            break
    else:
        most = (y1 - y0 - 2 * pad - len(sides) * head - (len(sides) - 1) * px(3.0) - len(note) * pitch) // pitch
        if rows > most:
            raise Fail(f"{rows} programs: more than the inside of the card holds ({most} at its smallest text)")
        raise Fail("a program's name (or a side's heading) is too wide for the list, at the smallest text")
    y = y0 + pad
    for s in sides:
        sheet.put('side', f"SIDE {s['side']}", mm + 0.4, fx0 + pad, y, black, side=s['side'])
        n = len(games(s))
        sheet.put('total', f"{n} program{'s' if n != 1 else ''}, {mmss(s['seconds'])}", mm, fx1 - pad, y, black,
                  small=True, align='r', side=s['side'])
        y += px(mm * 1.5)
        sheet.put('head', 'at', mm - 0.3, c_at, y, grey, small=True, align='r', side=s['side'])
        sheet.put('head', 'program', mm - 0.3, c_name, y, grey, small=True, side=s['side'])
        sheet.put('head', 'loads in', mm - 0.3, c_time, y, grey, small=True, align='r', side=s['side'])
        if counter:
            sheet.put('head', 'counter', mm - 0.3, fx1 - pad, y, grey, small=True, align='r', side=s['side'])
        y += px(1.0 + mm)
        sheet.rect((fx0 + pad, y, fx1 - pad, y + line), grey)
        y += px(2.0)
        for p in s['programs']:
            sheet.put('at', mmss(p['start']), mm, c_at, y, black, small=True, align='r', side=s['side'])
            sheet.put('name', p['name'], mm, c_name, y, black, small=True, side=s['side'])
            sheet.put('time', mmss(p['seconds']), mm, c_time, y, black, small=True, align='r', side=s['side'])
            if counter:
                sheet.put('counter', f"{int(round(counter(p['start']))):03d}", mm, fx1 - pad, y, black, small=True,
                          align='r', side=s['side'])
            y += pitch
        y += px(3.0)
    for i, t in enumerate(note):
        sheet.put('note', t, mm - 0.3, fx0 + pad, y - px(1.5) + i * px((mm - 0.3) * 1.5), grey, small=True)
    return sheet


def labels(o, title, sides, ttf):
    """the cassette's two labels, one above the other, with crop marks:
    the title and the side in a band along the top, a line along the
    foot, the middle (the shell's window) clear"""
    gap = 10.0
    px = lambda mm: int(round(mm * o['dpi'] / 25.4))
    sheet = Sheet('labels', (px(LABEL_W + 2 * MARGIN), px(2 * LABEL_H + gap + 2 * MARGIN)), o['dpi'], ttf)
    panel, ink = C64[o['colours'][0]], C64[o['colours'][1]]
    boxes = []
    by = {s['side']: s for s in sides}
    for i, side in enumerate('AB'):
        x0, y0 = px(MARGIN), px(MARGIN + i * (LABEL_H + gap))
        x1, y1 = x0 + px(LABEL_W), y0 + px(LABEL_H)
        boxes.append((x0, y0, x1, y1))
        marks(sheet, (x0, y0, x1, y1), ())
        line = max(1, px(0.12))
        for box in ((x0, y0, x1, y0 + line), (x0, y1 - line, x1, y1), (x0, y0, x0 + line, y1), (x1 - line, y0, x1, y1)):
            sheet.rect(box, (170, 170, 170))
        band = px(12.0)
        sheet.rect((x0, y0, x1, y0 + band), panel)
        sheet.put('label-side', side, 7.0, x1 - px(3.0), y0 + px(2.5), ink, align='r', side=side)
        room = x1 - x0 - px(3.0) * 3 - sheet.width(side, 7.0)
        scale = min(room // pix_cols(len(title)), px(5.0) // 7)
        if scale < sheet.least():
            raise Fail(f"-title \"{title}\": too long for a label (letters under {LEAST_MM} mm)")
        mm = scale * 7 * 25.4 / o['dpi'] + 1e-6
        sheet.put('label-title', title, mm, x0 + px(3.0), y0 + (band - px(mm)) // 2, ink, side=side)
        foot = y1 - px(5.5)
        left = x0 + px(3.0)
        if side in by:
            n = len(games(by[side]))
            what = (games(by[side])[0]['name'] if n == 1 else f"{n} programs") + f", {mmss(by[side]['seconds'])}"
            left = sheet.put('label-foot', what, 2.2, left, foot, (0, 0, 0), small=True, side=side)[2] + px(2.0)
        if o.get('publisher'):
            if sheet.width(o['publisher'], 2.2, small=True) > x1 - px(3.0) - left:
                raise Fail(f"-publisher \"{o['publisher']}\": too long for a label, beside what is on the side")
            sheet.put('label-publisher', o['publisher'], 2.2, x1 - px(3.0), foot, (0, 0, 0), small=True, align='r',
                      side=side)
    return sheet, boxes


# ---------------------------------------------------------------- the files

def write_pdf(path, images, dpi, paper, title):
    """a PDF, a page an image, each at its real size (dpi) in the middle
    of its page (paper: its size in mm, or None for the image's own)"""
    objs = []

    def add(body):
        objs.append(body)
        return len(objs)
    add(None)                                   # 1: the catalog
    add(None)                                   # 2: the pages
    kids = []
    for im in images:
        w, h = im.size
        wp, hp = w * 72.0 / dpi, h * 72.0 / dpi
        pw, ph = (paper[0] * 72 / 25.4, paper[1] * 72 / 25.4) if paper else (wp, hp)
        data = zlib.compress(im.convert('RGB').tobytes(), 9)
        img = add(b"<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB"
                  b" /BitsPerComponent 8 /Filter /FlateDecode /Length %d >>\nstream\n" % (w, h, len(data))
                  + data + b"\nendstream")
        cont = b"q %.3f 0 0 %.3f %.3f %.3f cm /Im0 Do Q" % (wp, hp, (pw - wp) / 2, (ph - hp) / 2)
        c = add(b"<< /Length %d >>\nstream\n" % len(cont) + cont + b"\nendstream")
        kids.append(add(b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.3f %.3f] /Contents %d 0 R"
                        b" /Resources << /XObject << /Im0 %d 0 R >> >> >>" % (pw, ph, c, img)))
    objs[0] = b"<< /Type /Catalog /Pages 2 0 R >>"
    objs[1] = b"<< /Type /Pages /Count %d /Kids [%s] >>" % (len(kids), b' '.join(b"%d 0 R" % k for k in kids))
    name = ''.join(ch if 32 <= ord(ch) < 127 and ch not in '()\\' else ' ' for ch in title)
    info = add(b"<< /Title (%s) /Producer (SlopLoad inlay.py) >>" % name.encode('ascii'))
    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    at = []
    for i, body in enumerate(objs):
        at.append(len(out))
        out += b"%d 0 obj\n" % (i + 1) + body + b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    for a in at:
        out += b"%010d 00000 n \n" % a
    out += b"trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, info, xref)
    G.write(path, bytes(out))


def parse(argv):
    o = dict(text=[], counter=[], tape='C60', colours='6,14', paper='a4', dpi=600, flap=FLAP_W, font=None)
    pos = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a.startswith('-') and len(a) > 1 and not a[1].isdigit():
            k = a.lstrip('-').lower()
            if k in ('h', 'help'):
                print(__doc__)
                sys.exit(0)
            if k == 'labels':
                o[k] = True
            elif k in ('title', 'publisher', 'picture', 'text', 'counter', 'tape', 'colours', 'colors', 'font',
                       'paper', 'dpi', 'flap'):
                if i + 1 >= len(argv):
                    raise Fail(f"{a} needs a value")
                v = argv[i + 1]
                i += 1
                k = 'colours' if k == 'colors' else k
                # (an empty title, picture or font was taken for none given; a
                # line of text and the publisher's may be empty: nothing printed)
                if not v.strip() and k not in ('text', 'publisher'):
                    raise Fail(f"{a} needs a value: an empty one was given")
                if k in ('text', 'counter'):
                    o[k].append(v)
                else:
                    o[k] = v
            else:
                raise Fail(f"unknown option {a}")
        else:
            pos.append(a)
        i += 1
    return o, pos


def make(out, taps, o):
    """the inlay: reads the tapes, draws the pages, writes the files.
    Returns dict(files, pages {name: image}, placed, geometry, sides)"""
    try:
        from PIL import Image  # noqa: F401
    except ImportError:
        raise Fail("this needs the Python imaging library (Pillow): pip install pillow")
    stem, ext = os.path.splitext(out)
    if ext.lower() not in ('', '.pdf', '.png'):
        raise Fail(f"{out}: the inlay is written as a .pdf and a .png (name either, or neither)")
    if not taps:
        raise Fail("no tape: usage: inlay.py OUT SIDE-A.tap [SIDE-B.tap] [options]")
    if len(taps) > 2:
        raise Fail(f"{len(taps)} tapes: an inlay is one cassette's, two sides at most (make one for each cassette)")
    try:
        dpi = S.whole(o['dpi'], hexes=False)
        flap = S.decimal(o['flap'])
    except ValueError:
        raise Fail("-dpi and -flap take numbers")
    if not 300 <= dpi <= 1200:
        raise Fail(f"-dpi {dpi}: 300 to 1200")
    if not 10 <= flap <= 30:
        raise Fail(f"-flap {o['flap']}: 10 to 30 mm")
    try:
        cols = [S.whole(x, hexes=False) for x in str(o['colours']).split(',')]
    except ValueError:
        cols = []
    if len(cols) != 2 or not all(0 <= c <= 15 for c in cols) or cols[0] == cols[1]:
        raise Fail(f"-colours {o['colours']}: the card's colour and its ink's, two different C64 colours (0-15)")
    paper = str(o['paper']).lower()
    if paper not in PAPERS and paper != 'card':
        raise Fail(f"-paper {o['paper']}: a4, letter or card")
    o = dict(o, dpi=dpi, colours=cols)
    counter = counter_fit(o['counter'], o['tape']) if o['counter'] else None
    if not o['counter']:
        thickness(o['tape'])
    sides = []
    for side, path in zip('AB', taps):
        if not os.path.isfile(path):
            raise Fail(f"{path}: no such file")
        progs, total = programs(path)
        sides.append(dict(side=side, path=path, programs=progs, seconds=total))
    count = sum(len(games(s)) for s in sides)
    title = o.get('title')
    if not title:
        if count != 1:
            raise Fail(f"{count} programs: the cassette needs a -title")
        title = next(p for s in sides for p in games(s))['name']
    title = ' '.join(title.split())
    if not title:
        raise Fail("-title: it is empty")
    if pix_ok(title):
        raise Fail(f"-title \"{title}\": the title is drawn in the project's font, which has no "
                   + ' '.join(pix_ok(title)) + " (it has letters, digits and ! % ' , - . : ?)")
    ttf = find_font(o.get('font'))
    # Pillow can read the font outside Python's open hook. Check all
    # inputs and all page destinations before saving the first sheet.
    files = dict(outside=stem + '.png', inside=stem + '-inside.png', pdf=stem + '.pdf')
    if o.get('labels'):
        files['labels'] = stem + '-labels.png'
    G.outputs(files.values(), [*taps, ttf, o.get('picture')])
    text = o['text'] if o['text'] else DEFAULT_TEXT
    o = dict(o, text=text)
    notes = []
    if not ttf:                                 # everything in the project's font: say what it can't show
        small = [o.get('publisher') or ''] + list(text) + [p['name'] for s in sides for p in s['programs']]
        lost = sorted({ch for t in small for ch in pix_ok(t)})
        if lost:
            why = "" if str(o.get('font')).lower() == 'none' else "no TrueType font found (-font FILE.ttf names one): "
            notes.append(why + "the project's font has no " + ' '.join(lost) + ", shown as ?")
    cover = read_cover(o['picture']) if o.get('picture') else None
    g = geometry(dpi, flap)
    pages = {'outside': outside(g, o, title, cover, ttf), 'inside': inside(g, o, sides, counter, ttf)}
    boxes = None
    if o.get('labels'):
        pages['labels'], boxes = labels(o, title, sides, ttf)
    for name, sheet in pages.items():
        with G.saving(files[name]) as staged:
            sheet.im.save(staged, dpi=(dpi, dpi))
    write_pdf(files['pdf'], [s.im for s in pages.values()], dpi, PAPERS.get(paper), title)
    return dict(files=files, pages={k: s.im for k, s in pages.items()},
                placed=[x for s in pages.values() for x in s.placed], geometry=g, sides=sides, title=title,
                font=ttf, notes=notes, labels=boxes, paper=paper, dpi=dpi, counter=counter, colours=cols)


def tool(argv):
    try:
        o, pos = parse(argv)
        if not pos:
            print(__doc__)
            return 1
        r = make(pos[0], pos[1:], o)
    except (Fail, OSError, G.Refused) as ex:
        print(f"inlay: {G.said(ex)}", file=sys.stderr)
        return 1
    g = r['geometry']
    w, h = g['sheet']
    mm = lambda n: n * 25.4 / r['dpi']
    print(f"{r['files']['pdf']}: {len(r['pages'])} pages ({r['paper']}), to print at 100%: \"{r['title']}\"")
    print(f"{r['files']['outside']}: {w} x {h} pixels at {r['dpi']} dpi ({mm(w):.1f} x {mm(h):.1f} mm); the card"
          f" {g['mm']['flap'] + g['mm']['spine'] + g['mm']['front']:.1f} x {g['mm']['height']:.1f} mm: its flap"
          f" {g['mm']['flap']:.1f}, its spine {g['mm']['spine']:.1f}, its front {g['mm']['front']:.1f}")
    for k in ('inside', 'labels'):
        if k in r['files']:
            print(f"{r['files'][k]}: " + ("the inside: what is on each side" if k == 'inside' else
                                         f"the two labels, {LABEL_W:.0f} x {LABEL_H:.0f} mm each"))
    print(f"  small text: {os.path.basename(r['font']) if r['font'] else 'the project font (no TrueType font)'}")
    for s in r['sides']:
        n = len(games(s))
        print(f"  side {s['side']} ({os.path.basename(s['path'])}): {n} program{'s' if n != 1 else ''},"
              f" {mmss(s['seconds'])}")
        for p in s['programs']:
            est = f"  counter about {int(round(r['counter'](p['start']))):03d}" if r['counter'] else ''
            print(f"    {mmss(p['start']):>6}  \"{p['name']}\"  loads in {mmss(p['seconds'])}{est}")
    for n in r['notes']:
        print("  " + n)
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
