#!/usr/bin/env python3
"""PETSCII screens as SlopLoad loader modules: a screen drawn in Petmate
or Marq's PETSCII editor shown while the program loads, through the
module (modules/petscii, PETSCII-Load).

    petscii.py SCREEN OUT.lm [-screen N] [-font FONT.64c] [-scroll TEXT]
               [-scrollrow N] [-scrollspeed N] [-scrollcolours HEX]
               [-counter ROW,COL] [-screech]
               [-pages FILE,FILE...] [-pagetime N]    the module, for SlopLoad 64
    petscii.py SCREEN -info [-screen N]     what the file holds
    petscii.py TEXT.txt -seq OUT.seq        a text file's pages as a C64 text
                                            file, for PAGES-LM on a C64

-pages FILE,...  more pages after SCREEN, for the player to turn with the
                 stick on port 2 while the program loads (right or fire:
                 the next, and from the last to the first; left: the one
                 before): a game's instructions. Each FILE is a screen
                 (.pet, .petmate, .c) or a text file (.txt, .seq: below),
                 which may be several pages. SCREEN may be a text file
                 too: then its pages are the module's. Every page is in
                 the first one's character set, border and background.
                 Not with -scroll or a font of its own
-pagetime N      each page gives way to the next by itself after N
                 seconds (1-255) unless the stick turns it first

-font FONT.64c   the screen in a font of its own: a .64c file (as Petmate
                 imports one: a load address, then up to 2,048 bytes, 8
                 a character; the rest blank). A .petmate screen drawn in
                 an imported font brings it with it; -font replaces it

-scroll TEXT     a message scrolling across a row (smooth, in that row's
                 colours from the screen, or -scrollcolours; {n} is
                 screen code n)
-scrollrow N     its row, 0-24 (default 24): the rows next to it are
                 cleared (spaces) if they aren't empty, as the split may
                 land a few lines late and shake what is on them
-scrollspeed N   pixels a frame, 1-4 (default 2)
-scrollcolours HEX  the message's row's colours instead of the screen's:
                 a colour (0-f, the C64's numbers) for each column from
                 column 1 on, repeated if shorter than 39 (7: all yellow,
                 27: red and yellow by turns). The colours stay put while
                 the message moves through them; column 0 is the
                 background's (the message leaves the row there)
-counter ROW,COL a block counter: three digits there (in the screen's
                 colours) counting the program's blocks down to 000 (first
                 in a chain: the next module's blocks)
-screech         Novaload's loading noise: voice 1 a sawtooth whose pitch
                 is each byte of the program as it loads. It has the SID:
                 a tune on the tape doesn't play beside it (one playing
                 already is cut off when the screen starts)

A text file as pages:
  .txt      plain text. A line is wrapped at 38 columns and starts in
            column 1 of rows 1-22; "# TITLE" is a heading (white), a
            line that starts with four spaces is kept as it is (light
            blue, 38 columns at most), a line of three or more dashes
            starts a new page, and so does a page that is full. Lower
            and upper case, black border and background, text light
            green. Rows 0 and 23 are left empty (a counter fits there:
            -counter 0,36), and with more than one page row 24 says
            which page it is and how to turn it
  .seq      a C64 text file (PETSCII, as an editor on a C64 saves one,
            and as PETSCII-LM reads): a line a row, 40 columns kept and
            the rest of a line dropped; its colour codes colour what
            follows; RVS ON and OFF; CLR, or a 26th line, starts a new
            page. Lower and upper case, black border and background,
            light green until a colour code

SCREEN is one of:
  .petmate  Petmate's own file (JSON): its first screen, or -screen N
  .pet      Petmate's export: width, height, border, background, case
            (0 lower, 1 upper), then the screen codes and the colours
  .c        Marq's PETSCII editor: border, background, screen codes,
            colours as numbers, and a "// META: 40 25 ... upper" line
40 x 25 characters, in the C64's own character set (upper case and
graphics, or lower and upper case) or a font of its own (from the
.petmate, or -font).

The PC tool takes the screen file itself: slopload.py prog.prg prog.tap
-module screen.pet. A .lm goes on a disk for SlopLoad 64 (or is given to
the PC tool as -module OUT.lm). On a C64, PETSCII-LM (on SlopLoad 64's
disk) makes the same .lm from a .pet file.

The module (modules/petscii, built by tools/build.py) is the template:
its second part at $BC00 is the screen codes; its main part has, from
byte 32 on (just after the header), the border, the background, the
$D018 value ($F4 upper case, $F6 lower case), the flags (bit 0 the
counter, bit 1 the scroller, bit 2 the screech, bit 3 pages), the 1,000 colours, then (byte 1036) the
scroller's row and speed, the counter's place (row x 40 + column) and
the message's length (words), the code, and the message at its end.
Then (byte 1042) the space's code (the scroller's row is cleared with
it) and the digit 0's (the counter's digits follow it): $20 and $30 in
the C64's own set. The header's claim (+10) covers the message; the CPU
share (+14) is 35 with a scroller (its split needs the time), 60 without.

A font of its own is a third part, between the main part and the
screen's: only the characters the module shows (the screen's, the
message's, a space with a message, the digits with a counter), in order
and numbered from 0, 8 bytes each. 128 or fewer go at $B800 ($D018
$FE), more at $B000 ($FC), both in VIC bank 2 with the screen at $BC00;
the screen codes, the message, the space's and the digit 0's codes are
renumbered to match. So the font costs the memory of the characters
shown, not 2 KB.
"""
import json
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MODS = os.path.join(ROOT, 'build', 'modules')
ENDINGS = ('.pet', '.petmate', '.c', '.txt', '.seq')
TEXTS = ('.txt', '.seq')        # ... of them, text: a file of pages
W, H = 40, 25
SET_AT = 32                     # the settings: right after the header
COL_AT = 36                     # the colours
EXT_AT = 1036                   # scroller row, speed, counter (word), message length (word),
EXT_LEN = 8                     # ... the space's code, the digit 0's
SHARE = {True: 35, False: 60}   # header +14: with a scroller (or pages) or not
MSG_MAX = 1000
SCOLS = 39                      # the message's row's colours: columns 1-39
D018 = {True: 0xf4, False: 0xf6}    # upper case at $1000 in the bank, lower case at $1800
FONT_BYTES = 2048               # a font of its own: 256 characters of 8 bytes
FONT_AT = {True: 0xb800, False: 0xb000}     # its part: 128 characters or fewer, more
FONT_D018 = {True: 0xfe, False: 0xfc}       # (the screen at $3C00 in the bank, the font at $3800, $3000)
PAGES_MAX = 127                 # pages in a module (the first among them)
TEXT_COLS, TEXT_ROW0, TEXT_ROWS = 38, 1, 22     # a .txt page: its text's columns (from 1) and rows
C_TEXT, C_HEAD, C_LIST, C_FOOT = 13, 1, 14, 12  # ... its colours: text, a heading, a kept line, the foot
SEQ_COLOURS = {0x05: 1, 0x1c: 2, 0x1e: 5, 0x1f: 6, 0x81: 8, 0x90: 0, 0x95: 9, 0x96: 10, 0x97: 11, 0x98: 12,
               0x99: 13, 0x9a: 14, 0x9b: 15, 0x9c: 4, 0x9e: 7, 0x9f: 3}     # PETSCII's colour codes


class Bad(Exception):
    pass


def _screen(name, w, h, border, bg, upper, codes, cols, font=None, fontname=None):
    if (w, h) != (W, H):
        raise Bad(f"{name}: the screen is {w} x {h}; a C64 screen is {W} x {H}")
    if len(codes) != W * H or len(cols) != W * H:
        raise Bad(f"{name}: {len(codes)} characters and {len(cols)} colours, not {W * H} of each")
    if any(not 0 <= c <= 255 for c in codes):
        raise Bad(f"{name}: a screen code outside 0-255")
    return dict(name=name, border=border & 15, bg=bg & 15, upper=upper,
                codes=bytes(codes), colours=bytes(c & 15 for c in cols), font=font, fontname=fontname)


def read_font(path):
    """a font of its own from a .64c file, as Petmate imports one: a load
    address (2 bytes, not used), then up to 2,048 bytes, 8 a character;
    the characters it doesn't have are blank. (font, its name)"""
    name = os.path.basename(path)
    try:
        raw = open(path, 'rb').read()
    except OSError as ex:
        raise Bad(f"{name}: {ex.strerror}")
    if len(raw) < 2 + 8:
        raise Bad(f"{name}: too short for a font (a load address, then 8 bytes a character)")
    return bytes(raw[2:2 + FONT_BYTES]).ljust(FONT_BYTES, b'\0'), name


def with_font(scr, path):
    """the screen in the font of a .64c file (-font)"""
    font, fname = read_font(path)
    return dict(scr, font=font, fontname=fname)


def describe(scr):
    """the screen's character set, said"""
    if scr.get('font') is not None:
        return f"its own font ({scr['fontname']})"
    return 'upper case and graphics' if scr['upper'] else 'lower and upper case'


def text_code(ch):
    """a character of a .txt file as a screen code of the lower and upper
    case set, or None"""
    o = ord(ch)
    if 'a' <= ch <= 'z':
        return o - 96
    if 'A' <= ch <= 'Z' or 32 <= o <= 63:
        return o
    return {'@': 0, '[': 27, '\u00a3': 28, ']': 29, '_': 100, '|': 93, '{': 40, '}': 41, '~': 45, '`': 39,
            '\\': 47, '\u2018': 39, '\u2019': 39, '\u201c': 34, '\u201d': 34, '\u2013': 45, '\u2014': 45,
            '\t': 32}.get(ch)


def text_screens(text, name):
    """a .txt file's pages (its rules: the top of this file): a list of
    screens"""
    pages, rows = [], []

    def close():
        if rows:
            pages.append(list(rows))
            rows.clear()
    for n, line in enumerate(text.replace('\r\n', '\n').replace('\r', '\n').split('\n'), 1):
        line = line.rstrip()
        if re.fullmatch(r' {0,3}-{3,}', line):           # (after four spaces it is kept as it is: a table's rule)
            close()
            continue
        if line.startswith('    '):
            out, col = [line[4:]], C_LIST
            if len(out[0]) > TEXT_COLS:
                raise Bad(f"{name}, line {n}: a line kept as it is has {len(out[0])} characters after its four"
                          f" spaces; {TEXT_COLS} fit")
        else:
            col = C_TEXT
            if line.startswith('# '):
                line, col = line[2:].strip(), C_HEAD
            out, cur = [], ''
            for word in line.split(' '):
                while len(word) > TEXT_COLS:            # (a word longer than a row: cut)
                    room = TEXT_COLS - len(cur) - (1 if cur else 0)
                    if room < 1:
                        out.append(cur)
                        cur, room = '', TEXT_COLS
                    cur, word = cur + (' ' if cur else '') + word[:room], word[room:]
                    out.append(cur)
                    cur = ''
                if cur and len(cur) + 1 + len(word) > TEXT_COLS:
                    out.append(cur)
                    cur = word
                else:
                    cur = cur + ' ' + word if cur else word
            out.append(cur)
        for t in out:
            bad = next((ch for ch in t if text_code(ch) is None), None)
            if bad is not None:
                raise Bad(f"{name}, line {n}: no C64 character for {bad!r}")
            if not t.strip() and not rows:
                continue                                # (no empty rows at a page's top)
            if len(rows) == TEXT_ROWS:
                close()
                if not t.strip():
                    continue
            rows.append((t, col))
    close()
    for pg in pages:                                    # (nor at its foot)
        while pg and not pg[-1][0].strip():
            pg.pop()
    pages = [pg for pg in pages if pg]
    if not pages:
        raise Bad(f"{name}: no text in it")
    out = []
    for k, pg in enumerate(pages):
        codes, cols = bytearray([0x20] * (W * H)), bytearray([C_TEXT] * (W * H))
        for r, (t, col) in enumerate(pg):
            at = (TEXT_ROW0 + r) * W
            cols[at:at + W] = bytes([col]) * W
            codes[at + 1:at + 1 + len(t)] = bytes(text_code(ch) for ch in t)
        if len(pages) > 1:
            hint = "stick: turn the page"
            foot = f"Page {k + 1} of {len(pages)}".ljust(TEXT_COLS - len(hint)) + hint
            cols[24 * W:25 * W] = bytes([C_FOOT]) * W
            codes[24 * W + 1:24 * W + 1 + len(foot)] = bytes(text_code(ch) for ch in foot)
        out.append(_screen(f"{name}, page {k + 1}" if len(pages) > 1 else name, W, H, 0, 0, False, codes, cols))
    return out


def seq_screens(raw, name):
    """a C64 text file's pages (PETSCII; its rules: the top of this file,
    and PETSCII-LM's the same): a list of screens"""
    pages = []
    colour, rvs, row, col, used = C_TEXT, 0, 0, 0, False
    codes = cols = None

    def new():
        nonlocal codes, cols, row, col, used
        codes, cols = bytearray([0x20] * (W * H)), bytearray([colour] * (W * H))
        row = col = 0
        used = False

    def close():
        if used:
            pages.append(_screen(name, W, H, 0, 0, False, codes, cols))
    new()
    for b in raw:
        if b == 0x0d:                                   # a line's end: the rest of the row in the colour now
            if row == H:                                # (a 26th line: the next page)
                close()
                new()
            cols[row * W + col:(row + 1) * W] = bytes([colour]) * (W - col)
            row, col, rvs, used = row + 1, 0, 0, True
        elif b == 0x93:                                 # CLR: the next page
            close()
            new()
        elif b in SEQ_COLOURS:
            colour = SEQ_COLOURS[b]
        elif b in (0x12, 0x92):
            rvs = 0x80 if b == 0x12 else 0
        else:
            if 0x20 <= b <= 0x3f:
                c = b
            elif 0x40 <= b <= 0x5f:
                c = b - 0x40
            elif 0x60 <= b <= 0x7f:
                c = b - 0x20
            elif 0xa0 <= b <= 0xbf:
                c = b - 0x40
            elif 0xc0 <= b <= 0xfe:
                c = b - 0x80
            elif b == 0xff:
                c = 0x5e
            else:
                continue                                # (another control code: nothing)
            if row == H:
                close()
                new()
            if col < W:
                codes[row * W + col], cols[row * W + col] = c | rvs, colour
                col += 1
            used = True
    close()
    if not pages:
        raise Bad(f"{name}: no text in it")
    for k, pg in enumerate(pages):
        if len(pages) > 1:
            pg['name'] = f"{name}, page {k + 1}"
    return pages


SEQ_CODES = {v: k for k, v in SEQ_COLOURS.items()}     # a colour's PETSCII code


def to_seq(screens):
    """pages as a C64 text file (PETSCII) that seq_screens reads back as
    the same pages: a colour code where the colour changes, RVS round a
    reversed character, a line a row (down to the page's last row with
    anything on it), CLR between pages. For pages whose rows are each in
    one colour (a .txt's); Bad if a page can't be written so"""
    out, colour = bytearray(), C_TEXT
    for k, scr in enumerate(screens):
        if k:
            out.append(0x93)
        rows = [(scr['codes'][r * W:(r + 1) * W], scr['colours'][r * W:(r + 1) * W]) for r in range(H)]
        last = max((r for r in range(H) if rows[r][0].strip(b' ')), default=-1)
        if last < 0:
            raise Bad(f"{scr['name']}: an empty page can't be a C64 text file's")
        for r in range(last + 1):
            codes, cols = rows[r]
            n = len(codes.rstrip(b' '))
            for c in range(n):
                if cols[c] != colour:
                    colour = cols[c]
                    out.append(SEQ_CODES[colour])
                ch = codes[c]
                rv, ch = ch & 0x80, ch & 0x7f
                pet = ch + 64 if ch < 32 else ch if ch < 64 else ch + 128 if ch < 96 else ch + 64
                out += bytes([0x12, pet, 0x92]) if rv else bytes([pet])
            if n < W and len(set(cols[n:])) == 1 and cols[n] != colour:
                colour = cols[n]                    # (the rest of the row: the colour at its end)
                out.append(SEQ_CODES[colour])
            out.append(0x0d)
        if seq_screens(bytes(out), 'x')[-1]['codes'] != scr['codes']:
            raise Bad(f"{scr['name']}: this page can't be written as a C64 text file")
    back = seq_screens(bytes(out), 'x')
    if len(back) != len(screens) or any(b['codes'] != s['codes'] or b['colours'] != s['colours']
                                        for b, s in zip(back, screens)):
        raise Bad("these pages don't come back the same from a C64 text file (a row in more than one colour"
                  " past its text, or rows of another colour under a page's last line)")
    return bytes(out)


def read_all(path, screen=0):
    """every screen a file gives: one for a screen's file, a text file's
    pages"""
    name = os.path.basename(path)
    if path.lower().endswith(TEXTS):
        try:
            raw = open(path, 'rb').read()
        except OSError as ex:
            raise Bad(f"{name}: {ex.strerror}")
        if screen:
            raise Bad(f"{name}: -screen picks a screen from a .petmate or .c file, not a page of text")
        if path.lower().endswith('.seq'):
            return seq_screens(raw, name)
        try:
            return text_screens(raw.decode('utf-8-sig'), name)
        except UnicodeDecodeError:
            raise Bad(f"{name}: not text (UTF-8)")
    return [read(path, screen)]


def read(path, screen=0):
    """the screen in a file: dict(border, bg, upper, codes, colours). A
    text file's first page, the rest of its pages in the dict's 'more'"""
    name = os.path.basename(path)
    low = path.lower()
    if low.endswith(TEXTS):
        pages = read_all(path, screen)
        return dict(pages[0], more=pages[1:])
    try:
        raw = open(path, 'rb').read()
    except OSError as ex:
        raise Bad(f"{name}: {ex.strerror}")
    if low.endswith('.pet'):
        if len(raw) < 5:
            raise Bad(f"{name}: too short for a .pet file")
        w, h, border, bg, case = raw[:5]
        n = w * h
        if (w, h) != (W, H):
            raise Bad(f"{name}: not a {W} x {H} .pet file (its first bytes say {w} x {h})")
        if len(raw) != 5 + 2 * n:
            raise Bad(f"{name}: {len(raw)} bytes; a {w} x {h} .pet file has {5 + 2 * n}")
        if case not in (0, 1):
            raise Bad(f"{name}: its character set ({case}) is neither upper nor lower case")
        if screen:
            raise Bad(f"{name}: a .pet file holds one screen (no screen {screen})")
        return _screen(name, w, h, border, bg, case == 1, raw[5:5 + n], raw[5 + n:])
    if low.endswith('.petmate'):
        try:
            ws = json.loads(raw.decode('utf-8-sig'))
            fbs = ws['framebufs']
        except (ValueError, KeyError, TypeError):
            raise Bad(f"{name}: not a Petmate file")
        if not isinstance(fbs, list):
            raise Bad(f"{name}: not a Petmate file")
        if not 0 <= screen < len(fbs):
            raise Bad(f"{name}: no screen {screen} (it has {len(fbs)}: 0-{len(fbs) - 1})")
        try:
            fb = fbs[screen]
            cs = fb.get('charset', 'upper')
            font = fname = None
            if cs not in ('upper', 'lower'):        # a font Petmate imported: in the file, by its id
                cf = (ws.get('customFonts') or {}).get(cs)
                if not isinstance(cf, dict):
                    raise Bad(f"{name}: screen {screen} uses a font ({cs}) the file doesn't have")
                bits = cf['font']['bits']
                if (not isinstance(bits, list) or not 8 <= len(bits) <= FONT_BYTES
                        or any(not isinstance(b, int) or not 0 <= b <= 255 for b in bits)):
                    raise Bad(f"{name}: its font {cf.get('name', cs)!r} isn't a font as Petmate keeps one")
                font = bytes(bits).ljust(FONT_BYTES, b'\0')
                fname = str(cf.get('name') or cs)
            cells = [c for row in fb['framebuf'] for c in row]
            return _screen(name, fb['width'], fb['height'], fb['borderColor'], fb['backgroundColor'],
                           cs != 'lower', [c['code'] for c in cells], [c['color'] for c in cells],
                           font, fname)
        except (KeyError, TypeError, AttributeError):
            raise Bad(f"{name}: screen {screen} isn't a Petmate screen as it should be (a part missing)")
    if low.endswith('.c'):
        frames, cur, w, h, upper = [], [], W, H, True
        for line in raw.decode('latin-1').splitlines():
            t = line.strip()
            if re.match(r'unsigned char\s+\w+\s*\[\]', t):
                continue
            if t.startswith('};'):
                frames.append(cur)
                cur = []
                continue
            m = re.match(r'//\s*META:\s*(\d+)\s+(\d+)\s+.*\b(upper|lower)', t)
            if m:
                w, h, upper = int(m.group(1)), int(m.group(2)), m.group(3) == 'upper'
                break
            t = t.split('//')[0].strip().rstrip(',')
            if t:
                try:
                    cur += [int(x) for x in t.split(',')]
                except ValueError:
                    raise Bad(f"{name}: not a PETSCII editor .c file (\"{t[:30]}\")")
        if not frames:
            raise Bad(f"{name}: no screen in it")
        if not 0 <= screen < len(frames):
            raise Bad(f"{name}: no screen {screen} (it has {len(frames)}: 0-{len(frames) - 1})")
        b = frames[screen]
        n = w * h
        if len(b) != 2 + 2 * n:
            raise Bad(f"{name}: screen {screen} has {len(b)} numbers; {w} x {h} needs {2 + 2 * n}")
        return _screen(name, w, h, b[0], b[1], upper, b[2:2 + n], b[2 + n:])
    raise Bad(f"{name}: a PETSCII screen ends in {', '.join(ENDINGS)}")


def screencodes(text, upper=True):
    """a message in screen codes: letters as the screen's case shows them
    (upper case set: either case as capitals; lower case set: as typed),
    digits and punctuation as they are, {n} for screen code n"""
    out, i = [], 0
    while i < len(text):
        ch = text[i]
        m = re.match(r'\{(\d+)\}', text[i:])
        if m and int(m.group(1)) < 256:
            out.append(int(m.group(1)))
            i += len(m.group(0))
            continue
        o = ord(ch)
        if 'a' <= ch <= 'z':
            out.append(o - 96)
        elif 'A' <= ch <= 'Z':
            out.append(o - 64 if upper else o)
        elif 32 <= o <= 63:
            out.append(o)
        elif ch in '@[£]':
            out.append({'@': 0, '[': 27, '£': 28, ']': 29}[ch])
        else:
            raise Bad(f"the message: no C64 character for {ch!r} (use {{n}} for a screen code)")
        i += 1
    return bytes(out)


def scroll_colours(text):
    """-scrollcolours: hex digits, a colour a column from column 1, the
    digits repeated to fill the 39 (a list of 39 colours)"""
    t = text.strip().lower()
    if not 1 <= len(t) <= SCOLS or any(c not in '0123456789abcdef' for c in t):
        raise Bad(f"-scrollcolours is 1-{SCOLS} colours as hex digits (0-f), one a column from column 1"
                  f" (such as 7, or 2a7), not {text!r}")
    return [int(t[i % len(t)], 16) for i in range(SCOLS)]


def check(scr, msg=b'', row=24, speed=2, counter=None, colours=None):
    """the scroller's and the counter's places on this screen: None, or Bad"""
    if colours is not None:
        if not msg:
            raise Bad("the scrolling message's colours go with a message")
        if len(colours) != SCOLS or any(not 0 <= c <= 15 for c in colours):
            raise Bad(f"the scrolling message's colours: {SCOLS} of them, 0-15")
    if msg:
        if not 0 <= row <= 24:
            raise Bad(f"the scrolling message's row is 0-24, not {row}")
        if not 1 <= speed <= 4:
            raise Bad(f"the scrolling message's speed is 1-4 pixels a frame, not {speed}")
        if len(msg) > MSG_MAX:
            raise Bad(f"the scrolling message is {len(msg)} characters; {MSG_MAX} at most")
    if counter:
        r, c = counter
        if not (0 <= r <= 24 and 0 <= c <= 37):
            raise Bad(f"the counter's place: row 0-24, column 0-37 (its three digits), not {r},{c}")
        if msg and row - 1 <= r <= row + 1:
            raise Bad(f"the counter on row {r} is on the scrolling message's rows ({max(0, row - 1)}"
                      f"-{min(24, row + 1)})")


def load_prg(path):
    d = open(path, 'rb').read()
    return d[0] | d[1] << 8, d[2:]


def template():
    """the PETSCII-Load module as built: (main address, bytes), (low address,
    bytes)"""
    main = os.path.join(MODS, 'petscii.prg')
    low = os.path.join(MODS, 'petscii_low.prg')
    if not (os.path.exists(main) and os.path.exists(low)):
        raise Bad("the PETSCII-Load module isn't built (run tools/build.py)")
    return load_prg(main), load_prg(low)


def empty_rows(scr):
    """each row of the screen: all spaces?"""
    return [all(c == 0x20 for c in scr['codes'][n * 40:n * 40 + 40]) for n in range(25)]


def clear_next(scr, row):
    """The rows next to a scrolling message's, cleared (spaces): it scrolls
    in a split of the screen, and while the loader runs the split can come
    a few lines late, so what is on them would shake. (the screen, the
    rows cleared)"""
    empty = empty_rows(scr)
    gone = [n for n in (row - 1, row + 1) if 0 <= n <= 24 and not empty[n]]
    codes = bytearray(scr['codes'])
    for n in gone:
        codes[n * 40:n * 40 + 40] = b' ' * 40
    return dict(scr, codes=bytes(codes)), gone


def cleared_note(scr, row, gone):
    """what clear_next did, said"""
    empty = empty_rows(scr)
    ok = [r for r in range(25) if (r == 0 or empty[r - 1]) and (r == 24 or empty[r + 1])]
    return (f"{scr['name']}: row{'s' if len(gone) > 1 else ''} {' and '.join(map(str, gone))} cleared"
            f" for the scrolling message on row {row}: what is next to it would shake (its split can"
            " come a few lines late while the loader runs). Rows that need nothing cleared: "
            + (' '.join(map(str, ok)) if ok else 'none'))


def font_part(codes, msg=b'', counter=False, font=b''):
    """A font of its own, cut to the characters the module shows (the
    screen's, the message's, a space with a message, the digits with a
    counter), numbered from 0 in their order: (the part's address, its
    bytes, the new code of each old one, $D018)"""
    used = set(codes) | set(msg) | ({0x20} if msg else set()) | (set(range(0x30, 0x3a)) if counter else set())
    order = sorted(used)
    small = len(order) <= 128
    return (FONT_AT[small], b''.join(font[c * 8:c * 8 + 8] for c in order),
            {c: i for i, c in enumerate(order)}, FONT_D018[small])


def module(scr, msg=b'', row=24, speed=2, counter=None, notes=None, colours=None, screech=False,
           pages=None, pagetime=0):
    """the module with this screen in it, and a scrolling message (screen
    codes) and a counter (row, column) if given: [(address, bytes)], the
    main part first, then a font of its own (font_part) if it has one,
    then the screen's codes. colours: the message's row's colours for
    columns 1-39 (39 of them) instead of the screen's. The rows next to
    the message are cleared (clear_next); notes, a list, gets what was
    cleared and the font's characters. screech: Novaload's loading noise
    (the flags' bit 2). pages: more screens after this one, for the
    player to turn to (the flags' bit 3; pagetime: the seconds a page
    shows before the next comes by itself, 0 never). In a chain the tools
    move it a VIC bank down where they must (relocs)"""
    check(scr, msg, row, speed, counter, colours)
    pages = list(pages or [])
    if pages or pagetime:
        if not pages:
            raise Bad("-pagetime goes with more pages than one (-pages, or a text file of several)")
        if msg:
            raise Bad("pages and a scrolling message don't go together: put the message on a page")
        if scr.get('font') is not None or any(p.get('font') is not None for p in pages):
            raise Bad("pages are in the C64's own character set: not with a font of their own")
        if not 0 <= pagetime <= 255:
            raise Bad(f"-pagetime is 1-255 seconds, not {pagetime}")
        if 1 + len(pages) > PAGES_MAX:
            raise Bad(f"{1 + len(pages)} pages; {PAGES_MAX} at most")
        for k, pg in enumerate(pages, 2):
            if pg['upper'] != scr['upper']:
                raise Bad(f"page {k} ({pg['name']}) is in the {'upper' if pg['upper'] else 'lower'} case set, the"
                          f" first page in the {'upper' if scr['upper'] else 'lower'} case one: every page is"
                          " shown in the first's")
            if notes is not None and (pg['border'], pg['bg']) != (scr['border'], scr['bg']):
                notes.append(f"page {k} ({pg['name']}): its border and background ({pg['border']}, {pg['bg']})"
                             f" give way to the first page's ({scr['border']}, {scr['bg']})")
    if msg:
        was = scr
        scr, gone = clear_next(scr, row)
        if gone and notes is not None:
            notes.append(cleared_note(was, row, gone))
    (ma, md), (la, ld) = template()
    if md[:4] != b'PLG1' or len(ld) != W * H or len(md) < EXT_AT + EXT_LEN + 1 or md[EXT_AT + EXT_LEN] != 0x50:
        raise Bad("the PETSCII-Load module isn't the expected layout (rebuild it)")
    code = len(md) - (md[EXT_AT + 4] | md[EXT_AT + 5] << 8)    # (the template's own message off)
    codes, d018, space, digit0, fpart = scr['codes'], D018[scr['upper']], 0x20, 0x30, []
    if scr.get('font') is not None:
        fa, fd, new, d018 = font_part(codes, msg, bool(counter), scr['font'])
        codes, msg = bytes(new[c] for c in codes), bytes(new[c] for c in msg)
        space, digit0 = new.get(0x20, 0x20) if msg else 0x20, new[0x30] if counter else 0x30
        fpart = [(fa, fd)]
        if notes is not None:
            notes.append(f"{scr['name']}: its own font ({scr['fontname']}), cut to the {len(fd) // 8}"
                         f" characters it shows: ${fa:04X}-${fa + len(fd) - 1:04X}")
    md = bytearray(md[:code]) + bytes(msg)
    if pages:
        block = pages_block([scr] + pages, pagetime)
        room = 0xfffa - (ma + len(md))
        if len(block) > room:
            raise Bad(f"the {1 + len(pages)} pages take {len(block)} bytes packed; {room} fit in the module's"
                      f" memory (to $FFF9): about {max(1, (1 + len(pages)) * room // len(block))} pages like these")
        md += block
        if notes is not None:
            notes.append(f"{1 + len(pages)} pages, {len(block)} bytes packed of the {room} that fit"
                         + (f"; each for {pagetime} seconds, or the stick" if pagetime else "; the stick turns them"))
    flags = (1 if counter else 0) | (2 if msg else 0) | (4 if screech else 0) | (8 if pages else 0)
    md[SET_AT:SET_AT + 4] = bytes([scr['border'], scr['bg'], d018, flags])
    md[COL_AT:COL_AT + W * H] = scr['colours']
    if colours is not None:                             # (the row's colour memory: it stays put)
        at = COL_AT + row * W + 1
        md[at:at + SCOLS] = bytes(colours)
    place = counter[0] * 40 + counter[1] if counter else 0
    md[EXT_AT:EXT_AT + EXT_LEN] = struct.pack('<BBHHBB', row if msg else 24, speed if msg else 2, place,
                                              len(msg), space, digit0)
    md[10:12] = struct.pack('<H', ma + len(md))         # the claim: to the message's end (the pages')
    md[14] = SHARE[bool(msg or pages)]                  # (pages: a row must be written in good time)
    if ma + len(md) > 0xfffa:
        raise Bad(f"the message is too long for the module's memory (${ma:04X}-$FFF9)")
    return [(ma, bytes(md))] + fpart + [(la, bytes(codes))]


def lm_bytes(parts, rel=None):
    """a .lm file (MODULES.md): each part's address, length and bytes, then
    its relocations (lmreloc.py: rel, or relocs(parts) for one that module()
    made)"""
    import lmreloc as LR
    return LR.join(parts, relocs(parts) if rel is None else rel)


def read_lm(path, rel=False):
    """the parts of a .lm file (rel: and its relocations, lmreloc.py's, or
    None: (parts, relocations))"""
    import lmreloc as LR
    try:
        parts, relocs = LR.split(open(path, 'rb').read())
    except LR.Bad as ex:
        raise Bad(f"{os.path.basename(path)}: not a module (.lm): {ex}")
    if not parts or parts[0][1][:4] != b'PLG1':
        raise Bad(f"{os.path.basename(path)}: not a module (.lm): no PLG1 header first")
    for i, (a, d) in enumerate(parts):
        for b, e in parts[i + 1:]:
            if max(a, b) < min(a + len(d), b + len(e)):
                raise Bad(f"{os.path.basename(path)}: its parts at ${a:04X} and ${b:04X} overlap")
    return (parts, relocs) if rel else parts


def pack_row(row):
    """a row's 40 codes (or colours) in tokens: 128-255, the next byte
    that many - 127 times, for each run of three or more alike; 0-127,
    that many + 1 bytes as they are, for what lies between runs"""
    out, lit, i = bytearray(), bytearray(), 0

    def flush():
        if lit:
            out.append(len(lit) - 1)
            out.extend(lit)
            lit.clear()
    while i < len(row):
        j = i
        while j < len(row) and row[j] == row[i]:
            j += 1
        if j - i >= 3:
            flush()
            out += bytes([0x80 + j - i - 1, row[i]])
            i = j
        else:
            lit.append(row[i])
            i += 1
    flush()
    return bytes(out)


def pack_page(scr):
    """a page's data: its 25 rows, each its codes then its colours"""
    return b''.join(pack_row(scr['codes'][r * W:(r + 1) * W]) + pack_row(scr['colours'][r * W:(r + 1) * W])
                    for r in range(H))


def unpack_page(data, at=0):
    """a page's codes and colours from its data (the module's own way,
    in Python: the tests' check of pack_page)"""
    out = ([], [])
    for r in range(H):
        for k in (0, 1):
            n = 0
            while n < W:
                t = data[at]
                if t & 0x80:
                    out[k].extend([data[at + 1]] * (t - 127))
                    n, at = n + t - 127, at + 2
                else:
                    out[k].extend(data[at + 1:at + 2 + t])
                    n, at = n + t + 1, at + 2 + t
            if n != W:
                raise Bad("a page's data: a token across a row's end")
    return bytes(out[0]), bytes(out[1]), at


def pages_block(screens, seconds=0):
    """the pages' data, after the message: how many, the seconds each
    shows, a word a page (its data's place from the block's start), the
    pages' data"""
    packed = [pack_page(s) for s in screens]
    at, table = 2 + 2 * len(packed), b''
    for d in packed:
        table += struct.pack('<H', at)
        at += len(d)
    return bytes([len(packed), seconds]) + table + b''.join(packed)


def relocs(parts):
    """the relocations (lmreloc.py: (lists, bank bytes)) of a module that
    module() made: the template's own in its main part, up to its message;
    the font's and the screen's parts stay (VIC bank 2, the ROM font's)"""
    import lmreloc as LR
    tp, trel = read_lm(os.path.join(MODS, 'petscii.lm'), rel=True)
    if not LR.movable(tp, trel):
        raise Bad("the PETSCII-Load module carries no relocations (rebuild it)")
    md = tp[0][1]
    code = len(md) - (md[EXT_AT + 4] | md[EXT_AT + 5] << 8)
    return [[o for o in trel[0][0] if o < code]] + [[] for _ in parts[1:]], []


def options(o, scr):
    """module()'s scroller and counter from options as given (strings)"""
    counter = None
    if o.get('-counter'):
        try:
            r, c = (whole(x) for x in o['-counter'].split(','))
        except ValueError:
            raise Bad(f"-counter is ROW,COL (such as 24,25), not {o['-counter']}")
        counter = (r, c)
    msg = screencodes(o['-scroll'], scr['upper']) if o.get('-scroll') else b''
    for k in ('-scrollrow', '-scrollspeed', '-scrollcolours'):
        if o.get(k) is not None and not o.get('-scroll'):
            raise Bad(f"{k} goes with -scroll (the message)")
    colours = scroll_colours(o['-scrollcolours']) if o.get('-scrollcolours') is not None else None

    def num(k, default):
        try:
            return whole(o.get(k) or default)
        except ValueError:
            raise Bad(f"{k} needs a number, not {o[k]!r}")
    pages = list(scr.get('more') or [])                 # (a text file of several pages)
    for f in [x for x in str(o.get('-pages') or '').split(',') if x.strip()]:
        pages += read_all(f.strip())
    return dict(msg=msg, row=num('-scrollrow', 24), speed=num('-scrollspeed', 2), counter=counter,
                colours=colours, screech=bool(o.get('-screech')), pages=pages, pagetime=num('-pagetime', 0))


def whole(text):
    """an option's whole number as typed (fileguard.whole: int() also
    reads 5_0 and the digits of other scripts)"""
    import fileguard
    return fileguard.whole(text)


def screen_number(opt):
    try:
        return whole(opt['-screen'])
    except ValueError:
        raise Bad(f"-screen needs a screen's number (0 the first), not {opt['-screen']!r}") from None


def parse(argv):
    """the command line's options, as given, and its other arguments:
    (options, the rest)"""
    opt = {'-screen': '0', '-scroll': None, '-scrollrow': None, '-scrollspeed': None, '-scrollcolours': None,
           '-counter': None, '-font': None, '-pages': None, '-pagetime': None}
    rest = []
    opt['-screech'] = False
    i = 0
    while i < len(argv):
        if argv[i] == '-screech':
            opt['-screech'] = True
            i += 1
        elif argv[i] in opt:
            if i + 1 == len(argv) or argv[i + 1] in opt or argv[i + 1] in ('-seq', '-info'):
                raise Bad(f"{argv[i]} needs a value")
            # (an empty value was taken for the option not given; a message may be blanks)
            if not (argv[i + 1] if argv[i] == '-scroll' else argv[i + 1].strip()):
                raise Bad(f"{argv[i]} needs a value: an empty one was given")
            if argv[i] == '-pages' and any(not x.strip() for x in argv[i + 1].split(',')):
                raise Bad(f"-pages {argv[i + 1]}: a file's name is missing in the list (FILE,FILE...)")
            opt[argv[i]] = argv[i + 1]
            i += 2
        else:
            rest.append(argv[i])
            i += 1
    return opt, rest


def made(path, opt, notes=None):
    """the screen in the file path (its font given, if any) and the module
    with it, for parse()'s options: (screen, parts). tools/build.py makes
    a module that is a screen this way (modules/NAME/NAME.pet)"""
    scr = read(path, screen_number(opt))
    if opt['-font']:
        scr = with_font(scr, opt['-font'])
    return scr, module(scr, **options(opt, scr), notes=notes)


def tool(argv):
    if not argv or argv[0] in ('-h', '-help', '--help'):
        print(__doc__)
        return 0 if argv else 1
    if '-chain' in argv:
        print("petscii: -chain is gone: every module can be first or second in a chain now, and"
              " the mastering tools move it where a chain needs it", file=sys.stderr)
        return 1
    try:
        opt, argv = parse(argv)
        odd = [a for a in argv if a.startswith('-') and a not in ('-info', '-seq')]
        if odd:
            raise Bad(f"unknown option {odd[0]}")
        if not argv or argv[0].startswith('-'):
            raise Bad("expected an input file")
        if len(argv) > 1 and argv[1] == '-seq':
            if len(argv) != 3 or argv[2].startswith('-'):
                raise Bad("-seq needs one output file")
        elif len(argv) > 2 or (len(argv) == 2 and argv[1].startswith('-') and argv[1] != '-info'):
            raise Bad("expected an output file, -info or -seq FILE")
        # what goes into a module isn't in a text file, nor in -info's list
        seq, info = '-seq' in argv, len(argv) < 2 or argv[1] == '-info'
        for k in opt:
            if (seq or info) and opt[k] and k != '-screen' and not (info and k == '-font'):
                raise Bad(f"{k} goes with a module (OUT.lm), not with " + ("-seq" if seq else "-info"))
    except Bad as ex:
        print(f"petscii: {ex}", file=sys.stderr)
        return 1
    import fileguard as G
    given = [argv[0] if argv else None, opt['-font']]                   # the files this run reads
    given += [x.strip() for x in str(opt['-pages'] or '').split(',')]
    try:
        if len(argv) >= 3 and argv[1] == '-seq':
            G.output(argv[2], given)            # asked before the work: not over a file it reads
            pages = read_all(argv[0], screen_number(opt))
            for pg in pages:                    # (what a text file has no code for)
                if pg['upper'] or pg.get('font'):
                    raise Bad(f"{pg['name']}: in " + ("a font of its own" if pg.get('font') else "the upper case set")
                              + ": a C64 text file's pages are shown in the C64's lower and upper case one")
            data = to_seq(pages)
            G.write(argv[2], data)
            lost = [pg for pg in pages if (pg['border'], pg['bg']) != (0, 0)]
            if lost:
                print(f"{lost[0]['name']}: its border and background ({lost[0]['border']}, {lost[0]['bg']})"
                      " aren't in the text file: its pages are on black")
            print(f"wrote {argv[2]}: {len(pages)} pages as a C64 text file, {len(data)} bytes"
                  f" ({-(-len(data) // 254)} blocks)")
            return 0
        if len(argv) >= 2 and argv[1] != '-info':
            G.output(argv[1], given)
        scr = read(argv[0], screen_number(opt))
        if opt['-font']:
            scr = with_font(scr, opt['-font'])
        print(f"{scr['name']}: 40 x 25, {describe(scr)}, border {scr['border']}, background {scr['bg']}")
        if len(argv) < 2 or argv[1] == '-info':
            return 0
        notes = []
        parts = module(scr, **options(opt, scr), notes=notes)
        out = argv[1]
        data = lm_bytes(parts, relocs(parts))
        G.write(out, data)
    except (Bad, ValueError, G.Refused) as ex:
        print(f"petscii: {ex}", file=sys.stderr)
        return 1
    for n in notes:
        print(n)
    print(f"wrote {out}: {len(data)} bytes ({-(-len(data) // 254)} blocks), parts "
          + ', '.join(f"${a:04X}-${a + len(d) - 1:04X}" for a, d in parts))
    return 0


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
