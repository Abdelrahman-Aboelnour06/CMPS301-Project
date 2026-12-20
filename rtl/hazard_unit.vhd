-------------------------------------------------------------------------------
-- hazard_unit.vhd -- pipeline control: stalls, flush, RET/RTI wait, HLT.
--
--   stall      : D keeps its instruction for one cycle, D/X1 gets a bubble:
--                  * load-use: D reads a register that the LDD/POP in X1 writes
--                    (afterwards the value is forwarded from M);
--                  * SWAP or HLT in D while a conditional jump is in X1. Both
--                    change state in D (rename map, halted), so they wait until
--                    the jump is resolved. All other instructions have no effect
--                    before X2 and are simply flushed.
--                Suppressed by a mispredict.
--   d_redirect : JMP / CALL / INT / IRQ micro-op / vector word, and a Jcc
--                predicted taken (dynamic predictor only), in D supplies the
--                fetch address.
--   w_load     : RET or RTI in M supplies the fetch address.
--   fetch_ok   : the word at the fetch address is consumed this cycle. Low on a
--                stall, at boot, after HLT, and while a RET/RTI is in D, X1 or X2.
--   dx1_flush  : bubble into D/X1 (stall or mispredict).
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
    d_is_swap      : in  std_logic;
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
    w_load         : out std_logic;
    halted         : out std_logic;
    dx1_flush      : out std_logic;
    fetch_ok       : out std_logic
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
  signal x1_is_jcc : std_logic;
  signal jcc_wait  : std_logic;
  signal d_is_ret  : std_logic;
  signal x1_is_ret : std_logic;
  signal x2_is_ret : std_logic;
  signal m_is_ret  : std_logic;
begin

  -- load-use: X1 holds a GPR load (LDD or POP; RET/RTI do not write a GPR)
  x1_load <= '1' when (x1_op = X2_LDD or x1_op = X2_POP) else '0';
  use_hit <= '1' when ((d_use_a = '1' and d_ra1 = x1_wa1) or
                       (d_use_b = '1' and d_ra2 = x1_wa1)) else '0';

  -- SWAP / HLT behind an unresolved conditional jump
  x1_is_jcc <= '1' when x1_op(3 downto 2) = "11" else '0';
  jcc_wait  <= '1' when (x1_is_jcc = '1' and (d_is_swap = '1' or d_flow = FLOW_HLT)) else '0';

  stall_i <= ((x1_load and use_hit) or jcc_wait) and not mispredict;

  redir_i <= d_redirect_req and not mispredict and not boot_busy;

  d_is_ret  <= '1' when (d_flow = FLOW_RET or d_flow = FLOW_RTI) else '0';
  x1_is_ret <= '1' when (x1_op  = X2_RET   or x1_op  = X2_RTI)   else '0';
  x2_is_ret <= '1' when (x2_op  = X2_RET   or x2_op  = X2_RTI)   else '0';
  m_is_ret  <= '1' when (m_op   = M_RET    or m_op   = M_RTI)    else '0';

  hold_i   <= d_is_ret or x1_is_ret or x2_is_ret;
  wload_i  <= m_is_ret;
  halt_now <= '1' when (d_flow = FLOW_HLT and mispredict = '0' and jcc_wait = '0') else '0';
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
  w_load     <= wload_i;
  halted     <= halted_r;

  dx1_flush <= stall_i or mispredict;

  -- A mispredict overrides a wrong-path RET/RTI that is holding the fetch.
  fetch_ok <= mispredict or not (stall_i or hold_i or hstop_i or boot_busy);
end architecture rtl;
