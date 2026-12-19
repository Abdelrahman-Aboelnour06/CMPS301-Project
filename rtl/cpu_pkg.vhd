-------------------------------------------------------------------------------
-- cpu_pkg.vhd
-- Global parameters, types, opcodes, ALU operation codes, merged control
-- encodings, and stage-minimized pipeline register records for the CMPS 301
-- six-stage pipelined processor.
-- Language: VHDL-93 (also compiles as VHDL-2008).
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package cpu_pkg is

  -- -------------------------------------------------------------------------
  -- Global design parameters
  -- -------------------------------------------------------------------------
  constant WIDTH      : natural := 32;    -- datapath width
  constant REGADDR    : natural := 3;     -- 2^3 = 8 registers
  constant NREGS      : natural := 8;
  constant MEMINDEX   : natural := 12;    -- 2^12 = 4096 words
  constant MEMDEPTH   : natural := 4096;
  constant ALUOP      : natural := 4;     -- ALU operation select width
  constant PIPESTAGES : natural := 6;     -- F, D, X1, X2, M, W

  subtype word_t   is std_logic_vector(WIDTH-1 downto 0);
  subtype raddr_t  is std_logic_vector(REGADDR-1 downto 0);
  subtype maddr_t  is std_logic_vector(MEMINDEX-1 downto 0);
  subtype aluop_t  is std_logic_vector(ALUOP-1 downto 0);
  subtype opcode_t is std_logic_vector(5 downto 0);

  type reg_array_t  is array (0 to NREGS-1) of word_t;
  type rename_map_t is array (0 to 7) of raddr_t;
  constant RENAME_MAP_RESET : rename_map_t := (
    "000", "001", "010", "011", "100", "101", "110", "111"
  );
  type mem_t is array (0 to MEMDEPTH-1) of word_t;

  constant WORD_ZERO  : word_t  := (others => '0');
  constant MADDR_ZERO : maddr_t := (others => '0');
  constant MEM_ZERO   : mem_t   := (others => (others => '0'));
  constant SP_RESET   : word_t  := x"00000FFF";   -- 4095

  -- -------------------------------------------------------------------------
  -- Opcodes (instruction bits [31:26])
  -- -------------------------------------------------------------------------
  constant OP_NOP  : opcode_t := "000000";
  constant OP_NOT  : opcode_t := "000001";
  constant OP_INC  : opcode_t := "000010";
  constant OP_OUT  : opcode_t := "000100";
  constant OP_IN   : opcode_t := "000101";
  constant OP_SETC : opcode_t := "000110";
  constant OP_HLT  : opcode_t := "000111";
  constant OP_MOV  : opcode_t := "010000";
  constant OP_SWAP : opcode_t := "010001";
  constant OP_ADD  : opcode_t := "010010";
  constant OP_SUB  : opcode_t := "010011";
  constant OP_AND  : opcode_t := "010100";
  constant OP_CMP  : opcode_t := "010101";
  constant OP_SHR  : opcode_t := "010110";
  constant OP_SHL  : opcode_t := "010111";
  constant OP_IADD : opcode_t := "011000";
  constant OP_PUSH : opcode_t := "100000";
  constant OP_POP  : opcode_t := "100001";
  constant OP_LDM  : opcode_t := "100010";
  constant OP_LDD  : opcode_t := "100011";
  constant OP_STD  : opcode_t := "100100";
  constant OP_JMP  : opcode_t := "110000";
  constant OP_JZ   : opcode_t := "110001";
  constant OP_JN   : opcode_t := "110010";
  constant OP_JC   : opcode_t := "110011";
  constant OP_CALL : opcode_t := "110100";
  constant OP_RET  : opcode_t := "110101";
  constant OP_RTI  : opcode_t := "110110";
  constant OP_INT  : opcode_t := "110111";

  -- -------------------------------------------------------------------------
  -- ALU operation codes
  -- Codes "0001".."0111" are the exact operations that update Z and N flags
  -- (zn_we = not op(3) and (op(2) or op(1) or op(0))); C updates via alu_cv.
  -- -------------------------------------------------------------------------
  constant ALU_PASSA : aluop_t := "0000";  -- y = a              (zn=0, c=0)
  constant ALU_NOT   : aluop_t := "0001";  -- y = not a          (= OP_NOT[3:0])
  constant ALU_INC   : aluop_t := "0010";  -- y = a + 1          (= OP_INC[3:0])
  constant ALU_SUB   : aluop_t := "0011";  -- y = a - b          (= OP_SUB[3:0])
  constant ALU_AND   : aluop_t := "0100";  -- y = a and b        (= OP_AND[3:0])
  constant ALU_ADD   : aluop_t := "0101";  -- y = a + b
  constant ALU_SHR   : aluop_t := "0110";  -- y = a >> shamt     (= OP_SHR[3:0])
  constant ALU_SHL   : aluop_t := "0111";  -- y = a << shamt     (= OP_SHL[3:0])
  constant ALU_PASSB : aluop_t := "1000";  -- y = b              (zn=0, c=0)
  constant ALU_SETC  : aluop_t := "1001";  -- y = a, c = 1       (zn=0, c=1)
  constant ALU_IN    : aluop_t := "1010";  -- y = in_port        (zn=0, c=0)

  -- Jcc condition codes (= opcode bits [1:0]; "00" = not a conditional jump)
  constant COND_NONE : std_logic_vector(1 downto 0) := "00";
  constant COND_Z    : std_logic_vector(1 downto 0) := "01";
  constant COND_N    : std_logic_vector(1 downto 0) := "10";
  constant COND_C    : std_logic_vector(1 downto 0) := "11";

  -- CCR bit positions
  constant CCR_Z : natural := 0;
  constant CCR_N : natural := 1;
  constant CCR_C : natural := 2;

  -- -------------------------------------------------------------------------
  -- Mutually exclusive D-stage control field encodings
  -- -------------------------------------------------------------------------
  -- Memory / stack operation (replaces 6 separate signals)
  subtype mem_op_t is std_logic_vector(2 downto 0);
  constant MEM_NONE : mem_op_t := "000";
  constant MEM_LDD  : mem_op_t := "001";   -- EA read (base = A)
  constant MEM_POP  : mem_op_t := "010";   -- SP++ read
  constant MEM_STD  : mem_op_t := "100";   -- EA write (base = B)
  constant MEM_PUSH : mem_op_t := "101";   -- SP write, SP--

  -- Write-back destination (replaces write_port_1_enable + write_out_port)
  subtype wb_op_t is std_logic_vector(1 downto 0);
  constant WB_NONE : wb_op_t := "00";
  constant WB_REG  : wb_op_t := "01";
  constant WB_OUT  : wb_op_t := "10";

  -- Control-flow / system action (replaces 8 separate jump/int/ret/halt/cond fields)
  -- Codes "0001".."0111" (flow_op(3)='0' and flow_op/=FLOW_NONE) all redirect in D.
  subtype flow_op_t is std_logic_vector(3 downto 0);
  constant FLOW_NONE : flow_op_t := "0000";
  constant FLOW_JZ   : flow_op_t := "0001";  -- low 2 bits = COND_Z ("01")
  constant FLOW_JN   : flow_op_t := "0010";  -- low 2 bits = COND_N ("10")
  constant FLOW_JC   : flow_op_t := "0011";  -- low 2 bits = COND_C ("11")
  constant FLOW_JMP  : flow_op_t := "0100";
  constant FLOW_CALL : flow_op_t := "0101";
  constant FLOW_INT  : flow_op_t := "0110";
  constant FLOW_HW   : flow_op_t := "0111";
  constant FLOW_RET  : flow_op_t := "1000";
  constant FLOW_RTI  : flow_op_t := "1001";
  constant FLOW_HLT  : flow_op_t := "1010";

  -- Decoded D-stage control record (8 orthogonal fields, 17 bits)
  type ctrl_t is record
    is_real_instruction   : std_logic;
    alu_operation         : aluop_t;
    reads_operand_a       : std_logic;
    reads_operand_b       : std_logic;
    read_port_1_uses_rdst : std_logic;
    mem_op                : mem_op_t;
    wb_op                 : wb_op_t;
    flow_op               : flow_op_t;
  end record;

  constant CTRL_NOP : ctrl_t := (
    is_real_instruction   => '0',
    alu_operation         => ALU_PASSA,
    reads_operand_a       => '0',
    reads_operand_b       => '0',
    read_port_1_uses_rdst => '0',
    mem_op                => MEM_NONE,
    wb_op                 => WB_NONE,
    flow_op               => FLOW_NONE);

  -- -------------------------------------------------------------------------
  -- Stage-minimized pipeline control encodings
  --   Control FFs: 10 (D/X1) + 4 (X1/X2) + 3 (X2/M) + 3 (M/W) = 20 FFs total
  -- -------------------------------------------------------------------------
  -- X2..W behavior code (14 states in 4 bits; carried in D/X1 and X1/X2)
  subtype x2_op_t is std_logic_vector(3 downto 0);
  constant X2_NOP    : x2_op_t := "0000";  -- bubble (is_real = 0)
  constant X2_REAL   : x2_op_t := "0001";  -- real instruction, no X2/M/W effect
  constant X2_WB_ALU : x2_op_t := "0010";  -- write result_1 to regfile in W
  constant X2_LDD    : x2_op_t := "0011";  -- EA read -> write q_b to regfile in W
  constant X2_OUT    : x2_op_t := "0100";  -- write result_1 to OUT.PORT in W
  constant X2_RET    : x2_op_t := "0101";  -- SP++ read -> load PC in M
  constant X2_POP    : x2_op_t := "0110";  -- SP++ read -> write q_b to regfile in W
  constant X2_RTI    : x2_op_t := "0111";  -- SP++ read -> load PC in M, restore CCR/ISR in W
  constant X2_STD    : x2_op_t := "1000";  -- EA write (base_b)
  constant X2_PUSH   : x2_op_t := "1001";  -- SP write, SP-- (PUSH, CALL)
  constant X2_ISR    : x2_op_t := "1010";  -- SP write, SP--, save CCR (INT, HW_IRQ)
  constant X2_JZ     : x2_op_t := "1101";  -- JZ resolution (low 2 bits = COND_Z)
  constant X2_JN     : x2_op_t := "1110";  -- JN resolution (low 2 bits = COND_N)
  constant X2_JC     : x2_op_t := "1111";  -- JC resolution (low 2 bits = COND_C)

  -- M..W behavior code (7 states in 3 bits; registered in X2/M)
  subtype m_op_t is std_logic_vector(2 downto 0);
  constant M_NOP     : m_op_t := "000";    -- bubble
  constant M_REAL    : m_op_t := "001";    -- real, no M/W effect
  constant M_WB_ALU  : m_op_t := "010";    -- forward result_1, write regfile in W
  constant M_WB_LOAD : m_op_t := "011";    -- select/forward q_b, write regfile in W
  constant M_OUT     : m_op_t := "100";    -- write OUT.PORT in W
  constant M_RET     : m_op_t := "101";    -- load PC <- q_b in M
  constant M_RTI     : m_op_t := "111";    -- load PC <- q_b in M, restore CCR/ISR in W

  -- W behavior code (5 states in 3 bits; registered in M/W)
  subtype w_op_t is std_logic_vector(2 downto 0);
  constant W_NOP     : w_op_t := "000";    -- bubble
  constant W_REAL    : w_op_t := "001";    -- real, no W effect
  constant W_REG     : w_op_t := "010";    -- write regfile
  constant W_OUT     : w_op_t := "100";    -- write OUT.PORT
  constant W_RTI     : w_op_t := "111";    -- restore CCR

  -- D -> X1 compact control record (10 bits)
  type dx1_ctrl_t is record
    alu_operation   : aluop_t;
    reads_operand_a : std_logic;
    reads_operand_b : std_logic;
    x2_op           : x2_op_t;
  end record;

  constant DX1_CTRL_NOP : dx1_ctrl_t := (
    alu_operation   => ALU_PASSA,
    reads_operand_a => '0',
    reads_operand_b => '0',
    x2_op           => X2_NOP);

  -- -------------------------------------------------------------------------
  -- Minimized inter-stage pipeline register bundles
  --   Total pipeline FFs: 2 (IF/D) + 95 (D/X1) + 63 (X1/X2) + 38 (X2/M) + 38 (M/W) = 236 FFs
  -- -------------------------------------------------------------------------
  type if_d_t is record
    is_valid            : std_logic;
    is_interrupt_vector : std_logic;
  end record;

  constant IF_D_NOP : if_d_t := (
    is_valid            => '0',
    is_interrupt_vector => '0');

  type d_x1_t is record
    control      : dx1_ctrl_t;
    operand_a    : word_t;
    operand_b    : word_t;
    fwd_sel_a    : std_logic_vector(1 downto 0);  -- forward select, computed in D
    fwd_sel_b    : std_logic_vector(1 downto 0);
    write_addr_1 : raddr_t;
    offset       : maddr_t;
  end record;

  constant D_X1_NOP : d_x1_t := (
    control      => DX1_CTRL_NOP,
    operand_a    => WORD_ZERO,
    operand_b    => WORD_ZERO,
    fwd_sel_a    => "00",
    fwd_sel_b    => "00",
    write_addr_1 => "000",
    offset       => MADDR_ZERO);

  -- STD base and LDD/STD offset only index 4K-word RAM (-40 FFs).
  type x1_x2_t is record
    control      : x2_op_t;
    result_1     : word_t;
    base_b       : maddr_t;
    offset       : maddr_t;
    write_addr_1 : raddr_t;
  end record;

  constant X1_X2_NOP : x1_x2_t := (
    control      => X2_NOP,
    result_1     => WORD_ZERO,
    base_b       => MADDR_ZERO,
    offset       => MADDR_ZERO,
    write_addr_1 => "000");

  type x2_m_t is record
    control      : m_op_t;
    result_1     : word_t;
    write_addr_1 : raddr_t;
  end record;

  constant X2_M_NOP : x2_m_t := (
    control      => M_NOP,
    result_1     => WORD_ZERO,
    write_addr_1 => "000");

  type m_w_t is record
    control      : w_op_t;
    result_1     : word_t;
    write_addr_1 : raddr_t;
  end record;

  constant M_W_NOP : m_w_t := (
    control      => W_NOP,
    result_1     => WORD_ZERO,
    write_addr_1 => "000");

  -- -------------------------------------------------------------------------
  -- Helpers
  -- -------------------------------------------------------------------------
  function sext16(v : std_logic_vector(15 downto 0)) return word_t;
  function zext16(v : std_logic_vector(15 downto 0)) return word_t;
  function alu_updates_zn(op : aluop_t) return std_logic;
  function to_dx1_ctrl(c : ctrl_t) return dx1_ctrl_t;
  function to_m_op(op : x2_op_t) return m_op_t;
  function to_w_op(op : m_op_t) return w_op_t;

end package cpu_pkg;

package body cpu_pkg is

  function sext16(v : std_logic_vector(15 downto 0)) return word_t is
  begin
    return std_logic_vector(resize(signed(v), WIDTH));
  end function;

  function zext16(v : std_logic_vector(15 downto 0)) return word_t is
  begin
    return std_logic_vector(resize(unsigned(v), WIDTH));
  end function;

  function alu_updates_zn(op : aluop_t) return std_logic is
  begin
    return (not op(3)) and (op(2) or op(1) or op(0));
  end function;

  function to_dx1_ctrl(c : ctrl_t) return dx1_ctrl_t is
    variable r : dx1_ctrl_t := DX1_CTRL_NOP;
  begin
    if c.is_real_instruction = '0' then
      return DX1_CTRL_NOP;
    end if;
    r.alu_operation   := c.alu_operation;
    r.reads_operand_a := c.reads_operand_a;
    r.reads_operand_b := c.reads_operand_b;

    if c.flow_op = FLOW_JZ then
      r.x2_op := X2_JZ;
    elsif c.flow_op = FLOW_JN then
      r.x2_op := X2_JN;
    elsif c.flow_op = FLOW_JC then
      r.x2_op := X2_JC;
    elsif c.flow_op = FLOW_INT or c.flow_op = FLOW_HW then
      r.x2_op := X2_ISR;
    elsif c.flow_op = FLOW_RET then
      r.x2_op := X2_RET;
    elsif c.flow_op = FLOW_RTI then
      r.x2_op := X2_RTI;
    elsif c.mem_op = MEM_PUSH then
      r.x2_op := X2_PUSH;
    elsif c.mem_op = MEM_STD then
      r.x2_op := X2_STD;
    elsif c.mem_op = MEM_POP then
      r.x2_op := X2_POP;
    elsif c.mem_op = MEM_LDD then
      r.x2_op := X2_LDD;
    elsif c.wb_op = WB_OUT then
      r.x2_op := X2_OUT;
    elsif c.wb_op = WB_REG then
      r.x2_op := X2_WB_ALU;
    else
      r.x2_op := X2_REAL;
    end if;
    return r;
  end function;

  function to_m_op(op : x2_op_t) return m_op_t is
  begin
    case op is
      when X2_NOP             => return M_NOP;
      when X2_WB_ALU          => return M_WB_ALU;
      when X2_LDD | X2_POP    => return M_WB_LOAD;
      when X2_OUT             => return M_OUT;
      when X2_RET             => return M_RET;
      when X2_RTI             => return M_RTI;
      when others             => return M_REAL;
    end case;
  end function;

  function to_w_op(op : m_op_t) return w_op_t is
  begin
    case op is
      when M_NOP                => return W_NOP;
      when M_WB_ALU | M_WB_LOAD => return W_REG;
      when M_OUT                => return W_OUT;
      when M_RTI                => return W_RTI;
      when others               => return W_REAL;
    end case;
  end function;

end package body cpu_pkg;
