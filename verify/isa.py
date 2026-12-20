"""Independent instruction-level model of the CMPS 301 ISA (PDF + Q&A answers).
Deliberately written from the documents, not from the RTL or the assembler's
built-in emulator."""
M32 = 0xFFFFFFFF
NAMES = {0x00:'NOP', 0x2E:'NOT', 0x27:'INC', 0x44:'OUT', 0x12:'IN', 0x03:'SETC',
 0x20:'HLT', 0x04:'MOV', 0x05:'SWAP', 0x36:'ADD', 0x37:'SUB', 0x1E:'AND',
 0x3F:'CMP', 0x06:'SHR', 0x07:'SHL', 0x26:'IADD', 0x0C:'PUSH', 0x52:'POP',
 0x13:'LDM', 0x42:'LDD', 0x14:'STD', 0x2A:'JMP', 0x1A:'JZ', 0x0B:'JN',
 0x1B:'JC', 0x08:'CALL', 0x72:'RET', 0x73:'RTI', 0x48:'INT'}
OPS = {v: k for k, v in NAMES.items()}

def enc(op, rd=0, rs1=0, rs2=0, imm=0, idx=0):
    """[31:25] opcode  [24:22] destination  [21:19] port A  [18:16] port B  [15:0] immediate"""
    a, b = rs1, rs2
    if op in ('NOT', 'INC', 'SHL', 'SHR'): a = rd
    if op == 'LDD': a, b = 0, rs1
    if op == 'SWAP': b = rd
    if op == 'INT': imm = 2 + idx
    return OPS[op] << 25 | rd << 22 | a << 19 | b << 16 | (imm & 0xFFFF)

class Bad(Exception):
    pass

class Cpu:
    """irqs: instruction counts before which a hardware interrupt is taken.
    code: range(s) in which instructions may be executed and nothing stored."""
    def __init__(s, mem, inp=0, irqs=(), code=None):
        s.m = list(mem); s.r = [0]*8; s.sp = 0xFFF; s.z = s.n = s.c = 0
        s.shadow = (0, 0, 0); s.out = 0; s.pc = s.m[0]; s.inp = inp
        s.irqs = list(irqs); s.count = 0; s.code = code; s.branches = 0

    def push(s, v):
        a = s.sp & 0xFFF
        if s.code and a in s.code: raise Bad('push into code')
        s.m[a] = v; s.sp = (s.sp - 1) & M32

    def pop(s):
        s.sp = (s.sp + 1) & M32
        return s.m[s.sp & 0xFFF]

    def zn(s, v):
        v &= M32; s.z = int(v == 0); s.n = v >> 31
        return v

    def step(s):
        """Execute one instruction; returns False at HLT."""
        while s.irqs and s.irqs[0] == s.count:
            s.irqs.pop(0); s.push(s.pc); s.shadow = (s.z, s.n, s.c); s.pc = s.m[1]
        if s.code and (s.pc & 0xFFF) not in s.code: raise Bad('pc outside code %x' % s.pc)
        w = s.m[s.pc & 0xFFF]; pc1 = (s.pc + 1) & M32; s.count += 1
        op = NAMES.get(w >> 25, 'NOP')
        rd, a, b = w >> 22 & 7, w >> 19 & 7, w >> 16 & 7
        if op == 'LDD': a = b
        imm = w & 0xFFFF; sx = imm | 0xFFFF0000 if imm & 0x8000 else imm; sh = imm & 31
        r = s.r; s.pc = pc1
        if   op == 'HLT':  return False
        elif op == 'NOT':  r[rd] = s.zn(~r[rd])
        elif op == 'INC':  s.c = int(r[rd] == M32); r[rd] = s.zn(r[rd] + 1)
        elif op == 'OUT':  s.out = r[a]
        elif op == 'IN':   r[rd] = s.inp
        elif op == 'SETC': s.c = 1
        elif op == 'MOV':  r[rd] = r[a]
        elif op == 'SWAP': r[rd], r[a] = r[a], r[rd]
        elif op == 'ADD':  t = r[a] + r[b]; s.c = t >> 32; r[rd] = s.zn(t)
        elif op == 'IADD': t = r[a] + sx;   s.c = t >> 32; r[rd] = s.zn(t)
        elif op == 'SUB':  s.c = int(r[a] < r[b]); r[rd] = s.zn(r[a] - r[b])
        elif op == 'CMP':  s.c = int(r[a] < r[b]); s.zn(r[a] - r[b])
        elif op == 'AND':  r[rd] = s.zn(r[a] & r[b])
        elif op == 'SHR':
            if sh: s.c = r[rd] >> (sh - 1) & 1
            r[rd] = s.zn(r[rd] >> sh)
        elif op == 'SHL':
            if sh: s.c = r[rd] >> (32 - sh) & 1
            r[rd] = s.zn(r[rd] << sh)
        elif op == 'PUSH': s.push(r[a])
        elif op == 'POP':  r[rd] = s.pop()
        elif op == 'LDM':  r[rd] = imm
        elif op == 'LDD':  r[rd] = s.m[(r[a] + sx) & 0xFFF]
        elif op == 'STD':
            t = (r[b] + sx) & 0xFFF
            if s.code and t in s.code: raise Bad('store into code')
            s.m[t] = r[a]
        elif op == 'JMP':  s.pc = imm
        elif op == 'JZ':
            s.branches += 1
            if s.z: s.pc = imm; s.z = 0
        elif op == 'JN':
            s.branches += 1
            if s.n: s.pc = imm; s.n = 0
        elif op == 'JC':
            s.branches += 1
            if s.c: s.pc = imm; s.c = 0
        elif op == 'CALL': s.push(pc1); s.pc = imm
        elif op == 'RET':  s.pc = s.pop()
        elif op == 'RTI':  s.pc = s.pop(); s.z, s.n, s.c = s.shadow
        elif op == 'INT':  s.push(pc1); s.shadow = (s.z, s.n, s.c); s.pc = s.m[imm & 0xFFF]
        return True

    def run(s, limit):
        while s.step():
            if s.count > limit: raise Bad('too long')
        return s
