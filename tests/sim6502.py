#!/usr/bin/env python3
"""
sim6502.py — run an assembled routine in a minimal 6502 simulator.

For testing pure computation (sorts, maths, table lookups) — no VIC/SID/
CIA emulation, no interrupts, no timing. Executes until a RTS with the
stack back at its starting level, or BRK, or a cycle limit. Nothing else
is a return: a jump to $fffe, where that RTS goes, runs what is there.

Usage from Python:
    from sim6502 import Sim
    s = Sim()
    s.load(origin, data)          # bytes from asm6502.assemble
    s.mem[0xfb] = 5
    s.call(labels['multiply'], a=3, x=0, y=0)
    print(s.a, s.mem[0x00fc])

Usage from shell:
    python3 tests/sim6502.py prog.asm entry_label [--set addr=val ...] [--show addr[:len] ...]
"""
import sys, argparse, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.append(os.path.join(os.path.dirname(sys.path[0]), 'tools'))       # (asm6502.py is there)
from asm6502 import OPS, ILLEGAL, assemble

# opcode -> (mnemonic, mode)
DECODE = {}
for m, modes in list(OPS.items()) + [(k, v) for k, v in ILLEGAL.items() if k not in ('axs', 'asr')]:
    for mode, op in modes.items():
        DECODE[op] = (m, mode)
# the one-byte no-ops a 6510 passes over (a program's 65816 test uses $3a,
# which a 65816 takes for dec a)
for op in (0x1a, 0x3a, 0x5a, 0x7a, 0xda, 0xfa):
    DECODE.setdefault(op, ('nop', 'imp'))
# ... the two- and three-byte ones (as $80 and $0c), and the two that do
# what $0b and $e9 do
for op in (0x04, 0x14, 0x34, 0x44, 0x54, 0x64, 0x74, 0xd4, 0xf4, 0x82, 0x89, 0xc2, 0xe2):
    DECODE.setdefault(op, ('dop', 'imp'))
for op in (0x1c, 0x3c, 0x5c, 0x7c, 0xdc, 0xfc):
    DECODE.setdefault(op, ('top', 'abx'))
DECODE[0x0c] = ('top', 'abs')           # (they read their operand and drop it: in the I/O a read counts)
DECODE.setdefault(0x2b, ('anc', 'imm'))
DECODE.setdefault(0xeb, ('sbc', 'imm'))

class Sim:
    sp0 = 0xff                   # the stack pointer before a call's JSR

    def __init__(self):
        self.mem = bytearray(65536)
        self.a = self.x = self.y = 0
        self.sp = 0xff
        self.pc = 0
        self.n = self.v = self.d = self.i = self.z = self.c = 0
        self.cycles = 0
        self.read_hook = None        # fn(addr) -> byte or None; lets tests model I/O reads
        self.hook_from = 0xd000      # (the hook sees reads from here up: lower it to model ROMs)
        self.write_hook = None       # fn(addr, value): called on every store to $d000-$dfff

    def load(self, origin, data):
        self.mem[origin:origin+len(data)] = data

    # ---- flags / stack helpers
    def setsp(self, v):
        self.sp = v
    def setnz(self, v):
        v &= 0xff; self.z = int(v == 0); self.n = int(v >> 7); return v
    def push(self, v):
        self.mem[0x100 + self.sp] = v & 0xff; self.sp = (self.sp - 1) & 0xff
    def pull(self):
        self.sp = (self.sp + 1) & 0xff; return self.mem[0x100 + self.sp]
    def flags(self):
        return (self.n << 7) | (self.v << 6) | 0x20 | (self.d << 3) | (self.i << 2) | (self.z << 1) | self.c
    def setflags(self, p):
        self.n = p >> 7 & 1; self.v = p >> 6 & 1; self.d = p >> 3 & 1
        self.i = p >> 2 & 1; self.z = p >> 1 & 1; self.c = p & 1

    def _wh(self, a, v):
        if self.write_hook and 0xd000 <= a < 0xe000: self.write_hook(a, v)

    def adc(self, v):
        r = self.a + v + self.c
        if self.d:
            # decimal mode as the NMOS 6502 does it: z the binary sum's, n and
            # v from before the high digit's correction
            lo = (self.a & 15) + (v & 15) + self.c
            if lo > 9: lo = ((lo + 6) & 15) + 16
            t = (self.a & 0xf0) + (v & 0xf0) + lo
            self.z = int(r & 0xff == 0)
            self.n = t >> 7 & 1
            self.v = int((~(self.a ^ v) & (self.a ^ t) & 0x80) != 0)
            if t >= 0xa0: t += 0x60
            self.c = int(t > 255)
            self.a = t & 0xff; return
        self.v = int((~(self.a ^ v) & (self.a ^ r) & 0x80) != 0)
        self.c = int(r > 255)
        self.a = self.setnz(r)

    def sbc(self, v):
        if self.d:
            # (every flag the binary one's)
            lo = (self.a & 15) - (v & 15) - (1 - self.c)
            if lo < 0: lo = ((lo - 6) & 15) - 16
            t = (self.a & 0xf0) - (v & 0xf0) + lo
            if t < 0: t -= 0x60
            self.d = 0
            self.adc(v ^ 0xff)
            self.d = 1
            self.a = t & 0xff; return
        self.adc(v ^ 0xff)

    def cmp_(self, r, v):
        d = r - v; self.c = int(d >= 0); self.setnz(d)

    def step(self):
        op = self.mem[self.pc]
        run = RUN[op]
        if run is None:
            self.pc = (self.pc + 1) & 0xffff
            raise RuntimeError(f"illegal opcode ${op:02x} at ${self.pc-1:04x}")
        run(self)

    def irq(self, addr, limit=2_000_000):
        """Enter an interrupt handler: push a return frame the way the CPU does
        (PC then flags) so the handler's RTI returns to the $fffe sentinel."""
        self.sp = 0xff
        self.push(0xff); self.push(0xfe); self.push(self.flags())
        self.pc = addr
        self._until(0x40, 0xff, limit)

    def _until(self, op, sp, limit):
        """run until an op (RTS, RTI) comes back to $fffe, the stack pointer
        at sp again (a JMP there, or an RTS too many, is no return: it was
        taken for one, and a tune that jumped into nowhere passed)"""
        start = self.cycles
        last = None
        while self.cycles - start < limit:
            pc = self.pc
            if pc == 0xfffe and self.sp == sp and last is not None and self.mem[last] == op: return
            last = pc
            try: self.step()
            except StopIteration: return
        raise RuntimeError("cycle limit")

    def enter(self, addr, a=0, x=0, y=0):
        """as after a JSR to addr, the registers set"""
        self.a, self.x, self.y = a, x, y
        self.sp = self.sp0
        self.push(0xff); self.push(0xfd)     # fake return to $fffe
        self.pc = addr

    def call(self, addr, a=0, x=0, y=0, limit=2_000_000):
        """JSR to addr with registers set; return when the matching RTS pops."""
        self.enter(addr, a, x, y)
        self._until(0x60, self.sp0, limit)


# ---- one function an opcode, written out here: a tune is tried for minutes
# of play calls, and deciding what an instruction is each time it ran took
# most of that. Each does what the instruction does in the order it does it:
# the address (pc past its bytes), the read (once: hooks may model
# clear-on-read), the store, then _wh told of it.
_EA = {
    'imm': 'a = PC1\ns.pc = a + 1',
    'zp':  'p = PC1\ns.pc = p + 1\na = m[p]',
    'zpx': 'p = PC1\ns.pc = p + 1\na = (m[p] + s.x) & 0xff',
    'zpy': 'p = PC1\ns.pc = p + 1\na = (m[p] + s.y) & 0xff',
    'abs': 'p = PC1\ns.pc = p + 2\na = m[p] | m[(p + 1) & 0xffff] << 8',
    'abx': 'p = PC1\ns.pc = p + 2\na = ((m[p] | m[(p + 1) & 0xffff] << 8) + s.x) & 0xffff',
    'aby': 'p = PC1\ns.pc = p + 2\na = ((m[p] | m[(p + 1) & 0xffff] << 8) + s.y) & 0xffff',
    'izx': 'p = PC1\ns.pc = p + 1\nz = (m[p] + s.x) & 0xff\na = m[z] | m[(z + 1) & 0xff] << 8',
    'izy': 'p = PC1\ns.pc = p + 1\nz = m[p]\na = ((m[z] | m[(z + 1) & 0xff] << 8) + s.y) & 0xffff',
    # (jmp (vector): the high byte from the same page, the 6502's bug)
    'ind': 'p = PC1\ns.pc = p + 2\nq = m[p] | m[(p + 1) & 0xffff] << 8\n'
           'a = m[q] | m[(q & 0xff00) | ((q + 1) & 0xff)] << 8',
    'rel': 'p = PC1\ns.pc = p + 1',
}
_READ = """v = None
if s.read_hook and a >= s.hook_from:
    v = s.read_hook(a)
if v is None:
    v = m[a]"""
_NZ = 's.z = int(R == 0)\ns.n = R >> 7'
_WH = '\ns._wh(a, R)'


def _nz(r):
    return _NZ.replace('R', r)


def _body(mn, mode):
    """an instruction's work, its address in a (none for imp and acc)"""
    rd, wr = _READ + '\n', _WH
    regs = dict(a='a', x='x', y='y')
    if mn in ('lda', 'ldx', 'ldy'):
        return f"{rd}s.{mn[2]} = v\n{_nz('v')}"
    if mn in ('sta', 'stx', 'sty'):
        return f"m[a] = v = s.{mn[2]}{wr.replace('R', 'v')}"
    if mn in ('tax', 'tay', 'txa', 'tya', 'tsx'):
        src = 'sp' if mn == 'tsx' else mn[1]
        return f"s.{regs[mn[2]]} = v = s.{src}\n{_nz('v')}"
    if mn in ('inx', 'iny', 'dex', 'dey'):
        return f"s.{mn[2]} = v = (s.{mn[2]} {'+' if mn[0] == 'i' else '-'} 1) & 0xff\n{_nz('v')}"
    if mn in ('inc', 'dec'):
        return f"m[a] = v = (m[a] {'+' if mn == 'inc' else '-'} 1) & 0xff\n{_nz('v')}{wr.replace('R', 'v')}"
    if mn in ('and', 'ora', 'eor'):
        return f"{rd}s.a = v = s.a {dict(ora='|', eor='^').get(mn, '&')} v\n{_nz('v')}"
    if mn in ('cmp', 'cpx', 'cpy'):
        return f"{rd}d = s.{dict(cmp='a', cpx='x', cpy='y')[mn]} - v\ns.c = int(d >= 0)\nd &= 0xff\n{_nz('d')}"
    if mn in ('adc', 'sbc'):
        return f"{rd}s.{mn}(v)"
    if mn == 'bit':
        return f"{rd}s.z = int((s.a & v) == 0)\ns.n = v >> 7\ns.v = v >> 6 & 1"
    if mn in ('asl', 'lsr', 'rol', 'ror'):
        get = 'v = s.a\n' if mode == 'acc' else 'v = m[a]\n'
        work = dict(asl='c = v >> 7\nv = (v << 1) & 0xff', lsr='c = v & 1\nv >>= 1',
                    rol='c = v >> 7\nv = ((v << 1) | s.c) & 0xff', ror='c = v & 1\nv = (v >> 1) | (s.c << 7)')[mn]
        return f"{get}{work}\ns.c = c\n{_nz('v')}\n" + ('s.a = v' if mode == 'acc' else 'm[a] = v' + wr.replace('R', 'v'))
    if mn in _BRANCH:
        return f"if {_BRANCH[mn]}:\n    off = m[p]\n    s.pc = (s.pc + (off - 256 if off > 127 else off)) & 0xffff"
    if mn == 'sei':
        return "s.setflags(s.flags() | 4)"      # (as plp and rti: one place sees i set,
    if mn == 'sed':
        return "s.setflags(s.flags() | 8)"      # ... and d)
    if mn in _FLAG:
        return f"s.{_FLAG[mn][0]} = {_FLAG[mn][1]}"
    return {
        'txs': 's.setsp(s.x)',
        'pha': 's.push(s.a)',
        'pla': f"s.a = v = s.pull()\n{_nz('v')}",
        'php': 's.push(s.flags() | 0x10)',
        'plp': 's.setflags(s.pull())',
        'jmp': 's.pc = a',
        'jsr': 'r = (s.pc - 1) & 0xffff\ns.push(r >> 8)\ns.push(r & 0xff)\ns.pc = a',
        'rts': 'lo = s.pull()\ns.pc = (s.pull() << 8 | lo) + 1 & 0xffff',
        'rti': 's.setflags(s.pull())\nlo = s.pull()\ns.pc = s.pull() << 8 | lo',
        'brk': "raise StopIteration('brk')",
        'nop': 'pass',
        'dop': 's.pc = (s.pc + 1) & 0xffff',
        'top': rd,
        # ---- illegal opcodes (the stable ones)
        'lax': f"{rd}s.a = s.x = v\n{_nz('v')}",
        'sax': f"m[a] = v = s.a & s.x{wr.replace('R', 'v')}",       # (each store told: sidstrip's lists)
        'sbx': f"{rd}d = (s.a & s.x) - v\ns.c = int(d >= 0)\ns.x = d = d & 0xff\n{_nz('d')}",
        'dcp': f"m[a] = v = (m[a] - 1) & 0xff{wr.replace('R', 'v')}\ns.cmp_(s.a, m[a])",
        'isc': f"m[a] = v = (m[a] + 1) & 0xff{wr.replace('R', 'v')}\ns.sbc(m[a])",
        'slo': f"v = m[a]\ns.c = v >> 7\nm[a] = v = (v << 1) & 0xff{wr.replace('R', 'v')}\ns.a = s.setnz(s.a | m[a])",
        'rla': f"v = m[a]\nc = v >> 7\nm[a] = v = ((v << 1) | s.c) & 0xff{wr.replace('R', 'v')}\ns.c = c\n"
               "s.a = s.setnz(s.a & m[a])",
        'sre': f"v = m[a]\ns.c = v & 1\nm[a] = v = v >> 1{wr.replace('R', 'v')}\ns.a = s.setnz(s.a ^ m[a])",
        'rra': f"v = m[a]\nc = v & 1\nm[a] = v = (v >> 1) | (s.c << 7){wr.replace('R', 'v')}\ns.c = c\ns.adc(m[a])",
        'anc': f"{rd}s.a = v = s.a & v\n{_nz('v')}\ns.c = s.n",
        'alr': f"{rd}v &= s.a\ns.c = v & 1\ns.a = v = v >> 1\n{_nz('v')}",
        'arr': f"{rd}v = ((s.a & v) >> 1) | (s.c << 7)\ns.a = v\n{_nz('v')}\n"
               "s.c = (v >> 6) & 1\ns.v = ((v >> 6) ^ (v >> 5)) & 1",
    }[mn]


_BRANCH = dict(bcc='not s.c', bcs='s.c', beq='s.z', bne='not s.z', bmi='s.n', bpl='not s.n', bvc='not s.v', bvs='s.v')
_FLAG = dict(clc='c0', sec='c1', cld='d0', cli='i0', clv='v0')


def _runs():
    out = [None] * 256
    for op, (mn, mode) in DECODE.items():
        skip = mode in ('imp', 'acc') or mn == 'dop'
        head = 's.pc = PC1' if skip else _EA[mode]
        text = 'm = s.mem\ns.cycles += 1\n' + head + '\n' + _body(mn, mode)
        text = text.replace('PC1', '(s.pc + 1) & 0xffff')
        names = {}
        exec(f"def {mn}_{op:02x}(s):\n" + '\n'.join('    ' + ln for ln in text.split('\n')), names)
        out[op] = names[f'{mn}_{op:02x}']
    return out


RUN = _runs()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('source'); ap.add_argument('entry')
    ap.add_argument('--set', action='append', default=[], help='addr=val (hex ok), or label=val')
    ap.add_argument('--show', action='append', default=[], help='addr or addr:len or label:len')
    ap.add_argument('--a', type=lambda s: int(s, 0), default=0)
    ap.add_argument('--x', type=lambda s: int(s, 0), default=0)
    ap.add_argument('--y', type=lambda s: int(s, 0), default=0)
    args = ap.parse_args()
    origin, data, labels, _ = assemble(open(args.source).read())
    s = Sim(); s.load(origin, data)
    def number(t):                              # ($ff, 0xff or 255)
        try:
            return int(t[1:], 16) if t.startswith('$') else int(t, 0)
        except ValueError:
            ap.error(f"{t}: not a label of {args.source}, or a number ($fb, 0xfb, 251)")
    def resolve(t): return labels[t] if t in labels else number(t)
    for kv in args.set:
        k, v = kv.split('='); s.mem[resolve(k)] = number(v) & 0xff
    s.call(resolve(args.entry), args.a, args.x, args.y)
    print(f"a={s.a:02x} x={s.x:02x} y={s.y:02x} flags n{s.n}v{s.v}z{s.z}c{s.c}  ({s.cycles} instructions)")
    for sh in args.show:
        t, _, ln = sh.partition(':'); addr = resolve(t); ln = int(ln or 1)
        print(f"{t}: " + ' '.join(f"{b:02x}" for b in s.mem[addr:addr+ln]))

if __name__ == '__main__':
    main()
