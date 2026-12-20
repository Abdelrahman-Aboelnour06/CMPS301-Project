# Instruction format

One 32-bit word per instruction.

| Bits | 31–25 | 24–22 | 21–19 | 18–16 | 15–0 |
|---|---|---|---|---|---|
| Field | opcode | destination | port A | port B | immediate |

| Instruction | Destination | Port A | Port B | Immediate |
|---|---|---|---|---|
| NOP, SETC, HLT, RET, RTI | 0 | 0 | 0 | 0 |
| NOT, INC | Rd | Rd | 0 | 0 |
| IN, POP | Rd | 0 | 0 | 0 |
| OUT, PUSH | 0 | Rs | 0 | 0 |
| MOV | Rd | Rs | 0 | 0 |
| SWAP Rd, Rs | Rd | Rs | Rd | 0 |
| ADD, SUB, AND Rd, Rs1, Rs2 | Rd | Rs1 | Rs2 | 0 |
| CMP Rs1, Rs2 | 0 | Rs1 | Rs2 | 0 |
| SHL, SHR Rd, n | Rd | Rd | 0 | n (0-31) |
| IADD Rd, Rs, imm | Rd | Rs | 0 | imm, sign-extended |
| LDM Rd, imm | Rd | 0 | 0 | imm, zero-extended |
| LDD Rd, off(Rs) | Rd | 0 | Rs | off |
| STD Rs1, off(Rs2) | 0 | Rs1 | Rs2 | off |
| JMP, JZ, JN, JC, CALL t | 0 | 0 | 0 | t, zero-extended |
| INT i | 0 | 0 | 0 | 2 + i, the vector address |

Unused fields are 0. The all-zero word is NOP.

## Opcodes

| Instruction | Opcode | Hex |
|---|---|---|
| NOP | 0000000 | 00 |
| NOT | 0101110 | 2E |
| INC | 0100111 | 27 |
| OUT | 1000100 | 44 |
| IN | 0010010 | 12 |
| SETC | 0000011 | 03 |
| HLT | 0100000 | 20 |
| MOV | 0000100 | 04 |
| SWAP | 0000101 | 05 |
| ADD | 0110110 | 36 |
| SUB | 0110111 | 37 |
| AND | 0011110 | 1E |
| CMP | 0111111 | 3F |
| SHR | 0000110 | 06 |
| SHL | 0000111 | 07 |
| IADD | 0100110 | 26 |
| PUSH | 0001100 | 0C |
| POP | 1010010 | 52 |
| LDM | 0010011 | 13 |
| LDD | 1000010 | 42 |
| STD | 0010100 | 14 |
| JMP | 0101010 | 2A |
| JZ | 0011010 | 1A |
| JN | 0001011 | 0B |
| JC | 0011011 | 1B |
| CALL | 0001000 | 08 |
| RET | 1110010 | 72 |
| RTI | 1110011 | 73 |
| INT | 1001000 | 48 |

Other opcodes are undefined: their effect is not specified and the assembler never produces them.

## Why this format

The earlier format had a 6-bit opcode and fields in assembly order. Two things cost hardware:

1. **Operand address muxes.** INC R1 had to read port A from the destination field, and LDD read port B from the first source field. Now the assembler writes each register number into the field of the port that reads it, so the fields go straight to the ports. INT carries the address of its vector, so it fetches like a jump.
2. **The decoder.** The opcode-to-control functions needed up to 6 inputs. The index bit of INT is no longer needed, which makes room for a 7th opcode bit, and the 29 codes were chosen by simulated annealing (`verify/isa_opt/search.c`) to minimise the decoder.

| Inputs per control function | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| Before | 2 | 1 | 3 | 6 | 10 | 5 |
| Now | 6 | 13 | 2 | 3 | 3 | 0 |

Is it optimal? Not proven: there are far too many assignments to check them all. Six independent searches ended within 4 % of each other in decoder cost and within 2 ALMs after synthesis, so a much better 7-bit code is unlikely. Area proxy: 374 to 361 logic ALMs (about 12 fewer). The Quartus value has to be measured.

The assembler is still one line to one word. It does not insert, remove or reorder instructions, and cycle counts are unchanged. **Programs assembled with the old assembler do not run on this version** and must be assembled again.
