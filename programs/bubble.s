# bubble.s -- bubble sort of 8 unsigned words: LDD/STD, load-use, CMP + JC
.ORG 0
.WORD MAIN
.ORG 10
MAIN:   LDM R7, 7          # outer passes
OUTER:  LDM R1, 300
        MOV R6, R7
INNER:  LDD R2, 0(R1)
        LDD R3, 1(R1)
        CMP R3, R2         # C = 1 when R3 < R2: swap
        JC  DOSWAP
BACK:   INC R1
        IADD R6, R6, FFFF
        JZ  ENDIN
        JMP INNER
DOSWAP: SWAP R2, R3
        STD R2, 0(R1)
        STD R3, 1(R1)
        JMP BACK
ENDIN:  IADD R7, R7, FFFF
        JZ  DONE
        JMP OUTER
DONE:   LDM R1, 300
        LDD R0, 0(R1)
        LDD R4, 7(R1)
        OUT R4
        HLT
.ORG 300
90
12
0F0
3
45
44
0AB
1
