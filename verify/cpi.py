#!/usr/bin/env python3
"""CPI comparison: original design, optimised static, optimised dynamic.

  python3 verify/cpi.py [--base COMMIT]

Counting rules (Q&A 46, 47, 53): cycles run from the first clock after reset
release to the clock in which the correct-path HLT is on the instruction-memory
port. SWAP is one instruction, NOPs and the HLT count, flushed instructions do
not. tb_system prints the clock n at which "halted" is seen; HLT was fetched at
n - 2 in all versions. Instruction counts come from the ISA model."""
import argparse, os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from isa import Cpu
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NEW = 'cpu_pkg control imm_gen forward_unit hazard_unit pc data_mem regfile operand_mux rotator alu ccr sp_unit branch_check branch_predictor top'.split()
OLD = 'cpu_pkg pc pc_mux data_mem if_d regfile control alu ccr addr_adder sp_unit branch_check forward_unit hazard_unit reset_fsm intr_fsm d_x1 x1_x2 x2_m m_w top'.split()
PROGS = [('test1', '0000ABCD'), ('test2', '00000300'), ('demo', '00000000'), ('bubble', '00000000'), ('calls', '00000000'), ('bp_demo', '00000000')]

def load(f):
    m = [0]*4096; a = 0
    for l in open(f):
        t = l.split('#')[0].split()
        if not t: continue
        if t[0][0] == '@': a = int(t[0][1:], 16); continue
        m[a] = int(t[0], 16); a += 1
    return m

def sh(*c): return subprocess.run(c, cwd=ROOT, capture_output=True, text=True)

def build(work, files):
    os.makedirs(ROOT + '/' + work, exist_ok=True)
    r = sh('ghdl', '-a', '--std=08', '--workdir=' + work, *files)
    if r.returncode: sys.exit(r.stderr)

def run(work, p, inp, *g, dir='programs'):
    r = sh('ghdl', '-r', '--std=08', '--workdir=' + work, 'tb_system', '-gMEM_FILE=%s/%s.mem' % (dir, p),
           '-gGOLDEN_FILE=programs/%s.golden' % p, '-gIN_VALUE=' + inp, '--ieee-asserts=disable-at-0', '--assert-level=error', *g)
    m = re.search(r'halted after (\d+)', r.stdout)
    return int(m.group(1)) - 2, 'PASS' in r.stdout

ap = argparse.ArgumentParser(); ap.add_argument('--base', default='73bff10')
# last commit whose program images use the original 6-bit-opcode encoding
ap.add_argument('--old-programs', default='6521eee'); a = ap.parse_args()
os.makedirs(ROOT + '/build/base/src', exist_ok=True); old = []
for f in ['rtl/%s.vhd' % x for x in OLD] + ['tb/tb_pkg.vhd', 'tb/tb_system.vhd']:
    r = sh('git', 'show', a.base + ':' + f); p = 'build/base/src/' + os.path.basename(f); old.append(p)
    open(ROOT + '/' + p, 'w').write(r.stdout)
build('build/base', old)
for p, _ in PROGS:
    open(ROOT + '/build/base/src/%s.mem' % p, 'w').write(sh('git', 'show', '%s:programs/%s.mem' % (a.old_programs, p)).stdout)
build('build/cpi', ['rtl/%s.vhd' % x for x in NEW] + ['tb/tb_pkg.vhd', 'tb/tb_system.vhd'])
print('%-9s %6s | %13s | %13s | %13s' % ('program', 'instr', 'original', 'static', 'dynamic'))
tot = [0]*4; ok = True
for p, inp in PROGS:
    n = Cpu(load(ROOT + '/programs/%s.mem' % p), int(inp, 16)).run(100000).count
    r = [run('build/base', p, inp, dir='build/base/src'), run('build/cpi', p, inp), run('build/cpi', p, inp, '-gDYNAMIC=true')]
    print('%-9s %6d | ' % (p, n) + ' | '.join('%5d  %.3f%s' % (c, c / n, '  ' if g else ' !') for c, g in r))
    ok &= all(g for _, g in r); tot = [tot[0] + n] + [t + c for t, (c, _) in zip(tot[1:], r)]
print('%-9s %6d | ' % ('total', tot[0]) + ' | '.join('%5d  %.3f  ' % (c, c / tot[0]) for c in tot[1:]))
print('all results match the golden files' if ok else 'MISMATCH (!)'); sys.exit(not ok)
