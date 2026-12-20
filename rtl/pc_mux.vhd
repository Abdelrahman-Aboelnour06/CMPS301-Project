library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity pc_mux is
  port (
    pc_q        : in  maddr_t;
    w_target    : in  maddr_t;
    x2_target   : in  maddr_t;
    d_target    : in  maddr_t;
    sel_w       : in  std_logic;
    sel_x2      : in  std_logic;
    sel_d       : in  std_logic;
    fetch       : out maddr_t
  );
end entity pc_mux;

architecture rtl of pc_mux is
begin
  fetch <= w_target    when sel_w    = '1' else
           x2_target   when sel_x2   = '1' else
           d_target    when sel_d    = '1' else
           pc_q;
end architecture rtl;
