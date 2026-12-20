-------------------------------------------------------------------------------
-- tb_branch.vhd -- branch_check truth table; branch_predictor: all counter
-- transitions, reset value, independence of the 16 entries.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_branch is
end entity tb_branch;

architecture sim of tb_branch is
  signal clk : std_logic := '0';
  signal reset, pr, t, mp, p, we, tk : std_logic := '0';
  signal cond : sel2_t := "00";
  signal f : std_logic_vector(2 downto 0) := "000";
  signal ri, wi : std_logic_vector(3 downto 0) := "0000";
begin
  a : entity work.branch_check port map (cond, f, pr, t, mp);
  b : entity work.branch_predictor generic map (4) port map (clk, reset, ri, p, we, wi, tk);
  process
    variable errs : natural := 0;
    variable v : std_logic_vector(5 downto 0);
    variable et : std_logic;
    type cnt_t is array (0 to 15) of integer range 0 to 3;
    variable m : cnt_t := (others => 2);
    variable i, x : natural;
  begin
    for k in 0 to 63 loop
      v := std_logic_vector(to_unsigned(k, 6)); cond <= v(5 downto 4); f <= v(3 downto 1); pr <= v(0); wait for 1 ns;
      et := '0';
      if v(5 downto 4) /= "00" then et := f(to_integer(unsigned(v(5 downto 4))) - 1); end if;
      check_sl(t, et, "taken", errs);
      check_sl(mp, to_sl(v(5 downto 4) /= "00" and et /= v(0)), "mispredict", errs);
    end loop;
    reset <= '1'; clk <= '1'; wait for 1 ns; clk <= '0'; reset <= '0'; wait for 1 ns;
    x := 7;
    for k in 1 to 3000 loop
      x := (x * 1103 + 12345) mod 65536; i := (x / 64) mod 16;
      wi <= std_logic_vector(to_unsigned(i, 4)); we <= to_sl(x mod 8 /= 0); tk <= to_sl((x / 4096) mod 2 = 1);
      wait for 1 ns; clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
      if we = '1' then
        if tk = '1' and m(i) < 3 then m(i) := m(i) + 1; elsif tk = '0' and m(i) > 0 then m(i) := m(i) - 1; end if;
      end if;
      for j in 0 to 15 loop
        ri <= std_logic_vector(to_unsigned(j, 4)); wait for 10 ps;
        check_sl(p, to_sl(m(j) >= 2), "prediction", errs);
      end loop;
    end loop;
    finish_tb("tb_branch", errs);
    wait;
  end process;
end architecture sim;
