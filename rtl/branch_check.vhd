-------------------------------------------------------------------------------
-- branch_check.vhd -- X2 resolution of JZ / JN / JC.
--   cond "01" -> Z, "10" -> N, "11" -> C, "00" -> not a Jcc (never mispredicts).
--   predicted = what D assumed: '0' not taken (static, the ranked build) or the
--   dynamic predictor's answer. mispredict = taken xor predicted: it flushes
--   IF/D, D/X1 and X1/X2 and reloads the PC with the address carried in the
--   ALU result (the jump target if predicted not taken, PC+1 if taken).
--   A taken jump also clears the tested flag (clr_mask).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity branch_check is
  port (
    cond       : in  std_logic_vector(1 downto 0);
    ccr        : in  std_logic_vector(3 downto 0);
    predicted  : in  std_logic := '0';
    taken      : out std_logic;
    mispredict : out std_logic;
    clr_mask   : out std_logic_vector(2 downto 0)
  );
end entity branch_check;

architecture rtl of branch_check is
  signal t : std_logic;
begin
  t <= ccr(CCR_Z) when cond = COND_Z else
       ccr(CCR_N) when cond = COND_N else
       ccr(CCR_C) when cond = COND_C else
       '0';

  taken      <= t;
  mispredict <= '1' when (cond /= COND_NONE and t /= predicted) else '0';

  clr_mask <= "001" when (t = '1' and cond = COND_Z) else
              "010" when (t = '1' and cond = COND_N) else
              "100" when (t = '1' and cond = COND_C) else
              "000";
end architecture rtl;
