-------------------------------------------------------------------------------
-- tb_branch_predictor.vhd -- branch_predictor: all counter transitions,
-- reset value, independence of the 16 entries.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_branch_predictor is
end entity tb_branch_predictor;

architecture sim of tb_branch_predictor is
  function sl(b : boolean) return std_logic is
  begin
    if b then return '1'; else return '0'; end if;
  end function;
  signal clk : std_logic := '0';
  signal reset, p, we, tk : std_logic := '0';
  signal ri, wi : std_logic_vector(3 downto 0) := "0000";
begin
  b : entity work.branch_predictor generic map (4) port map (clk, reset, ri, p, we, wi, tk);
  process
    variable errs : natural := 0;
    type cnt_t is array (0 to 15) of integer range 0 to 3;
    variable m : cnt_t := (others => 2);
    variable i, x : natural;
  begin
    reset <= '1'; clk <= '1'; wait for 1 ns; clk <= '0'; reset <= '0'; wait for 1 ns;
    x := 7;
    for k in 1 to 3000 loop
      x := (x * 1103 + 12345) mod 65536; i := (x / 64) mod 16;
      wi <= std_logic_vector(to_unsigned(i, 4)); we <= sl(x mod 8 /= 0); tk <= sl((x / 4096) mod 2 = 1);
      wait for 1 ns; clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
      if we = '1' then
        if tk = '1' and m(i) < 3 then m(i) := m(i) + 1; elsif tk = '0' and m(i) > 0 then m(i) := m(i) - 1; end if;
      end if;
      for j in 0 to 15 loop
        ri <= std_logic_vector(to_unsigned(j, 4)); wait for 1 ns;
        check_sl(p, sl(m(j) >= 2), "prediction", errs);
      end loop;
    end loop;
    finish_tb("tb_branch_predictor", errs);
    wait;
  end process;
end architecture sim;
