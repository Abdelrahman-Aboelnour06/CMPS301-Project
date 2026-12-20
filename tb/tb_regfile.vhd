-------------------------------------------------------------------------------
-- tb_regfile.vhd -- both write-edge versions: reset, write enable, visibility.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_regfile is
end entity tb_regfile;

architecture sim of tb_regfile is
  signal clk : std_logic := '1';
  signal reset, we : std_logic := '0';
  signal wa : raddr_t := "000";
  signal wd : word_t := WORD_ZERO;
  signal rf, rr : reg_array_t;
begin
  a : entity work.regfile generic map (true)  port map (clk, reset, we, wa, wd, rf);
  b : entity work.regfile generic map (false) port map (clk, reset, we, wa, wd, rr);
  process
    variable s1, s2 : positive := 42;
    impure function rnd return word_t is
      variable r : real; variable v : word_t;
    begin
      for k in 0 to 3 loop
        uniform(s1, s2, r);
        v(8*k+7 downto 8*k) := std_logic_vector(to_unsigned(integer(trunc(r * 256.0)), 8));
      end loop;
      return v;
    end function;
    variable errs : natural := 0;
    variable m, o : reg_array_t := (others => WORD_ZERO);
    variable r : word_t;
  begin
    for t in 1 to 2000 loop
      r := rnd; reset <= to_sl(r(9 downto 4) = "000000"); we <= r(3); wa <= r(2 downto 0); wd <= rnd;
      wait for 1 ns;                       -- first half of the cycle, clk = '1'
      clk <= '0'; wait for 1 ns;
      o := m;
      if reset = '1' then m := (others => WORD_ZERO); elsif we = '1' then m(to_integer(unsigned(wa))) := wd; end if;
      check(rf = m, "falling-edge version: visible in the same cycle", errs);
      check(rr = o, "rising-edge version: unchanged until the end", errs);
      wait for 1 ns; clk <= '1'; wait for 1 ns;
      check(rr = m, "rising-edge version: visible after the edge", errs);
    end loop;
    finish_tb("tb_regfile", errs);
    wait;
  end process;
end architecture sim;
