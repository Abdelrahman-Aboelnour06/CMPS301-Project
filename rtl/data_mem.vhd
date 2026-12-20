library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity data_mem is
  generic (
    INIT : mem_t := MEM_ZERO
  );
  port (
    clk    : in  std_logic;
    -- Port A (fetch)
    addr_a : in  maddr_t;
    en_a   : in  std_logic;
    q_a    : out word_t;
    -- Port B (load / store)
    addr_b : in  maddr_t;
    we_b   : in  std_logic;
    din_b  : in  word_t;
    q_b    : out word_t
  );
end entity data_mem;

architecture rtl of data_mem is
  signal ram : mem_t := INIT;
  attribute ram_init_file : string;
  attribute ram_init_file of ram : signal is "program.mif";
  attribute ramstyle : string;
  attribute ramstyle of ram : signal is "M10K, no_rw_check";

  signal qa_raw     : word_t    := (others => '0');
  signal qb_r       : word_t    := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      -- Port A: pure BRAM read
      if en_a = '1' then
        qa_raw <= ram(to_integer(unsigned(addr_a)));
      end if;

      -- Port B: read-before-write (old data on a same-address write)
      qb_r <= ram(to_integer(unsigned(addr_b)));
      if we_b = '1' then
        ram(to_integer(unsigned(addr_b))) <= din_b;
      end if;
    end if;
  end process;

  q_a <= qa_raw;
  q_b <= qb_r;
end architecture rtl;