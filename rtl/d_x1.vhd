-------------------------------------------------------------------------------
-- d_x1.vhd -- D/X1 pipeline register (107 FFs: 14 control + 93 datapath).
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
  signal sa_r   : std_logic_vector(1 downto 0) := "00";
  signal sb_r   : std_logic_vector(1 downto 0) := "00";
  signal wa1_r  : raddr_t    := "000";
  signal off_r  : maddr_t    := MADDR_ZERO;
  signal rot_r  : rot_t      := ROT_NONE;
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
        sa_r  <= d_in.fwd_sel_a;
        sb_r  <= d_in.fwd_sel_b;
        wa1_r <= d_in.write_addr_1;
        off_r <= d_in.offset;
        rot_r <= d_in.rot;
      end if;
    end if;
  end process;

  d_out <= (
    control      => ctrl_r,
    operand_a    => opa_r,
    operand_b    => opb_r,
    fwd_sel_a    => sa_r,
    fwd_sel_b    => sb_r,
    write_addr_1 => wa1_r,
    offset       => off_r,
    rot          => rot_r);
end architecture rtl;
