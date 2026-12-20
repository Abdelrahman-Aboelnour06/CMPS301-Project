-------------------------------------------------------------------------------
-- tb_hazard_unit.vhd -- directed self-checking testbench for hazard_unit.vhd
-- Load-use at distance 1 (stall) and distance 2 (no stall), via port A and
-- port B, POP and LDD, RET not a GPR load, stall suppressed by mispredict,
-- D redirect and its suppression, RET/RTI fetch-hold in D/X1/X2 and the
-- M-stage redirect, SWAP / HLT waiting for a conditional jump in X1, HLT and
-- its flush, boot control, reset.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_hazard_unit is
end entity tb_hazard_unit;

architecture sim of tb_hazard_unit is
  signal clk, reset        : std_logic := '1';
  signal d_flow            : flow_op_t := FLOW_NONE;
  signal d_use_a, d_use_b  : std_logic := '0';
  signal d_ra1, d_ra2      : raddr_t := "000";
  signal d_redirect_req    : std_logic := '0';
  signal d_is_swap         : std_logic := '0';
  signal x1_op, x2_op      : x2_op_t := X2_NOP;
  signal x1_wa1            : raddr_t := "000";
  signal m_op              : m_op_t := M_NOP;
  signal mispredict        : std_logic := '0';
  signal boot_busy         : std_logic := '0';
  signal stall, d_redirect, w_load : std_logic;
  signal halted, dx1_flush, fetch_ok : std_logic;
begin
  clk <= not clk after 5 ns;

  dut : entity work.hazard_unit
    port map (clk => clk, reset => reset, d_flow => d_flow,
              d_use_a => d_use_a, d_use_b => d_use_b,
              d_ra1 => d_ra1, d_ra2 => d_ra2,
              d_redirect_req => d_redirect_req, d_is_swap => d_is_swap,
              x1_op => x1_op, x1_wa1 => x1_wa1, x2_op => x2_op,
              m_op => m_op, mispredict => mispredict,
              boot_busy => boot_busy, stall => stall,
              d_redirect => d_redirect,
              w_load => w_load, halted => halted,
              dx1_flush => dx1_flush,
              fetch_ok => fetch_ok);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
    procedure idle is
    begin
      d_flow <= FLOW_NONE; d_use_a <= '0'; d_use_b <= '0';
      x1_op <= X2_NOP; x2_op <= X2_NOP; m_op <= M_NOP;
      d_redirect_req <= '0'; mispredict <= '0'; boot_busy <= '0'; d_is_swap <= '0';
    end procedure;
  begin
    tick;
    reset <= '0';
    idle;
    wait for 1 ns;
    check_sl(halted, '0', "reset halted", errs);
    check_sl(stall, '0', "idle stall", errs);
    check_sl(fetch_ok, '1', "idle fetch_ok", errs);
    check_sl(dx1_flush, '0', "idle dx1_flush", errs);

    ---------------------------------------------------------------- load-use
    -- distance 1, LDD in X1 writes R3, D reads R3 on port A
    x1_op <= X2_LDD; x1_wa1 <= "011";
    d_use_a <= '1'; d_use_b <= '0'; d_ra1 <= "011"; d_ra2 <= "000";
    wait for 1 ns;
    check_sl(stall, '1', "load-use d1 port A", errs);
    check_sl(fetch_ok, '0', "stall holds PC", errs);
    check_sl(dx1_flush, '1', "stall inserts bubble", errs);
    -- port B
    d_use_a <= '0'; d_use_b <= '1'; d_ra1 <= "000"; d_ra2 <= "011";
    wait for 1 ns;
    check_sl(stall, '1', "load-use d1 port B", errs);
    -- matching address but operand not used
    d_use_a <= '0'; d_use_b <= '0'; d_ra1 <= "011"; d_ra2 <= "011";
    wait for 1 ns;
    check_sl(stall, '0', "no use -> no stall", errs);
    -- different register
    d_use_a <= '1'; d_use_b <= '1'; d_ra1 <= "001"; d_ra2 <= "010";
    wait for 1 ns;
    check_sl(stall, '0', "different reg -> no stall", errs);
    -- POP in X1 (R0 boundary)
    x1_op <= X2_POP; x1_wa1 <= "000"; d_ra1 <= "000";
    wait for 1 ns;
    check_sl(stall, '1', "POP-use d1 (R0)", errs);
    -- RET in X1 is a load but not a GPR write
    x1_op <= X2_RET;
    wait for 1 ns;
    check_sl(stall, '0', "RET is not a GPR load", errs);
    -- non-load ALU producer in X1 is forwarded, no stall
    x1_op <= X2_WB_ALU;
    wait for 1 ns;
    check_sl(stall, '0', "ALU producer -> forward, no stall", errs);
    -- distance 2: load in X2, consumer in D -> forwarded from M later
    x1_op <= X2_NOP; x2_op <= X2_LDD; d_ra1 <= "000";
    wait for 1 ns;
    check_sl(stall, '0', "load-use d2 -> no stall", errs);
    -- stall suppressed by mispredict
    x2_op <= X2_NOP; x1_op <= X2_LDD; x1_wa1 <= "101";
    d_use_a <= '1'; d_use_b <= '0'; d_ra1 <= "101"; mispredict <= '1';
    wait for 1 ns;
    check_sl(stall, '0', "mispredict kills stall", errs);
    check_sl(dx1_flush, '1', "mispredict flushes D/X1", errs);
    check_sl(fetch_ok, '1', "mispredict loads PC", errs);
    idle;

    ---------------------------------------------------------------- redirect
    d_redirect_req <= '1';
    wait for 1 ns;
    check_sl(d_redirect, '1', "D redirect", errs);
    check_sl(fetch_ok, '1', "redirect loads PC", errs);
    mispredict <= '1';
    wait for 1 ns;
    check_sl(d_redirect, '0', "mispredict beats D redirect", errs);
    idle;

    ---------------------------------------------------------------- RET/RTI hold
    for s in 0 to 3 loop
      for k in 0 to 1 loop
        idle;
        case s is
          when 0 => if k = 1 then d_flow <= FLOW_RTI; else d_flow <= FLOW_RET; end if;
          when 1 => if k = 1 then x1_op  <= X2_RTI;   else x1_op  <= X2_RET;   end if;
          when 2 => if k = 1 then x2_op  <= X2_RTI;   else x2_op  <= X2_RET;   end if;
          when others => if k = 1 then m_op <= M_RTI; else m_op   <= M_RET;    end if;
        end case;
        wait for 1 ns;
        if s = 3 then
          check_sl(w_load, '1', "M loads PC", errs);
          check_sl(fetch_ok, '1', "fetch on M load", errs);
        else
          check_sl(w_load, '0', "no M load stage " & integer'image(s), errs);
          check_sl(fetch_ok, '0', "PC held stage " & integer'image(s), errs);
        end if;
      end loop;
    end loop;
    idle;
    wait for 1 ns;
    check_sl(w_load, '0', "no load in W", errs);
    check_sl(fetch_ok, '1', "fetch released in W", errs);

    -- wrong-path RET in D or X1 does not hold the fetch of the recovery address
    for s in 0 to 1 loop
      idle; mispredict <= '1';
      if s = 0 then d_flow <= FLOW_RET; else x1_op <= X2_RET; end if;
      wait for 1 ns;
      check_sl(fetch_ok, '1', "mispredict beats RET hold", errs);
    end loop;
    idle;

    ------------------------------------------------ SWAP / HLT behind a Jcc
    for s in 0 to 1 loop
      for k in 0 to 2 loop
        idle;
        case k is
          when 0 => x1_op <= X2_JZ;
          when 1 => x1_op <= X2_JN;
          when others => x1_op <= X2_JC;
        end case;
        if s = 0 then d_is_swap <= '1'; else d_flow <= FLOW_HLT; end if;
        wait for 1 ns;
        check_sl(stall, '1', "SWAP/HLT waits for Jcc in X1", errs);
        check_sl(fetch_ok, '0', "wait holds the fetch", errs);
        check_sl(dx1_flush, '1', "wait inserts a bubble", errs);
        tick;
        check_sl(halted, '0', "waiting HLT does not halt", errs);
        mispredict <= '1';
        wait for 1 ns;
        check_sl(stall, '0', "mispredict kills the wait", errs);
        mispredict <= '0'; x2_op <= x1_op; x1_op <= X2_NOP;
        wait for 1 ns;
        check_sl(stall, '0', "no wait for Jcc in X2", errs);
        idle;
      end loop;
    end loop;
    x1_op <= X2_JZ;
    wait for 1 ns;
    check_sl(stall, '0', "other instructions do not wait", errs);
    idle;
    x1_op <= X2_WB_ALU; d_is_swap <= '1';
    wait for 1 ns;
    check_sl(stall, '0', "SWAP waits only for a Jcc", errs);
    idle;

    ---------------------------------------------------------------- HLT
    d_flow <= FLOW_HLT; mispredict <= '1';
    wait for 1 ns;
    tick;
    check_sl(halted, '0', "flushed HLT does not halt", errs);
    mispredict <= '0';
    wait for 1 ns;
    check_sl(fetch_ok, '0', "HLT holds PC", errs);
    tick;
    d_flow <= FLOW_NONE;
    wait for 1 ns;
    check_sl(halted, '1', "halted", errs);
    check_sl(fetch_ok, '0', "PC frozen", errs);
    tick; tick;
    check_sl(halted, '1', "stays halted", errs);

    ---------------------------------------------------------------- boot / reset
    reset <= '1'; tick; reset <= '0';
    check_sl(halted, '0', "reset clears halted", errs);
    boot_busy <= '1';
    wait for 1 ns;
    check_sl(fetch_ok, '0', "boot_busy holds PC", errs);
    d_redirect_req <= '1';
    wait for 1 ns;
    check_sl(d_redirect, '0', "boot_busy blocks D redirect", errs);
    check_sl(fetch_ok, '0', "boot_busy holds PC during vector", errs);
    boot_busy <= '0';
    wait for 1 ns;
    check_sl(d_redirect, '1', "boot vector redirects after boot_busy", errs);
    check_sl(fetch_ok, '1', "boot vector loads PC <- M[0]", errs);
    idle;

    finish_tb("tb_hazard_unit", errs);
    wait;
  end process;
end architecture sim;
