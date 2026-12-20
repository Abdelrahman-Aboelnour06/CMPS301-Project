-------------------------------------------------------------------------------
-- m_w.vhd -- M/W pipeline register (38 FFs: 3 control + 35 datapath).
-- reset / flush clear ONLY ctrl_r (has priority over en); datapath FFs update
-- strictly on en = '1' with no reset or flush gating.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity m_w is
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    en    : in  std_logic;
    flush : in  std_logic;
    d_in  : in  m_w_t;
    d_out : out m_w_t
  );
end entity m_w;

architecture rtl of m_w is
  signal ctrl_r : w_op_t  := W_NOP;
  signal res1_r : word_t  := WORD_ZERO;
  signal wa1_r  : raddr_t := "000";
  -- Keep one copy of each pipeline bit: stops Quartus duplicating them
  attribute dont_replicate : boolean;
  attribute dont_replicate of ctrl_r : signal is true;
  attribute dont_replicate of res1_r : signal is true;
  attribute dont_replicate of wa1_r : signal is true;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or flush = '1' then
        ctrl_r <= W_NOP;
      elsif en = '1' then
        ctrl_r <= d_in.control;
      end if;

      if en = '1' then
        res1_r <= d_in.result_1;
        wa1_r  <= d_in.write_addr_1;
      end if;
    end if;
  end process;

  d_out <= (
    control      => ctrl_r,
    result_1     => res1_r,
    write_addr_1 => wa1_r);
end architecture rtl;
