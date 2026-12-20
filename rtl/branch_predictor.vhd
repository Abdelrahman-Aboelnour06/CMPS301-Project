-------------------------------------------------------------------------------
-- branch_predictor.vhd -- 2-bit dynamic predictor (bonus).
-- 2**IDX saturating counters, indexed by the low PC bits. The target is the
-- instruction's own immediate, so no target buffer is needed (Q&A 43). The
-- table is read while the jump leaves the instruction memory and updated when
-- the jump resolves in X2. Counters start at "10" (weakly taken), i.e. with the
-- static predictor's answer.
-- Instantiated only when top's generic DYNAMIC_PREDICTION is true; with the
-- generic false (the ranked build) it does not exist.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity branch_predictor is
  generic (
    IDX : positive := 4
  );
  port (
    clk     : in  std_logic;
    reset   : in  std_logic;
    rd_idx  : in  std_logic_vector(IDX-1 downto 0);
    predict : out std_logic;
    we      : in  std_logic;
    wr_idx  : in  std_logic_vector(IDX-1 downto 0);
    taken   : in  std_logic
  );
end entity branch_predictor;

architecture rtl of branch_predictor is
  type table_t is array (natural range <>) of std_logic_vector(1 downto 0);
  signal t : table_t(0 to 2**IDX-1) := (others => "10");
  attribute ramstyle : string;
  attribute ramstyle of t : signal is "logic";
begin
  process (clk)
    variable i : natural range 0 to 2**IDX-1;
    variable c : std_logic_vector(1 downto 0);
  begin
    if rising_edge(clk) then
      if reset = '1' then
        t <= (others => "10");
      elsif we = '1' then
        i := to_integer(unsigned(wr_idx));
        c := t(i);
        case c is
          when "00"   => t(i) <= '0' & taken;
          when "01"   => t(i) <= taken & '0';
          when "10"   => t(i) <= taken & '1';
          when others => t(i) <= '1' & taken;
        end case;
      end if;
    end if;
  end process;
  predict <= t(to_integer(unsigned(rd_idx)))(1);
end architecture rtl;
