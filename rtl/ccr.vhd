-------------------------------------------------------------------------------
-- ccr.vhd -- condition codes {C,N,Z} and the shadow copy for INT / RTI.
--   zn_we, c_we, restore : from X1 (already gated by the mispredict kill)
--   cond                 : conditional jump in X2. A taken jump clears the flag
--                          it tested; if it is not taken that flag is already
--                          0, so clearing it unconditionally is equivalent.
--   save                 : INT / interrupt micro-op in X2
-- An X1 write is younger than the jump in X2 and therefore wins.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity ccr is
  port (
    clk     : in  std_logic;
    reset   : in  std_logic;
    z, n, c : in  std_logic;
    zn_we   : in  std_logic;
    c_we    : in  std_logic;
    cond    : in  sel2_t;
    save    : in  std_logic;
    restore : in  std_logic;
    flags   : out std_logic_vector(2 downto 0)
  );
end entity ccr;

architecture rtl of ccr is
  signal f_r, sh_r : std_logic_vector(2 downto 0) := "000";
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if cond = COND_Z then f_r(CCR_Z) <= '0'; end if;
      if cond = COND_N then f_r(CCR_N) <= '0'; end if;
      if cond = COND_C then f_r(CCR_C) <= '0'; end if;
      if zn_we = '1' then
        f_r(CCR_Z) <= z;
        f_r(CCR_N) <= n;
      end if;
      if c_we = '1' then
        f_r(CCR_C) <= c;
      end if;
      if restore = '1' then
        f_r <= sh_r;
      end if;
      if save = '1' then
        sh_r <= f_r;
      end if;
      if reset = '1' then
        f_r  <= "000";
        sh_r <= "000";
      end if;
    end if;
  end process;
  flags <= f_r;
end architecture rtl;
