library ieee;
use ieee.std_logic_1164.all;
use work.cpu_pkg.all;

entity instr_mem is
  port (
    pc       : in  word_t;      -- current PC (address being fetched)
    hold     : in  std_logic;   -- '1' = keep the previously fetched word
    ram_addr : out maddr_t;     -- to data_mem Port A
    ram_en   : out std_logic;   -- to data_mem Port A clock enable
    ram_q    : in  word_t;      -- registered Port-A data from data_mem
    instr    : out word_t       -- instruction word for the D stage
  );
end entity instr_mem;

architecture rtl of instr_mem is
begin
  ram_addr <= pc(MEMINDEX-1 downto 0);
  ram_en   <= not hold;
  instr    <= ram_q;
end architecture rtl;
