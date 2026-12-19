-------------------------------------------------------------------------------
-- pc.vhd -- 32-bit program counter register with PC+1 incrementer.
-- Synchronous active-high reset to 0 (the reset FSM then loads M[0]).
-- en = '0' holds the current value (stall / fetch-hold / HLT).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity pc is
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    en       : in  std_logic;
    pc_next  : in  maddr_t;
    pc_q     : out word_t;
    pc_plus1 : out maddr_t
  );
end entity pc;

architecture rtl of pc is
  signal pc_r : word_t := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        pc_r <= (others => '0');
      elsif en = '1' then
        pc_r <= x"00000" & pc_next;   -- upper 20 bits stay 0 (RAM index is 12 bits)
      end if;
    end if;
  end process;

  pc_q     <= pc_r;
  pc_plus1 <= std_logic_vector(unsigned(pc_r(MEMINDEX-1 downto 0)) + 1);  -- 12-bit incrementer
end architecture rtl;
