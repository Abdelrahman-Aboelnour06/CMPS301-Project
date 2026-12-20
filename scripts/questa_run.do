# Run one testbench in Questa with a debug waveform.
#   vsim -do "do scripts/questa_compile.do; do scripts/questa_run.do tb_top"
# (For the discussion use scripts/ta_wave.do, which shows the main signals only.)
if {$argc > 0} { set tb $1 } else { set tb tb_top }
vsim -t ps work.$tb
if {$tb eq "tb_top" || $tb eq "tb_system"} {
    add wave -radix hex /$tb/clk /$tb/reset /$tb/intr_in /$tb/halted
    add wave -radix hex /$tb/dut/pc_out /$tb/dut/sp_out /$tb/dut/ccr_out /$tb/dut/out_port
    add wave -radix hex /$tb/dut/R_values
    add wave -radix hex -group fetch  /$tb/dut/fetch_addr /$tb/dut/inc /$tb/dut/ir /$tb/dut/d_valid /$tb/dut/d_vector
    add wave -radix hex -group hazard /$tb/dut/hold /$tb/dut/flush /$tb/dut/predict /$tb/dut/mispredict /$tb/dut/inject
    add wave -radix hex -group x1     /$tb/dut/op_a /$tb/dut/op_b /$tb/dut/alu_y
} else {
    add wave -r /$tb/*
}
run -all
