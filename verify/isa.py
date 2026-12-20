"""Independent instruction-level model of the CMPS 301 ISA (PDF + Q&A answers).
Deliberately written from the documents, not from the RTL or the assembler's
built-in emulator."""
M32 = 0xFFFFFFFF
NAMES = {0:'NOP',1:'NOT',2:'INC',4:'OUT',5:'IN',6:'SETC',7:'HLT',0x10:'MOV',0x11:'SWAP',
 0x12:'ADD',0x13:'SUB',0x14:'AND',0x15:'CMP',0x16:'SHR',0x17:'SHL',0x18:'IADD',0x20:'PUSH',
 0x21:'POP',0x22:'LDM',0x23:'LDD',0x24:'STD',0x30:'JMP',0x31:'JZ',0x32:'JN',0x33:'JC',
 0x34:'CALL',0x35:'RET',0x36:'RTI',0x37:'INT'}
OPS = {v: k for k, v in NAMES.items()}

def enc(op, rd=0, rs1=0, rs2=0, imm=0, idx=0):
    return OPS[op] << 26 | rd << 23 | rs1 << 20 | rs2 << 17 | idx << 16 | (imm & 0xFFFF)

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
        op = NAMES.get(w >> 26, 'NOP')
        rd, a, b = w >> 23 & 7, w >> 20 & 7, w >> 17 & 7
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
        elif op == 'INT':  s.push(pc1); s.shadow = (s.z, s.n, s.c); s.pc = s.m[2 + (w >> 16 & 1)]
        return True

    def run(s, limit):
        while s.step():
            if s.count > limit: raise Bad('too long')
        return s
