-------------------------------------------------------------------------------
-- tb_intr_fsm.vhd -- directed self-checking testbench for intr_fsm.vhd
-- Check IRQ edge capture, pipeline draining, ISR deferral and reset.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_intr_fsm is
end entity tb_intr_fsm;

architecture sim of tb_intr_fsm is
  signal clk, reset  : std_logic := '1';
  signal intr_in     : std_logic := '0';
  signal front_busy  : std_logic := '0';
  signal x1_op       : x2_op_t := X2_NOP;
  signal x2_op       : x2_op_t := X2_NOP;
  signal m_op        : m_op_t  := M_NOP;
  signal w_op        : w_op_t  := W_NOP;
  signal halted      : std_logic := '0';
  signal boot_busy   : std_logic := '0';
  signal inject, calm, drain, intr_pending, in_isr : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.intr_fsm
    port map (clk => clk, reset => reset, intr_in => intr_in, front_busy => front_busy,
              halted => halted, x1_op => x1_op, x2_op => x2_op,
              m_op => m_op, w_op => w_op,
              boot_busy => boot_busy, inject => inject, calm => calm, drain => drain,
              intr_pending => intr_pending, in_isr => in_isr);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
    procedure quiet is
    begin
      x1_op <= X2_NOP; x2_op <= X2_NOP;
      m_op  <= M_NOP;  w_op  <= W_NOP;
      halted <= '0'; boot_busy <= '0'; front_busy <= '0';
    end procedure;
  begin
    intr_in <= '1';                 -- held high during reset: must not latch
    tick; tick;
    check_sl(intr_pending, '0', "reset pending", errs);
    check_sl(in_isr, '0', "reset in_isr", errs);
    reset <= '0'; quiet; tick;
    check_sl(intr_pending, '0', "level after reset is not an edge", errs);
    wait for 1 ns;
    check_sl(calm, '1', "calm", errs);
    check_sl(inject, '0', "nothing pending", errs);

    -- rising edge latches
    intr_in <= '0'; tick;
    intr_in <= '1'; tick;
    check_sl(intr_pending, '1', "edge latched", errs);
    check_sl(inject, '1', "inject when calm", errs);

    -- Any in-flight instruction must finish before injection.
    for g in 0 to 6 loop
      quiet;
      case g is
        when 0 => front_busy <= '1';
        when 1 => x1_op <= X2_RET;
        when 2 => x2_op <= X2_JZ;
        when 3 => m_op  <= M_RTI;
        when 4 => w_op  <= W_REAL;
        when 5 => boot_busy <= '1';
        when others => halted <= '1';
      end case;
      wait for 1 ns;
      check_sl(calm, '0', "pipeline unavailable", errs);
      check_sl(inject, '0', "wait before injecting", errs);
      check_sl(intr_pending, '1', "pending kept", errs);
      if g < 5 then
        check_sl(drain, '1', "block new fetches during drain", errs);
      else
        check_sl(drain, '0', "no drain during boot or halt", errs);
      end if;
    end loop;
    quiet;

    -- injection cycle: pending is cleared on inject, no second injection
    tick;
    check_sl(intr_pending, '0', "cleared on inject", errs);
    check_sl(inject, '0', "no re-inject once cleared", errs);

    -- micro-op / INT leaves X2: in_isr set, pending stays clear
    x2_op <= X2_ISR; tick;
    x2_op <= X2_NOP;
    check_sl(in_isr, '1', "in ISR", errs);
    check_sl(intr_pending, '0', "pending clear after X2->M", errs);

    -- new edge while in ISR is queued, not dropped
    intr_in <= '0'; tick; intr_in <= '1'; tick;
    check_sl(intr_pending, '1', "edge queued in ISR", errs);
    check_sl(inject, '0', "no inject while in ISR", errs);
    check_sl(drain, '0', "ISR fetches can continue", errs);

    -- RTI in W clears in_isr; the queued request is injected next
    w_op <= W_RTI; tick;
    w_op <= W_NOP;
    check_sl(in_isr, '0', "RTI clears in_isr", errs);
    wait for 1 ns;
    check_sl(inject, '1', "queued edge injects after RTI", errs);
    tick;
    check_sl(intr_pending, '0', "queued request consumed", errs);
    -- level still high: no new request
    tick;
    check_sl(intr_pending, '0', "held level does not re-trigger", errs);

    -- an edge in the same cycle as an injection wins (set beats clear)
    boot_busy <= '1';               -- hold injection off while latching
    intr_in <= '0'; tick; intr_in <= '1'; tick;
    check_sl(intr_pending, '1', "latched again", errs);
    check_sl(inject, '0', "boot blocks inject", errs);
    intr_in <= '0'; tick;
    boot_busy <= '0'; intr_in <= '1'; tick;   -- inject cycle + new edge
    check_sl(intr_pending, '1', "edge beats coincident clear", errs);

    -- reset clears everything
    intr_in <= '0'; tick; intr_in <= '1'; tick;
    reset <= '1'; tick;
    check_sl(intr_pending, '0', "reset pending", errs);
    check_sl(in_isr, '0', "reset in_isr", errs);
    reset <= '0'; intr_in <= '0';
    finish_tb("tb_intr_fsm", errs);
    wait;
  end process;
end architecture sim;
