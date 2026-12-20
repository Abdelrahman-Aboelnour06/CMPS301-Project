-------------------------------------------------------------------------------
-- tb_control.vhd -- decoder: every specified output of all 29 instructions.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_control is
end entity tb_control;

architecture sim of tb_control is
  signal op : opcode_t;
  signal d  : dec_t;
begin
  dut : entity work.control port map (op, d);
  process
    variable errs : natural := 0;
    -- use_a use_b swap halt ret int redir link is_in is_iadd is_sh right
    -- zn_we c_we we ld outp store dec inc rti fn(3:0) cond(1:0);  '-' = not specified
    procedure t(o : opcode_t; e : std_logic_vector(0 to 26)) is
      variable g : std_logic_vector(0 to 26);
    begin
      op <= o; wait for 1 ns;
      g := d.use_a & d.use_b & d.swap & d.halt & d.ret & d.int & d.redir & d.link & d.is_in & d.is_iadd &
           d.is_sh & d.right & d.zn_we & d.c_we & d.we & d.ld & d.outp & d.store & d.dec & d.inc & d.rti &
           d.fn & d.cond;
      check(std_match(g, e), "opcode " & to_string(o) & " got " & to_string(g) & " exp " & to_string(e), errs);
    end procedure;
  begin
    t(OP_NOP, "0000000-----000000000----00");
    t(OP_NOT, "1000000-0-0-101000000110000");
    t(OP_INC, "100000000-0-111000000010100");
    t(OP_OUT, "1000000-0-0-000010000101000");
    t(OP_IN,  "0000000-1-0-001000000101000");
    t(OP_SETC,"0000000---0-010000000001000");
    t(OP_HLT, "0001000-----000000000----00");
    t(OP_MOV, "1000000-0-0-001000000101000");
    t(OP_SWAP,"1010000-0-0-001000000101000");
    t(OP_ADD, "1100000-0-0-111000000010000");
    t(OP_SUB, "1100000-0-0-111000000011100");
    t(OP_AND, "1100000-0-0-101000000100000");
    t(OP_CMP, "1100000-0-0-110000000011100");
    t(OP_SHR, "100000000011111000000100000");
    t(OP_SHL, "100000000010111000000100000");
    t(OP_IADD,"10000000010-111000000010000");
    t(OP_PUSH,"1000000-0-0-00000-100101000");
    t(OP_POP, "0000000-----001100010----00");
    t(OP_LDM, "00000000-00-001000000000000");
    t(OP_LDD, "01000000--0-001100000----00");
    t(OP_STD, "110000000-0-000001000101000");
    t(OP_JMP, "0000001-----000000000----00");
    t(OP_JZ,  "00000011-00-000000000000001");
    t(OP_JN,  "00000011-00-000000000000010");
    t(OP_JC,  "00000011-00-000000000000011");
    t(OP_CALL,"00000011----00000-100000000");
    t(OP_RET, "0000100-----000100010----00");
    t(OP_RTI, "0000100-----000100011----00");
    t(OP_INT, "00000111----00000-100000000");
    finish_tb("tb_control", errs);
    wait;
  end process;
end architecture sim;
