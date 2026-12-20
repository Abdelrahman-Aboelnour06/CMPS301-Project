-------------------------------------------------------------------------------
-- tb_pc.vhd -- directed self-checking testbench for pc.vhd
-- Reset value and priority, PC <- fetch + inc, hold (+0), 12-bit wrap, upper
-- PC bits stay 0, sequential counting.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_pc is
end entity tb_pc;

architecture sim of tb_pc is
  signal clk      : std_logic := '0';
  signal reset    : std_logic := '1';
  signal inc      : std_logic := '0';
  signal fetch    : maddr_t := (others => '0');
  signal pc_q     : word_t;
begin
  clk <= not clk after 5 ns;

  dut : entity work.pc
    port map (clk => clk, reset => reset, inc => inc, fetch => fetch, pc_q => pc_q);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    fetch <= x"EEF"; inc <= '1'; reset <= '1';
    tick;
    check_eq(pc_q, x"00000000", "reset -> 0 (priority)", errs);

    reset <= '0'; fetch <= x"010"; inc <= '1'; tick;
    check_eq(pc_q, x"00000011", "fetch 0x10 -> PC 0x11", errs);

    fetch <= pc_q(11 downto 0); inc <= '0'; tick;
    check_eq(pc_q, x"00000011", "hold", errs);
    tick;
    check_eq(pc_q, x"00000011", "hold 2", errs);

    fetch <= x"999"; tick;
    check_eq(pc_q, x"00000999", "redirect without consuming", errs);

    fetch <= x"FFF"; tick;
    check_eq(pc_q, x"00000FFF", "max (upper bits 0)", errs);
    inc <= '1'; tick;
    check_eq(pc_q, x"00000000", "4095 + 1 wraps to 0 (12-bit)", errs);

    for i in 1 to 5 loop
      fetch <= pc_q(11 downto 0); tick;
    end loop;
    check_eq(pc_q, x"00000005", "count to 5", errs);

    reset <= '1'; tick;
    check_eq(pc_q, x"00000000", "reset again", errs);
    finish_tb("tb_pc", errs);
    wait;
  end process;
end architecture sim;
