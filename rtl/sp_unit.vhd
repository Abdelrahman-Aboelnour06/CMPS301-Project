-------------------------------------------------------------------------------
-- sp_unit.vhd -- X2: data-memory address and the 32-bit stack pointer.
--   LDD / STD : addr = base + offset
--   push (dec): addr = SP          SP <- SP - 1
--   pop  (inc): addr = SP + 1      SP <- SP + 1
-- One 12-bit adder makes all three addresses (operands muxed in front of the
-- carry chain, +1 is the carry in). Only SP[11:0] reaches the RAM, but SP
-- itself is a full 32-bit register with 32-bit arithmetic.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity sp_unit is
  port (
    clk    : in  std_logic;
    reset  : in  std_logic;
    dec    : in  std_logic;
    inc    : in  std_logic;
    base   : in  maddr_t;
    offset : in  maddr_t;
    sp     : out word_t;
    addr   : out maddr_t
  );
end entity sp_unit;

architecture rtl of sp_unit is
  signal sp_r   : word_t := SP_RESET;
  signal step   : unsigned(31 downto 0);
  signal stack  : std_logic;
  signal p, q   : maddr_t;
  signal sum    : unsigned(MEMINDEX downto 0);
begin
  stack <= dec or inc;

  step <= (0 => '1', others => dec);       -- +1 or -1
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        sp_r <= SP_RESET;
      elsif stack = '1' then
        sp_r <= std_logic_vector(unsigned(sp_r) + step);
      end if;
    end if;
  end process;

  p <= sp_r(MEMINDEX-1 downto 0) when stack = '1' else base;
  q <= (others => '0')           when stack = '1' else offset;
  sum  <= unsigned(p & inc) + unsigned(q & inc);
  addr <= std_logic_vector(sum(MEMINDEX downto 1));
  sp   <= sp_r;
end architecture rtl;
