-------------------------------------------------------------------------------
-- top_wrap.vhd -- Quartus-only wrapper around top: 6 pins instead of ~390.
--
-- Not part of the design and not used in simulation. It exists so the whole
-- processor fits the FPGA's I/O when you only want ALM / register / Fmax
-- numbers.
--   in_port  : a 32-bit shift register fed from one pin (the processor still
--              sees a real, unknown IN.PORT, so the IN path is not optimised
--              away).
--   out_port : XOR-reduced to one pin (so OUT.PORT and everything behind it
--              is kept).
--   R_values, pc_out, sp_out, ccr_out are left open: they are only
--              observation copies of nets the processor itself uses.
-- Cost of the wrapper: 32 registers and about 7 ALMs, the same for every
-- version of the design. In the entity report read the row of the "top"
-- instance, or subtract the wrapper's own row.
-- Set the top-level entity to top_wrap, and add every rtl/*.vhd.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity top_wrap is
  generic (
    DYNAMIC_PREDICTION : boolean := false   -- false: the ranked build
  );
  port (
    clk     : in  std_logic;
    reset   : in  std_logic;
    intr_in : in  std_logic;
    in_si   : in  std_logic;                -- serial input to IN.PORT
    out_xor : out std_logic;                -- XOR of OUT.PORT
    halted  : out std_logic
  );
end entity top_wrap;

architecture rtl of top_wrap is
  signal in_sr    : std_logic_vector(31 downto 0) := (others => '0');
  signal out_port : std_logic_vector(31 downto 0);
  signal halted_i : std_logic;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      in_sr <= in_sr(30 downto 0) & in_si;
    end if;
  end process;

  u_top : entity work.top
    generic map (DYNAMIC_PREDICTION => DYNAMIC_PREDICTION)
    port map (
      clk      => clk,
      reset    => reset,
      intr_in  => intr_in,
      in_port  => in_sr,
      out_port => out_port,
      R_values => open,
      pc_out   => open,
      sp_out   => open,
      ccr_out  => open,
      halted   => halted_i);

  process (out_port)
    variable x : std_logic;
  begin
    x := '0';
    for i in out_port'range loop
      x := x xor out_port(i);
    end loop;
    out_xor <= x;
  end process;

  halted <= halted_i;
end architecture rtl;
