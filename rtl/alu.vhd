-------------------------------------------------------------------------------
-- alu.vhd -- X1 ALU: one 32-bit adder, one 33-bit logic-only barrel shifter
-- (SHL via bit reversal, no DSP blocks), and an output mux.
-- The adder computes F0(a,b) + F1(b) + cin, so it also does AND and the
-- pass-throughs: F0 and F1 fit in the LUTs in front of the carry chain, and no
-- separate logic unit is needed. NOT is a + 0 inverted in the output mux.
-- PASSB is a + b: operand a must be 0 (D clears it when no register is read).
--
--   op         y                 z  n  c                     cv
--   PASSA      a                 *  *  -                     0
--   NOT        not a             *  *  -                     0
--   INC        a + 1             *  *  carry out             1
--   SUB        a - b             *  *  borrow (a < b, unsig) 1
--   AND        a and b           *  *  -                     0
--   ADD        a + b             *  *  carry out             1
--   SHR        a >> s (logical)  *  *  last bit out a(s-1)   1 if s/=0
--   SHL        a << s            *  *  last bit out a(32-s)  1 if s/=0
--   PASSB      b  (a must be 0)  *  *  -                     0
--   SETC       a                 *  *  1                     1
--   IN         in_port           *  *  -                     0
-- z = (y = 0), n = y(31). cv = '1' means c is meaningful (C is updated).
-- s = shamt = Imm[4:0].
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity alu is
  port (
    a       : in  word_t;
    b       : in  word_t;
    in_port : in  word_t;
    shamt   : in  std_logic_vector(4 downto 0);
    op      : in  aluop_t;
    y       : out word_t;
    z       : out std_logic;
    n       : out std_logic;
    c       : out std_logic;
    cv      : out std_logic
  );
end entity alu;

architecture rtl of alu is

  function reverse(v : unsigned(WIDTH-1 downto 0)) return unsigned is
    variable r : unsigned(WIDTH-1 downto 0);
  begin
    for i in 0 to WIDTH-1 loop
      r(i) := v(WIDTH-1-i);
    end loop;
    return r;
  end function;

  signal y_i : word_t;

begin

  process (a, b, in_port, shamt, op)
    variable s34     : unsigned(WIDTH+1 downto 0);
    variable f0      : word_t;
    variable f1      : word_t;
    variable cin     : std_logic;
    variable is_sub  : std_logic;
    variable add_r   : word_t;
    variable shift_r : word_t;
    variable r       : word_t;
    variable x       : unsigned(WIDTH-1 downto 0);
    variable sh33    : unsigned(WIDTH downto 0);
    variable sh      : unsigned(WIDTH-1 downto 0);
    variable cc      : std_logic;
    variable cvv     : std_logic;
    variable k       : natural range 0 to 31;
  begin
    -- 1. Adder: f0 + f1 + cin
    --   ADD, PASSB : a + b            SUB : a + not b + 1
    --   AND        : (a and b) + 0    INC : a + 0 + 1
    --   others     : a + 0
    f0     := a;
    f1     := WORD_ZERO;
    cin    := '0';
    is_sub := '0';
    if op = ALU_ADD or op = ALU_PASSB then
      f1 := b;
    elsif op = ALU_SUB then
      f1     := not b;
      cin    := '1';
      is_sub := '1';
    elsif op = ALU_AND then
      f0 := a and b;
    end if;
    if op = ALU_INC then
      cin := '1';
    end if;
    s34   := ('0' & unsigned(f0) & cin) + ('0' & unsigned(f1) & cin);
    add_r := std_logic_vector(s34(WIDTH downto 1));

    -- 2. Single 33-bit barrel shifter: SHR / SHL
    k := to_integer(unsigned(shamt));
    if op = ALU_SHL then
      x := reverse(unsigned(a));
    else
      x := unsigned(a);
    end if;
    sh33 := shift_right(x & '0', k);
    sh   := sh33(WIDTH downto 1);
    if op = ALU_SHL then
      shift_r := std_logic_vector(reverse(sh));
    else
      shift_r := std_logic_vector(sh);
    end if;

    -- 3. Output mux (sum, inverted sum, shifter, IN.PORT) + carry selection
    cc  := '0';
    cvv := '0';
    case op is
      when ALU_INC | ALU_ADD | ALU_SUB =>
        r   := add_r;
        cc  := s34(WIDTH+1) xor is_sub;
        cvv := '1';
      when ALU_SHL | ALU_SHR =>
        r := shift_r;
        if k > 0 then
          cc  := sh33(0);
          cvv := '1';
        end if;
      when ALU_IN =>
        r := in_port;
      when ALU_NOT =>
        r := not add_r;
      when ALU_SETC =>
        r   := add_r;
        cc  := '1';
        cvv := '1';
      when others =>
        r := add_r;
    end case;

    y_i <= r;
    c   <= cc;
    cv  <= cvv;
  end process;

  y <= y_i;
  z <= '1' when y_i = WORD_ZERO else '0';
  n <= y_i(WIDTH-1);

end architecture rtl;
