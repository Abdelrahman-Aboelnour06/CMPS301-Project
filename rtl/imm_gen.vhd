-------------------------------------------------------------------------------
-- imm_gen.vhd -- D stage: the 32-bit "aux" operand and the shift decode.
--
--   aux = pc    link value: return address, or fall-through PC of a branch
--                predicted taken
--         imm   IADD (sign-extended); LDM, LDD/STD offset and branch target
--               (zero-extended)
--         mask  SHL / SHR
--         0     INC  (a + 0 + 1)
--
-- The shift amount is always an immediate, so it is fully decoded here:
--   SHL s = rotl(a, s)        and  (bits i >= s)
--   SHR s = rotl(a, 32 - s)   and  (bits i <= 31 - s)
-- X1 then needs one rotator and the AND that the ALU already has, rather than
-- a two-direction shifter. The last bit shifted out is bit 0 (SHL) or bit 31
-- (SHR) of the rotated word.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity imm_gen is
  port (
    pc      : in  word_t;
    imm     : in  std_logic_vector(15 downto 0);
    use_pc  : in  std_logic;
    is_sh   : in  std_logic;
    is_inc  : in  std_logic;
    is_iadd : in  std_logic;
    right   : in  std_logic;               -- '1' SHR, '0' SHL
    aux     : out word_t;
    rot     : out rot_t;
    sh_nz   : out std_logic                -- shift amount /= 0
  );
end entity imm_gen;

architecture rtl of imm_gen is
  signal p, q : std_logic_vector(3 downto 0);   -- per byte: above / at the edge
  signal f    : std_logic_vector(7 downto 0);   -- position within the edge byte
  signal mask : std_logic_vector(15 downto 0);
  signal sel  : sel2_t;
  attribute keep : boolean;
  attribute keep of p, q, f, mask, sel : signal is KEEP_LEVELS;
begin
  -- Shift mask: bit i is set when i >= s (SHL) or 31-i >= s (SHR). Bit i of
  -- byte h, position l:  p(h) or (q(h) and f(l)).  Written with bitwise logic
  -- so that synthesis does not build comparators. For the upper half-word p
  -- and q also carry the sign extension, which saves a separate mux level.
  process (imm, right, is_sh, is_iadd)
    variable h : unsigned(1 downto 0);
    variable n : unsigned(2 downto 0);
    variable gt, eq, ge : std_logic;
  begin
    for i in 0 to 3 loop
      h  := to_unsigned(i, 2);
      gt := '0';
      eq := '1';
      for k in 1 downto 0 loop
        gt := gt or (eq and (h(k) xor right) and not imm(3 + k));
        eq := eq and not (h(k) xor right xor imm(3 + k));
      end loop;
      if i >= 2 then
        p(i) <= (is_sh and gt) or (is_iadd and imm(15));
        q(i) <= is_sh and eq;
      else
        p(i) <= gt;
        q(i) <= eq;
      end if;
    end loop;
    for i in 0 to 7 loop
      n  := to_unsigned(i, 3);
      ge := '1';
      for k in 0 to 2 loop
        if (n(k) xor right) /= imm(k) then
          ge := not imm(k);
        end if;
      end loop;
      f(i) <= ge;
    end loop;
  end process;

  low : for i in 0 to 15 generate
    mask(i) <= p(i / 8) or (q(i / 8) and f(i mod 8));
  end generate;

  sel <= "00" when use_pc = '1' else
         "01" when is_sh  = '1' else
         "10" when is_inc = '1' else
         "11";
  with sel select aux(15 downto 0) <=
    pc(15 downto 0) when "00",
    mask            when "01",
    x"0000"         when "10",
    imm             when others;

  high : for i in 16 to 31 generate
    aux(i) <= pc(i) when use_pc = '1' else
              p(i / 8) or (q(i / 8) and f(i mod 8));
  end generate;

  -- Rotate-left amount r = s (SHL) or 32 - s (SHR), split into digits.
  process (imm, right)
    variable r   : std_logic_vector(4 downto 0);
    variable nz  : std_logic;
  begin
    nz := '0';
    for k in 0 to 4 loop
      r(k) := imm(k) xor (right and nz);
      nz   := nz or imm(k);
    end loop;
    rot.q <= r(4 downto 3);
    rot.r <= not (r(4) xor r(3)) & not r(3);   -- q - 1
    case r(2 downto 0) is                  -- 0..7 = 3*u + t
      when "000"  => rot.u <= "00"; rot.t <= "00";
      when "001"  => rot.u <= "00"; rot.t <= "01";
      when "010"  => rot.u <= "00"; rot.t <= "10";
      when "011"  => rot.u <= "01"; rot.t <= "00";
      when "100"  => rot.u <= "01"; rot.t <= "01";
      when "101"  => rot.u <= "01"; rot.t <= "10";
      when "110"  => rot.u <= "10"; rot.t <= "00";
      when others => rot.u <= "10"; rot.t <= "01";
    end case;
  end process;

  sh_nz <= to_sl(imm(4 downto 0) /= "00000");
end architecture rtl;
