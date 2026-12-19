-------------------------------------------------------------------------------
-- tb_addr_adder.vhd -- directed self-checking testbench for addr_adder.vhd
-- Positive / negative / zero offsets, 32-bit wrap-around, 12-bit boundary.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_addr_adder is
end entity tb_addr_adder;

architecture sim of tb_addr_adder is
  signal base, offset, ea : maddr_t := (others => '0');
begin
  dut : entity work.addr_adder
    port map (base => base, offset => offset, ea => ea);

  stim : process
    variable errs : natural := 0;
    procedure t(bv, ov, ev : maddr_t; name : string) is
    begin
      base <= bv; offset <= ov;
      wait for 1 ns;
      check_eq(ea, ev, name, errs);
    end procedure;
  begin
    t(x"000", x"000", x"000", "0+0");
    t(x"100", x"005", x"105", "base+5");
    t(x"100", x"FFF", x"0FF", "base-1 (offset 12-bit two's complement)");
    t(x"100", x"800", x"900", "base-2048");
    t(x"000", x"7FF", x"7FF", "0+2047");
    t(x"FFF", x"001", x"000", "4095+1 wraps to 0");
    t(x"000", x"FFF", x"FFF", "0-1");
    t(x"800", x"800", x"000", "2048+2048 wraps");
    finish_tb("tb_addr_adder", errs);
    wait;
  end process;
end architecture sim;
