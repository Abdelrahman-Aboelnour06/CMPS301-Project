-------------------------------------------------------------------------------
-- top72.vhd -- synthesis wrapper with 72 pins, for area comparisons:
-- clk, reset, intr_in (3) + in_port (32) + out_port (32) + ccr_out (4) + halted.
-- R0-R7, PC and SP are simulation outputs and are left open. The processor
-- itself needs all bits of R0-R7 and PC. It never reads SP[31:12], so Quartus
-- may remove those bits here.
-- It fits both the original top.vhd (main) and the optimised one.
-- compare.tcl replaces the marker line below by a generic map.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity top72 is
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    intr_in  : in  std_logic;
    in_port  : in  std_logic_vector(31 downto 0);
    out_port : out std_logic_vector(31 downto 0);
    ccr_out  : out std_logic_vector(3 downto 0);
    halted   : out std_logic
  );
end entity top72;

architecture wrap of top72 is
begin
  u_cpu : entity work.top
    --@GENERICS@
    port map (
      clk => clk, reset => reset, intr_in => intr_in, in_port => in_port,
      out_port => out_port, R_values => open, pc_out => open, sp_out => open,
      ccr_out => ccr_out, halted => halted);
end architecture wrap;
