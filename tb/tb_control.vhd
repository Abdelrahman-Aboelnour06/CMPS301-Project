-------------------------------------------------------------------------------
-- tb_control.vhd -- decoder: the side-effect outputs of all 29 instructions.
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
    -- flags: use_a use_b a_rdst swap halt ret int jump jcc we ld outp store dec inc rti
    procedure t(o : opcode_t; e : std_logic_vector(0 to 15)) is
      variable g : std_logic_vector(0 to 15);
    begin
      op <= o; wait for 1 ns;
      g := (d.use_a, d.use_b, d.a_rdst, d.swap, d.halt, d.ret, d.int, d.jump,
            d.is_jcc, d.we, d.ld, d.outp, d.store, d.dec, d.inc, d.rti);
      check_eq(g, e, "opcode " & to_string(o), errs);
    end procedure;
  begin
    t(OP_NOP,  "0000000000000000"); t(OP_NOT,  "1010000001000000");
    t(OP_INC,  "1010000001000000"); t(OP_OUT,  "1000000000010000");
    t(OP_IN,   "0000000001000000"); t(OP_SETC, "0000000000000000");
    t(OP_HLT,  "0000100000000000"); t(OP_MOV,  "1000000001000000");
    t(OP_SWAP, "1001000001000000"); t(OP_ADD,  "1100000001000000");
    t(OP_SUB,  "1100000001000000"); t(OP_AND,  "1100000001000000");
    t(OP_CMP,  "1100000000000000"); t(OP_SHR,  "1010000001000000");
    t(OP_SHL,  "1010000001000000"); t(OP_IADD, "1000000001000000");
    t(OP_PUSH, "1000000000000100"); t(OP_POP,  "0000000001100010");
    t(OP_LDM,  "0000000001000000"); t(OP_LDD,  "0100000001100000");
    t(OP_STD,  "1100000000001000"); t(OP_JMP,  "0000000100000000");
    t(OP_JZ,   "0000000010000000"); t(OP_JN,   "0000000010000000");
    t(OP_JC,   "0000000010000000"); t(OP_CALL, "0000000100000100");
    t(OP_RET,  "0000010000100010"); t(OP_RTI,  "0000010000100011");
    t(OP_INT,  "0000001100000100");
    finish_tb("tb_control", errs);
    wait;
  end process;
end architecture sim;
