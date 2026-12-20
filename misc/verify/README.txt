Verification tools kept from the bonus branch (bonus/dynamic-branch-prediction).
They are reference material and are NOT wired into this design's Makefile.

  isa.py        Python model of the instruction set: runs a program and gives the
                expected registers, SP, PC, flags, OUT.PORT and memory.
  stress.py     Random programs (with wrong-path "poison" behind branches and
                optional random interrupts) run on the VHDL and compared with isa.py.
  cpi.py        Cycles per instruction of the RTL on those programs.
  tb_stress.vhd The VHDL bench stress.py drives.

They were written against that branch's RTL (different module list and ports),
so stress.py and tb_stress.vhd need porting before they run on this design.
For random comparisons that work on this design see scripts/fuzz.py.
