-------------------------------------------------------------------------------
-- tb_pc.vhd -- fetch select, +1 / hold, full 32-bit PC, vector addresses.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_pc is
end entity tb_pc;

architecture sim of tb_pc is
  signal clk : std_logic := '0';
  signal reset, sm, sx, sd, dv, dr, inc : std_logic := '0';
  signal mt, xt, dt, f, q : word_t := WORD_ZERO;
  signal va : sel2_t := "00";
begin
  dut : entity work.pc port map (clk, reset, sm, sx, sd, mt, xt, dt, dv, dr, va, inc, f, q);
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
    variable p, e, r : word_t := WORD_ZERO;
  begin
    for t in 1 to 4000 loop
      r := rnd; mt <= rnd; xt <= rnd; dt <= rnd;
      sm <= '0'; sx <= '0'; sd <= '0'; dv <= '0'; dr <= '0'; inc <= r(0); va <= r(5 downto 4);
      reset <= to_sl(r(31 downto 26) = "000000");
      case r(3 downto 1) is
        when "000" => sm <= '1';
        when "001" => sx <= '1'; sd <= r(6);            -- X2 recovery beats D
        when "010" => sd <= '1'; dv <= '1';
        when "011" => sd <= '1'; dr <= '1';
        when "100" => sd <= '1';
        when others => null;
      end case;
      wait for 1 ns;
      if sm = '1' then e := mt; elsif sx = '1' then e := xt;
      elsif sd = '1' then
        if dv = '1' then e := dt; elsif dr = '1' then e := x"0000000" & "00" & va;
        else e := x"0000" & dt(15 downto 0); end if;
      else e := p; end if;
      check_eq(f(11 downto 0), e(11 downto 0), "fetch address", errs);
      if dr = '0' then check_eq(f, e, "fetch, 32 bits", errs); end if;
      e := f;
      clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
      if reset = '1' then p := WORD_ZERO;
      elsif inc = '1' then p := std_logic_vector(unsigned(e) + 1); else p := e; end if;
      check_eq(q, p, "PC", errs);
    end loop;
    -- carry through the upper half
    reset <= '0'; sm <= '1'; sx <= '0'; sd <= '0'; inc <= '1'; mt <= x"0000FFFF"; wait for 1 ns;
    clk <= '1'; wait for 1 ns; check_eq(q, x"00010000", "32-bit increment", errs);
    finish_tb("tb_pc", errs);
    wait;
  end process;
end architecture sim;
