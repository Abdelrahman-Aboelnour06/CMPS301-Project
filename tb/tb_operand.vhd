-------------------------------------------------------------------------------
-- tb_operand.vhd -- forward_unit + operand_mux: every register number against
-- every combination of matching producers in X1, X2 and M, youngest wins.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_operand is
end entity tb_operand;

architecture sim of tb_operand is
  signal regs : reg_array_t;
  signal x2r, mr, wr, ext, y, yw : word_t;
  signal ra, a1, a2, a3 : raddr_t := "000";
  signal we : std_logic_vector(3 downto 1) := "000";
  signal e, no1, hit : std_logic := '0';
  signal sel : opsel_t;
begin
  f : entity work.forward_unit port map (ra, e, no1, we(1), a1, we(2), a2, we(3), a3, hit, sel);
  m : entity work.operand_mux generic map (false) port map (regs, x2r, mr, wr, ext, sel, y);
  n : entity work.operand_mux generic map (true)  port map (regs, x2r, mr, wr, ext, sel, yw);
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
    variable v, vw : word_t;
    variable r : word_t;
  begin
    for t in 1 to 12000 loop
      for i in 0 to 7 loop regs(i) <= rnd; end loop;
      x2r <= rnd; mr <= rnd; wr <= rnd; ext <= rnd;
      r := rnd;
      ra <= r(2 downto 0); a1 <= r(5 downto 3); a2 <= r(8 downto 6); a3 <= r(11 downto 9);
      if r(12) = '1' then a1 <= r(2 downto 0); end if;
      if r(13) = '1' then a2 <= r(2 downto 0); end if;
      if r(14) = '1' then a3 <= r(2 downto 0); end if;
      we <= r(17 downto 15); no1 <= r(18) and r(19); e <= r(20) and r(21) and r(22);
      wait for 1 ns;
      v := regs(to_integer(unsigned(ra)));
      vw := v;
      if we(3) = '1' and a3 = ra then vw := wr; end if;
      if we(2) = '1' and a2 = ra then v := mr; vw := mr; end if;
      if we(1) = '1' and a1 = ra and no1 = '0' then v := x2r; vw := x2r; end if;
      check_sl(hit, to_sl(we(1) = '1' and a1 = ra and no1 = '0'), "hit", errs);
      if e = '1' then v := ext; vw := ext; end if;
      check_eq(y, v, "operand", errs); check_eq(yw, vw, "operand, rising-edge RF", errs);
    end loop;
    finish_tb("tb_operand", errs);
    wait;
  end process;
end architecture sim;
