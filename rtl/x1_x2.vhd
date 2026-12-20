-------------------------------------------------------------------------------
-- x1_x2.vhd -- X1/X2 pipeline register (63 FFs: 4 control + 59 datapath).
-- reset / flush clear ONLY ctrl_r (has priority over en); datapath FFs update
-- strictly on en = '1' with no reset or flush gating.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity x1_x2 is
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    en    : in  std_logic;
    flush : in  std_logic;
    d_in  : in  x1_x2_t;
    d_out : out x1_x2_t
  );
end entity x1_x2;

architecture rtl of x1_x2 is
  signal ctrl_r : x2_op_t := X2_NOP;
  signal res1_r : word_t  := WORD_ZERO;
  signal base_r : maddr_t := MADDR_ZERO;
  signal off_r  : maddr_t := MADDR_ZERO;
  signal wa1_r  : raddr_t := "000";
  -- Keep one copy of each pipeline bit: stops Quartus duplicating them
  attribute dont_replicate : boolean;
  attribute dont_replicate of ctrl_r : signal is true;
  attribute dont_replicate of res1_r : signal is true;
  attribute dont_replicate of base_r : signal is true;
  attribute dont_replicate of off_r : signal is true;
  attribute dont_replicate of wa1_r : signal is true;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or flush = '1' then
        ctrl_r <= X2_NOP;
      elsif en = '1' then
        ctrl_r <= d_in.control;
      end if;

      if en = '1' then
        res1_r <= d_in.result_1;
        base_r <= d_in.base_b;
        off_r  <= d_in.offset;
        wa1_r  <= d_in.write_addr_1;
      end if;
    end if;
  end process;

  d_out <= (
    control      => ctrl_r,
    result_1     => res1_r,
    base_b       => base_r,
    offset       => off_r,
    write_addr_1 => wa1_r);
end architecture rtl;
