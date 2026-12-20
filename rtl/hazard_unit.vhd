-------------------------------------------------------------------------------
-- hazard_unit.vhd -- front-end control: IF/D state, holds, HLT, RET wait and
-- the interrupt micro-op.
--
--   IF/D state: valid   the word leaving the RAM is an instruction
--               vector  it is a vector (M[0..3]); D jumps to it
--               boot    first cycle after reset, M[0] is being read
--
--   hold    D keeps its instruction: load-use (one bubble), or the first half
--           of a SWAP (which does issue, so no bubble)
--   inc     the word at the fetch address is consumed this cycle
--   inject  interrupt micro-op in an empty D slot: push PC, read M[1]
--
-- Interrupt: the pulse is latched; from then on nothing new is fetched, and
-- everything already fetched completes in order. The micro-op waits for an
-- empty D slot and for every older change of control (Jcc, RET, RTI, vector),
-- so the PC it pushes is the next instruction in program order (Q&A 37).
--
-- A mispredict kills the (wrong-path) instructions in D and X1 and undoes a
-- wrong-path HLT or RET that has already stopped the fetch.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity hazard_unit is
  port (
    clk        : in  std_logic;
    reset      : in  std_logic;
    intr_in    : in  std_logic;
    -- decoded D instruction (qualified here with "valid")
    d          : in  dec_t;
    predict    : in  std_logic;            -- Jcc prediction, '1' = taken
    hit_a      : in  std_logic;            -- port A / B source written by X1
    hit_b      : in  std_logic;
    -- older instructions
    x1_ld      : in  std_logic;
    x1_cond    : in  sel2_t;
    mispredict : in  std_logic;            -- X2
    m_ret      : in  std_logic;            -- RET / RTI in M
    -- control
    boot       : out std_logic;            -- first cycle after reset
    valid      : out std_logic;
    swap_2nd   : out std_logic;
    hold       : out std_logic;
    flush      : out std_logic;            -- D/X1 receives a bubble
    inject     : out std_logic;
    sel_d      : out std_logic;
    vector     : out std_logic;
    inc        : out std_logic;
    halted     : out std_logic
  );
end entity hazard_unit;

architecture rtl of hazard_unit is
  signal valid_r, vector_r, pending_r : std_logic := '0';
  signal boot_r                       : std_logic := '1';
  signal wait_r, halt_r, swap_r       : std_logic := '0';
  signal load_use, split, hold_i      : std_logic;
  signal inject_i, to_vector, inc_i   : std_logic;
begin
  load_use <= valid_r and x1_ld and ((d.use_a and hit_a) or (d.use_b and hit_b));
  split    <= valid_r and d.swap and not swap_r and not load_use;
  hold_i   <= (load_use or split) and not mispredict;

  inject_i <= pending_r and not (valid_r or vector_r or boot_r or wait_r or halt_r
                                 or mispredict or x1_cond(1) or x1_cond(0));

  to_vector <= (inject_i or (valid_r and d.int)) and not mispredict;

  inc_i <= not pending_r and
           (mispredict or m_ret or
            not (boot_r or wait_r or halt_r or hold_i or
                 (valid_r and (d.halt or d.ret))));

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        boot_r    <= '1';
        valid_r   <= '0';
        vector_r  <= '0';
        wait_r    <= '0';
        halt_r    <= '0';
        swap_r    <= '0';
        pending_r <= '0';
      else
        boot_r    <= '0';
        vector_r  <= boot_r or to_vector;
        valid_r   <= hold_i or (inc_i and not to_vector);
        wait_r    <= (wait_r or (valid_r and d.ret)) and not (mispredict or m_ret);
        halt_r    <= (halt_r or (valid_r and d.halt)) and not mispredict;
        swap_r    <= split and not mispredict;
        pending_r <= intr_in or (pending_r and not inject_i);
      end if;
    end if;
  end process;

  boot     <= boot_r;
  valid    <= valid_r;
  vector   <= vector_r;
  swap_2nd <= swap_r;
  hold     <= hold_i;
  inject   <= inject_i;
  inc      <= inc_i;
  flush    <= not valid_r or load_use or mispredict;
  sel_d    <= vector_r or inject_i or
              (valid_r and d.redir and (predict or not (d.cond(1) or d.cond(0))));
  halted   <= halt_r and not mispredict;
end architecture rtl;
