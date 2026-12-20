-------------------------------------------------------------------------------
-- tb_sp_unit.vhd -- LDD/STD address, push / pop address, 32-bit SP arithmetic.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_sp_unit is
end entity tb_sp_unit;

architecture sim of tb_sp_unit is
  signal clk : std_logic := '0';
  signal reset, dec, inc : std_logic := '0';
  signal base, off, addr : maddr_t := (others => '0');
  signal sp : word_t;
begin
  dut : entity work.sp_unit port map (clk, reset, dec, inc, base, off, sp, addr);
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
    variable m : unsigned(31 downto 0) := x"00000FFF";
    variable e : unsigned(31 downto 0);
    variable r : word_t;
    procedure step(d, i : std_logic) is
    begin
      dec <= d; inc <= i; r := rnd; base <= r(11 downto 0); off <= r(23 downto 12); wait for 1 ns;
      if d = '1' then e := m; elsif i = '1' then e := m + 1;
      else e := resize(unsigned(base), 32) + unsigned(off); end if;
      check_eq(addr, std_logic_vector(e(11 downto 0)), "address", errs);
      clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
      if d = '1' then m := m - 1; elsif i = '1' then m := m + 1; end if;
      check_eq(sp, std_logic_vector(m), "SP", errs);
    end procedure;
  begin
    reset <= '1'; clk <= '1'; wait for 1 ns; clk <= '0'; reset <= '0'; wait for 1 ns;
    check_eq(sp, x"00000FFF", "reset value", errs);
    step('0', '1'); check_eq(sp, x"00001000", "carry past bit 11", errs); step('1', '0');
    for t in 1 to 4200 loop step('1', '0'); end loop;
    check(sp(31) = '1', "SP borrows through 32 bits", errs);
    for t in 1 to 4200 loop r := rnd; step('0', r(0) or r(1)); end loop;
    finish_tb("tb_sp_unit", errs);
    wait;
  end process;
end architecture sim;
