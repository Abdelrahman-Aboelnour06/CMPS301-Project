-------------------------------------------------------------------------------
-- intr_fsm.vhd -- Latch IRQ edges, drain the pipeline, then issue the
-- interrupt micro-op. One request can wait while an ISR runs; RTI releases it.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity intr_fsm is
  port (
    clk          : in  std_logic;
    reset        : in  std_logic;
    intr_in      : in  std_logic;
    front_busy   : in  std_logic;   -- valid D word or a vector being fetched
    halted       : in  std_logic;
    x1_op        : in  x2_op_t;
    x2_op        : in  x2_op_t;
    m_op         : in  m_op_t;
    w_op         : in  w_op_t;
    boot_busy    : in  std_logic;
    inject       : out std_logic;
    calm         : out std_logic;
    drain        : out std_logic;
    intr_pending : out std_logic;
    in_isr       : out std_logic
  );
end entity intr_fsm;

architecture rtl of intr_fsm is
  signal prev_r    : std_logic := '1';
  signal pending_r : std_logic := '0';
  signal in_isr_r  : std_logic := '0';
  signal pipe_busy : std_logic;
  signal calm_i    : std_logic;
  signal inject_i  : std_logic;
  signal drain_i   : std_logic;
begin

  pipe_busy <= '1' when (x1_op /= X2_NOP or x2_op /= X2_NOP or
                         m_op  /= M_NOP  or w_op  /= W_NOP) else '0';
  calm_i    <= not (front_busy or pipe_busy or boot_busy or halted);

  drain_i  <= pending_r and not (in_isr_r or boot_busy or halted);
  inject_i <= drain_i and calm_i;
  inject   <= inject_i;
  calm     <= calm_i;
  drain    <= drain_i;

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        prev_r    <= '1';          -- a level already high at reset is not an edge
        pending_r <= '0';
        in_isr_r  <= '0';
      else
        prev_r <= intr_in;

        if halted = '0' and intr_in = '1' and prev_r = '0' then
          pending_r <= '1';
        elsif inject_i = '1' then
          pending_r <= '0';
        end if;

        if x2_op = X2_ISR then
          in_isr_r <= '1';
        elsif w_op = W_RTI then
          in_isr_r <= '0';
        end if;
      end if;
    end if;
  end process;

  intr_pending <= pending_r;
  in_isr       <= in_isr_r;
end architecture rtl;
