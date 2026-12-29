#!/usr/bin/env python3
"""A test tape for a real deck: one self-checking program mastered at
several speeds, one after another, each its own file "SPEED N".

    speedtest.py out.tap|out.wav [-speeds 3,5,7,9,11,13] [-show MODE|all]
                 [-module FILE] [-sid FILE|none] [-picture file.koa] [-kb 16]
                 [-precomp deck.json]

MODE is what shows while loading (slopload.py -show): module (the demo
Flappy-Load, build/modules/flappy.lm, unless -module gives another .lm),
none (screen off), picture, picmusic (pictures/slopload.koa unless
-picture gives another), music. The module and the music shows play the
demo tune music/build/enigma.sid unless -sid gives another (none: the
module without music). -show all
makes one tape per mode, out-<mode>.tap, so each situation can be
measured on the deck; each file's name carries its mode
("SPEED 7 PIC+MUS").

Record it to a cassette (a TAPuino or an Ultimate writes the .tap; a PC
plays the .wav into the deck's record input), then on the C64 LOAD each
file in turn: LOAD alone takes the next one, LOAD"SPEED 7" a given one.
Each loads with Flappy-Load running (unless -show none) and, as soon as
it is in, starts by itself and checks its own bytes: PASS on a
green border, FAIL on a red one. A
"TAPE ERROR" on the game's status line is a fail for that speed too.
The fastest speed that passes every time, with some to spare, is the
one to master with for that deck and tape.
"""
import contextlib
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import taplib as T  # noqa: E402
import slopload as S  # noqa: E402
import fileguard as G  # noqa: E402


TAG = {'module': 'GAME', 'none': 'OFF', 'picture': 'PIC', 'picmusic': 'PIC+MUS', 'music': 'MUSIC'}


def make(out, show, speeds, opt, staged):
    """one tape: the test program at each speed, with show, made in
    staged. Returns the line that says what the tape holds, for when it
    is written: until then nothing is in out"""
    end = 0x0801 + opt['kb'] * 1024
    pulses, checks = [], []
    with tempfile.TemporaryDirectory() as d:
        prg = os.path.join(d, 'test.prg')
        subprocess.run([sys.executable, os.path.join(ROOT, 'tests', 'mktest.py'), prg, hex(end), '7'],
                       check=True, capture_output=True)
        for sp in speeds:
            args = [prg, os.path.join(d, f's{sp}.tap'), '-speed', str(sp),
                    '-filename', f'SPEED {sp} {TAG[show]}']
            args += ['-module', opt['picture']] if show in ('picture', 'picmusic') else ['-show', show]
            if show == 'module' and opt['module']:
                args += ['-module', opt['module']]
            if show in ('module', 'picmusic', 'music') and opt['sid'] != 'none':
                args += ['-sid', opt['sid']]
            if opt['precomp']:
                args += ['-precomp', opt['precomp'], '-hires']
            o, pos = S.parse_args(args)
            result = S.master(pos[0], pos[1], o, quiet=True)
            p = result['pulses']
            print(f"  SPEED {sp:2d} {TAG[show]:8s}: {sum(p) / T.PAL_HZ:5.1f} s")
            if pulses:                      # the trailer only at the tape's end
                pulses = pulses[:len(pulses) - S.TRAILER_PULSES]
            checks.append((len(pulses), result['name'], result['check']))
            pulses += p
    if out.lower().endswith(('.wav', '.mp3')):
        back = S.write_sound(staged, pulses, {})
        if len(back) != len(pulses):
            raise S.Fail(f"{out} read back with {len(back) - len(pulses):+d} edges")
        back = [max(8, round(v)) for v in back]
    else:
        # 8-cycle units, as every player and writer takes them; exact
        # counts only matter with -precomp
        T.tap_write(staged, pulses, hires=bool(opt['precomp']))
        back = T.tap_read(staged)
    # Check each complete recording after the final encode. Equal edge
    # counts alone do not guarantee that the loader or payload survived.
    for i, (start, name, check) in enumerate(checks):
        end = checks[i + 1][0] if i + 1 < len(checks) else len(back)
        S.check_recording(out, name, back[start:end], check)
    return (f"{out}: {len(speeds)} files, {sum(pulses) / T.PAL_HZ / 60:.1f} minutes,"
            f" a {opt['kb']} KB test program each, show {show}"
            + (f" ({os.path.basename(opt['module'])})" if show == 'module' and opt['module'] else ""))


@G.guarded
def main(argv):
    if not argv or argv[0] in ('-h', '-help', '--help'):
        print(__doc__)
        return 0 if argv else 1
    out = argv[0]
    opt = {'speeds': '3,5,7,9,11,13', 'show': 'module', 'kb': '16', 'precomp': None,
           'module': os.path.join(ROOT, 'build', 'modules', 'flappy.lm'),
           'sid': os.path.join(ROOT, 'music', 'build', 'enigma.sid'),
           'picture': os.path.join(ROOT, 'pictures', 'slopload.koa')}
    i = 1
    given = set()
    if out.startswith('-'):
        print("speedtest: the file to write comes first (speedtest.py out.tap [options])", file=sys.stderr)
        return 1
    while i < len(argv):
        k = argv[i].lstrip('-')
        if not argv[i].startswith('-') or k not in opt:
            print(f"speedtest: unknown option {argv[i]}", file=sys.stderr)
            return 1
        if i + 1 >= len(argv):
            print(f"speedtest: {argv[i]} needs a value", file=sys.stderr)
            return 1
        if k in given:
            print(f"speedtest: {argv[i]} is given twice", file=sys.stderr)
            return 1
        given.add(k)
        if not argv[i + 1].strip():             # (an empty one was taken for the usual tune, picture, profile)
            print(f"speedtest: {argv[i]} needs a value: an empty one was given", file=sys.stderr)
            return 1
        # (none in any case, as slopload.py takes it: NONE went on as a file's name, or left GAME on a tape without one)
        opt[k] = 'none' if argv[i + 1].strip().lower() == 'none' else argv[i + 1]
        i += 2
    import fileguard as G
    try:
        speeds = [G.whole(v) for v in opt['speeds'].split(',')]
    except ValueError:
        print(f"speedtest: -speeds wants numbers, as 3,5,7: not {opt['speeds']!r}", file=sys.stderr)
        return 1
    if opt['show'] not in TAG and opt['show'] != 'all':
        print("speedtest: -show needs module, none, picture, picmusic, music or all", file=sys.stderr)
        return 1
    try:
        opt['kb'] = G.whole(opt['kb'])
        if not 1 <= opt['kb'] <= (0xffff - 0x0801) // 1024:
            raise ValueError
    except ValueError:
        print("speedtest: -kb needs a whole number from 1 to 61", file=sys.stderr)
        return 1
    if opt['module'] == 'none':                 # (as -show none)
        if 'show' in given and opt['show'] != 'none':
            print(f"speedtest: -module none is -show none: not with -show {opt['show']}", file=sys.stderr)
            return 1
        opt['show'] = 'none'
    if opt['picture'] == 'none' and opt['show'] in ('picture', 'picmusic', 'all'):
        print(f"speedtest: -show {opt['show']} needs a picture (omit -picture for the demo one)", file=sys.stderr)
        return 1
    for k, users in (('module', ('module',)), ('picture', ('picture', 'picmusic')),
                     ('sid', ('module', 'picmusic', 'music'))):      # (a file named and never looked at)
        if k in given and opt[k] != 'none' and opt['show'] not in (*users, 'all'):
            print(f"speedtest: -{k} isn't used with -show {opt['show']}", file=sys.stderr)
            return 1
    shows = list(TAG) if opt['show'] == 'all' else [opt['show']]       # (every mode: a tape each)
    stem, ext = os.path.splitext(out)
    paths = [out if len(shows) == 1 else f"{stem}-{show}{ext}" for show in shows]
    inputs = [opt[k] for k in ('module', 'picture', 'sid', 'precomp') if opt[k] and opt[k] != 'none']
    lines = {}

    def told(path):
        """say a tape's line when it has been written, and only then (a
        run that is refused, or stops at a later tape, wrote none)"""
        def leave(kind, error, trace):
            if kind is None:
                print(lines[path])
        return leave

    try:
        G.outputs(paths, inputs)
        dests = [S.tape_destination(path, inputs) for path in paths]
        if opt['show'] in ('picmusic', 'music', 'all') and opt['sid'] == 'none':
            raise S.Fail(f"-show {opt['show']} needs a SID (omit -sid for the demo tune)")
        with contextlib.ExitStack() as batch:
            # Every tape is made before the first is written. The stack is
            # left last in, first out: entered in reverse, the tapes are
            # written in their order, each one's line after it.
            staged = {}
            for path, dest in reversed(list(zip(paths, dests))):
                batch.push(told(path))
                staged[path] = batch.enter_context(S.staged_output(path, dest))
            for path, show in zip(paths, shows):
                lines[path] = make(path, show, speeds, opt, staged[path])
            # Mastering can discover more inputs, such as a module's other parts.
            G.outputs(paths, inputs)
    except subprocess.CalledProcessError as ex:
        print(f"speedtest: test program generation failed (exit {ex.returncode})", file=sys.stderr)
        return 1
    except (G.Refused, S.Fail, OSError) as ex:
        print(f"speedtest: {G.said(ex)}", file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
