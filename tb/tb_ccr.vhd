-------------------------------------------------------------------------------
-- tb_ccr.vhd -- flag writes, clear on taken jump, save / restore, priorities.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_ccr is
end entity tb_ccr;

architecture sim of tb_ccr is
  signal clk : std_logic := '0';
  signal reset, z, n, c, zw, cw, save, rest : std_logic := '0';
  signal cond : sel2_t := "00";
  signal f : std_logic_vector(2 downto 0);
begin
  dut : entity work.ccr port map (clk, reset, z, n, c, zw, cw, cond, save, rest, f);
  process
    variable errs : natural := 0;
    variable m, s, o : std_logic_vector(2 downto 0) := "000";
    variable v : std_logic_vector(9 downto 0);
  begin
    reset <= '1'; clk <= '1'; wait for 1 ns; clk <= '0'; reset <= '0'; wait for 1 ns;
    for k in 0 to 3 loop for i in 0 to 1023 loop        -- every input combination, 4 orders
      v := std_logic_vector(to_unsigned((i * (2*k + 1) + 37 * k) mod 1024, 10));
      (z, n, c, zw, cw, save, rest) <= v(6 downto 0); cond <= v(8 downto 7);
      wait for 1 ns; clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
      o := m;
      if v(8 downto 7) = "01" then m(0) := '0'; elsif v(8 downto 7) = "10" then m(1) := '0';
      elsif v(8 downto 7) = "11" then m(2) := '0'; end if;
      if v(3) = '1' then m(0) := v(6); m(1) := v(5); end if;
      if v(2) = '1' then m(2) := v(4); end if;
      if v(0) = '1' then m := s; end if;
      if v(1) = '1' then s := o; end if;
      check_eq(f, m, "flags", errs);
    end loop; end loop;
    finish_tb("tb_ccr", errs);
    wait;
  end process;
end architecture sim;
