# Control signals per instruction (on-set, care-set): python3 constraints.py > t.h; gcc -O3 search.c -lm; ./a.out 7 <seed> 1500000
I="NOP NOT INC OUT IN SETC HLT MOV SWAP ADD SUB AND CMP SHR SHL IADD PUSH POP LDM LDD STD JMP JZ JN JC CALL RET RTI INT".split()
A=set(I); S=lambda s:set(s.split())
ua=S("NOT INC OUT MOV SWAP ADD SUB AND CMP SHR SHL IADD PUSH STD"); ub=S("ADD SUB AND CMP LDD STD")
fn=dict(NOT="1100",INC="0101",OUT="1010",IN="1010",SETC="0010",MOV="1010",SWAP="1010",ADD="0100",SUB="0111",AND="1000",CMP="0111",SHR="1000",SHL="1000",IADD="0100",PUSH="1010",LDM="0000",STD="1010",JZ="0000",JN="0000",JC="0000",CALL="0000",INT="0000")
F={}
F['use_a']=(ua,A); F['use_b']=(ub,A)
for n,s in dict(swap="SWAP",halt="HLT",ret="RET RTI",int="INT",redir="JMP CALL INT JZ JN JC",cond1="JN JC",cond0="JZ JC",zn_we="NOT INC ADD SUB AND CMP SHR SHL IADD",c_we="INC SETC ADD SUB CMP SHR SHL IADD",we="NOT INC IN MOV SWAP ADD SUB AND SHR SHL IADD POP LDM LDD",ld="POP LDD RET RTI",outp="OUT",dec="PUSH CALL INT",inc="POP RET RTI",rti="RTI").items(): F[n]=(S(s),A)
F['store']=({'STD'},A-S("PUSH CALL INT"))
F['link']=(S("CALL INT JZ JN JC"),S("CALL INT JZ JN JC INC SHR SHL IADD LDM LDD STD"))
F['is_in']=({'IN'},ua|{'IN'})
F['is_iadd']=({'IADD'},S("IADD LDM SHR SHL JZ JN JC"))
F['is_sh']=(S("SHR SHL"),ua|S("IN SETC LDM LDD STD JZ JN JC"))
F['right']=({'SHR'},S("SHR SHL"))
for b in range(4): F['fn%d'%(3-b)]=({i for i in fn if fn[i][b]=='1'},set(fn))
if __name__=='__main__':
    print('#define NI %d\n#define NF %d'%(len(I),len(F)))
    print('static const int F[NF][NI]={'+',\n'.join('{'+','.join('1' if i in on else '0' if i in care else '2' for i in I)+'}' for on,care in F.values())+'};')
    print('static const char*FN[NF]={'+','.join('"%s"'%f for f in F)+'};\nstatic const char*IN[NI]={'+','.join('"%s"'%i for i in I)+'};')
