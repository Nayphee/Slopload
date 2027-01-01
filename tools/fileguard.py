"""What the smaller PC tools ask of the files they are given, the same
in each (asm6502.py, audio.py, bastok.py, c64model.py, deckmodel.py,
inlay.py, petscii.py, picturelm.py, prglm.py, sidfile.py, sidreloc.py,
sidstrip.py, tmpsrc.py): a file that can't be read or written is said in
a line, of the name given, and a tool never writes over a file the same
run reads, nor over a file of SlopLoad's own.

    run()                   a tool's run: with run(): ... around its work
    output(path, inputs)    asked before the work: can path be written,
                            and is it none of the files the run reads,
                            and none of SlopLoad's own?
    own_as(target)          the file of SlopLoad's own that a file is
    read(path, text=False)  the file's bytes, or its text
    write(path, data)       the bytes into the file, whole or not at all
    saving(path)            the same for what a library writes: the name
                            to give it
    arguments(argv, ...)    the command line: options and files

and of the numbers they are given, the same in each tool too:

    whole(text)             an option's whole number as it is typed
    decimal(text)           one that may have a fraction: seconds

Each raises Refused with the line to print. A file that is there is
replaced when the new one is whole, from a folder beside it (up to
1.0-rc18 these tools wrote into it, and a full disk left part of one). A
write-protected file isn't replaced: output() says so before the work.
slopload.py has its own checks, which do more (output_destination,
staged_output, staged_sides: every side of a set or none).

The files a run reads: those the command line names (output()'s inputs,
asked before the work), and every file the run opens to read, whoever
opens it: a module's own program, a source another includes, a table of
the build's. A tool can't list those ahead (c64model.py's list in 1.0-rc9
missed four), so the run itself is watched: Python tells of each file
opened (sys.addaudithook), run() keeps the ones opened to read, with the
tools' own program files and VERSION, read before the run began, and an
open to write one of them is refused there and then, before anything is
written: output() asks at the start, the open of the file at the end,
when all the reading is done. Outside a run nothing is kept or refused
(a build or a test that calls a tool reads and writes as it likes), and
each thread's run is its own.

SlopLoad's own files: which files a run reads depends on what it is asked
to make (c64model.py reads src/abi.asm for a module with a tune and not
for a plain tape: 1.0-rc10 still made that tape in src/abi.asm when it
was named, and the next tool to read the source ended in a traceback).
So a run writes over none of the files a release holds, read or not:
MANIFEST.txt lists them in a release; the source tree a release is made
from has tools/release.py's list of what goes in one, and its tools and
tests besides. They are known by the file, as the files read are: a link
to one, or its second name, is that file. A file that is in SlopLoad's
folder and not SlopLoad's (a by-product in build/, a module of the
user's own) is written as asked. What makes SlopLoad's own files again
is the build (tools/build.py, tools/c64build.py), which is no run.
"""
import contextlib
import errno
import os
import shutil
import stat
import sys
import tempfile
import threading

import releasefiles

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WRITING = os.O_WRONLY | os.O_RDWR | os.O_APPEND | os.O_CREAT | os.O_TRUNC


class Refused(Exception):
    """why a file can't be read or written, said of the name given"""


class Overwrite(Refused, OSError):
    """an open to write a file the run reads, refused as the system would
    refuse it (an OSError: its strerror the reason, its filename the name
    given), and a Refused whose line says both"""
    def __str__(self):
        return f"{self.filename}: {self.strerror}"


def no_arguments(doc):
    """A build script's command line: it takes nothing. -h shows what it
    does (it built everything instead), anything else is refused"""
    a = sys.argv[1:]
    if not a:
        return
    if any(x.lower() in ('-h', '-help', '--help') for x in a):
        print(doc)
        sys.exit(0)
    print(f"{os.path.splitext(os.path.basename(sys.argv[0]))[0]}: {a[0]}: it takes no arguments", file=sys.stderr)
    sys.exit(1)


def said(ex):
    """an error in a line, the file it is about first: "x: Permission
    denied", where Python has "[Errno 13] Permission denied: 'x'"."""
    if isinstance(ex, OSError) and not isinstance(ex, Refused) and ex.strerror:
        name = os.fspath(ex.filename) if isinstance(ex.filename, (str, bytes, os.PathLike)) else None
        return ex.strerror if name is None else f"{os.fsdecode(name)}: {ex.strerror}"
    return str(ex)


def why(path, ex):
    return f"{path}: {ex.strerror or ex}"


# ---------------------------------------------------------------- a run, and the files it reads

_state = threading.local()          # .reads: {(device, inode): [names]} in a run, None outside one;
                                    # .wrote: the names of the files the run made (its own work)
_hooked = False


def _key(st):
    return st.st_dev, st.st_ino


def _keep(path):
    """path is read in this run (kept by the file, not the name: a link
    to it, or its second name, is that file)"""
    try:
        st = os.stat(path)
        if any(os.path.samestat(st, os.stat(own)) for own in _state.wrote if os.path.exists(own)):
            return                      # (what the run wrote itself, read back: no input)
    except (OSError, ValueError):
        return
    if stat.S_ISREG(st.st_mode):
        names = _state.reads.setdefault(_key(st), [])
        if path not in names:
            names.append(path)


def whole(text, hexes=False):
    """An option's whole number as people type one: the digits 0 to 9, a
    sign before them at most (hexes: or 0x and hex digits), blanks round
    it or not ("6, 14" in a list). ValueError for anything else. Python's
    own int() reads more than was typed for a number: 5_0 as 50, the
    digits of other scripts"""
    t = str(text).strip()
    body = t[1:] if t[:1] in ('+', '-') else t
    if body.isascii() and body.isdigit():
        return int(t)                   # (ValueError too: one of thousands of digits)
    if hexes and body[:2] in ('0x', '0X') and body[2:] and all(c in '0123456789abcdefABCDEF' for c in body[2:]):
        return int(t, 16)
    raise ValueError(f"not a whole number: {t[:40]!r}")


def decimal(text):
    """A number that may have a fraction, as typed: 12, 12.5, .5, a minus
    sign before it at most. ValueError for anything else (float() also
    reads 1e3, 5_0, inf and nan, and the digits of other scripts)"""
    t = str(text).strip()
    body = t[1:] if t[:1] == '-' else t
    whole_part, dot, fraction = body.partition('.')
    if (body.isascii() and (whole_part or fraction) and (whole_part.isdigit() or not whole_part)
            and (fraction.isdigit() or not fraction)):
        return float(t)
    raise ValueError(f"not a number: {t[:40]!r}")


def arguments(argv, flags=(), values=(), least=0, most=None, usage=''):
    """A small tool's command line, after its name: (options, files).
    options: each option given, without its dash: True, or its value for
    one of values; 'h' in it when -h, -help or --help asks for the help.
    Refused: an option there is not (a slip such as -frmaes was taken for
    a file's name, or passed over), one given twice, a value left out or
    empty, and fewer files than least or more than most"""
    given, files = {}, []
    rest = list(argv)
    if any(a.lower() in ('-h', '-help', '--help') for a in rest):
        return {'h': True}, []
    while rest:
        a = rest.pop(0)
        if not a.startswith('-') or a == '-':
            files.append(a)
            continue
        name = a[1:]
        if name not in flags and name not in values:
            raise Refused(f"unknown option {a}" + (f" ({usage})" if usage else ''))
        if name in given:
            raise Refused(f"{a} is given twice")
        if name in flags:
            given[name] = True
            continue
        if not rest or rest[0][:1] == '-' and rest[0][1:] in (*flags, *values):
            raise Refused(f"{a} needs a value")
        given[name] = rest.pop(0)
        if not given[name].strip():
            raise Refused(f"{a} needs a value: an empty one was given")
    if any(not f.strip() for f in files):
        raise Refused("an empty file name was given")
    if len(files) < least:
        raise Refused((f"needs {least} file{'s' if least > 1 else ''}, {len(files)} given")
                      + (f" ({usage})" if usage else ''))
    if most is not None and len(files) > most:
        raise Refused(f"{files[most]}: not expected after {files[most - 1] if most else 'the options'}"
                      + (f" ({usage})" if usage else ''))
    return given, files


def read_as(target):
    """the name this run read the file by (target: its os.stat), or None.
    Asked again of the name: a file that was read and is gone doesn't
    hand its number on to the next file made."""
    reads = getattr(_state, 'reads', None)
    for name in (reads or {}).get(_key(target), ()):
        try:
            if os.path.samestat(target, os.stat(name)):
                return name
        except OSError:
            continue
    return None


def shown(name):
    """a file of SlopLoad's own by its place in it, one below the current
    folder by its place there, another in full"""
    for base in (ROOT, os.getcwd()):
        try:
            if os.path.commonpath([base, name]) == base:
                return os.path.relpath(name, base).replace(os.sep, '/')
        except (OSError, ValueError):
            continue
    return name


# ---------------------------------------------------------------- SlopLoad's own files

_own = None                         # {(device, inode): its path}, found when first asked


def _own_names():
    """the names of SlopLoad's own files, from ROOT: the ones a release
    holds. A release lists them in its MANIFEST.txt (a checksum, two
    spaces, the name). The source tree has no such file: there
    tools/release.py says what goes in a release, and the tree's tools
    and tests are its own as well"""
    names = [name for _, name in releasefiles.files()]
    try:
        with open(os.path.join(ROOT, 'MANIFEST.txt'), encoding='utf-8', errors='replace') as f:
            names += [name for line in f for check, gap, name in [line.rstrip('\r\n').partition('  ')]
                     if len(check) == 64 and name]
        return names + ['MANIFEST.txt']
    except OSError:
        pass
    names.append('MANIFEST.txt')
    if not os.path.isfile(os.path.join(HERE, 'release.py')):
        return names
    for folder in ('tools', 'tests'):
        try:
            names += [f'{folder}/{f}' for f in sorted(os.listdir(os.path.join(ROOT, folder)))]
        except OSError:
            pass
    return names


def _own_files():
    global _own
    if _own is None:
        found = {}
        for name in _own_names():
            path = os.path.join(ROOT, *name.split('/'))
            try:
                st = os.stat(path)
            except (OSError, ValueError):
                continue                # (not there: nothing to write over)
            if stat.S_ISREG(st.st_mode):
                found.setdefault(_key(st), path)
        _own = found
    return _own


def own_as(target):
    """the file of SlopLoad's own that target (an os.stat) is, by its
    path, or None. Asked again of that path, as read_as() asks."""
    path = _own_files().get(_key(target))
    if path is not None:
        try:
            if os.path.samestat(target, os.stat(path)):
                return path
        except OSError:
            pass
    return None


def _hook(event, args):
    if event != 'open' or getattr(_state, 'reads', None) is None:
        return
    try:
        path, flags = args[0], args[2]
        if not isinstance(path, (str, bytes, os.PathLike)) or not isinstance(flags, int):
            return                      # (a descriptor, opened before)
        # Keep '..' until the filesystem has followed directory links.
        path = os.path.join(os.getcwd(), os.fsdecode(path))
        if not flags & WRITING:
            _keep(path)
            return
        try:
            there = os.stat(path)
        except OSError:
            there = None                # (a new file, or one the open itself will refuse)
        name = read_as(there) if there is not None else None
        mine = own_as(there) if there is not None and name is None else None
        # the run's own work from here on: a file it makes, or empties to
        # fill (asking whether a file can be written, as output() does,
        # is neither: what is in it may yet be read)
        made = flags & os.O_TRUNC or (there is None and flags & os.O_CREAT)
        if name is None and mine is None and made and path not in _state.wrote:
            _state.wrote.append(path)
    except (OSError, ValueError, TypeError, IndexError):
        return
    if name is not None:
        raise Overwrite(errno.EACCES, f"would overwrite {shown(name)}, a file this run reads", os.fspath(args[0]))
    if mine is not None:
        raise Overwrite(errno.EACCES, f"would overwrite {shown(mine)}, a file of SlopLoad's own", os.fspath(args[0]))


def printable():
    """from now on a character that the output can't show is written as an
    escape (\\u65e5): a file's name can have one, in a console or a file of
    another encoding, or a byte that is no character of any"""
    if getattr(sys.stdout, 'errors', None) in ('strict', 'surrogateescape') and hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(errors='backslashreplace')


@contextlib.contextmanager
def run():
    """A tool's run. The files it opens to read are kept, and an open to
    write one of them is refused (Overwrite), as is an open to write a
    file of SlopLoad's own. The tools' program files and VERSION were
    read before the run began: they are kept too."""
    global _hooked
    if getattr(_state, 'reads', None) is not None:      # (a run inside a run is that run)
        yield
        return
    printable()
    _own_files()                        # (found before the run is watched: finding them opens files)
    if not _hooked:
        sys.addaudithook(_hook)
        _hooked = True
    _state.reads, _state.wrote = {}, []
    try:
        for module in list(sys.modules.values()):
            source = getattr(module, '__file__', None)
            if isinstance(source, str):
                _keep(os.path.abspath(source))
        _keep(os.path.join(ROOT, 'VERSION'))
        yield
    finally:
        _state.reads, _state.wrote = None, []


def guarded(main):
    """main(...) as a run"""
    def run_main(*args, **kw):
        with run():
            return main(*args, **kw)
    run_main.__doc__ = main.__doc__
    return run_main


def read(path, text=False):
    """the file's bytes (text: its text, UTF-8, less the mark some editors
    put before it), or Refused"""
    try:
        with open(path, 'rb') as f:
            d = f.read()
    except OSError as ex:
        raise Refused(why(path, ex))
    if not text:
        return d
    try:                                # (line ends as a file opened as text gives them)
        return d.decode('utf-8-sig').replace('\r\n', '\n').replace('\r', '\n')
    except UnicodeDecodeError:
        raise Refused(f"{path}: not a text file (UTF-8)")


def unplaced(path):
    """Refused for the name of a new file (os.stat finds none) that leads
    nowhere: through a folder that isn't there and back out of it by ..
    (none/../tape.wav), in the name or in a link it follows. The system
    finds no file by such a name; os.path.realpath drops both parts and
    gives another file's, which was written over (1.0-rc19 and before)"""
    if not os.path.isdir(os.path.dirname(path) or os.curdir) or os.path.lexists(os.path.realpath(path)):
        raise Refused(f"{path}: {os.strerror(errno.ENOENT)}")


def output(path, inputs=()):
    """Asked before the work is done, and nothing is written: can path be
    written, and is it none of the files this run reads (inputs: the ones
    the command line names; and what the run has read so far), and none
    of SlopLoad's own? The file itself is asked, not its name: a link to
    an input, or an input's second name, is that input. Refused if not."""
    try:
        target = os.stat(path)
    except FileNotFoundError:
        target = None
    except OSError as ex:               # (a link to itself, a file where a folder should be)
        raise Refused(why(path, ex))
    if target is None:                  # a new file: its folder must be there, and take one
        unplaced(path)
        try:
            with tempfile.TemporaryFile(dir=os.path.dirname(os.path.realpath(path))):
                pass
        except OSError as ex:
            raise Refused(why(path, ex))
        return
    for source in inputs:
        if not source:
            continue
        try:
            same = os.path.samestat(target, os.stat(source))
        except OSError:
            continue                    # (what is wrong with an input is the tool's to say)
        if same:
            raise Refused(f"{path}: would overwrite input {source}")
    name = read_as(target)
    if name is not None:
        raise Refused(f"{path}: would overwrite {shown(name)}, a file this run reads")
    mine = own_as(target)
    if mine is not None:
        raise Refused(f"{path}: would overwrite {shown(mine)}, a file of SlopLoad's own")
    if stat.S_ISDIR(target.st_mode):
        raise Refused(f"{path}: is a folder")
    if stat.S_ISREG(target.st_mode):
        # asked of the system as a writer would ask (nothing is written):
        # the permission bits alone don't tell on every filesystem
        try:
            os.close(os.open(path, os.O_WRONLY))
        except PermissionError:
            raise Refused(f"{path}: is write-protected, and left as it is (allow writing to it, or give"
                          " another name)")
        except OSError as ex:
            raise Refused(why(path, ex))


def outputs(paths, inputs=()):
    """Check a whole batch, including aliases of another output."""
    names, identities = set(), set()
    for path in paths:
        output(path, inputs)
        name = os.path.normcase(os.path.realpath(path))
        try:
            key = _key(os.stat(path))
        except FileNotFoundError:
            key = None
        if name in names or key in identities:
            raise Refused(f"{path}: two outputs would overwrite the same file")
        names.add(name)
        if key is not None:
            identities.add(key)


@contextlib.contextmanager
def saving(path):
    """A file written whole or not at all: gives the name to write it
    under. Where a file is there already that is one in a folder beside
    it, which takes its place once it is finished (its permissions kept,
    a link to it still a link): a disk that filled left half a file where
    a good one had been. A new file is written under its own name, and
    what there is of it taken away if it fails. A device or a pipe is
    written into, as is a file in a folder that takes no new one. What
    goes wrong is Refused, said of the name given."""
    folder = None
    try:
        there = os.stat(path)           # (the name as given: realpath's may be another file's)
    except FileNotFoundError:
        there = None                    # (a new file)
        unplaced(path)
    except OSError:
        there = None                    # (the writing itself will refuse it)
    target = os.path.realpath(path)
    if there is not None and stat.S_ISREG(there.st_mode):
        name, mine = read_as(there), None       # (the open that would ask this is of another file)
        if getattr(_state, 'reads', None) is not None and name is None:
            mine = own_as(there)
        if name is not None:
            raise Overwrite(errno.EACCES, f"would overwrite {shown(name)}, a file this run reads", os.fspath(path))
        if mine is not None:
            raise Overwrite(errno.EACCES, f"would overwrite {shown(mine)}, a file of SlopLoad's own", os.fspath(path))
        try:
            os.close(os.open(target, os.O_WRONLY))      # (write-protected: not replaced behind its back)
            folder = tempfile.mkdtemp(dir=os.path.dirname(target))
        except PermissionError:
            folder = None               # (the open below says it, or a folder that takes no new file)
        except OSError as ex:
            raise Refused(why(path, ex))
    try:
        staged = os.path.join(folder, os.path.basename(path)) if folder else path
        try:
            yield staged
            if folder:
                os.chmod(staged, stat.S_IMODE(there.st_mode))
                os.replace(staged, target)
                if getattr(_state, 'reads', None) is not None and target not in _state.wrote:
                    _state.wrote.append(target)         # (the run's own work, read back or written again)
        except BaseException as ex:
            if there is None and os.path.isfile(path):
                os.unlink(target)
            if isinstance(ex, OSError) and not isinstance(ex, Refused):
                raise Refused(why(path, ex))
            raise
    finally:
        if folder:
            shutil.rmtree(folder, ignore_errors=True)


def write(path, data):
    """the bytes into the file, whole (saving() above), or Refused"""
    with saving(path) as staged, open(staged, 'wb') as f:
        f.write(data)
