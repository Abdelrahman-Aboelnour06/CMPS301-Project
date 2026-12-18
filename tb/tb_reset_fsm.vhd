-------------------------------------------------------------------------------
-- tb_reset_fsm.vhd -- directed self-checking testbench for reset_fsm.vhd
-- boot_busy = '1' while reset is high (any duration) and for 1 cycle after
-- reset deasserts, then clears on the first rising edge with reset = '0';
-- reset re-asserted from idle and during the 1-cycle busy window.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.tb_pkg.all;

entity tb_reset_fsm is
end entity tb_reset_fsm;

architecture sim of tb_reset_fsm is
  signal clk       : std_logic := '0';
  signal reset     : std_logic := '1';
  signal boot_busy : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.reset_fsm
    port map (clk => clk, reset => reset, boot_busy => boot_busy);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    tick; tick; tick;
    check_sl(boot_busy, '1', "busy while reset", errs);

    reset <= '0'; wait for 1 ns;
    check_sl(boot_busy, '1', "busy 1 cycle after reset release", errs);
    tick;
    check_sl(boot_busy, '0', "clears on first rising edge with reset=0", errs);
    for i in 1 to 10 loop tick; end loop;
    check_sl(boot_busy, '0', "stays idle", errs);

    -- reset from idle
    reset <= '1'; wait for 1 ns;
    check_sl(boot_busy, '0', "sync reset before edge", errs);
    tick;
    check_sl(boot_busy, '1', "reset from idle", errs);
    -- single-cycle reset, then reset during 1-cycle busy window
    reset <= '0'; wait for 1 ns;
    check_sl(boot_busy, '1', "busy after 1-cycle reset", errs);
    tick;
    check_sl(boot_busy, '0', "clears after 1-cycle reset", errs);

    reset <= '1'; tick;
    reset <= '0'; wait for 1 ns;
    check_sl(boot_busy, '1', "busy before edge", errs);
    reset <= '1'; tick;
    check_sl(boot_busy, '1', "re-asserted reset keeps busy", errs);
    reset <= '0'; wait for 1 ns;
    check_sl(boot_busy, '1', "busy 1 cycle again", errs);
    tick;
    check_sl(boot_busy, '0', "idle again", errs);
    finish_tb("tb_reset_fsm", errs);
    wait;
  end process;
end architecture sim;
