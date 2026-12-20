-------------------------------------------------------------------------------
-- rotator.vhd -- 32-bit rotate left by 8*q + 3*u + t (decoded in D).
-- Three mux levels, two bits per ALM in each.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity rotator is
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
  signal b, c, e : word_t;
  attribute keep : boolean;
  attribute keep of b, c, e : signal is KEEP_LEVELS;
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

  with rot.u select c <=
    b          when "00",
    rotl(b, 3) when "01",
    rotl(b, 6) when others;
  with rot.t select e <=
    c          when "00",
    rotl(c, 1) when "01",
    rotl(c, 2) when others;
  y <= e;
end architecture rtl;
