-------------------------------------------------------------------------------
-- x2_m.vhd -- X2/M pipeline register (38 FFs: 3 control + 35 datapath).
-- reset / flush clear ONLY ctrl_r (has priority over en); datapath FFs update
-- strictly on en = '1' with no reset or flush gating.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity x2_m is
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    en    : in  std_logic;
    flush : in  std_logic;
    d_in  : in  x2_m_t;
    d_out : out x2_m_t
  );
end entity x2_m;

architecture rtl of x2_m is
  signal ctrl_r : m_op_t  := M_NOP;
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
        ctrl_r <= M_NOP;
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
