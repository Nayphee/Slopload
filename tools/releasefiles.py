"""File inventory shared by the release builder and the installed tools.
It must also work without MANIFEST.txt or the source-only release builder.
"""
import glob
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PAPERS = ['VERSION', 'CHANGES.md', 'README.md', 'MODULES.md', 'LMFORMAT.md', 'LMGUIDE.md', 'DESIGN.md',
          'REALTEST.md']
TOOLS = ['slopload.py', 'taplib.py', 'realtape.py', 'sidfile.py', 'sidstrip.py', 'sidreloc.py', 'audio.py',
         'speedtest.py', 'petscii.py', 'picturelm.py', 'lmreloc.py', 'prglm.py', 'bastok.py', 'tmpsrc.py', 'c64docs.py',
         'build.py', 'asm6502.py', 'c64build.py', 'c64model.py', 'inlay.py', 'deckmodel.py', 'deckgen.py',
         'c64words.py', 'seamcheck.py',         # (seamcheck.py: README.md and REALTEST.md name it)
         'releasefiles.py', 'fileguard.py']                        # (what the smaller tools ask of their files: each imports it)
BUILT = ['core.bin', 'core.sym.json', 'core_stripes.bin', 'core_stripes.sym.json', 'core_flat.bin',
         'core_flat.sym.json', 'core_fx.bin', 'core_fx.sym.json', 'stage1.sym.json',
         'stage1_block.bin', 'stage1_header.bin', 'align.prg', 'align.sym.json', 'slopload64.prg', 'tapwriter.prg', 'petscii-lm.prg',
         'sid-slm.prg', 'picture-lm.prg', 'petscii-ed.prg', 'prg-lm.prg', 'notes.prg', 'deck-check.prg', 'pages-lm.prg', 'tapreader.prg', 'slopload.slm', 'slopload.slm.sha256', 'enigma.slm', 'enigma.slm.sha256',
         'ozgold.slm', 'ozgold.slm.sha256',
         'slopload64-tools.d64', 'slopload64-docs.d64', 'slopload64-assets.d64', 'slopload64.d81']
MODS = ['flappy', 'crossy', 'squeeze', 'rubble', 'bounce', 'chute', 'mix', 'template', 'ozgold', 'petscii', 'hello']
MUSIC = ['slopload.sid', 'enigma.sid', 'ozgold.sid']      # the demo tunes: files like any other
# binaries tools/build.py makes, compared with the release's when it is run there
def low_parts():
    """the modules with a second part (build/modules/<name>_low.prg: a
    module's .prg needs it beside it)"""
    return [g for g in MODS if os.path.exists(os.path.join(ROOT, 'build', 'modules', f'{g}_low.prg'))]


def matching(pattern):
    """the files of the project a pattern names, as paths in it, in order
    (glob's own root_dir is Python 3.10's: 3.8 will do here)"""
    return sorted(os.path.relpath(p, ROOT).replace(os.sep, '/')
                  for p in glob.glob(os.path.join(glob.escape(ROOT), *pattern.split('/'))))


def files():
    """(source, path in the release) for every file in it"""
    out = [(p, p) for p in PAPERS]
    out += [(f'tools/{t}', f'tools/{t}') for t in TOOLS]
    out += [('tests/mktest.py', 'tests/mktest.py'), ('tests/sim6502.py', 'tests/sim6502.py')]
    out += [(f'build/{b}', f'build/{b}') for b in BUILT]
    for g in MODS:
        for x in ('prg', 'lm', 'parts.json'):       # (a parts file only with a second part)
            if x != 'parts.json' or os.path.exists(os.path.join(ROOT, 'build', 'modules', f'{g}.{x}')):
                out.append((f'build/modules/{g}.{x}', f'build/modules/{g}.{x}'))
    for g in low_parts():                           # second parts (once a fixed list: Bounce-Load's
        out.append((f'build/modules/{g}_low.prg', f'build/modules/{g}_low.prg'))    # and Flappy-Load's were left out)
    out.append(('build/modules/show.prg', 'build/modules/show.prg'))    # (no .lm: the tools build it in)
    out += [(f'music/build/{m}', f'music/build/{m}') for m in MUSIC]
    out += [(p, p) for p in ('pictures/slopload.koa', 'pictures/mkslopload.py', 'pictures/cassette.spr',
                             'pictures/mkcassette.py')]
    for pat in ('src/*.asm', 'src/*.py', 'c64/*.asm', 'c64/*.bas'):
        out += [(p, p) for p in matching(pat)]
    for g in MODS + ['show']:
        for p in matching(f'modules/{g}/*'):
            if os.path.isfile(os.path.join(ROOT, p)) and not p.endswith(('.pyc', '.png')):
                out.append((p, p))
    return out
