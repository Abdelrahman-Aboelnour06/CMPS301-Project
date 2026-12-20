#!/usr/bin/env python3
"""Randomised co-simulation: RTL (tb_stress under GHDL) against verify/isa.py.

  python3 verify/stress.py [--seed S] [--batches N] [--irq] [--sweep] [--dynamic] [--dsp] [--rising]

Every batch is 8 random programs. Compared: R0-R7, SP, PC, CCR, OUT.PORT, all 4096 memory words,
the number of committed instructions, that the halted state is frozen and that
an interrupt while halted is ignored. With --irq, INTR.IN is pulsed at a random
cycle and the model takes the interrupt at the instruction boundary the RTL
chose; the pushed return address and the ISR's view are then checked exactly.
Programs contain wrong-path "poison" (HLT, RET, RTI, PUSH, STD, SWAP, INT,
CALL, flag writers) behind branches whose outcome is known."""
import argparse, os, random, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from isa import Cpu, Bad, enc

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CODE = range(0, 0x700)

def poison(g):
    R = g.randrange
    return g.choice([lambda: enc('HLT'), lambda: enc('RET'), lambda: enc('RTI'),
        lambda: enc('PUSH', rs1=R(8)), lambda: enc('POP', rd=R(8)), lambda: enc('INT', idx=R(2)),
        lambda: enc('STD', rs1=R(8), rs2=R(8), imm=R(65536)), lambda: enc('SWAP', rd=R(8), rs1=R(8)),
        lambda: enc('CALL', imm=0x600), lambda: enc('JMP', imm=0x608), lambda: enc('INC', rd=R(8)),
        lambda: enc('SETC'), lambda: enc('OUT', rs1=R(8)), lambda: enc('LDD', rd=R(8), rs1=R(8)),
        lambda: enc('JZ', imm=0x610), lambda: enc('JC', imm=0x610), lambda: enc('NOT', rd=R(8))])()

def program(g, transparent_isr):
    R = g.randrange; m = [0]*4096
    for a in range(0x700, 0x1000): m[a] = g.getrandbits(32)
    for a in range(0x600, 0x640): m[a] = poison(g)
    m[0] = 0x10; m[1] = 0x500; m[2] = 0x540; m[3] = 0x580
    code = []; base = 0x10
    here = lambda: base + len(code)
    few = [R(8) for _ in range(3)]                             # few registers -> many hazards
    reg = lambda: g.choice(few) if g.random() < .7 else R(8)
    subs = []
    def simple(no=()):
        while True:
            k = g.choices(['ADD','SUB','AND','CMP','IADD','INC','NOT','MOV','SWAP','SHL','SHR','LDM','LDD',
                           'STD','IN','OUT','SETC','NOP'], [3,3,2,2,3,2,2,2,5,3,3,3,6,4,1,1,1,1])[0]
            rd, a, b = reg(), reg(), reg()
            if k in ('LDD', 'STD'):
                # make an address register first most of the time
                if g.random() < .6:
                    p = reg()
                    if p in no: continue
                    code.append(enc('LDM', rd=p, imm=0x800 + R(0x300)))
                    if k == 'LDD':
                        if rd in no: continue
                        code.append(enc('LDD', rd=rd, rs1=p, imm=R(16) - 8)); return
                    code.append(enc('STD', rs1=a, rs2=p, imm=R(16) - 8)); return
                if k == 'STD': continue
            if rd in no and k not in ('CMP', 'OUT', 'SETC', 'NOP'): continue
            if k == 'SWAP' and a in no: continue
            imm = g.choice([0, 1, 31, 16, R(32)]) if k in ('SHL', 'SHR') else g.choice([0, 1, 0xFFFF, 0x8000, R(65536)])
            code.append(enc(k, rd, a, b, imm if k in ('SHL','SHR','IADD','LDM','LDD') else 0)); return
    def fwd(op):                                              # branch over a few words
        at = len(code); code.append(0)
        for _ in range(R(4)): simple(busy) if g.random() < .6 else code.append(enc('NOP'))
        code[at] = enc(op, imm=here())
    busy = ()
    def item(depth=0):
        nonlocal busy
        x = g.random()
        if x < .55: simple(busy)
        elif x < .70: fwd(g.choice(['JZ', 'JN', 'JC', 'JMP']))
        elif x < .76:                                         # surely taken, poison behind
            code.append(enc('SETC')); n = 1 + R(3)
            for _ in range(R(2)): code.append(enc('MOV', rd=0, rs1=0))
            code.append(enc('JC', imm=here() + 1 + n))
            for _ in range(n): code.append(poison(g))
        elif x < .82:                                         # surely not taken, target is poison
            r = reg()
            code.append(enc('CMP', rs1=r, rs2=r)); code.append(enc(g.choice(['JN', 'JC']), imm=0x600 + R(48)))
        elif x < .87:
            k = reg(); code.append(enc('PUSH', rs1=k))
            for _ in range(R(3)): simple(busy)
            t = reg()
            while t in busy: t = reg() if len(set(few) - set(busy)) else R(8)
            code.append(enc('POP', rd=t))
        elif x < .91: code.append(enc('INT', idx=R(2)))
        elif x < .95 and not depth: subs.append(len(code)); code.append(0)
        elif not depth:                                       # counted loop
            c = R(8); old = busy; busy = (c,)
            code.append(enc('LDM', rd=c, imm=1 + R(6))); top = here()
            for _ in range(1 + R(5)): item(1)
            code.append(enc('IADD', rd=c, rs1=c, imm=0xFFFF))
            if g.random() < .5:
                code.append(enc('JZ', imm=here() + 2)); code.append(enc('JMP', imm=top))
            else:                                             # bottom test, taken while c != 0
                code.append(enc('JC', imm=top + 0)) if g.random() < .0 else code.extend(
                    [enc('JZ', imm=here() + 3), enc('SETC'), enc('JC', imm=top)])
            busy = old
    for _ in range(10 + R(60)): item()
    code.append(enc('HLT'))
    for _ in range(4): code.append(poison(g))
    for at in subs:
        code[at] = enc('CALL', imm=here())
        for _ in range(1 + R(5)): simple()
        code.append(enc('RET'))
        if g.random() < .5: code.append(poison(g))
    if base + len(code) > 0x500: raise Bad('long')
    m[base:base + len(code)] = code
    for v in range(4):                                        # PC is 32 bits wide
        if g.random() < .4: m[v] |= g.getrandbits(20) << 12
    # handlers
    def isr(at, body):
        m[at:at + len(body)] = body
    isr(0x500, [enc('PUSH', rs1=5), enc('PUSH', rs1=6), enc('LDM', rd=6, imm=0x7F0), enc('LDD', rd=5, rs1=6),
                enc('INC', rd=5), enc('STD', rs1=5, rs2=6), enc('POP', rd=6), enc('POP', rd=5)] +
               [enc(g.choice(['SETC', 'NOP']))] + [enc('RTI')] + [poison(g) for _ in range(3)])
    isr(0x540, [enc('CMP', rs1=R(8), rs2=R(8)), enc('SETC'), enc('RTI'), poison(g), poison(g)])
    isr(0x580, [enc('INC', rd=R(8)) if g.random() < .5 else enc('NOP'), enc('RTI'), poison(g)])
    return m

def build(gh='ghdl'):
    f = ['cpu_pkg','control','imm_gen','forward_unit','hazard_unit','pc','data_mem','regfile','operand_mux',
         'rotator','alu','ccr','sp_unit','branch_check','branch_predictor','top']
    os.makedirs(ROOT + '/build/st', exist_ok=True)
    o = ['--std=08', '--workdir=build/st']
    subprocess.run([gh, '-a', *o, *['rtl/%s.vhd' % x for x in f], 'tb/tb_stress.vhd'], cwd=ROOT, check=True)

def simulate(prefix, n, args, gh='ghdl'):
    g = ['-gPREFIX=' + prefix, '-gNCORE=%d' % n, '-gDYNAMIC=%s' % str(args.dynamic).lower(),
         '-gDSP=%s' % str(args.dsp).lower(), '-gFALLING=%s' % str(not args.rising).lower()]
    r = subprocess.run([gh, '-r', '--std=08', '--workdir=build/st', 'tb_stress', *g,
                        '--ieee-asserts=disable-at-0', '--max-stack-alloc=0'], cwd=ROOT, capture_output=True, text=True)
    if r.returncode: sys.exit(r.stdout + r.stderr)

def read(path):
    d = {'IRQ': []}; L = open(path).read().split('\n'); i = 0
    while L[i] != 'MEM':
        k, v = L[i].split()
        if k == 'IRQ': d['IRQ'].append(int(v))
        else: d[k] = v
        i += 1
    d['MEM'] = [int(x, 16) for x in L[i + 1:i + 4097]]
    return d

def compare(m, inp, d, code=CODE):
    e = []
    if d['HALTED'] != '1': return ['did not halt']
    c = Cpu(m, inp, d['IRQ'], code).run(20000)
    chk = lambda n, a, b: e.append('%s rtl=%x model=%x' % (n, a, b)) if a != b else None
    for i in range(8): chk('R%d' % i, int(d['R%d' % i], 16), c.r[i])
    chk('SP', int(d['SP'], 16), c.sp); chk('PC', int(d['PC'], 16), c.pc); chk('OUT', int(d['OUT'], 16), c.out)
    chk('CCR', int(d['CCR'], 16), c.z | c.n << 1 | c.c << 2)
    chk('committed', int(d['COMMITTED']), c.count); chk('frozen', int(d['FROZEN']), 1)
    chk('irq left', len(c.irqs), 0)
    for a in range(4096): chk('M[%x]' % a, d['MEM'][a], c.m[a])
    return e[:8]

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--seed', type=int, default=1); p.add_argument('--batches', type=int, default=20)
    p.add_argument('--sweep', action='store_true', help='one program per batch, INTR.IN at every possible cycle')
    for f in ('irq', 'dynamic', 'dsp', 'rising', 'nobuild'): p.add_argument('--' + f, action='store_true')
    a = p.parse_args()
    if not a.nobuild: build()
    tag = 'build/st/s%d_%d_' % (a.seed, os.getpid()); n = 8; tot = ins = cyc = taken = miss = br = 0
    def run(progs, b):
        nonlocal tot, ins, cyc, taken, miss
        for k, (m, inp, q) in enumerate(progs):
            open(ROOT + '/%s%d.hex' % (tag, k), 'w').write('\n'.join('%08X' % w for w in m) + '\n')
            open(ROOT + '/%s%d.cfg' % (tag, k), 'w').write('%08X %d -1\n' % (inp, q))
        simulate(tag, len(progs), a); last = 0
        for k, (m, inp, q) in enumerate(progs):
            d = read(ROOT + '/%s%d.res' % (tag, k))
            try: e = compare(m, inp, d)
            except Bad as x: e = ['model: %s' % x]
            if e:
                print('FAIL seed %d batch %d prog %d irq %d:' % (a.seed, b, k, q), '; '.join(e)); print('files', tag, k)
                sys.exit(1)
            tot += 1; ins += int(d['COMMITTED']); cyc += int(d['CYCLES']); taken += len(d['IRQ']); miss += int(d['MISPREDICTS'])
            last = int(d['CYCLES']) if not d['IRQ'] else 0
        return last
    for b in range(a.batches):
        progs = []; s = 0
        while len(progs) < (1 if a.sweep else n):
            g = random.Random('%d/%d/%d/%d' % (a.seed, b, len(progs), s)); s += 1
            try:
                m = program(g, True); inp = g.getrandbits(32); c = Cpu(m, inp, (), CODE).run(120 if a.sweep else 1500)
            except Bad: continue
            progs.append((m, inp, g.randrange(1, int(c.count * 1.4) + 4) if a.irq else -1))
        if a.sweep:
            m, inp, _ = progs[0]; total = run([(m, inp, -1)], b)
            q = list(range(0, total + 5))
            for i in range(0, len(q), n): run([(m, inp, x) for x in q[i:i + n]], b)
        else: run(progs, b)
    for k in range(n):
        for x in ('hex', 'cfg', 'res'):
            if os.path.exists(ROOT + '/%s%d.%s' % (tag, k, x)): os.unlink(ROOT + '/%s%d.%s' % (tag, k, x))
    print('PASS %d programs, %d instructions, %d interrupts taken, %d mispredicts, CPI %.3f' % (tot, ins, taken, miss, cyc / ins))
if __name__ == '__main__': main()
