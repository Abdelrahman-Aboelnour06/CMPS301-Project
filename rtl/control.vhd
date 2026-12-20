-------------------------------------------------------------------------------
-- control.vhd -- opcode decoder (combinational, D stage).
--
-- The 7-bit opcodes in cpu_pkg.vhd were chosen by a search (docs/ISA.md) for
-- the cheapest decoder, so every output depends on only a few opcode bits. The
-- equations below are the minimised functions; tb_control checks each output
-- for all 29 instructions against the instruction table.
--
--   * The outputs describe the opcode only. Whether the word is a real
--     instruction is decided by the hazard unit and the D/X1 flush.
--   * Outputs that do not matter for an instruction are not specified (for
--     example fn of JMP), and neither is the effect of an undefined opcode. The
--     assembler cannot produce one. The all-zero word is NOP.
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
  alias k : opcode_t is opcode;
begin
  d.use_a   <= k(2);
  d.use_b   <= (k(1) and k(6) and not k(4)) or (k(2) and k(4));
  d.swap    <= k(0) and not k(1);
  d.halt    <= k(5) and not k(1);
  d.ret     <= k(5) and k(6);
  d.int     <= k(3) and k(6);
  d.redir   <= k(3) and not k(2);
  d.link    <= k(3);
  d.is_in   <= not k(2);
  d.is_iadd <= k(5);
  d.is_sh   <= k(1) and k(2) and not k(3) and not k(5);
  d.right   <= not k(0);
  d.zn_we   <= k(1) and k(2);
  d.c_we    <= (k(1) and not k(3) and not k(4) and not k(6)) or (k(4) and k(5) and not k(6));
  d.we      <= (k(2) and k(3) and k(4) and not k(5)) or (k(2) and k(5) and not k(3)) or (k(2) and k(5) and not k(4)) or (k(2) and not k(3) and not k(4) and not k(6)) or (k(4) and not k(2) and not k(3) and not k(5)) or (k(6) and not k(2) and not k(3) and not k(5));
  d.ld      <= k(1) and k(6);
  d.outp    <= k(2) and k(6);
  d.store   <= k(4) and not k(1);
  d.dec     <= k(3) and not k(1);
  d.inc     <= k(4) and k(6);
  d.rti     <= k(0) and k(6);
  d.fn(3)   <= (k(2) and k(3) and not k(0)) or (k(2) and not k(5)) or (not k(0) and not k(3) and not k(5));
  d.fn(2)   <= k(5);
  d.fn(1)   <= (k(0) and k(2) and k(4)) or (k(2) and not k(1)) or (not k(0) and not k(2) and not k(3)) or (not k(2) and not k(3) and not k(4));
  d.fn(0)   <= k(0) and k(5);
  d.cond(1) <= k(0) and k(3) and not k(2);
  d.cond(0) <= k(3) and k(4) and not k(2);
end architecture rtl;
