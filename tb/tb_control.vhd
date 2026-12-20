-------------------------------------------------------------------------------
-- tb_control.vhd -- directed self-checking testbench for control.vhd
-- The 28 defined opcodes are decoded with valid = '1' and compared field-by-field (record equality) against an
-- independent expected table; valid = '0' must give CTRL_NOP; inject = '1'
-- must give the IRQ micro-op on ctrl while ctrl_raw stays the plain decode.
-- Also checks stage-packing helpers (to_dx1_ctrl, to_m_op, to_w_op, alu_updates_zn).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_control is
end entity tb_control;

architecture sim of tb_control is
  -- The decoder treats the 36 other opcodes as don't-cares (see control.vhd).
  function is_defined(i : natural) return boolean is
  begin
    case i is
      when 0 | 1 | 2 | 4 | 5 | 6 | 7 | 16 to 24 | 32 to 36 | 48 to 55 => return true;
      when others => return false;
    end case;
  end function;
  signal opcode   : opcode_t := (others => '0');
  signal valid    : std_logic := '0';
  signal inject   : std_logic := '0';
  signal ctrl_raw : ctrl_t;
  signal ctrl     : ctrl_t;
  signal dx1      : dx1_ctrl_t;

  constant C_REAL_NOP : ctrl_t := (
    is_real_instruction   => '1',
    alu_operation         => ALU_PASSA,
    reads_operand_a       => '0',
    reads_operand_b       => '0',
    read_port_1_uses_rdst => '0',
    mem_op                => MEM_NONE,
    wb_op                 => WB_NONE,
    flow_op               => FLOW_NONE);

  type exp_table_t is array (0 to 63) of ctrl_t;
  constant EXP : exp_table_t := (
    0  => C_REAL_NOP,
    1  => (is_real_instruction => '1', alu_operation => ALU_NOT,   reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '1', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    2  => (is_real_instruction => '1', alu_operation => ALU_INC,   reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '1', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    4  => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_OUT,  flow_op => FLOW_NONE),
    5  => (is_real_instruction => '1', alu_operation => ALU_IN,    reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    6  => (is_real_instruction => '1', alu_operation => ALU_SETC,  reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_NONE),
    7  => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_HLT),
    16 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    17 => C_REAL_NOP,
    18 => (is_real_instruction => '1', alu_operation => ALU_ADD,   reads_operand_a => '1', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    19 => (is_real_instruction => '1', alu_operation => ALU_SUB,   reads_operand_a => '1', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    20 => (is_real_instruction => '1', alu_operation => ALU_AND,   reads_operand_a => '1', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    21 => (is_real_instruction => '1', alu_operation => ALU_SUB,   reads_operand_a => '1', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_NONE),
    22 => (is_real_instruction => '1', alu_operation => ALU_SHR,   reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '1', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    23 => (is_real_instruction => '1', alu_operation => ALU_SHL,   reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '1', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    24 => (is_real_instruction => '1', alu_operation => ALU_ADD,   reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    32 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '1', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_PUSH, wb_op => WB_NONE, flow_op => FLOW_NONE),
    33 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_POP,  wb_op => WB_REG,  flow_op => FLOW_NONE),
    34 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_REG,  flow_op => FLOW_NONE),
    35 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_LDD,  wb_op => WB_REG,  flow_op => FLOW_NONE),
    36 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '1', reads_operand_b => '1', read_port_1_uses_rdst => '0', mem_op => MEM_STD,  wb_op => WB_NONE, flow_op => FLOW_NONE),
    48 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_JMP),
    49 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_JZ),
    50 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_JN),
    51 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_NONE, wb_op => WB_NONE, flow_op => FLOW_JC),
    52 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_PUSH, wb_op => WB_NONE, flow_op => FLOW_CALL),
    53 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_POP,  wb_op => WB_NONE, flow_op => FLOW_RET),
    54 => (is_real_instruction => '1', alu_operation => ALU_PASSA, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_POP,  wb_op => WB_NONE, flow_op => FLOW_RTI),
    55 => (is_real_instruction => '1', alu_operation => ALU_PASSB, reads_operand_a => '0', reads_operand_b => '0', read_port_1_uses_rdst => '0', mem_op => MEM_PUSH, wb_op => WB_NONE, flow_op => FLOW_INT),
    others => C_REAL_NOP);

  constant EXP_HW : ctrl_t := (
    is_real_instruction   => '1',
    alu_operation         => ALU_PASSB,
    reads_operand_a       => '0',
    reads_operand_b       => '0',
    read_port_1_uses_rdst => '0',
    mem_op                => MEM_PUSH,
    wb_op                 => WB_NONE,
    flow_op               => FLOW_HW);

begin
  dut : entity work.control
    port map (opcode => opcode, valid => valid, inject => inject,
              ctrl_raw => ctrl_raw, ctrl => ctrl, dx1 => dx1);

  stim : process
    variable errs : natural := 0;
  begin
    -- 1. plain decode of all 64 opcodes
    valid <= '1'; inject <= '0';
    for i in 0 to 63 loop
      opcode <= std_logic_vector(to_unsigned(i, 6));
      wait for 1 ns;
      if is_defined(i) then
        check(ctrl_raw = EXP(i), "ctrl_raw opcode=" & integer'image(i), errs);
        check(ctrl = EXP(i), "ctrl opcode=" & integer'image(i), errs);
      end if;
      -- both decoders agree on every opcode, defined or not
      check(dx1 = to_dx1_ctrl(ctrl), "dx1 == to_dx1_ctrl opcode=" & integer'image(i), errs);
    end loop;

    -- 2. spot checks of key fields and stage conversions
    opcode <= OP_CMP; wait for 1 ns;
    check_eq(ctrl.wb_op, WB_NONE, "CMP does not write", errs);
    check_eq(ctrl.alu_operation, ALU_SUB, "CMP uses SUB", errs);
    check_sl(alu_updates_zn(ctrl.alu_operation), '1', "CMP updates ZN", errs);
    check_eq(to_dx1_ctrl(ctrl).x2_op, X2_REAL, "CMP x2_op", errs);

    opcode <= OP_SWAP; wait for 1 ns;
    check_eq(ctrl.wb_op, WB_NONE, "SWAP no wb", errs);
    check_sl(ctrl.is_real_instruction, '1', "SWAP real", errs);

    opcode <= OP_JN; wait for 1 ns;
    check_eq(ctrl.flow_op, FLOW_JN, "JN flow", errs);
    check_eq(ctrl.alu_operation, ALU_PASSB, "JN uses PASSB", errs);
    check_sl(alu_updates_zn(ctrl.alu_operation), '0', "JN does not touch ZN", errs);
    check_eq(to_dx1_ctrl(ctrl).x2_op, X2_JN, "JN x2_op", errs);

    opcode <= OP_STD; wait for 1 ns;
    check_eq(ctrl.mem_op, MEM_STD, "STD mem_op", errs);
    check_eq(to_dx1_ctrl(ctrl).x2_op, X2_STD, "STD x2_op", errs);

    opcode <= OP_IN; wait for 1 ns;
    check_eq(ctrl.alu_operation, ALU_IN, "IN uses ALU_IN", errs);
    check_eq(ctrl.wb_op, WB_REG, "IN writes Rdst", errs);
    check_sl(alu_updates_zn(ctrl.alu_operation), '0', "IN does not touch ZN", errs);

    opcode <= OP_RTI; wait for 1 ns;
    check_eq(to_w_op(to_m_op(to_dx1_ctrl(ctrl).x2_op)), W_RTI, "RTI -> W_RTI", errs);

    -- 3. valid = '0' -> bubble for every opcode
    valid <= '0';
    for i in 0 to 63 loop
      opcode <= std_logic_vector(to_unsigned(i, 6));
      wait for 1 ns;
      check(ctrl_raw = CTRL_NOP, "bubble raw opcode=" & integer'image(i), errs);
      check(ctrl = CTRL_NOP, "bubble opcode=" & integer'image(i), errs);
      check(to_dx1_ctrl(ctrl) = DX1_CTRL_NOP, "bubble dx1", errs);
      check(dx1 = DX1_CTRL_NOP, "bubble direct dx1", errs);
    end loop;

    -- 4. inject -> IRQ micro-op, raw decode untouched
    valid <= '1'; inject <= '1';
    for i in 0 to 63 loop
      opcode <= std_logic_vector(to_unsigned(i, 6));
      wait for 1 ns;
      check(ctrl = EXP_HW, "inject opcode=" & integer'image(i), errs);
      if is_defined(i) then
        check(ctrl_raw = EXP(i), "inject raw opcode=" & integer'image(i), errs);
      end if;
      check(dx1 = to_dx1_ctrl(ctrl), "inject dx1 opcode=" & integer'image(i), errs);
    end loop;

    finish_tb("tb_control", errs);
    wait;
  end process;
end architecture sim;
