-------------------------------------------------------------------------------
-- rotator.vhd -- 32-bit rotate left by 8*q + 3*u + t (decoded in D).
--   USE_DSP = false : three mux levels, two bits per ALM in each.
--   USE_DSP = true  : the fine rotation (0..7) is a multiplication by a one-hot
--                     number in one DSP block. Optional: the project documents
--                     do not say whether DSP blocks are acceptable.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity rotator is
  generic (
    USE_DSP : boolean := false
  );
  port (
    a   : in  word_t;
    rot : in  rot_t;
    y   : out word_t
  );
end entity rotator;

architecture rtl of rotator is
  function rotl(v : word_t; n : natural) return word_t is
    variable r : word_t;
  begin
    for i in 0 to 31 loop
      r((i + n) mod 32) := v(i);
    end loop;
    return r;
  end function;
  signal b : word_t;
  attribute keep : boolean;
  attribute keep of b : signal is KEEP_LEVELS;
begin
  -- Rotate by 8*q. Result bytes 0 and 1 (and likewise 2 and 3) are selected
  -- from the same four source bytes; byte 1 uses the select r = q - 1 so that
  -- both are the SAME 4:1 function: a 4x2 crossbar, one ALM for two bits.
  with rot.q select b(7 downto 0) <=
    a(7 downto 0)   when "00",
    a(31 downto 24) when "01",
    a(23 downto 16) when "10",
    a(15 downto 8)  when others;
  with rot.r select b(15 downto 8) <=
    a(7 downto 0)   when "00",
    a(31 downto 24) when "01",
    a(23 downto 16) when "10",
    a(15 downto 8)  when others;
  with rot.q select b(23 downto 16) <=
    a(23 downto 16) when "00",
    a(15 downto 8)  when "01",
    a(7 downto 0)   when "10",
    a(31 downto 24) when others;
  with rot.r select b(31 downto 24) <=
    a(23 downto 16) when "00",
    a(15 downto 8)  when "01",
    a(7 downto 0)   when "10",
    a(31 downto 24) when others;

  lut : if not USE_DSP generate
    signal c, e : word_t;
    attribute keep of c, e : signal is KEEP_LEVELS;
  begin
    with rot.u select c <=
      b          when "00",
      rotl(b, 3) when "01",
      rotl(b, 6) when others;
    with rot.t select e <=
      c          when "00",
      rotl(c, 1) when "01",
      rotl(c, 2) when others;
    y <= e;
  end generate;

  dsp : if USE_DSP generate
    signal k      : unsigned(7 downto 0);
    signal lo, hi : unsigned(23 downto 0);
  begin
    process (rot)
      variable n : natural range 0 to 15;
    begin
      n := 3 * to_integer(unsigned(rot.u)) + to_integer(unsigned(rot.t));
      for i in 0 to 7 loop
        k(i) <= to_sl(n = i);
      end loop;
    end process;
    lo <= unsigned(b(15 downto 0))  * k;
    hi <= unsigned(b(31 downto 16)) * k;
    y(7 downto 0)   <= std_logic_vector(lo(7 downto 0) or hi(23 downto 16));
    y(15 downto 8)  <= std_logic_vector(lo(15 downto 8));
    y(23 downto 16) <= std_logic_vector(lo(23 downto 16) or hi(7 downto 0));
    y(31 downto 24) <= std_logic_vector(hi(15 downto 8));
  end generate;
end architecture rtl;
