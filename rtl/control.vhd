-------------------------------------------------------------------------------
-- control.vhd -- opcode decoder (combinational, D stage).
-- The outputs describe the opcode only; the hazard unit and the D/X1 flush
-- decide whether the word is a real instruction.
--
-- Opcode bit 3 separates only IADD (011000) from MOV (010000). It is ignored
-- everywhere else, so nearly every output is a function of the same five bits
-- (two per ALM). Consequence: an undefined opcode behaves like the defined one
-- it aliases, or like NOP. The assembler cannot produce undefined opcodes.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity control is
  port (
    opcode : in  opcode_t;
    d      : out dec_t
  );
end entity control;

architecture rtl of control is
begin
  process (opcode)
    variable c : dec_t;
    variable k : opcode_t;
  begin
    k := opcode(5 downto 4) & '0' & opcode(2 downto 0);
    c := (fn => FN_PASSB, others => '0');
    case k is
      when OP_NOT =>
        c.use_a := '1'; c.a_rdst := '1'; c.fn := FN_NOT;
        c.zn_we := '1'; c.we := '1';
      when OP_INC =>
        c.use_a := '1'; c.a_rdst := '1'; c.fn := FN_INC; c.is_inc := '1';
        c.zn_we := '1'; c.c_we := '1'; c.we := '1';
      when OP_OUT =>
        c.use_a := '1'; c.fn := FN_PASSA; c.outp := '1';
      when OP_IN =>
        c.is_in := '1'; c.fn := FN_PASSA; c.we := '1';
      when OP_SETC =>
        c.fn := FN_SETC; c.c_we := '1';
      when OP_HLT =>
        c.halt := '1';
      when OP_MOV =>                       -- and IADD
        c.use_a := '1'; c.we := '1';
        if opcode(3) = '0' then
          c.fn := FN_PASSA;
        else
          c.fn := FN_ADD; c.zn_we := '1'; c.c_we := '1';
        end if;
      when OP_SWAP =>
        -- two register moves, issued back to back (see top.vhd)
        c.use_a := '1'; c.fn := FN_PASSA; c.we := '1'; c.swap := '1';
      when OP_ADD =>
        c.use_a := '1'; c.use_b := '1'; c.fn := FN_ADD;
        c.zn_we := '1'; c.c_we := '1'; c.we := '1';
      when OP_SUB =>
        c.use_a := '1'; c.use_b := '1'; c.fn := FN_SUB;
        c.zn_we := '1'; c.c_we := '1'; c.we := '1';
      when OP_AND =>
        c.use_a := '1'; c.use_b := '1'; c.fn := FN_AND;
        c.zn_we := '1'; c.we := '1';
      when OP_CMP =>
        c.use_a := '1'; c.use_b := '1'; c.fn := FN_SUB;
        c.zn_we := '1'; c.c_we := '1';
      when OP_SHR | OP_SHL =>
        -- rotate, then AND with the mask that D puts on operand B;
        -- C is written only for a non-zero amount (gated in top.vhd)
        c.use_a := '1'; c.a_rdst := '1'; c.fn := FN_AND; c.is_sh := '1';
        c.zn_we := '1'; c.c_we := '1'; c.we := '1';
      when OP_PUSH =>
        c.use_a := '1'; c.fn := FN_PASSA; c.dec := '1';
      when OP_POP =>
        c.we := '1'; c.ld := '1'; c.inc := '1';
      when OP_LDM =>
        c.we := '1';
      when OP_LDD =>
        c.use_b := '1'; c.we := '1'; c.ld := '1';
      when OP_STD =>
        c.use_a := '1'; c.use_b := '1'; c.fn := FN_PASSA; c.store := '1';
      when OP_JMP =>
        c.jump := '1';
      when OP_JZ | OP_JN | OP_JC =>
        c.is_jcc := '1';
      when OP_CALL =>
        c.jump := '1'; c.dec := '1';
      when OP_RET =>
        c.ret := '1'; c.ld := '1'; c.inc := '1';
      when OP_RTI =>
        c.ret := '1'; c.ld := '1'; c.inc := '1'; c.rti := '1';
      when OP_INT =>
        c.jump := '1'; c.int := '1'; c.dec := '1';
      when others =>
        null;                              -- NOP
    end case;
    c.is_iadd := opcode(3);                -- sign-extend the immediate
    d <= c;
  end process;
end architecture rtl;
