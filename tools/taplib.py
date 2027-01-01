"""TAP file reading/writing, the KERNAL's tape format, and the SlopLoad
turbo format (encoder and a model of the decoder, for checking).

Pulse lengths are in PAL cycles. A .tap (version 1) stores each as
cycles / 8 in one byte, or 0 + 24-bit cycles for long ones.
"""
import struct
import sys

PAL_HZ = 985248

# ---------------------------------------------------------------- TAP files

def tap_cycles(c, hires=False):
    """Duration of a pulse after TAP encoding, in cycles."""
    if hires:
        return round(c)
    v = round(c / 8)
    return 8 * v if 1 <= v <= 255 else int(c)


def disk_sized(n):
    """Could a file of n bytes be a disk image, by its length? A sector is
    256 bytes, and an image may have a byte of error info for each: every
    kind VICE knows is a multiple of 256 or of 257 bytes long. VICE goes by
    that alone (src/diskimage/fsimage-probe.c), whatever the file is called
    or starts with: a .tap of 183,552 bytes was a D64 of 37 tracks to it,
    and it typed LOAD"*",8,1"""
    return n % 256 == 0 or n % 257 == 0


def tap_write(path, pulses, hires=False):
    """hires: every pulse as its exact cycle count (0 + 24 bits), for
    precompensation finer than the usual 8 cycles. A file that would be a
    disk image's size gets a KERNAL short pulse more at its end, or two.
    Returns the pulses written"""
    out = bytearray()
    for c in pulses:
        c = tap_cycles(c, hires)
        if not 0 <= c <= 0xffffff:
            raise ValueError(f"pulse of {c} cycles outside the 24-bit TAP range (0 to 16777215)")
        if not hires and 8 <= c <= 2040:
            out.append(c // 8)
        else:
            out += bytes([0, c & 255, (c >> 8) & 255, (c >> 16) & 255])
    more = 0
    while disk_sized(20 + len(out)):
        out += struct.pack('<I', ROM_S << 8) if hires else bytes([ROM_S // 8])
        more += 1
    hdr = b'C64-TAPE-RAW' + bytes([1, 0, 0, 0]) + struct.pack('<I', len(out))
    with open(path, 'wb') as f:
        f.write(hdr + out)
    return len(pulses) + more


_told = set()


def tap_warn(text):
    """a warning about a tape file: one line on stderr, each said once"""
    if text not in _told:
        _told.add(text)
        print(f"warning: {text}", file=sys.stderr)


def tap_read(path, phase=0, warn=tap_warn, halves=False):
    """the pulses (cycles) of a TAP file. Version 2 holds half-waves (as
    some captures write): two make a pulse, paired from the half-wave at
    phase (0 or 1); halves: as they are, not paired. A header whose size is not the file's (a capture that
    was interrupted leaves 0, or the whole file's length) is told through
    warn and the file's own length is used, as VICE uses it: the pulses
    are all there. What can't be read is refused (ValueError)."""
    with open(path, 'rb') as f:
        d = f.read()
    if d[:12] != b'C64-TAPE-RAW':
        raise ValueError(f"{path}: not a TAP file")
    if len(d) < 20:
        raise ValueError(f"{path}: truncated TAP header")
    ver = d[12]
    if ver not in (0, 1, 2):
        raise ValueError(f"{path}: unsupported TAP version {ver}")
    size = struct.unpack_from('<I', d, 16)[0]
    if size != len(d) - 20:
        warn(f"{path}: the TAP header says {size} data bytes, the file has {len(d) - 20}:"
             " reading what the file has")
    try:
        v = tap_values(d)
    except ValueError as ex:
        raise ValueError(f"{path}: {ex}") from ex
    if ver == 2 and not halves:
        h = v[phase:]
        return [a + b for a, b in zip(h[0::2], h[1::2])]
    return v


def tap_either(path, score=None, warn=tap_warn):
    """tap_read's pulses, with a version 2's half-waves paired the way
    that shows more of a tape (score(pulses): the bytes in the KERNAL
    blocks found, unless another is given): a capture begun on the other
    half of a wave has every pulse made of two different ones, and read
    as an empty tape. Where neither shows more, the way its half-waves
    pair (turned): a calibration tape turned over was read as it came, and
    its sound had none of its sections (audio.py, 1.0-rc19 and before)"""
    p = tap_read(path, warn=warn)
    with open(path, 'rb') as f:
        if f.read(13)[12:13] != b'\x02':
            return p
    other = tap_read(path, phase=1, warn=warn)
    if score is None:
        def score(p):
            return sum(len(b) for _, _, b in rom_decode(p))
    other_shows, shows = score(other), score(p)
    if other_shows == shows:                    # (no KERNAL block either way: a calibration tape's
        return other if turned(tap_read(path, halves=True, warn=lambda _: None)) else p     # pulses, say)
    return other if other_shows > shows else p


def turned(halves):
    """Half-waves (cycles) in the order they came: do they make pulses
    from the second on rather than from the first? The two halves of a
    pulse are written alike and go through a deck alike, so with the right
    ones together a long half has a long one beside it; with each pulse's
    second half put to the next one's first they have nothing to do with
    each other. Told by how the two go together (their correlation), which
    a deck that makes every low half longer than the high one doesn't
    change. False too where there is nothing to tell by"""
    top = 2048                                  # (a pause, not a pulse's half)

    def together(a, b):
        n = min(len(a), len(b))
        if n < 16:
            return 0.0
        a, b = [min(v, top) for v in a[:n]], [min(v, top) for v in b[:n]]
        ma, mb = sum(a) / n, sum(b) / n
        va, vb = sum((x - ma) ** 2 for x in a), sum((y - mb) ** 2 for y in b)
        return sum((x - ma) * (y - mb) for x, y in zip(a, b)) / (va * vb) ** .5 if va > 0 and vb > 0 else 0.0
    return together(halves[1::2], halves[2::2]) > together(halves[0::2], halves[1::2]) + .1


def tap_values(d):
    ver = d[12]
    p = []
    i = 20
    while i < len(d):
        b = d[i]
        if b == 0:
            if ver >= 1:
                if i + 4 > len(d):
                    raise ValueError("truncated TAP extended pulse")
                p.append(d[i + 1] | d[i + 2] << 8 | d[i + 3] << 16)
                i += 4
            else:
                p.append(256 * 8)
                i += 1
        else:
            p.append(b * 8)
            i += 1
    return p

# ---------------------------------------------------------------- KERNAL format

ROM_S, ROM_M, ROM_L = 0x30 * 8, 0x42 * 8, 0x56 * 8


def rom_byte(b):
    """One byte as the KERNAL writes it: marker, 8 bits lsb first, odd parity."""
    out = [ROM_L, ROM_M]
    par = 1
    for i in range(8):
        bit = (b >> i) & 1
        par ^= bit
        out += [ROM_M, ROM_S] if bit else [ROM_S, ROM_M]
    out += [ROM_M, ROM_S] if par else [ROM_S, ROM_M]
    return out


def rom_block(data, repeat):
    """Sync countdown, data, xor check, end marker."""
    sync = range(0x09, 0, -1) if repeat else range(0x89, 0x80, -1)
    out = []
    for s in sync:
        out += rom_byte(s)
    chk = 0
    for b in data:
        out += rom_byte(b)
        chk ^= b
    out += rom_byte(chk)
    out += [ROM_L, ROM_S]
    return out


def rom_file(header, data, leader=0x6A00, gap=0x1500):
    """A whole KERNAL file: header block twice, data block twice; gap: the
    leader between them (0x1500: the KERNAL's own, for a deck the C64
    stops while it waits at FOUND)."""
    out = [ROM_S] * leader
    out += rom_block(header, False) + [ROM_S] * 79
    out += rom_block(header, True) + [ROM_S] * 79
    out += [ROM_S] * gap
    out += rom_block(data, False) + [ROM_S] * 79
    out += rom_block(data, True) + [ROM_S] * 78
    return out


def rom_decode(pulses):
    """KERNAL blocks found: list of (first pulse, bytes incl. sync)."""
    def cls(c):
        t = c // 8
        if 0x24 <= t <= 0x36:
            return 'S'
        if 0x37 <= t <= 0x4a:
            return 'M'
        if 0x4b <= t <= 0x64:
            return 'L'
        return '?'
    c = ''.join(cls(x) for x in pulses)
    blocks = []
    i = 0
    while True:
        j = c.find('LM', i)
        if j < 0:
            break
        bs = []
        k = j
        while c[k:k + 2] == 'LM':
            bits = []
            for b in range(9):
                pr = c[k + 2 + 2 * b:k + 4 + 2 * b]
                if pr == 'SM':
                    bits.append(0)
                elif pr == 'MS':
                    bits.append(1)
                else:
                    break
            if len(bits) < 9 or sum(bits) % 2 != 1:
                break
            bs.append(sum(bits[b] << b for b in range(8)))
            k += 20
        if len(bs) > 9:
            blocks.append((j, k, bs))
        i = max(k, j + 2)
    return blocks

ROM_SYNCS = (list(range(0x89, 0x80, -1)), list(range(0x09, 0, -1)))
ROM_HEADER = 9 + 192 + 1            # a header block as rom_decode gives it: sync, 192 bytes, check
ROM_RUN = 8                         # short pulses in a row that make leader (a block's bits have two at most)
ROM_NOISE = 2000                    # pulses that aren't leader, at most, between one file's blocks: noise, not a
#                                     turbo part (tests/mastercheck.py holds the shortest turbo part well above it)


def rom_stray(pulses, a, b):
    """the pulses from a to b that aren't leader (leader: ROM_RUN short
    pulses or more in a row; a block's own bits never have three)"""
    out = []
    run = []
    for x in pulses[a:b]:
        if 0x24 <= x // 8 <= 0x36:
            run.append(x)
        else:
            if len(run) < ROM_RUN:
                out += run
            run = []
            out.append(x)
    return out if len(run) >= ROM_RUN else out + run


def rom_copy(bs):
    """a block from rom_decode: 0 a first copy, 1 a repeat, if its sync
    countdown and its check are right; None a damaged one (a piece of a
    block with a dropout in it, mostly)"""
    for c, sync in enumerate(ROM_SYNCS):
        if bs[:9] == sync and len(bs) > 10 and not xor_all(bs[9:]):
            return c
    return None


def rom_files(pulses, blocks):
    """rom_decode's blocks as the KERNAL files they are the parts of, on a
    tape that may be damaged or cut at either end. A file is a header
    block and a data block, each written twice (a first copy and a
    repeat), with leader and nothing else between them; a block with a
    dropout in it comes from rom_decode as pieces. For each file a dict:
      first, end   the pulses its blocks span
      header, data the bytes of a good copy (sync and check left off);
                   None where neither copy is good
      wrong        what is damaged or missing, in words (empty: all four
                   blocks are whole)
      conflict     true if two checksum-valid header copies disagree
      unlike       the lengths of whole blocks left out, their checks
                   right, for not being as long as the header says the
                   data block is"""
    def short(x):
        return 0x24 <= x // 8 <= 0x36

    def marker(k):
        return k + 1 < len(pulses) and 0x4b <= pulses[k] // 8 <= 0x64 and short(pulses[k + 1])

    def declared(h):
        """Length of the program in bytes, without sync or checksum."""
        n = (h[3] | h[4] << 8) - (h[1] | h[2] << 8)
        return n if h[0] in (1, 3) and n > 0 else None

    def sizes(f):
        # Either header can survive its XOR check with compensating errors.
        copies = f['copies']
        return {declared(copies[a]) for a in (0, 1) if a in copies} - {None}

    def longest(f):
        """the longest block a piece of file f can be part of from here on,
        in bytes as rom_decode gives them; None if that isn't known. A
        header is ROM_HEADER; a data block is as long as a good copy of it,
        or as the header says"""
        data = next((len(f['copies'][a]) + 10 for a in (2, 3) if a in f['copies']), None)
        if data is None:
            data = max((n + 10 for n in sizes(f)), default=None)
        if data is None:
            return None
        return data if f['slots'] and f['slots'][-1] >= 1 else max(ROM_HEADER, data)   # (past both headers: data only)

    files = []
    cur = None
    end = 0
    for j, k, bs in blocks:
        c = rom_copy(bs)
        if not marker(k):
            c = None                        # a whole block ends with its marker (long, short): a piece doesn't
        # a header: 192 bytes of type 1 or 3 (a program), 4 (a data file's) or 5 (the end of a tape)
        slot = None if c is None else (0 if len(bs) == ROM_HEADER and bs[9] in (1, 3, 4, 5) else 2) + c
        synced = bs[:9] in ROM_SYNCS
        if cur is None:
            new = True
        else:
            # What lies between this file's last piece and this one, leader
            # left out. Up to ROM_NOISE pulses is noise, in a block or in
            # the leader between two: the same file. More is a turbo part
            # (SlopLoad's shortest has some 4,000), and the next file's
            # block follows it,
            # rom_decode stops before the long/short end marker. Neither
            # pulse belongs to the noise budget. A fragment may lack it.
            stray = rom_stray(pulses, end + 2 if marker(end) else end, j)
            new = len(stray) > ROM_NOISE
            if new and not (marker(end) and synced):
                # unless it is a longer burst that took part of a block,
                # with a piece of that block left on a side of it. What
                # noise took of a block and what is left of it can't come
                # to more than the block: so the piece joins the file if
                # what lies between (in bytes: by the count of its pulses,
                # or by their time where noise came as many short ones)
                # fits in what those blocks still lack, and ROM_NOISE more
                # for the leader it may have run on into. A turbo part
                # doesn't fit: it is there on top of whatever the blocks
                # lost. (1.0-rc3 let any piece have a header's length of
                # noise, 4,040 pulses: more than the turbo part after a
                # program of some 450 bytes or less, so the next program's
                # damaged header was taken for this file's.)
                lost = min(len(stray) / 20, sum(stray) * len(bs) / sum(pulses[j:k]))
                top = longest(cur)
                if top is None:
                    fits = ROM_HEADER
                else:
                    fits = (0 if marker(end) else max(0, top - cur['last'])) + (0 if synced else max(0, top - len(bs)))
                new = lost > fits + ROM_NOISE / 20
        if not new and cur['slots']:        # header, its repeat, data, its repeat: in that order only
            new = (3 if slot is None else slot) <= cur['slots'][-1]
        if new:
            cur = dict(first=j, slots=[], copies={}, unlike=[])
            files.append(cur)
        allowed = sizes(cur)
        if slot is not None and slot >= 2 and allowed and len(bs) - 10 not in allowed:
            # Not the data block this file's header tells of: a header copy
            # that lost whole bytes whose xor is 0 (two the same: its check
            # still holds), mostly. Not a good copy of anything.
            cur['unlike'].append(len(bs) - 10)
            slot = None
        if slot is not None:
            cur['slots'].append(slot)
            cur['copies'][slot] = bs[9:-1]
        cur['end'] = end = k
        cur['last'] = len(bs)
    for f in files:
        told = sizes(f)
        got = f.pop('copies')
        del f['slots'], f['last']
        f['wrong'] = []
        for name, a in (('header', 0), ('data', 2)):
            f[name] = got.get(a, got.get(a + 1))
            if a not in got and a + 1 not in got:
                f['wrong'].append(f"both copies of its {name} block are damaged or missing")
            elif a not in got or a + 1 not in got:
                f['wrong'].append(f"the {'first' if a not in got else 'second'} copy of its {name} block"
                                  " is damaged or missing")
        f['conflict'] = 0 in got and 1 in got and got[0] != got[1]
        if f['conflict']:
            actual = {len(got[a]) for a in (2, 3) if a in got}
            matches = [a for a in (0, 1) if declared(got[a]) in actual]
            if len(matches) == 1:
                pick = matches[0]
                f['header'] = got[pick]
                reason = f"the {'second' if pick else 'first'} matches the data block length"
            else:
                reason = "length cannot distinguish them, showing the first"
            f['wrong'].append(f"its header copies disagree: {reason}")
        if f['data'] is None and f['unlike']:
            f['wrong'].append(f"a block of {' and of '.join(str(n) for n in sorted(set(f['unlike'])))} bytes is there:"
                              f" its header says {' or '.join(map(str, sorted(told)))}")
    return files

# ---------------------------------------------------------------- turbo format
#
# A pulse of class k lasts (4 + 2k) * h cycles and carries 2 bits (the
# class number), most significant pair first. Block: pilot of class 0,
# one class 3 sync, bytes. See src/core.asm for the header layout.

TB_START = 11
CAL_START, CAL_END = 16, 80       # stage 1: 64 pulses from $ff7f (src/abi.asm cal_end)
CAL_LEN = 64                       # the core: 64 pulses, then again
H_DEF = 122
HEADER_SEED = 0x69                 # a block's header: its nine bytes' xor (src/abi.asm hseed)
HEADER_SEED_XOR = 0xa5             # ... on a tape up to 1.0-rc29, whose check byte is the data's xor
CHECK_SEED = 0x1b                  # what the check byte starts from (chkseed)

F_GAMEREADY = 0x01
F_MAINEND = 0x02
F_CHAIN = 0x04           # a chain's second module is in: switch to it (src/chain.asm)
F_LAST = 0x80


F_PREFIX = 0x40          # header flags: bits 4-5 = pulse set m - 2, bit 6 prefix code
F_UNDERIO = 0x08         # ... bit 3: the block stores into $d000-$dfff


def pulse(k, h, m=4):
    """class k in pulse set m: (m + 2k) quanta of h cycles"""
    return (m + 2 * k) * h


def prefix_classes(data, key=0):
    """The prefix code (class 0 = 1, 1 = 01, 2 = 001, 3 = 000) of some
    bytes, msb first. The last code is finished with spare bits, which
    the decoder takes as the start of a byte it never completes."""
    bits = []
    for b in data:
        b ^= key
        bits += [(b >> i) & 1 for i in range(7, -1, -1)]
    out = []
    i = 0
    n = len(bits)
    while i < n:
        if bits[i]:
            out.append(0)
            i += 1
        elif i + 1 < n and bits[i + 1]:
            out.append(1)
            i += 2
        elif i + 1 >= n:
            out.append(1)         # "0" then a spare 1
            i += 1
        elif i + 2 < n and bits[i + 2]:
            out.append(2)
            i += 3
        elif i + 2 >= n:
            out.append(2)         # "00" then a spare 1
            i += 2
        else:
            out.append(3)
            i += 3
    return out


def best_prefix_key(data):
    """Xor key giving more 1 bits (a 1 is the shortest pulse alone)."""
    key = 0
    for bit in range(8):
        ones = sum((b >> bit) & 1 for b in data)
        if ones * 2 < len(data):
            key |= 1 << bit
    return key


def turbo_classes(data, key=0):
    """The pulse classes (0-3) for some bytes, msb pair first."""
    out = []
    for b in data:
        b ^= key
        out += [(b >> 6) & 3, (b >> 4) & 3, (b >> 2) & 3, b & 3]
    return out


def best_key(data):
    """Xor key that makes the block shortest: chosen per 2-bit position,
    so the most common pair at each position becomes the shortest pulse."""
    key = 0
    for sh in (6, 4, 2, 0):
        freq = [0, 0, 0, 0]
        for b in data:
            freq[(b >> sh) & 3] += 1
        best = min(range(4), key=lambda k: sum(freq[v] * (4 + 2 * (v ^ k)) for v in range(4)))
        key |= best << sh
    return key


def header_bytes(addr, data_len, key, flags, seq, prog):
    lo = data_len & 255
    hi = (data_len + 255) >> 8          # dec-to-zero form used by the core
    h = [addr & 255, addr >> 8, lo, hi, key, flags, seq & 255, prog & 255]
    c = HEADER_SEED
    for b in h:
        c ^= b
    return h + [c]


def block_check(data):
    """a block's check byte (src/core.asm, b_data): CHECK_SEED, and each
    byte and 1 more, summed"""
    return CHECK_SEED + len(data) + sum(data) & 255


def xor_all(data):
    c = 0
    for b in data:
        c ^= b
    return c

# ---------------------------------------------------------------- decoder model

class Decoder:
    """Model of the CIA-timer decoder in stage 1 and the core: each pulse
    gives timer b = 11 - floor(T / period), and the period comes from the
    pilot measurement with the same rounding the 6502 code does."""

    DTAB = [3, 3, 3, 2, 2, 1, 1, 0, 0, 0, 0, 0]

    CBASE = [3, 3, 3, 3, 3, 2, 2, 1, 1, 0, 0, 0, 0, 0]   # src/core.asm cbase

    def __init__(self):
        self.reset()

    def reset(self):
        self.period = H_DEF
        self.count = 0
        self.cal = False
        self.elapsed = 0
        self.gap = False

    core = False        # stage 1's pilot measure (the first block) or the core's
    gap = False         # a gap since the sync: no block the loader takes is good with one

    def tb(self, t):
        n = int(t // self.period)
        return TB_START - n if n <= TB_START else TB_START

    def find_sync(self, pulses, i):
        """Advance through a pilot to the sync pulse. Returns the index
        after the sync, or None at the end of the pulses."""
        self.reset()
        while i < len(pulses):
            t = pulses[i]
            i += 1
            x = self.tb(t)
            if x >= 7:
                if x >= TB_START:
                    self.reset()
                    continue
                self.count = (self.count + 1) & 255
                if self.core:               # 64 pulses from $ff7f, again and again
                    if self.count == CAL_START:
                        self.elapsed = 0
                    elif CAL_START < self.count <= CAL_START + CAL_LEN:
                        self.elapsed += t
                    if self.count == CAL_START + CAL_LEN:
                        e = min(self.elapsed, 0xff7f)
                        hi = 255 - ((0xff7f - e) >> 8)
                        self.period = hi
                        self.cal = True
                        self.count = CAL_START
                        self.elapsed = 0
                    continue
                if self.count == CAL_START:
                    self.elapsed = 0
                elif CAL_START < self.count <= CAL_END:
                    self.elapsed += t
                if self.count == CAL_END:
                    e = min(self.elapsed, 0xff7f)
                    self.period = 255 - ((0xff7f - int(e)) >> 8)
                    self.cal = True
                continue
            if x >= 3 or not self.cal:
                self.reset()
                continue
            return i
        return None

    def cls(self, t, m):
        # timer b run out (12 quanta or more: the tape stopped, or edges
        # lost); stage 1 takes a pulse of none (a glitch) for one as well
        n = int(t // self.period)
        if n > TB_START or n < 1 and not self.core:
            self.gap = True
        return self.CBASE[min(13, self.tb(t) + m - 2)]      # (m 5: a damaged header's)

    def read_bytes(self, pulses, i, n, m=4, prefix=False):
        out = []
        if not prefix:
            for _ in range(n):
                if i + 4 > len(pulses):
                    return out, i
                b = 0
                for _ in range(4):
                    b = (b << 2) | self.cls(pulses[i], m)
                    i += 1
                out.append(b)
            return out, i
        sr = 1                                  # bits over a marker, as the core
        while len(out) < n and i < len(pulses):
            k = self.cls(pulses[i], m)
            i += 1
            for bit in ([1], [0, 1], [0, 0, 1], [0, 0, 0])[k]:
                sr = (sr << 1) | bit
                if sr & 256:
                    out.append(sr & 255)
                    sr = 1
                    if len(out) == n:
                        break
        return out, i


def decode_turbo(pulses, start, s1_pages):
    """Decode the turbo part of a SlopLoad tape: the stage-1 block (core),
    then headered blocks. Returns a list of dicts: ok, the loader would
    take it (its check byte right, and no gap in it from its sync on: gap).
    A header with a gap in it, or one that says it has no bytes or less
    than none, is a damaged one, whatever its check says: listed with no
    data, and what comes after it is looked through for the next"""
    dec = Decoder()
    found = []
    i = dec.find_sync(pulses, start)
    if i is None:
        return found
    n = s1_pages * 256
    data, i = dec.read_bytes(pulses, i, n + 1)
    dec.core = True                     # every block after the core's
    found.append(dict(kind='core', addr=0x0400, data=bytes(data[:n]), gap=dec.gap,
                      ok=len(data) == n + 1 and xor_all(data[:n]) == data[n] and not dec.gap,
                      period=dec.period, pulse=i))
    while True:
        i = dec.find_sync(pulses, i)
        if i is None:
            break
        hdr, i = dec.read_bytes(pulses, i, 9)       # 2 bits a pulse, m = 4
        check = {HEADER_SEED: block_check, HEADER_SEED_XOR: xor_all}.get(xor_all(hdr[:9]))
        if len(hdr) < 9 or not check:
            continue
        m = 2 + ((hdr[5] >> 4) & 3)
        pfx = bool(hdr[5] & F_PREFIX)
        addr = hdr[0] | hdr[1] << 8
        hi = hdr[3] if hdr[2] == 0 else hdr[3] - 1
        ln = hi * 256 + hdr[2]
        raw = b''
        if ln > 0 and not dec.gap:
            raw, i = dec.read_bytes(pulses, i, ln + 2, m, pfx)   # pad, data, check
        raw = raw[1:]
        data = bytes(b ^ hdr[4] for b in raw[:max(0, ln)])
        ok = raw != b'' and len(raw) == ln + 1 and check(data) == raw[ln] and not dec.gap
        found.append(dict(kind='block', addr=addr, data=data, key=hdr[4], flags=hdr[5],
                          seq=hdr[6], prog=hdr[7], ok=ok, gap=dec.gap, period=dec.period, pulse=i,
                          m=m, prefix=pfx))
    return found
