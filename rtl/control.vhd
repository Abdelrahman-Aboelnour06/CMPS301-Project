-------------------------------------------------------------------------------
-- control.vhd -- opcode -> decoded minimal control record (ctrl_t).
--   ctrl_raw : decode of the fetched instruction (bubble if valid = '0').
--   ctrl     : ctrl_raw, or the hardware-interrupt micro-op when inject='1'.
-- Register-field usage:
--   port-1 address = Rdst for NOT, INC, SHR, SHL; Rsrc1 otherwise
--   port-2 address = Rsrc2 (STD base, 2-reg ALU ops)
-- Undefined opcodes decode as NOP.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity control is
  port (
    opcode   : in  opcode_t;
    valid    : in  std_logic;
    inject   : in  std_logic;
    ctrl_raw : out ctrl_t;
    ctrl     : out ctrl_t
  );
end entity control;

architecture rtl of control is
  signal raw : ctrl_t;
  signal hw  : ctrl_t;
begin
  process (opcode, valid)
    variable c : ctrl_t;
  begin
    c := CTRL_NOP;
    if valid = '1' then
      c.is_real_instruction := '1';
      case opcode is
        when OP_NOP | OP_SWAP =>
          null;  -- SWAP is handled by rename_map in D
        when OP_NOT | OP_INC | OP_SHR | OP_SHL =>
          c.alu_operation         := opcode(3 downto 0);
          c.reads_operand_a       := '1';
          c.read_port_1_uses_rdst := '1';
          c.wb_op                 := WB_REG;
        when OP_OUT =>
          c.reads_operand_a := '1';
          c.wb_op           := WB_OUT;
        when OP_IN =>
          c.alu_operation := ALU_IN;
          c.wb_op         := WB_REG;
        when OP_SETC =>
          c.alu_operation := ALU_SETC;
        when OP_HLT =>
          c.flow_op := FLOW_HLT;
        when OP_MOV =>
          c.reads_operand_a := '1';
          c.wb_op           := WB_REG;
        when OP_ADD =>
          c.alu_operation   := ALU_ADD;
          c.reads_operand_a := '1';
          c.reads_operand_b := '1';
          c.wb_op           := WB_REG;
        when OP_SUB | OP_AND =>
          c.alu_operation   := opcode(3 downto 0);
          c.reads_operand_a := '1';
          c.reads_operand_b := '1';
          c.wb_op           := WB_REG;
        when OP_CMP =>
          c.alu_operation   := ALU_SUB;
          c.reads_operand_a := '1';
          c.reads_operand_b := '1';
        when OP_IADD =>
          c.alu_operation   := ALU_ADD;
          c.reads_operand_a := '1';
          c.wb_op           := WB_REG;
        when OP_PUSH =>
          c.reads_operand_a := '1';
          c.mem_op          := MEM_PUSH;
        when OP_POP =>
          c.mem_op := MEM_POP;
          c.wb_op  := WB_REG;
        when OP_LDM =>
          c.alu_operation := ALU_PASSB;
          c.wb_op         := WB_REG;
        when OP_LDD =>
          c.reads_operand_a := '1';
          c.mem_op          := MEM_LDD;
          c.wb_op           := WB_REG;
        when OP_STD =>
          c.reads_operand_a := '1';
          c.reads_operand_b := '1';
          c.mem_op          := MEM_STD;
        when OP_JMP =>
          c.flow_op := FLOW_JMP;
        when OP_JZ | OP_JN | OP_JC =>
          c.alu_operation := ALU_PASSB;
          c.flow_op       := "00" & opcode(1 downto 0);
        when OP_CALL =>
          c.alu_operation := ALU_PASSB;
          c.mem_op        := MEM_PUSH;
          c.flow_op       := FLOW_CALL;
        when OP_RET =>
          c.mem_op  := MEM_POP;
          c.flow_op := FLOW_RET;
        when OP_RTI =>
          c.mem_op  := MEM_POP;
          c.flow_op := FLOW_RTI;
        when OP_INT =>
          c.alu_operation := ALU_PASSB;
          c.mem_op        := MEM_PUSH;
          c.flow_op       := FLOW_INT;
        when others =>
          null;  -- undefined opcode: NOP
      end case;
    end if;
    raw <= c;
  end process;

  -- Hardware-interrupt micro-op: push unfetched PC, redirect to vector M[1],
  -- save CCR to shadow and set in_ISR in X2.
  hw <= (
    is_real_instruction   => '1',
    alu_operation         => ALU_PASSB,
    reads_operand_a       => '0',
    reads_operand_b       => '0',
    read_port_1_uses_rdst => '0',
    mem_op                => MEM_PUSH,
    wb_op                 => WB_NONE,
    flow_op               => FLOW_HW);

  ctrl_raw <= raw;
  ctrl     <= hw when inject = '1' else raw;
end architecture rtl;
