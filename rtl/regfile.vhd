-------------------------------------------------------------------------------
-- regfile.vhd -- R0-R7, 8 x 32 flip-flops, one write port, all registers
-- visible (the read multiplexers are in operand_mux.vhd).
--   FALLING_WRITE = true  : written in the middle of the W cycle, so X1 reads
--                           the new value in the second half of that cycle.
--   FALLING_WRITE = false : written at the end of W; top.vhd then adds a W
--                           forwarding path.
-- Never mapped to RAM blocks (ramstyle "logic").
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity regfile is
  generic (
    FALLING_WRITE : boolean := true
  );
  port (
    clk   : in  std_logic;
    reset : in  std_logic;
    we    : in  std_logic;
    wa    : in  raddr_t;
    wd    : in  word_t;
    regs  : out reg_array_t
  );
end entity regfile;

architecture rtl of regfile is
  signal r : reg_array_t := (others => WORD_ZERO);
  attribute ramstyle : string;
  attribute ramstyle of r : signal is "logic";
begin
  fall : if FALLING_WRITE generate
    process (clk)
    begin
      if falling_edge(clk) then
        if reset = '1' then
          r <= (others => WORD_ZERO);
        elsif we = '1' then
          r(to_integer(unsigned(wa))) <= wd;
        end if;
      end if;
    end process;
  end generate;

  rise : if not FALLING_WRITE generate
    process (clk)
    begin
      if rising_edge(clk) then
        if reset = '1' then
          r <= (others => WORD_ZERO);
        elsif we = '1' then
          r(to_integer(unsigned(wa))) <= wd;
        end if;
      end if;
    end process;
  end generate;

  regs <= r;
end architecture rtl;
