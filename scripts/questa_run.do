# Run one testbench in Questa with the standard waveform set.
#   vsim -do "do scripts/questa_compile.do; do scripts/questa_run.do tb_top"
if {$argc > 0} { set tb $1 } else { set tb tb_top }
vsim -t ps work.$tb
if {[string match "tb_top" $tb] || [string match "tb_system" $tb]} {
    add wave -radix hex /$tb/clk /$tb/reset /$tb/intr_in /$tb/halted
    add wave -radix hex /$tb/dut/current_pc /$tb/dut/stack_pointer_value /$tb/dut/ccr_val /$tb/dut/out_port
    add wave -radix hex /$tb/R_logical
    add wave -radix hex -group fetch  /$tb/dut/current_pc /$tb/dut/instruction_word /$tb/dut/if_d_reg.is_valid /$tb/dut/if_d_reg.is_interrupt_vector
    add wave -radix hex -group hazard /$tb/dut/stall /$tb/dut/mispredict /$tb/dut/d_redirect \
                                      /$tb/dut/decode_inject_irq
    add wave -radix hex -group fwd    /$tb/dut/forwarded_operand_a /$tb/dut/forwarded_operand_b
} else {
    add wave -r /$tb/*
}
run -all
