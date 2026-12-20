#!/usr/bin/env python3
"""Run every TA program (correctness T01-T07 and CPI C01-C03) in Questa, all at once.

  python scripts/ta_waves.py                 one Questa window per test, with waves (default)
  python scripts/ta_waves.py --batch         no windows: run all in parallel, print a PASS/FAIL table
  python scripts/ta_waves.py --only T06 C02  only these tests (name prefix)
  python scripts/ta_waves.py --ta-dir "TA test"  folder with "Correctness Test Cases" and "CPI Test Cases"
  python scripts/ta_waves.py --questa C:/questasim64_2021.1/win64   folder with vsim/vlog (or have it on PATH)

What it does, per test:
  1. assembles the .asm with Assembler/asm.c (built with gcc into the work folder),
  2. writes a .golden file from the "Expected final state" comment in the .asm
     (R0..R7, SP, flags, the last OUT.PORT value, and the Memory = M[..] words),
  3. compiles the RTL once (the file list is read from scripts/questa_compile.do),
  4. starts one vsim on tb_system with the TA's setup (IN.PORT, the one-cycle
     INTR.IN pulse of T06, the halt / interrupt / reset sequence of T07).
Everything is written to %TEMP%/cmps301_ta (no spaces in the path, the repo is not touched).
Each test folder there has its transcript, the wave file (vsim.wlf) and the .mem.

Not checked: the whole OUT.PORT sequence (only the last value), and the CPI count in the
TA's way (use the printed halt cycle as a rough guide).
"""
import argparse, os, re, shutil, subprocess, sys, tempfile, glob, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace('\\', '/')
WORK = os.path.join(tempfile.gettempdir(), 'cmps301_ta').replace('\\', '/')

def find_tool(name, questa):
    cands = [os.path.join(questa, name)] if questa else []
    for c in cands:
        for ext in ('', '.exe'):
            if os.path.exists(c + ext):
                return c + ext
    p = shutil.which(name)
    if p:
        return p
    for d in glob.glob('C:/questasim*/win64') + glob.glob('C:/intelFPGA*/*/questa*/win64*') + glob.glob('C:/modeltech*/win64'):
        for ext in ('.exe', ''):
            if os.path.exists(os.path.join(d, name + ext)):
                return os.path.join(d, name + ext)
    sys.exit('cannot find %s: pass --questa <folder with vsim.exe> or add it to PATH' % name)

def parse_expected(asm_text):
    """Expected final state from the comment block at the top of a TA program."""
    exp = {'R': None, 'SP': None, 'FL': None, 'OUT': [], 'MEM': [], 'IN': None}
    for line in asm_text.splitlines():
        t = line.strip().lstrip('#').strip()
        m = re.match(r'R0\.\.R7\s*=\s*(.*)', t)
        if m: exp['R'] = m.group(1).split()
        m = re.match(r'Z N C\s*=\s*(\d) (\d) (\d)\s+SP\s*=\s*([0-9A-Fa-f]+)', t)
        if m:
            z, n, c = int(m.group(1)), int(m.group(2)), int(m.group(3))
            exp['FL'] = z + 2 * n + 4 * c
            exp['SP'] = m.group(4)
        m = re.match(r'OUT\.PORT sequence\s*=\s*(.*)', t)
        if m: exp['OUT'] = [x.strip() for x in m.group(1).split(',')]
        m = re.match(r'Memory\s*=\s*(.*)', t)
        if m: exp['MEM'] = re.findall(r'M\[([0-9A-Fa-f]+)\]=([0-9A-Fa-f]+)', m.group(1))
        m = re.match(r'Setup: IN\.PORT = ([0-9A-Fa-f]+)', t)
        if m: exp['IN'] = m.group(1)
    return exp

def write_golden(path, exp):
    L = ['# golden from the TA comment block']
    for i, v in enumerate(exp['R'] or []):
        L.append('R%d %s' % (i, v))
    if exp['SP']: L.append('SP %s' % exp['SP'])
    if exp['FL'] is not None: L.append('CCR %X' % exp['FL'])
    if exp['OUT']: L.append('OUT %s' % exp['OUT'][-1])
    for a, v in exp['MEM']:
        L.append('M%s %s' % (a, v))
    open(path, 'w').write('\n'.join(L) + '\n')

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--ta-dir', default=os.path.join(ROOT, 'TA test'))
    ap.add_argument('--batch', action='store_true')
    ap.add_argument('--only', nargs='*', default=[])
    ap.add_argument('--questa', default=None)
    ap.add_argument('--no-compile', action='store_true', help='reuse the compiled library from the last run')
    a = ap.parse_args()

    vsim = find_tool('vsim', a.questa)
    vcom = find_tool('vcom', a.questa)
    vlib = find_tool('vlib', a.questa)
    vmap = find_tool('vmap', a.questa)
    os.makedirs(WORK, exist_ok=True)

    asms = sorted(glob.glob(os.path.join(a.ta_dir, '*', '*.asm')))
    if not asms:
        sys.exit('no .asm files under %s/*/' % a.ta_dir)
    if a.only:
        asms = [f for f in asms if any(os.path.basename(f).upper().startswith(o.upper()) for o in a.only)]

    # assembler
    asm_exe = os.path.join(WORK, 'asm.exe')
    if not os.path.exists(asm_exe) or os.path.getmtime(asm_exe) < os.path.getmtime(ROOT + '/Assembler/asm.c'):
        subprocess.run(['gcc', '-O1', '-o', asm_exe, ROOT + '/Assembler/asm.c'], check=True)

    # compile once
    lib = WORK + '/work'
    if not a.no_compile or not os.path.isdir(lib):
        shutil.rmtree(lib, ignore_errors=True)
        subprocess.run([vlib, lib], check=True, stdout=subprocess.DEVNULL)
        cdo = open(ROOT + '/scripts/questa_compile.do').read()
        rtl = re.search(r'set rtl \{(.*?)\}', cdo, re.S).group(1).split()
        for f in rtl:
            r = subprocess.run([vcom, '-93', '-work', lib, '%s/rtl/%s.vhd' % (ROOT, f)], capture_output=True, text=True)
            if r.returncode: sys.exit(r.stdout + r.stderr)
        for f in ('tb_pkg', 'tb_system'):
            r = subprocess.run([vcom, '-2008', '-work', lib, '%s/tb/%s.vhd' % (ROOT, f)], capture_output=True, text=True)
            if r.returncode: sys.exit(r.stdout + r.stderr)

    procs = []
    for f in asms:
        name = os.path.splitext(os.path.basename(f))[0]
        short = name.split('_')[0]
        d = '%s/%s' % (WORK, short)
        shutil.rmtree(d, ignore_errors=True)
        os.makedirs(d)
        text = open(f, encoding='utf-8', errors='replace').read()
        exp = parse_expected(text)
        in_val = exp['IN'] or '00000000'
        shutil.copy(f, d + '/%s.asm' % name)
        r = subprocess.run([asm_exe, name + '.asm', in_val], cwd=d, capture_output=True, text=True)
        if r.returncode:
            print('%s: ASSEMBLER FAILED\n%s%s' % (short, r.stdout, r.stderr)); continue
        write_golden(d + '/%s.golden' % name, exp)
        # the HLT the program ends on (success stop): last "HLT" line's address is not needed, run to halted
        subprocess.run([vmap, 'work', lib], cwd=d, check=True, capture_output=True)
        irq = 100 if short == 'T06' else -1
        t07 = 'true' if short == 'T07' else 'false'
        do = []
        do.append('vsim -t ps -voptargs=+acc -wlf vsim.wlf -gMEM_FILE=%s/%s.mem -gGOLDEN_FILE=%s/%s.golden '
                  '-gIN_VALUE=%s -gIRQ_CYCLE=%d -gHALT_IRQ_RESET=%s work.tb_system'
                  % (d, name, d, name, in_val, irq, t07))
        do.append('set NumericStdNoWarnings 1')
        do.append('add wave -noupdate -label "CLK"       /tb_system/dut/clk')
        do.append('add wave -noupdate -label "Reset"     /tb_system/dut/reset')
        do.append('add wave -noupdate -label "INTR.IN"   /tb_system/dut/intr_in')
        do.append('add wave -noupdate -radix hex -label "IN.PORT"  /tb_system/dut/in_port')
        do.append('add wave -noupdate -radix hex -label "OUT.PORT" /tb_system/dut/out_port')
        do.append('add wave -noupdate -radix hex -label "PC"       /tb_system/dut/current_pc')
        do.append('add wave -noupdate -radix hex -label "SP"       /tb_system/dut/stack_pointer_value')
        do.append('add wave -noupdate -radix bin -label "Flags (C N Z)" /tb_system/dut/ccr_val')
        do.append('add wave -noupdate -radix hex -label "R0-R7"    /tb_system/R_logical')
        do.append('add wave -noupdate -label "halted"   /tb_system/dut/halted')
        do.append('run -all')
        do.append('wave zoom full')
        if a.batch:
            do.append('quit -f')
        open(d + '/run.do', 'w').write('\n'.join(do) + '\n')
        cmd = [vsim, '-do', 'run.do'] if not a.batch else [vsim, '-c', '-do', 'run.do', '-l', 'transcript.txt']
        out = open(d + '/stdout.txt', 'w') if a.batch else None
        procs.append((short, name, d, subprocess.Popen(cmd, cwd=d, stdout=out, stderr=subprocess.STDOUT if out else None)))
        print('started %s' % name)

    if not a.batch:
        print('\n%d Questa windows started. Each has its own wave window; close them when done.' % len(procs))
        print('Files per test: %s/<Txx>/ (transcript, vsim.wlf, .mem, .golden)' % WORK)
        return

    t0 = time.time()
    for short, name, d, p in procs:
        try:
            p.wait(timeout=max(5, 280 - (time.time() - t0)))
        except subprocess.TimeoutExpired:
            p.kill()
    print('\n%-30s %-6s %s' % ('test', 'cycles', 'result'))
    bad = 0
    for short, name, d, p in procs:
        log = open(d + '/stdout.txt', errors='replace').read()
        m = re.search(r'halted after (\d+) cycles', log)
        passed = 'PASS tb_system' in log
        fails = re.findall(r'^(?:#\s*)?(?:\*\* )?(?:Error|FAIL|Failure)[^\n]*', log, re.M)
        res = 'PASS' if passed else 'FAIL'
        bad += 0 if passed else 1
        print('%-30s %-6s %s' % (name, m.group(1) if m else '-', res))
        if not passed:
            for line in [l for l in log.splitlines() if 'FAIL' in l or 'Error' in l or 'mismatch' in l.lower()][:6]:
                print('      ' + line.strip())
    print('\n%d of %d passed. Logs: %s/<Txx>/stdout.txt' % (len(procs) - bad, len(procs), WORK))
    sys.exit(1 if bad else 0)

if __name__ == '__main__':
    main()
