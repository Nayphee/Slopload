#!/usr/bin/env python3
"""SlopLoad's tapes as audio: for playing from a CD, an MP3 player or a
PC through a cassette adapter or an audio-to-datasette lead, and for
measuring what that does to the pulses.

    audio.py tape.tap out.wav [-rate 44100] [-invert]   the tape as a WAV
    audio.py tape.tap out.mp3 [-rate 44100] [-invert]   as an MP3 (320 kbit/s)
    audio.py in.wav|in.mp3 out.tap [-invert]            the pulses back

A sound made is read back before it is kept: with pulses lost in it (a
rate too low for them) nothing is written. Of a stereo recording both
channels are read, and the one kept that has more of a tape on it.
A silence longer than the 17 seconds a .tap's pulse can hold is made
that long, and said.

Synthesis: each pulse is one period of a square wave, low half first,
so the falling edge (the one the C64's cassette input counts) is at the
pulse's start. -invert swaps the halves, for a player or lead that
inverts (nothing loads, not even the KERNAL part, with the wrong one). The square is box-filtered: a sample an edge falls in
gets the average of the two levels over it, so an edge keeps its time
between samples through a DAC (at 44.1 kHz a sample is 22 cycles).

Reading: falling zero crossings with hysteresis (a Schmitt trigger, as
in the datasette), each placed between its two samples by linear
interpolation. A recording is read both ways up, and the way kept that
finds more of a tape's KERNAL blocks (said when it is the swapped one);
one with none in it, such as slopload.py -calibrate's tape, by which way
the two halves of its pulses go together. -invert reads it swapped
whatever is found. Compressed files (MP3 and the rest) are decoded with
GStreamer (gst-launch-1.0), and encoded with it too (encode_mp3).
"""
import collections
import math
import os
import subprocess
import sys
import tempfile
import wave
from array import array

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import taplib as T  # noqa: E402

RATE = 44100
MP3_BITRATE = 320               # (as slopload.py's)
MP3_RATES = (8000, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000)     # all an MP3 can have
TAP_LONGEST = 0xffffff          # cycles in a .tap's pulse at most (24 bits: 17 s)
LONG = 19705                    # a pulse this long (20 ms) or longer is a pause: silence in the sound
LONG_HALF = 256                 # ... between halves this long (cycles)


def sample_count(cycles, first, rate, lead_s=0.5):
    """Include both silences, the two half periods and the final samples.
    first: the first pulse, whose half opens the sound (and one as long
    ends it)"""
    return int((cycles + opening(first)) * (rate / T.PAL_HZ) + 2 * lead_s * rate) + 2


def opening(first):
    """the cycles of the two half periods round the tape: the first
    pulse's, or a short one's where the tape begins with a pause (half a
    pause at full level is no silence: the first edge moved)"""
    return 2 * LONG_HALF if first >= LONG else first


def synth(pulses, rate=RATE, amp=0.7, invert=False, lead_s=0.5):
    """16-bit samples (array 'h') for pulses in PAL cycles: silence, a
    half period high, the pulses, a closing falling edge and a half
    period low, silence. So every pulse has both its edges."""
    scale = rate / T.PAL_HZ
    a = int(32767 * amp) * (-1 if invert else 1)
    lead = lead_s * rate
    first = opening(pulses[0]) * scale / 2 if pulses else 0
    edges = [(lead, 1)]
    t = lead + first
    for p in pulses:
        half = p * scale / 2
        if p >= LONG:                   # a pause: its edge, a half as a short pulse's,
            q = LONG_HALF * scale       # silence, then high again for the next edge
            edges += [(t, -1), (t + q, 0), (t + 2 * half - q, 1)]
        else:
            edges += [(t, -1), (t + half, 1)]
        t += 2 * half
    edges += [(t, -1), (t + first, 0)]
    n = sample_count(sum(pulses), pulses[0] if pulses else 0, rate, lead_s)
    buf = array('h', bytes(2 * n))
    level = 0
    k = 0
    for x, new in edges:
        i = int(x)
        if i > k:
            buf[k:i] = array('h', [level * a]) * (i - k)
            k = i
        if i == k:
            f = x - i                   # the part of sample i before the edge
            buf[i] = round(a * (level * f + new * (1 - f)))
            k = i + 1
        level = new
    return buf


def write_wav(path, samples, rate=RATE):
    # (the file opened here, not by wave: a path it can't open is an OSError
    # and no more, where wave's own open leaves its object to complain as well)
    with open(path, 'wb') as f, wave.open(f, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(samples.tobytes())


def read_wav(path):
    """(rate, [each channel's samples]), 16-bit; a channel the same as
    one before it, sample for sample, is left out"""
    with wave.open(path, 'rb') as w:
        if w.getsampwidth() != 2:
            raise ValueError(f"{path}: only 16-bit WAVs")
        ch, rate = w.getnchannels(), w.getframerate()
        data = array('h', w.readframes(w.getnframes()))
    if sys.byteorder == 'big':
        data.byteswap()
    channels = []
    for i in range(ch):
        c = data[i::ch] if ch > 1 else data
        if c not in channels:
            channels.append(c)
    return rate, channels


def loudness(samples):
    """the mean of the samples' sizes: a tape is loud all the way through,
    where a click or two on an empty channel is as high and no louder"""
    return sum(map(abs, samples)) / max(1, len(samples))


def loudest(channels):
    """the first channel at least half as loud as the loudest"""
    if len(channels) == 1:
        return channels[0]
    loud = [loudness(c) for c in channels]
    return next(c for c, v in zip(channels, loud) if 2 * v >= max(loud))


def location(path):
    """a file for gst-launch-1.0, in quotes: it reads a backslash and a
    quote in a name as its own (a folder with one was never found)"""
    return 'location="' + path.replace('\\', '\\\\').replace('"', '\\"') + '"'


def gst(pipeline):
    r = subprocess.run(['gst-launch-1.0', '-q'] + pipeline, capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(f"gst-launch-1.0 failed: {r.stderr.strip() or r.stdout.strip()}")


def decode_to_wav(src, dst, rate=None):
    """any file GStreamer can play (MP3, OGG, FLAC, ...) to a 16-bit WAV of
    one channel or two (not two made one: a tape on one of them with
    something else on the other, or turned over on it, was spoilt)"""
    caps = 'audio/x-raw,format=S16LE,channels=[1,2]' + (f',rate={rate}' if rate else '')
    gst(['filesrc', location(src), '!', 'decodebin', '!', 'audioconvert', '!',
         'audioresample', '!', caps, '!', 'wavenc', '!', 'filesink', location(dst)])


def encode_mp3(src_wav, dst, bitrate=192, vbr_quality=None):
    """a WAV to MP3 with LAME: constant bitrate, or VBR at a quality 0-9"""
    enc = (['lamemp3enc', 'target=quality', f'quality={vbr_quality}'] if vbr_quality is not None
           else ['lamemp3enc', 'target=bitrate', f'bitrate={bitrate}', 'cbr=true'])
    gst(['filesrc', location(src_wav), '!', 'wavparse', '!', 'audioconvert', '!']
        + enc + ['!', 'filesink', location(dst)])


def mp3_rate(rate):
    """why an MP3 can't have this rate, or None"""
    if rate in MP3_RATES:
        return None
    return f"-rate {rate}: an MP3 has {', '.join(map(str, MP3_RATES[:-1]))} or {MP3_RATES[-1]} samples a second"


def mp3_bitrate(path):
    """the bitrate (kbit/s) of an MP3's first frame, from its header, or
    None. LAME takes the nearest the format has at the sound's rate: 64 at
    most at 8000 to 12000 samples a second, 160 to 24000, 320 above"""
    with open(path, 'rb') as f:
        d = f.read(65536)
    for i in range(len(d) - 3):
        if d[i] == 0xff and d[i + 1] & 0xe6 == 0xe2 and 0 < d[i + 2] >> 4 < 15 and d[i + 2] >> 2 & 3 < 3:
            table = ((32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320) if d[i + 1] >> 3 & 3 == 3
                     else (8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160))
            return table[(d[i + 2] >> 4) - 1]
    return None


def read_audio(path):
    """(rate, samples) from a WAV, or from anything else via GStreamer: its
    only channel, or its loudest (read_channels has them all)"""
    rate, channels = read_channels(path)
    return rate, loudest(channels)


def read_channels(path):
    """(rate, [each channel's samples]) from any sound file"""
    channels = None
    # a file with nothing in it isn't GStreamer's to ask: gst-launch-1.0
    # (1.24) says "Stream contains no data" and, one time in three on a
    # busy machine, doesn't end
    if os.path.isfile(path) and os.path.getsize(path) == 0:
        raise ValueError(f"{path}: no audio samples")
    if path.lower().endswith('.wav'):
        try:
            rate, channels = read_wav(path)
        except (ValueError, wave.Error, EOFError):      # (EOFError: a file too short to be a WAV)
            pass
    if channels is None:
        with tempfile.TemporaryDirectory() as d:
            w = os.path.join(d, 'decoded.wav')
            decode_to_wav(path, w)
            rate, channels = read_wav(w)
    if not channels or not channels[0]:
        raise ValueError(f"{path}: no audio samples")
    if rate <= 0:
        raise ValueError(f"{path}: invalid sample rate ({rate} Hz)")
    return rate, channels


def filtered(samples, rate, lowpass=None, highpass=None):
    """one-pole low- and high-pass filters (a player's output and an
    adapter's head), as floats"""
    x = [float(v) for v in samples]
    import math
    if lowpass:
        al = 1 - math.exp(-2 * math.pi * lowpass / rate)
        y = 0.0
        for i, v in enumerate(x):
            y += al * (v - y)
            x[i] = y
    if highpass:
        ah = math.exp(-2 * math.pi * highpass / rate)
        prev_in = prev_out = 0.0
        for i, v in enumerate(x):
            o = ah * (prev_out + v - prev_in)
            prev_in, prev_out = v, o
            x[i] = o
    return x


def level(samples):
    """the sound's peak, but for a click or two: the loudest of its blocks
    of 4,096 samples (a tenth of a second) after the few that are louder,
    a twentieth of them and ten at most. A weak recording with a loud click
    in it was all below the threshold the click set"""
    if isinstance(samples, array):
        view = memoryview(samples)
        peaks = [max(max(view[i:i + 4096]), -min(view[i:i + 4096])) for i in range(0, len(samples), 4096)]
    else:
        peaks = [max(max(samples[i:i + 4096]), -min(samples[i:i + 4096])) for i in range(0, len(samples), 4096)]
    peaks.sort(reverse=True)
    return (peaks[min(10, len(peaks) // 20)] or peaks[0]) if peaks else 0


def falling_edges(samples, rate, thr_frac=0.1, invert=False):
    """times (in samples) of falling zero crossings, with hysteresis of
    thr_frac of the sound's level either side of zero. invert: of the sound
    with its polarity swapped, that is its rising crossings, read from
    the samples as they are (a swapped copy of a tape side's sound is
    gigabytes as Python numbers: 1.0-rc16 made one to try both ways)"""
    thr = thr_frac * (level(samples) or 1)
    out = []
    armed = False
    last_pos = 0                    # last sample at or above zero (below: at or under it)
    if invert:
        for i, v in enumerate(samples):
            if v <= 0:
                last_pos = i
                if v < -thr:
                    armed = True
            elif armed and v > thr:
                j = last_pos
                a, b = samples[j], samples[j + 1]
                out.append(j + (a / (a - b) if a != b else 0.0))
                armed = False
        return out
    for i, v in enumerate(samples):
        if v >= 0:
            last_pos = i
            if v > thr:
                armed = True
        elif armed and v < -thr:
            j = last_pos            # crossing between j and j + 1
            a, b = samples[j], samples[j + 1]
            out.append(j + (a / (a - b) if a != b else 0.0))
            armed = False
    return out


def pulses_from_audio(samples, rate, thr_frac=0.1, invert=False):
    """PAL cycles between falling edges (invert: of the sound swapped)"""
    e = falling_edges(samples, rate, thr_frac, invert)
    k = T.PAL_HZ / rate
    return [(b - a) * k for a, b in zip(e, e[1:])]


def tape_bytes(pulses):
    """the bytes of a tape's files that read right: each KERNAL file's
    header and data (once, however many copies), the turbo blocks after it
    whose check holds, the level loader's files"""
    import slopload as S
    n = 0
    for f in S.tape_files(pulses, T.rom_decode(pulses)):
        n += len(f['header'] or b'') + len(f['data'] or b'')
        n += sum(len(b['data']) for b in f['blocks'] if b['ok'])
        n += sum(len(d) for _, _, d, ok, _ in f['levels'] if ok)
    return n


def cal_pulses(pulses):
    """the pulses of a calibration tape (slopload.py -calibrate) that read
    right: it has no KERNAL block to be known by"""
    import realtape as R
    want = R.CAL_MARKER + R.cal_symbols()
    good, _ = R.checked(pulses, R.find_sections(pulses), want)
    return sum(len(want) - errors for *_, errors in good)


def faults(pulses, window=2048):
    """pulses of a length the ones round them don't have (within a tenth
    of it, 4 at least in the 2,048 there): a dropout's, a click's. For two
    recordings of one tape, whatever kind it is"""
    n = 0
    for i in range(0, len(pulses), window):
        near = collections.Counter(int(math.log(max(1, p)) * 12) for p in pulses[i:i + window])
        n += sum(c for b, c in near.items() if near[b - 1] + c + near[b + 1] < 4)
    return n


def pulses_either(channels, rate, invert=None, score=None):
    """a recording's pulses in whole cycles (8 at least), and whether they
    were read with its polarity swapped. invert True or False: read that
    way. None: read both ways, and the one kept that has more to show for
    itself (score(pulses): the bytes in the KERNAL blocks found, or if
    there are none the pulses of a calibration tape's (cal_pulses), unless
    another is given); where neither has more, the way the halves of its
    pulses go together (taplib.turned). channels: read_channels'. Of more
    than one, the one is kept with more of a tape's files read right
    (tape_bytes: the KERNAL blocks alone chose a channel with holes in its
    turbo part, and left the whole one, 1.0-rc20; not where another score
    is given), then with more to show, then the one with least wrong with
    it (faults). Where none shows anything only one that is loud and has as
    many pulses as any counts (three clicks on an empty channel, loud as
    they were, were taken for the tape and the tape on the other left:
    1.0-rc19; and hum for a calibration tape recorded low beside it, which
    showed nothing here: 1.0-rc25)"""
    whole = tape_bytes if score is None and len(channels) > 1 else lambda p: 0
    if score is None:
        def score(p):
            n = sum(len(b) for _, _, b in T.rom_decode(p))
            return n, 0 if n else cal_pulses(p)
    k = T.PAL_HZ / rate
    cycles = lambda e: [max(8, round((b - a) * k)) for a, b in zip(e, e[1:])]

    def read(samples):
        """(what it shows, its pulses, swapped)"""
        if invert is not None:
            p = cycles(falling_edges(samples, rate, invert=bool(invert)))
            return score(p) if len(channels) > 1 else None, p, bool(invert)
        down, up = falling_edges(samples, rate), falling_edges(samples, rate, invert=True)
        normal, swapped = cycles(down), cycles(up)
        a, b = score(normal), score(swapped)
        turn = b > a
        if a == b and down and up:              # (its half-waves, from the first falling edge on)
            edges = sorted(down + up)[down[0] > up[0]:]
            turn = T.turned([(y - x) * k for x, y in zip(edges, edges[1:])])
        return (b, swapped, True) if turn else (a, normal, False)

    reads = [read(c) for c in channels]
    if len(reads) > 1:
        shown = [(whole(p), shows) for shows, p, _ in reads]
        best = [(loudness(c), r) for c, r, s in zip(channels, reads, shown) if s == max(shown)]
        loud = [r for v, r in best if 2 * v >= max(v for v, _ in best)]
        reads = [r for _, r in best] if any(w or (any(s) if isinstance(s, tuple) else s) for w, s in shown) else loud
        longest = max(len(p) for _, p, _ in reads)
        reads = [r for r in reads if 2 * len(r[1]) >= longest]
        # (as good as each other: a loud one, the first)
        reads.sort(key=lambda r: (faults(r[1]) + longest - len(r[1]), not any(r is x for x in loud)))
    return reads[0][1:]


def tape_to_audio_file(pulses, path, rate=RATE, invert=False):
    write_wav(path, synth(pulses, rate, invert=invert), rate)


def tool(argv):
    import fileguard as G
    try:
        o, files = G.arguments(argv[1:], ('invert',), ('rate',), 2, 2, "audio.py tape.tap out.wav, or"
                               " audio.py in.wav out.tap") if len(argv) > 1 else ({'h': True}, [])
    except G.Refused as ex:
        print(f"audio: {ex}", file=sys.stderr)
        return 1
    if 'h' in o:
        print(__doc__)
        return 0 if len(argv) > 1 else 1
    src, dst = files
    try:                                        # (whole: int() also reads 44_100, and digits of other scripts)
        rate = G.whole(o['rate']) if 'rate' in o else RATE
    except ValueError:
        print("audio: -rate needs a number (samples a second)", file=sys.stderr)
        return 1
    if not 8000 <= rate <= 192000:
        print("audio: -rate must be 8000 to 192000 samples a second", file=sys.stderr)
        return 1
    invert = 'invert' in o
    taps = src.lower().endswith('.tap')
    try:                                        # no such file, or one that can't be read: said in a line
        G.output(dst, [src])                    # (asked before the work: not over the file it reads)
        if taps and not dst.lower().endswith(('.wav', '.mp3')):
            raise ValueError(f"{dst}: a tape's sound is written as a .wav or an .mp3 (by its ending)")
        if not taps and not dst.lower().endswith('.tap'):
            raise ValueError(f"{dst}: a recording's pulses are written as a .tap")
        if not taps and 'rate' in o:
            raise ValueError("-rate goes with a .tap made into sound (a recording has its own)")
        if taps and dst.lower().endswith('.mp3') and mp3_rate(rate):
            raise ValueError(mp3_rate(rate))
        if taps:
            pulses = T.tap_either(src)
            if not pulses:
                raise ValueError(f"{src}: no pulses in it")
        else:
            r, s = read_channels(src)
    except (OSError, ValueError, G.Refused) as ex:
        print(f"audio: {G.said(ex)}", file=sys.stderr)
        return 1
    except RuntimeError as ex:
        print(f"audio: {src}: can't read it as sound ({ex})", file=sys.stderr)
        return 1
    try:
        if taps:
            print(sound_file(pulses, dst, rate, invert))
        else:
            # (-invert: the recording read with its polarity swapped; without
            # it both ways, as slopload.py -info reads one)
            p, swapped = pulses_either(s, r, True if invert else None)
            if not p:
                raise ValueError("no pulses detected in the recording")
            cut = sum(v > TAP_LONGEST for v in p)
            with G.saving(dst) as staged:
                T.tap_write(staged, [min(v, TAP_LONGEST) for v in p], hires=True)
            print(f"{dst}: {len(p)} pulses from {src} ({r} Hz)" + (", read with its polarity swapped" if swapped else ""))
            if cut:
                print(f"  {cut} silence{'s' if cut > 1 else ''} longer than a .tap's pulse can be: made"
                      f" {TAP_LONGEST / T.PAL_HZ:.0f} seconds")
    except G.Refused as ex:
        print(f"audio: {ex}", file=sys.stderr)
        return 1
    except (ValueError, RuntimeError) as ex:
        print(f"audio: {src}: {ex}", file=sys.stderr)
        return 1
    except OSError as ex:
        print(f"audio: {dst}: {ex.strerror or ex}", file=sys.stderr)
        return 1
    return 0


def sound_file(pulses, dst, rate, invert):
    """the pulses as dst, a .wav or an .mp3, read back before it is kept;
    what to say of it. ValueError: pulses are lost in it, and nothing is
    written"""
    import fileguard as G
    samples = synth(pulses, rate, invert=invert)
    how, made = '', None
    if dst.lower().endswith('.mp3'):
        with tempfile.TemporaryDirectory() as d:
            wav, mp3 = os.path.join(d, 'tape.wav'), os.path.join(d, 'tape.mp3')
            write_wav(wav, samples, rate)
            try:
                encode_mp3(wav, mp3, bitrate=MP3_BITRATE)
            except FileNotFoundError as ex:
                raise RuntimeError(f"an MP3 needs GStreamer with lamemp3enc ({ex.strerror}: {ex.filename})")
            how = f", MP3 {mp3_bitrate(mp3)} kbit/s"
            with open(mp3, 'rb') as f:
                made = f.read()
            _, samples_back = read_audio(mp3)
    else:
        samples_back = samples
    back = pulses_from_audio(samples_back, rate, invert=invert)
    if len(back) != len(pulses):
        raise ValueError(f"at {rate} samples a second {len(back)} of its {len(pulses)} pulses can be read back:"
                         f" nothing written (-rate {RATE} suits every speed)")
    if made is None:
        with G.saving(dst) as staged:
            write_wav(staged, samples, rate)
    else:
        G.write(dst, made)
    worst = max(abs(a - b) for a, b in zip(pulses, back))
    return f"{dst}: {rate} Hz{how}; read back, every pulse is there, moved {worst:.1f} cycles at most"


def main(argv):
    """the tool as one run: it writes over no file the run reads (fileguard.py)"""
    import fileguard as G
    with G.run():
        return tool(argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv))
