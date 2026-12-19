-------------------------------------------------------------------------------
-- forward_unit.vhd -- 4-way forwarding muxes for the two X1 operands.
-- Sources, highest priority first (youngest producer wins):
--   "01" X1/X2 register (instruction now in X2): x2_res1
--   "10" M stage (X2/M result_1 or RAM q_b)    : m_res1
--   "11" M/W   register (instruction now in W) : w_res1
--   "00" no match: value read from the register file in D (or preloaded aux).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity forward_unit is
  port (
    -- consumer (instruction in X1)
    ra1     : in  raddr_t;
    ra2     : in  raddr_t;
    use_a   : in  std_logic;
    use_b   : in  std_logic;
    rf_a    : in  word_t;
    rf_b    : in  word_t;
    -- producer in X2 (X1/X2 register)
    x2_we1  : in  std_logic;
    x2_wa1  : in  raddr_t;
    x2_res1 : in  word_t;
    -- producer in M (already muxed with RAM q_b in top.vhd)
    m_we1   : in  std_logic;
    m_wa1   : in  raddr_t;
    m_res1  : in  word_t;
    -- producer in W (M/W register)
    w_we1   : in  std_logic;
    w_wa1   : in  raddr_t;
    w_res1  : in  word_t;
    -- outputs
    fa      : out word_t;
    fb      : out word_t;
    sel_a   : out std_logic_vector(1 downto 0);
    sel_b   : out std_logic_vector(1 downto 0)
  );
end entity forward_unit;

architecture rtl of forward_unit is
begin

  process (ra1, ra2, use_a, use_b, rf_a, rf_b,
           x2_we1, x2_wa1, x2_res1,
           m_we1, m_wa1, m_res1,
           w_we1, w_wa1, w_res1)
  begin
    -- operand A
    if use_a = '1' and x2_we1 = '1' and x2_wa1 = ra1 then
      fa <= x2_res1; sel_a <= "01";
    elsif use_a = '1' and m_we1 = '1' and m_wa1 = ra1 then
      fa <= m_res1;  sel_a <= "10";
    elsif use_a = '1' and w_we1 = '1' and w_wa1 = ra1 then
      fa <= w_res1;  sel_a <= "11";
    else
      fa <= rf_a;    sel_a <= "00";
    end if;

    -- operand B
    if use_b = '1' and x2_we1 = '1' and x2_wa1 = ra2 then
      fb <= x2_res1; sel_b <= "01";
    elsif use_b = '1' and m_we1 = '1' and m_wa1 = ra2 then
      fb <= m_res1;  sel_b <= "10";
    elsif use_b = '1' and w_we1 = '1' and w_wa1 = ra2 then
      fb <= w_res1;  sel_b <= "11";
    else
      fb <= rf_b;    sel_b <= "00";
    end if;
  end process;

end architecture rtl;
