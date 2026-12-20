# Questa / ModelSim: compile the RTL as VHDL-93 and the testbenches as
# VHDL-2008.  Usage (from the repository root):
#     vsim -c -do scripts/questa_compile.do
#     vsim -c -do "do scripts/questa_compile.do; do scripts/questa_run.do tb_alu"
if {[file exists work]} { vdel -lib work -all }
vlib work
vmap work work

set rtl {cpu_pkg control imm_gen forward_unit hazard_unit pc data_mem regfile
         operand_mux rotator alu ccr sp_unit branch_check branch_predictor top}
foreach f $rtl { vcom -93 -work work rtl/$f.vhd }

set tbs {tb_pkg tb_alu tb_control tb_operand tb_pc tb_sp_unit tb_ccr tb_branch
         tb_regfile tb_data_mem tb_top tb_hazards tb_system}
foreach f $tbs { vcom -2008 -work work tb/$f.vhd }
