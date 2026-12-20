-------------------------------------------------------------------------------
-- branch_check.vhd -- X2: resolve JZ / JN / JC against the CCR.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity branch_check is
  port (
    cond       : in  sel2_t;
    flags      : in  std_logic_vector(2 downto 0);
    predicted  : in  std_logic;            -- '1' = was predicted taken in D
    taken      : out std_logic;
    mispredict : out std_logic
  );
end entity branch_check;

architecture rtl of branch_check is
  signal t : std_logic;
begin
  with cond select t <=
    flags(CCR_Z) when COND_Z,
    flags(CCR_N) when COND_N,
    flags(CCR_C) when COND_C,
    '0'          when others;
  taken      <= t;
  mispredict <= to_sl(cond /= COND_NONE and t /= predicted);
end architecture rtl;
