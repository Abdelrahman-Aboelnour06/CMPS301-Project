-------------------------------------------------------------------------------
-- tb_if_d.vhd -- directed self-checking testbench for if_d.vhd
-- Reset forces (1,1) boot vector (beating flush and hold), hold, capture,
-- flush (squash) and flush priority over hold, is_vec propagation and clearing.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_if_d is
end entity tb_if_d;

architecture sim of tb_if_d is
  signal clk   : std_logic := '0';
  signal reset : std_logic := '1';
  signal en    : std_logic := '1';
  signal flush : std_logic := '0';
  signal d_in  : if_d_t := (is_valid => '1', is_interrupt_vector => '0');
  signal d_out : if_d_t;
begin
  clk <= not clk after 5 ns;

  dut : entity work.if_d
    port map (clk => clk, reset => reset, en => en, flush => flush,
              d_in => d_in, d_out => d_out);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    d_in.is_valid <= '0'; d_in.is_interrupt_vector <= '0';
    flush <= '1'; en <= '0';
    tick;
    check_sl(d_out.is_valid, '1', "reset valid", errs);
    check_sl(d_out.is_interrupt_vector, '1', "reset is_vec", errs);

    -- hold reset vector when decode_enable = '0' (during boot_busy)
    reset <= '0'; flush <= '0'; tick;
    check_sl(d_out.is_valid, '1', "hold reset vector valid", errs);
    check_sl(d_out.is_interrupt_vector, '1', "hold reset vector is_vec", errs);

    en <= '1'; d_in.is_valid <= '1'; d_in.is_interrupt_vector <= '0'; tick;
    check_sl(d_out.is_valid, '1', "capture valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "capture is_vec", errs);

    -- stall: hold (mutate both inputs so hold is genuinely verified)
    en <= '0'; d_in.is_valid <= '0'; d_in.is_interrupt_vector <= '1'; tick;
    check_sl(d_out.is_valid, '1', "hold valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "hold is_vec", errs);

    -- flush while stalled: flush wins
    flush <= '1'; d_in.is_valid <= '1'; d_in.is_interrupt_vector <= '1'; tick;
    check_sl(d_out.is_valid, '0', "flush beats hold valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "flush beats hold is_vec", errs);

    -- vector word
    flush <= '0'; en <= '1'; d_in.is_valid <= '1'; d_in.is_interrupt_vector <= '1'; tick;
    check_sl(d_out.is_interrupt_vector, '1', "is_vec captured", errs);
    check_sl(d_out.is_valid, '1', "vector word valid", errs);

    -- flush clears ('1', '1')
    flush <= '1'; tick;
    check_sl(d_out.is_valid, '0', "flush clears valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "flush clears is_vec", errs);

    -- capture ('0', '0') then ('1', '1'), then reset clears both
    flush <= '0'; d_in.is_valid <= '0'; d_in.is_interrupt_vector <= '0'; tick;
    check_sl(d_out.is_valid, '0', "capture bubble valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "capture bubble is_vec", errs);

    d_in.is_valid <= '1'; d_in.is_interrupt_vector <= '1'; tick;
    check_sl(d_out.is_valid, '1', "re-capture valid", errs);
    check_sl(d_out.is_interrupt_vector, '1', "re-capture is_vec", errs);

    flush <= '1'; tick;
    check_sl(d_out.is_valid, '0', "flush before reset valid", errs);
    check_sl(d_out.is_interrupt_vector, '0', "flush before reset is_vec", errs);

    reset <= '1'; flush <= '1'; en <= '0';
    d_in.is_valid <= '0'; d_in.is_interrupt_vector <= '0'; tick;
    check_sl(d_out.is_valid, '1', "reset again valid", errs);
    check_sl(d_out.is_interrupt_vector, '1', "reset again is_vec", errs);
    finish_tb("tb_if_d", errs);
    wait;
  end process;
end architecture sim;
