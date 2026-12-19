-------------------------------------------------------------------------------
-- addr_adder.vhd -- X2 effective-address adder for LDD / STD.
--   ea = base + offset, modulo 2^12: the RAM index is only 12 bits, so the
--   adder is 12 bits wide (the upper address bits never reach the RAM).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity addr_adder is
  port (
    base   : in  maddr_t;
    offset : in  maddr_t;
    ea     : out maddr_t
  );
end entity addr_adder;

architecture rtl of addr_adder is
begin
  ea <= std_logic_vector(unsigned(base) + unsigned(offset));
end architecture rtl;
