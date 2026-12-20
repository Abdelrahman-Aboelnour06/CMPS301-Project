# Compile everything and run every testbench and program, in both prediction
# modes. From the repository root:
#     vsim -c -do scripts/questa_all.do
# The transcript must contain one PASS line per run and no "CHECK FAILED".
do scripts/questa_compile.do
set NumericStdNoWarnings 1
proc one {args} { eval vsim -quiet -onfinish stop $args; run -all; quit -sim }
foreach t {tb_alu tb_control tb_operand tb_pc tb_sp_unit tb_ccr tb_branch tb_regfile tb_data_mem tb_top} { one work.$t }
one -gFALLING=false work.tb_top
foreach d {false true} {
    one -gDYNAMIC=$d work.tb_hazards
    foreach {p in irq} {demo 00000000 -1  test1 0000ABCD -1  test1 0000ABCD 25  test2 00000300 -1
                        poll2 00000000 30  isr_pulse 00000000 14
                        bubble 00000000 -1  calls 00000000 -1  bp_demo 00000000 -1} {
        one -gDYNAMIC=$d -gMEM_FILE=programs/$p.mem -gGOLDEN_FILE=programs/$p.golden -gIN_VALUE=$in -gIRQ_CYCLE=$irq work.tb_system
    }
}
quit -f
