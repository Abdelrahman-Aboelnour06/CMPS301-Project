-------------------------------------------------------------------------------
-- tb_sp_unit.vhd -- directed self-checking testbench for sp_unit.vhd
-- Reset value 4095, post-decrement push address, pre-increment pop address,
-- idle hold, push/pop sequence, 12-bit adder wrap (0 -> 0xFFF), SP register upper bits stay 0, dec priority.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_sp_unit is
end entity tb_sp_unit;

architecture sim of tb_sp_unit is
  signal clk   : std_logic := '0';
  signal reset : std_logic := '1';
  signal dec   : std_logic := '0';
  signal inc   : std_logic := '0';
  signal sp    : word_t;
  signal addr  : maddr_t;
begin
  clk <= not clk after 5 ns;

  dut : entity work.sp_unit
    port map (clk => clk, reset => reset, dec => dec, inc => inc,
              sp => sp, addr => addr);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    dec <= '1'; tick;
    check_eq(sp, x"00000FFF", "reset 4095 (priority over dec)", errs);
    reset <= '0'; dec <= '0';
    wait for 1 ns;
    check_eq(addr, x"FFF", "idle addr = SP", errs);

    -- push: address SP, SP <- SP-1
    dec <= '1';
    wait for 1 ns;
    check_eq(addr, x"FFF", "push addr = SP", errs);
    tick;
    check_eq(sp, x"00000FFE", "after push", errs);
    tick;
    check_eq(sp, x"00000FFD", "after 2nd push", errs);

    -- pop: address SP+1, SP <- SP+1
    dec <= '0'; inc <= '1';
    wait for 1 ns;
    check_eq(addr, x"FFE", "pop addr = SP+1", errs);
    tick;
    check_eq(sp, x"00000FFE", "after pop", errs);

    -- idle
    inc <= '0'; tick;
    check_eq(sp, x"00000FFE", "idle hold", errs);

    -- dec has priority when both asserted
    dec <= '1'; inc <= '1';
    wait for 1 ns;
    check_eq(addr, x"FFE", "both: dec addr = SP", errs);
    tick;
    check_eq(sp, x"00000FFD", "both: dec wins", errs);

    -- pop above 4095: 12-bit adder wraps to 0
    dec <= '0'; inc <= '1';
    for i in 1 to 3 loop tick; end loop;
    check_eq(sp, x"00000000", "SP wraps 0xFFF -> 0 (12-bit)", errs);

    -- wrap below zero
    reset <= '1'; inc <= '0'; tick; reset <= '0';
    dec <= '1';
    for i in 1 to 4095 loop tick; end loop;
    check_eq(sp, x"00000000", "SP reaches 0", errs);
    wait for 1 ns;
    check_eq(addr, x"000", "push at 0 uses address 0", errs);
    tick;
    check_eq(sp, x"00000FFF", "SP wraps to 0xFFF (12-bit)", errs);
    dec <= '0';
    finish_tb("tb_sp_unit", errs);
    wait;
  end process;
end architecture sim;
