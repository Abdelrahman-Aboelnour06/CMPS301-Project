-------------------------------------------------------------------------------
-- tb_x2_m.vhd -- directed self-checking testbench for x2_m.vhd
-- Reset, capture of every field, hold (en = 0), flush -> bubble, flush
-- priority over hold, boundary data values.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_x2_m is
end entity tb_x2_m;

architecture sim of tb_x2_m is
  signal clk, reset : std_logic := '1';
  signal en, flush  : std_logic := '0';
  signal d_in       : x2_m_t := X2_M_NOP;
  signal d_out      : x2_m_t;
begin
  clk <= not clk after 5 ns;

  dut : entity work.x2_m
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
    d_in.control <= M_WB_ALU; d_in.result_1 <= x"80000000";
    d_in.write_addr_1 <= "000";
    tick;
    check_eq(d_out.control, M_NOP, "reset bubble", errs);

    reset <= '0'; tick;
    check_eq(d_out.control, M_WB_ALU, "capture ctrl", errs);
    check_eq(d_out.result_1, x"80000000", "res1 min", errs);
    check_eq(d_out.write_addr_1, "000", "wa1 R0", errs);

    en <= '0'; d_in.result_1 <= x"00000000"; d_in.control <= M_NOP; tick;
    check_eq(d_out.control, M_WB_ALU, "hold ctrl", errs);
    check_eq(d_out.result_1, x"80000000", "hold res1", errs);

    flush <= '1'; tick;
    check_eq(d_out.control, M_NOP, "flush beats hold", errs);
    check_eq(d_out.result_1, x"80000000", "flush holds datapath when en=0", errs);

    flush <= '0'; en <= '1'; d_in.control <= M_WB_ALU; tick;
    check_eq(d_out.control, M_WB_ALU, "resume", errs);
    check_eq(d_out.result_1, x"00000000", "zero res1", errs);

    reset <= '1'; tick;
    check_eq(d_out.control, M_NOP, "reset again", errs);
    finish_tb("tb_x2_m", errs);
    wait;
  end process;
end architecture sim;
