-------------------------------------------------------------------------------
-- hazard_unit.vhd -- pipeline control: load-use stall, flush generation,
-- fetch-hold for RET/RTI, HLT, and the next-PC enable.
--
--   stall      : D instruction reads a register that the GPR load (LDD/POP)
--                in X1 will write. One bubble; afterwards the value is
--                forwarded from M (RAM q_b). Suppressed by a mispredict.
--   d_redirect : JMP / CALL / Jcc (predict taken) / INT / IRQ micro-op /
--                vector word in D redirects the PC (unless X2 flushes).
--   fetch_hold : RET or RTI anywhere in D, X1, X2, M -> no new fetch
--                until M loads the PC.
--   halt_stop  : HLT reached D (not flushed) or the core is halted.
--                Fetch stops forever; older instructions drain. No clock
--                gating.
--   ifd_flush  : squash the word being fetched this cycle.
--   dx1_flush  : bubble into D/X1 (stall or mispredict).
--                (Note: X1/X2 never needs a mispredict flush because any Jcc
--                 in X2 already flushed IF/D two cycles earlier, guaranteeing
--                 X1 already holds a bubble.)
--   pc_en      : PC register enable.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity hazard_unit is
  port (
    clk            : in  std_logic;
    reset          : in  std_logic;
    -- D stage
    d_flow         : in  flow_op_t;
    d_use_a        : in  std_logic;
    d_use_b        : in  std_logic;
    d_ra1          : in  raddr_t;
    d_ra2          : in  raddr_t;
    d_redirect_req : in  std_logic;
    -- X1..M compact stage ops
    x1_op          : in  x2_op_t;
    x1_wa1         : in  raddr_t;
    x2_op          : in  x2_op_t;
    m_op           : in  m_op_t;
    -- X2 branch resolution & boot
    mispredict     : in  std_logic;
    boot_busy      : in  std_logic;
    -- outputs
    stall          : out std_logic;
    d_redirect     : out std_logic;
    fetch_hold     : out std_logic;
    w_load         : out std_logic;
    halt_stop      : out std_logic;
    halted         : out std_logic;
    ifd_flush      : out std_logic;
    dx1_flush      : out std_logic;
    pc_en          : out std_logic
  );
end entity hazard_unit;

architecture rtl of hazard_unit is
  signal halted_r : std_logic := '0';
  signal stall_i  : std_logic;
  signal redir_i  : std_logic;
  signal hold_i   : std_logic;
  signal wload_i  : std_logic;
  signal halt_now : std_logic;
  signal hstop_i  : std_logic;
  signal x1_load  : std_logic;
  signal use_hit  : std_logic;
  signal d_is_ret  : std_logic;
  signal x1_is_ret : std_logic;
  signal x2_is_ret : std_logic;
  signal m_is_ret  : std_logic;
begin

  -- load-use: X1 holds a GPR load (LDD or POP; RET/RTI do not write a GPR)
  x1_load <= '1' when (x1_op = X2_LDD or x1_op = X2_POP) else '0';
  use_hit <= '1' when ((d_use_a = '1' and d_ra1 = x1_wa1) or
                       (d_use_b = '1' and d_ra2 = x1_wa1)) else '0';
  stall_i <= x1_load and use_hit and not mispredict;

  redir_i <= d_redirect_req and not mispredict and not boot_busy;

  d_is_ret  <= '1' when (d_flow = FLOW_RET or d_flow = FLOW_RTI) else '0';
  x1_is_ret <= '1' when (x1_op  = X2_RET   or x1_op  = X2_RTI)   else '0';
  x2_is_ret <= '1' when (x2_op  = X2_RET   or x2_op  = X2_RTI)   else '0';
  m_is_ret  <= '1' when (m_op   = M_RET    or m_op   = M_RTI)    else '0';

  hold_i   <= d_is_ret or x1_is_ret or x2_is_ret or m_is_ret;
  wload_i  <= m_is_ret;
  halt_now <= '1' when (d_flow = FLOW_HLT and mispredict = '0') else '0';
  hstop_i  <= halted_r or halt_now;

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        halted_r <= '0';
      elsif halt_now = '1' then
        halted_r <= '1';
      end if;
    end if;
  end process;

  stall      <= stall_i;
  d_redirect <= redir_i;
  fetch_hold <= hold_i;
  w_load     <= wload_i;
  halt_stop  <= hstop_i;
  halted     <= halted_r;

  ifd_flush <= mispredict or redir_i or hold_i or hstop_i;
  dx1_flush <= stall_i or mispredict;

  pc_en <= wload_i or mispredict or redir_i or
           not (stall_i or hold_i or hstop_i or boot_busy);
end architecture rtl;
