-------------------------------------------------------------------------------
-- tb_d_x1.vhd -- directed self-checking testbench for d_x1.vhd
-- Reset to bubble, capture of every field, hold (en = 0), flush -> bubble
-- without unnecessarily clocking datapath on en = 0, flush priority over en.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_d_x1 is
end entity tb_d_x1;

architecture sim of tb_d_x1 is
  signal clk, reset : std_logic := '1';
  signal en, flush  : std_logic := '0';
  signal d_in       : d_x1_t := D_X1_NOP;
  signal d_out      : d_x1_t;

  constant C_ADD : dx1_ctrl_t := (
    alu_operation   => ALU_ADD,
    reads_operand_a => '1',
    reads_operand_b => '1',
    x2_op           => X2_WB_ALU);
begin
  clk <= not clk after 5 ns;

  dut : entity work.d_x1
    port map (clk => clk, reset => reset, en => en, flush => flush,
              d_in => d_in, d_out => d_out);

  stim : process
    variable errs : natural := 0;
    procedure tick is
    begin
      wait until rising_edge(clk);
      wait for 1 ns;
    end procedure;
  begin
    en <= '1';
    wait for 1 ns;
    d_in.control <= C_ADD;
    d_in.operand_a <= x"11111111"; d_in.operand_b <= x"22222222";
    d_in.fwd_sel_a <= "01"; d_in.fwd_sel_b <= "10"; d_in.write_addr_1 <= "011";
    d_in.offset <= x"ABC"; d_in.rot <= ("01", "10", "11", "10");
    tick;
    check(d_out.control = DX1_CTRL_NOP, "reset -> bubble", errs);

    reset <= '0'; tick;
    check(d_out.control = C_ADD, "capture ctrl", errs);
    check_eq(d_out.operand_a, x"11111111", "capture a", errs);
    check_eq(d_out.operand_b, x"22222222", "capture b", errs);
    check_eq(d_out.fwd_sel_a, "01", "capture sel_a", errs);
    check_eq(d_out.fwd_sel_b, "10", "capture sel_b", errs);
    check_eq(d_out.write_addr_1, "011", "capture wa1", errs);
    check_eq(d_out.offset, x"ABC", "capture offset", errs);
    check(d_out.rot = ("01", "10", "11", "10"), "capture rot", errs);

    -- hold
    en <= '0'; d_in.operand_a <= x"FFFFFFFF"; d_in.control <= DX1_CTRL_NOP; tick;
    check(d_out.control = C_ADD, "hold ctrl", errs);
    check_eq(d_out.operand_a, x"11111111", "hold a", errs);

    -- flush while en = 0: control cleared, datapath held (not unnecessarily clocked)
    flush <= '1'; tick;
    check(d_out.control = DX1_CTRL_NOP, "flush beats hold", errs);
    check_eq(d_out.operand_a, x"11111111", "flush does not clock datapath when en=0", errs);

    -- flush with en = 1 and a valid control word
    en <= '1'; d_in.control <= C_ADD; tick;
    check(d_out.control = DX1_CTRL_NOP, "flush -> bubble", errs);
    check_eq(d_out.control.x2_op, X2_NOP, "bubble has X2_NOP", errs);

    flush <= '0'; tick;
    check(d_out.control = C_ADD, "normal again", errs);
    check_eq(d_out.operand_a, x"FFFFFFFF", "max a", errs);

    reset <= '1'; tick;
    check(d_out.control = DX1_CTRL_NOP, "reset again", errs);
    finish_tb("tb_d_x1", errs);
    wait;
  end process;
end architecture sim;
