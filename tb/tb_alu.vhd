-------------------------------------------------------------------------------
-- tb_alu.vhd -- control + imm_gen + alu together, as D and X1 use them:
-- every ALU instruction against the ISA definition with corner and random
-- operands; SHL / SHR for all 32 amounts; IN through operand B.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_alu is
end entity tb_alu;

architecture sim of tb_alu is
  signal op   : opcode_t := OP_NOP;
  signal ctrl : ctrl_t;
  signal dx1  : dx1_ctrl_t;
  signal a, b, pc, inp, aux, opb, y : word_t := WORD_ZERO;
  signal imm : std_logic_vector(15 downto 0) := x"0000";
  signal rot : rot_t;
  signal nz, right, upc, is_in, is_sh, is_inc, is_iadd, z, n, c : std_logic;

  function to_sl(v : boolean) return std_logic is
  begin
    if v then return '1'; else return '0'; end if;
  end function;
begin
  -- same wiring as top.vhd
  right   <= not op(0);
  upc     <= to_sl(ctrl.flow_op(3) = '0' and ctrl.flow_op /= FLOW_NONE);
  is_in   <= to_sl(op = OP_IN);
  is_sh   <= to_sl(op = OP_SHL or op = OP_SHR);
  is_inc  <= to_sl(op = OP_INC);
  is_iadd <= to_sl(op = OP_IADD);
  opb     <= b when dx1.reads_operand_b = '1' else aux;
  u_c : entity work.control port map (opcode => op, valid => '1', inject => '0', ctrl_raw => open, ctrl => ctrl, dx1 => dx1);
  u_i : entity work.imm_gen port map (pc, inp, imm, upc, is_in, is_sh, is_inc, is_iadd, right, aux, rot, nz);
  u_a : entity work.alu port map (a, opb, dx1.alu_operation(7 downto 4), rot,
                                  dx1.alu_operation(2), dx1.alu_operation(3), y, z, n, c);

  process
    variable s1, s2 : positive := 42;
    impure function rnd return word_t is
      variable r : real; variable v : word_t;
    begin
      for k in 0 to 3 loop
        uniform(s1, s2, r);
        v(8*k+7 downto 8*k) := std_logic_vector(to_unsigned(integer(trunc(r * 256.0)), 8));
      end loop;
      return v;
    end function;
    variable errs : natural := 0;
    type corner_t is array (0 to 6) of word_t;
    constant K : corner_t := (x"00000000", x"00000001", x"FFFFFFFF", x"80000000", x"7FFFFFFF",
                              x"0000FFFF", x"A5A5C3C3");
    procedure one(o : opcode_t; ra, rb : word_t; i : std_logic_vector(15 downto 0)) is
      variable e : unsigned(32 downto 0);
      variable ec, hasc, haszn : std_logic := '0';
      variable s : natural;
      variable sx : unsigned(32 downto 0);
      constant ua : unsigned(32 downto 0) := unsigned('0' & ra);
      constant ub : unsigned(32 downto 0) := unsigned('0' & rb);
    begin
      op <= o; a <= ra; b <= rb; imm <= i; pc <= not ra; inp <= rb xor x"5A5A00FF"; wait for 1 ns;
      sx := resize(unsigned(i), 33); if i(15) = '1' then sx(31 downto 16) := x"FFFF"; end if;
      s := to_integer(unsigned(i(4 downto 0)));
      haszn := '1';
      case o is
        when OP_ADD  => e := ua + ub; ec := e(32); hasc := '1';
        when OP_IADD => e := ua + sx; ec := e(32); hasc := '1';
        when OP_INC  => e := ua + 1;  ec := e(32); hasc := '1';
        when OP_SUB | OP_CMP => e := ua - ub; ec := to_sl(ua < ub); hasc := '1';
        when OP_AND  => e := ua and ub;
        when OP_NOT  => e := '0' & not ua(31 downto 0);
        when OP_SHL  => e := shift_left(ua, s);  if s > 0 then ec := ra(32 - s); hasc := '1'; end if;
        when OP_SHR  => e := shift_right(ua, s); if s > 0 then ec := ra(s - 1);  hasc := '1'; end if;
        when OP_IN   => e := '0' & (ub(31 downto 0) xor unsigned'(x"5A5A00FF")); haszn := '0';
        when OP_LDM  => e := resize(unsigned(i), 33); haszn := '0';
        when OP_CALL => e := '0' & unsigned(pc); haszn := '0';
        when OP_SETC => ec := '1'; hasc := '1'; haszn := '0'; e := unsigned('0' & y);
        when others  => e := ua; haszn := '0';   -- MOV, SWAP, OUT, PUSH, STD: pass A
      end case;
      check_eq(y, std_logic_vector(e(31 downto 0)), "result op " & to_string(o) & " imm " & to_hstring(i), errs);
      check_sl(alu_updates_zn(dx1.alu_operation), haszn, "zn_we " & to_string(o), errs);
      check_sl(dx1.alu_operation(0) and (nz or not is_sh), hasc, "c_we " & to_string(o), errs);
      if haszn = '1' then
        check_sl(z, to_sl(e(31 downto 0) = 0), "Z " & to_string(o), errs);
        check_sl(n, e(31), "N " & to_string(o), errs);
      end if;
      if hasc = '1' then check_sl(c, ec, "C " & to_string(o) & " imm " & to_hstring(i), errs); end if;
    end procedure;
    type ops_t is array (natural range <>) of opcode_t;
    constant OPS : ops_t := (OP_ADD, OP_IADD, OP_SUB, OP_CMP, OP_AND, OP_NOT, OP_LDM, OP_CALL,
                             OP_SETC, OP_MOV, OP_SWAP, OP_OUT, OP_IN, OP_PUSH, OP_STD);
    variable r : word_t;
  begin
    for o in OPS'range loop
      for i in K'range loop for j in K'range loop
        one(OPS(o), K(i), K(j), K(j)(15 downto 0));
      end loop; end loop;
      for t in 1 to 300 loop
        r := rnd; one(OPS(o), rnd, rnd, r(15 downto 0));
      end loop;
    end loop;
    for s in 0 to 31 loop
      for i in K'range loop
        one(OP_SHL, K(i), rnd, std_logic_vector(to_unsigned(s, 16)));
        one(OP_SHR, K(i), rnd, std_logic_vector(to_unsigned(s, 16)));
      end loop;
      for t in 1 to 40 loop
        -- bits above [4:0] of the amount are ignored (Q&A 38)
        r := rnd; r(4 downto 0) := std_logic_vector(to_unsigned(s, 5));
        one(OP_SHL, rnd, rnd, r(15 downto 0)); one(OP_SHR, rnd, rnd, r(15 downto 0));
      end loop;
    end loop;
    for i in K'range loop one(OP_INC, K(i), rnd, x"0000"); one(OP_INC, K(i), rnd, x"8001"); end loop;
    finish_tb("tb_alu", errs);
    wait;
  end process;
end architecture sim;
