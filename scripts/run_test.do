# run_test.do -- run one assembled TA program on our design in QuestaSim.
# Usage, from the repository root (after: vsim -c -do "do scripts/questa_compile.do; quit"
# and assembling the program with Assembler/asm.exe):
#
#   vsim -c -do "do scripts/run_test.do work/T01_alu_flags.mem 00000000 normal; quit"   (no window)
#   vsim    -do "do scripts/run_test.do work/T01_alu_flags.mem 00000000 normal"         (with waves)
#
# Arguments:  1 = .mem file   2 = value on IN.PORT (8 hex digits; T02 uses 12345678)
#             3 = normal | irq   (irq = T06: one INTR.IN pulse 100 cycles after reset)
#                 | halt         (T07: pulse INTR.IN after HLT, then reset and rerun)
# Clock period 10 ns. Cycle 0 = the first rising clock edge after reset is released.

set mem  $1
set inv  $2
set mode $3

vsim -t ps work.top
radix -hexadecimal

# Main signals only
add wave -position end sim:/top/clk sim:/top/reset sim:/top/intr_in
add wave -position end sim:/top/in_port sim:/top/out_port
add wave -position end sim:/top/current_pc sim:/top/stack_pointer_value sim:/top/ccr_val
add wave -position end -label r0 sim:/top/r_logical(0)
add wave -position end -label r1 sim:/top/r_logical(1)
add wave -position end -label r2 sim:/top/r_logical(2)
add wave -position end -label r3 sim:/top/r_logical(3)
add wave -position end -label r4 sim:/top/r_logical(4)
add wave -position end -label r5 sim:/top/r_logical(5)
add wave -position end -label r6 sim:/top/r_logical(6)
add wave -position end -label r7 sim:/top/r_logical(7)
add wave -position end sim:/top/halted

# Clock and inputs
force -freeze sim:/top/clk 0 0, 1 {5 ns} -r 10 ns
force sim:/top/intr_in 0 0
force sim:/top/in_port 16#$inv 0

# Load the memory image
mem load -infile $mem -format hex /top/u_mem/ram

# Reset, then release
force sim:/top/reset 1 0
run 30 ns
force sim:/top/reset 0 0

if {$mode == "irq"} {
  # T06: one-cycle INTR.IN pulse 100 cycles (1000 ns) after reset is released
  force sim:/top/intr_in 1 1000ns, 0 1010ns
}

# Run until the processor halts (HLT), then 100 ns more
when {sim:/top/halted == 1} {stop}
run 1 ms
if {$mode == "halt"} {
  # T07: INTR.IN pulse while halted, then reset and run again
  force sim:/top/intr_in 1 0, 0 10ns
  run 100 ns
  force sim:/top/reset 1 0
  run 30 ns
  force sim:/top/reset 0 0
  run 1 ms
}
run 100 ns
echo "finished at $now ps"
