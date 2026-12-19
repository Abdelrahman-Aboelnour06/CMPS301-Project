-------------------------------------------------------------------------------
-- tb_x1_x2.vhd -- directed self-checking testbench for x1_x2.vhd
-- Reset, capture, hold, flush -> bubble (clears control only, holds datapath
-- when en = 0), flush priority over en.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_x1_x2 is
end entity tb_x1_x2;

architecture sim of tb_x1_x2 is
  signal clk, reset : std_logic := '1';
  signal en, flush  : std_logic := '0';
  signal d_in       : x1_x2_t := X1_X2_NOP;
  signal d_out      : x1_x2_t;
begin
  clk <= not clk after 5 ns;

  dut : entity work.x1_x2
    port map (clk => clk, reset => reset, en => en, flush => flush,
              d_in => d_in, d_out => d_out);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    en <= '1';
    wait for 1 ns;
    d_in.control <= X2_STD; d_in.result_1 <= x"00000001";
    d_in.base_b <= x"00B"; d_in.offset <= x"104";
    d_in.write_addr_1 <= "111";
    tick;
    check_eq(d_out.control, X2_NOP, "reset bubble", errs);

    reset <= '0'; tick;
    check_eq(d_out.control, X2_STD, "capture ctrl", errs);
    check_eq(d_out.result_1, x"00000001", "res1", errs);
    check_eq(d_out.base_b, x"00B", "base_b", errs);
    check_eq(d_out.offset, x"104", "offset", errs);
    check_eq(d_out.write_addr_1, "111", "wa1", errs);

    en <= '0'; d_in.result_1 <= x"FFFFFFFF"; tick;
    check_eq(d_out.result_1, x"00000001", "hold", errs);

    flush <= '1'; tick;
    check_eq(d_out.control, X2_NOP, "flush beats hold", errs);
    check_eq(d_out.result_1, x"00000001", "flush holds datapath when en=0", errs);

    flush <= '0'; en <= '1'; tick;
    check_eq(d_out.control, X2_STD, "resume", errs);
    check_eq(d_out.result_1, x"FFFFFFFF", "max res1", errs);

    reset <= '1'; tick;
    check_eq(d_out.control, X2_NOP, "reset again", errs);
    finish_tb("tb_x1_x2", errs);
    wait;
  end process;
end architecture sim;
