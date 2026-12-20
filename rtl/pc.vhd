-------------------------------------------------------------------------------
-- pc.vhd -- F stage: fetch-address select and the 32-bit program counter.
--
--   fetch = RAM word        RET / RTI in M
--           X2 recovery PC  mispredicted conditional jump in X2
--           D target        JMP, CALL, INT, vector word, predicted-taken Jcc
--           PC              otherwise
--   PC   <- fetch + inc     inc = '1' when the word at "fetch" is consumed
--
-- The redirect target goes to the RAM address in the same cycle in which it is
-- known, so a taken jump has no bubble. Holding the PC is "+0" (no clock
-- enable). "fetch" is the address on the instruction-memory port; the PC
-- register is the address of the next word that has not been fetched yet.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity pc is
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    sel_m    : in  std_logic;
    sel_x2   : in  std_logic;
    sel_d    : in  std_logic;
    m_target : in  word_t;
    x2_target: in  word_t;
    d_target : in  word_t;
    d_vector : in  std_logic;              -- D holds a 32-bit vector word
    d_rd_vec : in  std_logic;              -- D wants a vector: read M[vec_addr]
    vec_addr : in  sel2_t;
    inc      : in  std_logic;
    fetch    : out word_t;
    pc_q     : out word_t
  );
end entity pc;

architecture rtl of pc is
  signal pc_r  : word_t := (others => '0');
  signal t, f  : word_t;
  signal s, s_hi, s_lo : sel2_t;
  attribute keep : boolean;
  attribute keep of t, s_hi, s_lo : signal is KEEP_LEVELS;
  signal sum   : unsigned(32 downto 0);
begin
  -- sel_m and sel_x2 are mutually exclusive: nothing is fetched behind a RET
  s <= "01" when sel_m  = '1' else
       "10" when sel_x2 = '1' else
       "00";

  -- Each target bit is one 5-input function; the fourth select state is 0.
  -- D targets: a vector word is a full 32-bit address; a jump immediate is
  -- zero-extended from 16 bits; a vector fetch reads M[1..3]. For the latter
  -- bits 15:12 are irrelevant: only the RAM address matters, the vector word
  -- redirects again one cycle later.
  s_hi <= "11" when s = "00" and d_vector = '0' else s;
  s_lo <= "11" when s = "00" and d_rd_vec = '1' else s;
  process (s, s_hi, s_lo, m_target, x2_target, d_target, vec_addr)
    variable k : sel2_t;
  begin
    for i in 0 to 31 loop
      if    i >= 16       then k := s_hi;
      elsif i >= MEMINDEX then k := s;
      else                     k := s_lo;
      end if;
      case k is
        when "01"   => t(i) <= m_target(i);
        when "10"   => t(i) <= x2_target(i);
        when "00"   => t(i) <= d_target(i);
        when others => t(i) <= '0';
      end case;
    end loop;
    for i in 0 to 1 loop
      if s_lo = "11" then t(i) <= vec_addr(i); end if;
    end loop;
  end process;

  f   <= t when (sel_m or sel_x2 or sel_d) = '1' else pc_r;
  sum <= unsigned(f & inc) + unsigned(WORD_ZERO & inc);

  process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        pc_r <= (others => '0');
      else
        pc_r <= std_logic_vector(sum(32 downto 1));
      end if;
    end if;
  end process;

  fetch <= f;
  pc_q  <= pc_r;
end architecture rtl;
