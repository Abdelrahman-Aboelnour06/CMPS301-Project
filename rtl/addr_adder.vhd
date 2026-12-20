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
