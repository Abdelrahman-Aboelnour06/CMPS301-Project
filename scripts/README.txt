Historical Python 3 models for reproducing the original audit (no dependencies).
They retain the old stack convention, and the cycle model predates SWAP by
renaming and the current IRQ drain logic. For verification of the current RTL,
run the VHDL testbenches using make all or questa_test_commands.txt.

  python3 run_tbs.py          # TB programs: RTL model vs ISA model vs TB expected values
  python3 fuzz.py 2000 0.05   # random differential test, 5% INTR.IN pulse rate
  python3 targeted.py         # BUG-001 / BUG-002 reproductions
  python3 trace.py            # load-use pipeline traces (distance 1..3)
The historical run_tbs.py loader uses an absolute path to programs/demo.mem.
Fix flags in Rtl(..., fix=...): 'starve' = BUG-001 fix, 'irqlatch2' = BUG-002 fix as in the patch.
