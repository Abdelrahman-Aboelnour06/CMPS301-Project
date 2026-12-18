-------------------------------------------------------------------------------
-- reset_fsm.vhd -- boot sequencer (1-FF boot_busy).
--   On reset = '1', PC = 0 is presented to RAM Port A and IF/D is marked as a
--   valid vector word ('1', '1'). boot_busy = '1' holds PC = 0 and IF/D for one
--   cycle after reset release while registered Port A reads M[0], then drops
--   to '0' so D's vector redirect loads PC <- M[0].
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity reset_fsm is
  port (
    clk       : in  std_logic;
    reset     : in  std_logic;
    boot_busy : out std_logic
  );
end entity reset_fsm;

architecture rtl of reset_fsm is
  signal busy_r : std_logic := '1';
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        busy_r <= '1';
      else
        busy_r <= '0';
      end if;
    end if;
  end process;

  boot_busy <= busy_r;
end architecture rtl;
