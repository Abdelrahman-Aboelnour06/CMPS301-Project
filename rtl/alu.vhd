-------------------------------------------------------------------------------
-- alu.vhd -- X1 ALU: rotator in front of one carry chain that also performs
-- the logic functions (function table in cpu_pkg.vhd).
--   z, n : from the result
--   c    : carry out (ADD, IADD, INC), borrow (SUB, CMP), 1 (SETC), or the
--          last bit shifted out (SHL, SHR)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity alu is
  generic (
    USE_DSP_SHIFT : boolean := false
  );
  port (
    a     : in  word_t;
    b     : in  word_t;
    fn    : in  alufn_t;
    rot   : in  rot_t;
    sh    : in  std_logic;                 -- shift operation
    right : in  std_logic;                 -- SHR (only looked at when sh = '1')
    y     : out word_t;
    z     : out std_logic;
    n     : out std_logic;
    c     : out std_logic
  );
end entity alu;

architecture rtl of alu is
  signal r      : word_t;
  signal f0, f1 : word_t;
  signal s      : unsigned(WIDTH+1 downto 0);
  signal y_i    : word_t;
begin
  u_rot : entity work.rotator
    generic map (USE_DSP => USE_DSP_SHIFT)
    port map (a => a, rot => rot, y => r);

  process (r, b, fn)
  begin
    for i in 0 to WIDTH-1 loop
      if fn(3) = '0' then
        f0(i) <= r(i) and fn(2);
        f1(i) <= b(i) xor fn(1);
      else
        f0(i) <= (not fn(2) and r(i) and b(i)) or (fn(2) and not r(i));
        f1(i) <= r(i) and not b(i) and fn(1);
      end if;
    end loop;
  end process;

  s   <= unsigned('0' & f0 & fn(0)) + unsigned('0' & f1 & fn(0));
  y_i <= std_logic_vector(s(WIDTH downto 1));

  y <= y_i;
  z <= to_sl(y_i = WORD_ZERO);
  n <= y_i(WIDTH-1);
  c <= s(WIDTH+1) xor fn(1) when sh = '0' else
       r(31)                when right = '1' else
       r(0);
end architecture rtl;
