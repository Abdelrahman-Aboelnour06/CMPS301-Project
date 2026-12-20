-------------------------------------------------------------------------------
-- pc.vhd -- 32-bit program counter register.
--   PC <- fetch + inc, where "fetch" is the address on the instruction-memory
--   port (pc_mux) and inc = '1' when the word read there is consumed. Holding
--   the PC is "+0", so the register needs no clock enable.
-- The PC is the address of the next word that has not been fetched yet.
-- Synchronous active-high reset to 0 (the reset FSM then reads M[0]).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity pc is
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    inc      : in  std_logic;
    fetch    : in  maddr_t;
    pc_q     : out word_t
  );
end entity pc;

architecture rtl of pc is
  signal pc_r : word_t := (others => '0');
  signal sum  : unsigned(MEMINDEX downto 0);
begin
  -- One 12-bit chain; inc enters as the carry in.
  sum <= unsigned(fetch & inc) + unsigned(MADDR_ZERO & inc);

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        pc_r <= (others => '0');
      else
        pc_r <= x"00000" & std_logic_vector(sum(MEMINDEX downto 1));   -- 12-bit RAM index
      end if;
    end if;
  end process;

  pc_q <= pc_r;
end architecture rtl;
