-------------------------------------------------------------------------------
-- cpu_pkg.vhd -- types, opcodes and pipeline-register records of the
-- CMPS 301 six-stage pipelined processor (F / D / X1 / X2 / M / W).
-- Language: VHDL-93 (also compiles as VHDL-2008).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package cpu_pkg is

  constant WIDTH    : natural := 32;
  constant NREGS    : natural := 8;
  constant MEMINDEX : natural := 12;      -- 2^12 = 4096 words
  constant MEMDEPTH : natural := 4096;

  subtype word_t   is std_logic_vector(WIDTH-1 downto 0);
  subtype raddr_t  is std_logic_vector(2 downto 0);
  subtype maddr_t  is std_logic_vector(MEMINDEX-1 downto 0);
  subtype opcode_t is std_logic_vector(6 downto 0);
  subtype sel2_t   is std_logic_vector(1 downto 0);

  -- Synthesis only: mark the multiplexer levels of operand_mux, rotator and
  -- imm_gen as nets to keep. Each level is two 5-input functions per ALM; if
  -- synthesis merges levels to save depth it needs 6-input functions, which
  -- take a whole ALM each. No effect on behaviour.
  constant KEEP_LEVELS : boolean := true;

  -- Synthesis only: shape of the register read multiplexer (operand_mux).
  --   true  : 4:1 levels. Ports A and B select from the same four registers,
  --           which is a 4x2 crossbar: two 6-input functions in one ALM.
  --   false : 3:1 levels, two 5-input functions per ALM.
  constant READ_MUX4 : boolean := true;

  type reg_array_t is array (0 to NREGS-1) of word_t;
  type mem_t       is array (0 to MEMDEPTH-1) of word_t;

  constant WORD_ZERO : word_t := (others => '0');
  constant MEM_ZERO  : mem_t  := (others => (others => '0'));
  constant SP_RESET  : word_t := x"00000FFF";   -- 2^12 - 1

  -- ------------------------------------------------- opcodes (bits [31:25])
  constant OP_NOP  : opcode_t := "0000000";
  constant OP_NOT  : opcode_t := "0101110";
  constant OP_INC  : opcode_t := "0100111";
  constant OP_OUT  : opcode_t := "1000100";
  constant OP_IN   : opcode_t := "0010010";
  constant OP_SETC : opcode_t := "0000011";
  constant OP_HLT  : opcode_t := "0100000";
  constant OP_MOV  : opcode_t := "0000100";
  constant OP_SWAP : opcode_t := "0000101";
  constant OP_ADD  : opcode_t := "0110110";
  constant OP_SUB  : opcode_t := "0110111";
  constant OP_AND  : opcode_t := "0011110";
  constant OP_CMP  : opcode_t := "0111111";
  constant OP_SHR  : opcode_t := "0000110";
  constant OP_SHL  : opcode_t := "0000111";
  constant OP_IADD : opcode_t := "0100110";
  constant OP_PUSH : opcode_t := "0001100";
  constant OP_POP  : opcode_t := "1010010";
  constant OP_LDM  : opcode_t := "0010011";
  constant OP_LDD  : opcode_t := "1000010";
  constant OP_STD  : opcode_t := "0010100";
  constant OP_JMP  : opcode_t := "0101010";
  constant OP_JZ   : opcode_t := "0011010";
  constant OP_JN   : opcode_t := "0001011";
  constant OP_JC   : opcode_t := "0011011";
  constant OP_CALL : opcode_t := "0001000";
  constant OP_RET  : opcode_t := "1110010";
  constant OP_RTI  : opcode_t := "1110011";
  constant OP_INT  : opcode_t := "1001000";

  -- ------------------------------------------------- CCR bit positions
  constant CCR_Z : natural := 0;
  constant CCR_N : natural := 1;
  constant CCR_C : natural := 2;

  -- Jcc condition (= opcode bits [1:0]; "00" = not a conditional jump)
  constant COND_NONE : sel2_t := "00";
  constant COND_Z    : sel2_t := "01";
  constant COND_N    : sel2_t := "10";
  constant COND_C    : sel2_t := "11";

  -- -------------------------------------------------------------------------
  -- ALU function. Every function is "F0 + F1 + cin" on ONE carry chain:
  --     F0 = f(a, b, fn(3), fn(2))      F1 = f(a, b, fn(3), fn(1))
  -- which is what a Cyclone V ALM in arithmetic mode offers per adder bit, so
  -- the logic unit costs no ALMs beyond the adder itself.
  --   fn(3)='0' : F0 = (a   if fn(2) else 0)    F1 = (not b if fn(1) else b)
  --   fn(3)='1' : F0 = (not a if fn(2) else a and b)
  --               F1 = (a and not b if fn(1) else 0)      -- never carries
  --   fn(0)     : carry in
  --   carry flag = carry out xor fn(1)    (borrow for SUB; constant 1 for SETC)
  -- -------------------------------------------------------------------------
  subtype alufn_t is std_logic_vector(3 downto 0);
  constant FN_PASSB : alufn_t := "0000";   -- 0 + b         (also the bubble)
  constant FN_ADD   : alufn_t := "0100";   -- a + b
  constant FN_INC   : alufn_t := "0101";   -- a + b + 1, with b = 0 from D
  constant FN_SUB   : alufn_t := "0111";   -- a + not b + 1
  constant FN_SETC  : alufn_t := "0010";   -- 0 + not b: no carry out, so C = 1
  constant FN_AND   : alufn_t := "1000";   -- a and b       (SHL/SHR: b = mask)
  constant FN_PASSA : alufn_t := "1010";   -- (a and b) + (a and not b) = a
  constant FN_NOT   : alufn_t := "1100";   -- not a

  -- Rotate-left amount, decoded in D:  8*q + 3*u + t,  t and u in 0..2
  type rot_t is record
    t : sel2_t;                            -- rotate by 0, 1, 2
    u : sel2_t;                            -- rotate by 0, 3, 6
    q : sel2_t;                            -- rotate by 0, 8, 16, 24
    r : sel2_t;                            -- q - 1 (see rotator.vhd)
  end record;
  constant ROT_NONE : rot_t := ("00", "00", "00", "11");

  -- Operand select for one read port, decided in D (see operand_mux.vhd)
  type opsel_t is record
    ra  : sel2_t;                          -- register number, low bits
    hi  : std_logic;                       -- '1' R6/R7, '0' X2 forward
    grp : sel2_t;                          -- READ_MUX4 = false:
                                           --   00: R0-2  01: R3-5  1x: R6/R7/X2
                                           -- READ_MUX4 = true:
                                           --   00: R0-3  01: R4-7  1x: X2
    ext : std_logic;                       -- '1' external input (IN.PORT / aux)
    m   : std_logic;                       -- '1' forward from M
    w   : std_logic;                       -- '1' forward from W (rising-edge RF)
  end record;
  constant OPSEL_ZERO : opsel_t := ("00", '0', "00", '0', '0', '0');

  -- -------------------------------------------------------------------------
  -- Decoder output (valid only when the D-stage word is a real instruction)
  -- -------------------------------------------------------------------------
  type dec_t is record
    -- used in D only
    use_a   : std_logic;                   -- reads port A
    use_b   : std_logic;                   -- reads port B
    swap    : std_logic;
    halt    : std_logic;
    ret     : std_logic;                   -- RET or RTI
    int     : std_logic;
    redir   : std_logic;                   -- JMP, CALL, INT, JZ, JN, JC
    link    : std_logic;                   -- aux = PC (CALL, INT, JZ, JN, JC)
    is_in   : std_logic;
    is_iadd : std_logic;
    is_sh   : std_logic;
    right   : std_logic;                   -- SHR (when is_sh)
    -- carried into X1
    fn      : alufn_t;
    zn_we   : std_logic;
    c_we    : std_logic;
    we      : std_logic;                   -- writes a general register
    ld      : std_logic;                   -- result is the RAM word (LDD/POP/RET/RTI)
    outp    : std_logic;
    store   : std_logic;                   -- STD
    dec     : std_logic;                   -- push: M[SP], SP-1
    inc     : std_logic;                   -- pop : M[SP+1], SP+1
    rti     : std_logic;
    cond    : sel2_t;                      -- conditional jump, "00" = none
  end record;

  -- -------------------------------------------------------------------------
  -- Pipeline registers: control part (cleared by a flush) and data part
  -- -------------------------------------------------------------------------
  type dx1_ctl_t is record
    fn    : alufn_t;
    rot   : rot_t;
    sh    : std_logic;                     -- shift: C comes from the rotator
    zn_we : std_logic;
    c_we  : std_logic;
    rti   : std_logic;                     -- restore CCR
    isr   : std_logic;                     -- INT / hardware interrupt: save CCR
    cond  : sel2_t;                        -- conditional jump
    we    : std_logic;
    ld    : std_logic;
    outp  : std_logic;
    store : std_logic;
    dec   : std_logic;
    inc   : std_logic;
  end record;
  constant DX1_CTL_NOP : dx1_ctl_t :=
    (FN_PASSB, ROT_NONE, '0', '0', '0', '0', '0', "00",
     '0', '0', '0', '0', '0', '0');

  type x1x2_ctl_t is record
    isr   : std_logic;
    cond  : sel2_t;
    we    : std_logic;
    ld    : std_logic;
    outp  : std_logic;
    store : std_logic;
    dec   : std_logic;
    inc   : std_logic;
  end record;
  constant X1X2_CTL_NOP : x1x2_ctl_t :=
    ('0', "00", '0', '0', '0', '0', '0', '0');

  type x2m_ctl_t is record
    we   : std_logic;
    ld   : std_logic;                      -- ld and not we = RET/RTI
    outp : std_logic;
  end record;
  constant X2M_CTL_NOP : x2m_ctl_t := ('0', '0', '0');

  type mw_ctl_t is record
    we   : std_logic;
    outp : std_logic;
  end record;
  constant MW_CTL_NOP : mw_ctl_t := ('0', '0');

  function to_sl(b : boolean) return std_logic;

end package cpu_pkg;

package body cpu_pkg is
  function to_sl(b : boolean) return std_logic is
  begin
    if b then return '1'; else return '0'; end if;
  end function;
end package body cpu_pkg;
