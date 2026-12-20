# bp_demo.s -- bonus demonstration: branch-heavy code whose conditional jumps
# are mostly NOT taken, which a static predict-taken machine gets wrong.
# Counts the values below 8 and the zero values in a 16-word table, 4 times.
.ORG 0
.WORD MAIN
.ORG 10
MAIN:   LDM R0, 4          # passes
        LDM R6, 0          # count of values < 8
        LDM R7, 0          # count of zeros
PASS:   LDM R1, 200        # pointer
        LDM R2, 10         # 16 words
        LDM R5, 8
LOOP:   LDD R3, 0(R1)
        IADD R3, R3, 0     # flags of the value
        JZ  ZERO           # rarely taken
        CMP R3, R5
        JC  SMALL          # rarely taken
NEXT:   INC R1
        IADD R2, R2, FFFF
        JZ  DONE           # taken once in 16
        JMP LOOP
ZERO:   INC R7
        JMP NEXT
SMALL:  INC R6
        JMP NEXT
DONE:   IADD R0, R0, FFFF
        JZ  FINISH
        JMP PASS
FINISH: OUT R6
        HLT
.ORG 200
10
20
0
33
44
5
66
77
88
99
7
0BB
0CC
0DD
0
0FF
