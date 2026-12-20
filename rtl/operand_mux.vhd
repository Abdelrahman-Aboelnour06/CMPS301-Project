-------------------------------------------------------------------------------
-- operand_mux.vhd -- one X1 operand: register read + forwarding + one external
-- source (IN.PORT on port A, the aux word on port B).
--
-- Shaped for the Cyclone V ALM (8 inputs):
--   * the 4:1 read muxes of the two ports have the same data inputs and private
--     selects: a 4x2 crossbar, one ALM for both ports;
--   * the remaining levels are 3:1 muxes (5-input functions, two per ALM), so
--     forwarding and the external source use the spare input of a level that is
--     needed anyway.
-- cpu_pkg.READ_MUX4 = false selects a tree of 3:1 muxes only.
-- The selects are decided in D (forward_unit.vhd) and registered in D/X1.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity operand_mux is
  generic (
    W_BYPASS : boolean := false            -- needed only by a rising-edge RF
  );
  port (
    regs   : in  reg_array_t;
    x2_res : in  word_t;
    m_res  : in  word_t;
    w_res  : in  word_t;
    ext    : in  word_t;
    sel    : in  opsel_t;
    y      : out word_t
  );
end entity operand_mux;

architecture rtl of operand_mux is
  signal g0, g1, g2, g, gw, y_i : word_t;
  attribute keep : boolean;
  attribute keep of g0, g1, g2, g, y_i : signal is KEEP_LEVELS;
begin
  mux3 : if not READ_MUX4 generate
    with sel.ra select g0 <=
      regs(0) when "00",
      regs(1) when "01",
      regs(2) when others;

    with sel.ra select g1 <=
      regs(4) when "00",
      regs(5) when "01",
      regs(3) when others;

    g2 <= x2_res  when sel.hi = '0' else
          regs(6) when sel.ra(0) = '0' else
          regs(7);
  end generate;

  mux4 : if READ_MUX4 generate
    with sel.ra select g0 <=
      regs(0) when "00",
      regs(1) when "01",
      regs(2) when "10",
      regs(3) when others;
    with sel.ra select g1 <=
      regs(4) when "00",
      regs(5) when "01",
      regs(6) when "10",
      regs(7) when others;
    g2 <= x2_res;
  end generate;

  with sel.grp select g <=
    g0 when "00",
    g1 when "01",
    g2 when others;

  no_byp : if not W_BYPASS generate
    gw <= g;
  end generate;
  byp : if W_BYPASS generate
    gw <= w_res when sel.w = '1' else g;
  end generate;

  y_i <= ext   when sel.ext = '1' else
         m_res when sel.m   = '1' else
         gw;
  y <= y_i;
end architecture rtl;
