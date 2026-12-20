-------------------------------------------------------------------------------
-- control.vhd -- opcode -> decoded minimal control record (ctrl_t).
--   ctrl_raw : decode of the fetched instruction (bubble if valid = '0').
--   ctrl     : ctrl_raw, or the hardware-interrupt micro-op when inject='1'.
--   dx1      : the D->X1 control record (alu op, operand use, x2_op) decoded
--              directly from the opcode in a single step; always equal to
--              to_dx1_ctrl(ctrl) (checked in tb_control).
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
    ctrl     : out ctrl_t;
    dx1      : out dx1_ctrl_t
  );
end entity control;

architecture rtl of control is
  -- Only the 28 defined opcodes ever reach the decoder (the assembler cannot
  -- produce another one and rejects a program that would execute one), so the
  -- 36 others are don't-cares. They are folded onto defined opcodes in the way
  -- that needs the least logic:
  --   bit 3 only matters in 01xxxx, where 011xxx is IADD (MOV..SHL have it 0);
  --   000011 (between INC and OUT) is INC;
  --   1001xx, 10011x, 10010x: bit 2 set means STD (PUSH, POP, LDM, LDD have it 0).
  function canon(op : opcode_t) return opcode_t is
    variable r : opcode_t;
  begin
    if op(5 downto 3) = "011" then
      return OP_IADD;
    end if;
    r := op(5 downto 4) & '0' & op(2 downto 0);
    if r = "000011" then
      r := OP_INC;
    elsif r(5 downto 4) = "10" and r(2) = '1' then
      r := OP_STD;
    end if;
    return r;
  end function;
  signal raw : ctrl_t;
  signal hw  : ctrl_t;
begin
  process (opcode, valid)
    variable c  : ctrl_t;
    variable op : opcode_t;
  begin
    op := canon(opcode);
    c := CTRL_NOP;
    if valid = '1' then
      c.is_real_instruction := '1';
      case op is
        when OP_NOP | OP_SWAP =>
          null;  -- SWAP is handled by rename_map in D
        when OP_NOT | OP_INC | OP_SHR | OP_SHL =>
          case op is
            when OP_NOT => c.alu_operation := ALU_NOT;
            when OP_INC => c.alu_operation := ALU_INC;
            when OP_SHR => c.alu_operation := ALU_SHR;
            when others => c.alu_operation := ALU_SHL;
          end case;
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
          if op = OP_SUB then
            c.alu_operation := ALU_SUB;
          else
            c.alu_operation := ALU_AND;
          end if;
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
          c.reads_operand_b := '1';      -- base register is read on port 2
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
          c.flow_op       := "00" & op(1 downto 0);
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


  -- D->X1 control record decoded straight from the opcode (one level):
  -- alu op, operand use and the packed x2_op, without going through the
  -- intermediate mem_op / wb_op / flow_op fields. Equivalent to
  -- to_dx1_ctrl(ctrl); the IRQ micro-op (inject) takes priority.
  process (opcode, valid, inject)
    variable d  : dx1_ctrl_t;
    variable op : opcode_t;
  begin
    op := canon(opcode);
    d := DX1_CTRL_NOP;
    if inject = '1' then
      d.alu_operation := ALU_PASSB;
      d.x2_op         := X2_ISR;
    elsif valid = '1' then
      d.x2_op := X2_REAL;
      case op is
        when OP_NOT | OP_INC | OP_SHR | OP_SHL =>
          case op is
            when OP_NOT => d.alu_operation := ALU_NOT;
            when OP_INC => d.alu_operation := ALU_INC;
            when OP_SHR => d.alu_operation := ALU_SHR;
            when others => d.alu_operation := ALU_SHL;
          end case;
          d.reads_operand_a := '1';
          d.x2_op           := X2_WB_ALU;
        when OP_OUT =>
          d.reads_operand_a := '1';
          d.x2_op           := X2_OUT;
        when OP_IN =>
          d.alu_operation := ALU_IN;
          d.x2_op         := X2_WB_ALU;
        when OP_SETC =>
          d.alu_operation := ALU_SETC;
        when OP_MOV =>
          d.reads_operand_a := '1';
          d.x2_op           := X2_WB_ALU;
        when OP_ADD =>
          d.alu_operation   := ALU_ADD;
          d.reads_operand_a := '1';
          d.reads_operand_b := '1';
          d.x2_op           := X2_WB_ALU;
        when OP_SUB | OP_AND =>
          if op = OP_SUB then
            d.alu_operation := ALU_SUB;
          else
            d.alu_operation := ALU_AND;
          end if;
          d.reads_operand_a := '1';
          d.reads_operand_b := '1';
          d.x2_op           := X2_WB_ALU;
        when OP_CMP =>
          d.alu_operation   := ALU_SUB;
          d.reads_operand_a := '1';
          d.reads_operand_b := '1';
        when OP_IADD =>
          d.alu_operation   := ALU_ADD;
          d.reads_operand_a := '1';
          d.x2_op           := X2_WB_ALU;
        when OP_PUSH =>
          d.reads_operand_a := '1';
          d.x2_op           := X2_PUSH;
        when OP_POP =>
          d.x2_op := X2_POP;
        when OP_LDM =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_WB_ALU;
        when OP_LDD =>
          d.reads_operand_b := '1';
          d.x2_op           := X2_LDD;
        when OP_STD =>
          d.reads_operand_a := '1';
          d.reads_operand_b := '1';
          d.x2_op           := X2_STD;
        when OP_JZ =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_JZ;
        when OP_JN =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_JN;
        when OP_JC =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_JC;
        when OP_CALL =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_PUSH;
        when OP_RET =>
          d.x2_op := X2_RET;
        when OP_RTI =>
          d.x2_op := X2_RTI;
        when OP_INT =>
          d.alu_operation := ALU_PASSB;
          d.x2_op         := X2_ISR;
        when others =>
          null;  -- NOP, SWAP, HLT, JMP, undefined: real, no X2/M/W effect
      end case;
    end if;
    dx1 <= d;
  end process;

  ctrl_raw <= raw;
  ctrl     <= hw when inject = '1' else raw;
end architecture rtl;
