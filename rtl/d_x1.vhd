-------------------------------------------------------------------------------
-- d_x1.vhd -- D/X1 pipeline register (95 FFs: 10 control + 85 datapath).
-- reset / flush clear ONLY ctrl_r (has priority over en); datapath FFs update
-- strictly on en = '1' with no reset or flush gating.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity d_x1 is
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    en    : in  std_logic;
    flush : in  std_logic;
    d_in  : in  d_x1_t;
    d_out : out d_x1_t
  );
end entity d_x1;

architecture rtl of d_x1 is
  signal ctrl_r : dx1_ctrl_t := DX1_CTRL_NOP;
  signal opa_r  : word_t     := WORD_ZERO;
  signal opb_r  : word_t     := WORD_ZERO;
  signal ra1_r  : raddr_t    := "000";
  signal ra2_r  : raddr_t    := "000";
  signal wa1_r  : raddr_t    := "000";
  signal off_r  : maddr_t    := MADDR_ZERO;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or flush = '1' then
        ctrl_r <= DX1_CTRL_NOP;
      elsif en = '1' then
        ctrl_r <= d_in.control;
      end if;

      if en = '1' then
        opa_r <= d_in.operand_a;
        opb_r <= d_in.operand_b;
        ra1_r <= d_in.read_addr_1;
        ra2_r <= d_in.read_addr_2;
        wa1_r <= d_in.write_addr_1;
        off_r <= d_in.offset;
      end if;
    end if;
  end process;

  d_out <= (
    control      => ctrl_r,
    operand_a    => opa_r,
    operand_b    => opb_r,
    read_addr_1  => ra1_r,
    read_addr_2  => ra2_r,
    write_addr_1 => wa1_r,
    offset       => off_r);
end architecture rtl;
