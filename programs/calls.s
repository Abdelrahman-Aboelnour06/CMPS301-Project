# calls.s -- recursive sum 1..10 (CALL / RET / PUSH / POP) and INT 0 / RTI
.ORG 0
.WORD MAIN
.ORG 2
.WORD ISR0
.ORG 10
MAIN:   LDM R1, 0A
        LDM R2, 0
        CALL SUM
        OUT R2
        SETC
        INT 0
        JC  GOOD           # C restored by RTI
        LDM R2, 0BAD
GOOD:   HLT
SUM:    PUSH R1
        ADD R2, R2, R1
        IADD R1, R1, FFFF
        JZ  LEAF
        CALL SUM
LEAF:   POP R1
        RET
ISR0:   INC R5
        CMP R5, R5
        RTI
