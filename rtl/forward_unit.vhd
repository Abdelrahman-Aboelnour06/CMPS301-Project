-------------------------------------------------------------------------------
-- forward_unit.vhd -- D stage: operand selects for X1 and the load-use check.
-- X1, X2 and M never stall, so a producer now in X1 / X2 / M is in X2 / M / W
-- when this instruction reaches X1. Priority: youngest producer first.
--   no_x1 : second half of a SWAP. It must read the value Rdst had BEFORE the
--           first half, so the first half (now in X1) is not a producer.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity forward_unit is
  port (
    ra    : in  raddr_t;
    ext   : in  std_logic;                 -- operand is the external input
    no_x1 : in  std_logic;
    x1_we : in  std_logic;
    x1_wa : in  raddr_t;
    x2_we : in  std_logic;
    x2_wa : in  raddr_t;
    m_we  : in  std_logic;
    m_wa  : in  raddr_t;
    hit_x1 : out std_logic;                -- for the load-use stall
    sel    : out opsel_t
  );
end entity forward_unit;

architecture rtl of forward_unit is
  signal h1, h2, h3 : std_logic;
begin
  h1 <= to_sl(x1_we = '1' and x1_wa = ra and no_x1 = '0');
  h2 <= to_sl(x2_we = '1' and x2_wa = ra);
  h3 <= to_sl(m_we  = '1' and m_wa  = ra);
  hit_x1 <= h1;

  sel.ra     <= ra(1 downto 0);
  sel.hi     <= not h1;
  sel.grp(1) <= h1 when READ_MUX4 else h1 or (ra(2) and ra(1));
  sel.grp(0) <= ra(2) when READ_MUX4 else ra(2) or (ra(1) and ra(0));
  sel.ext    <= ext;
  sel.m      <= h2 and not h1;
  sel.w      <= h3 and not h1 and not h2;
end architecture rtl;
