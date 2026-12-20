-------------------------------------------------------------------------------
-- top.vhd -- CMPS 301 six-stage pipelined processor, top-level integrator.
--
--   F  : PC or a redirect target drives RAM Port A (a taken jump has no bubble);
--        registered RAM output = D-stage instruction.
--   D  : decode, rename_map lookup, regfile read (with W->D write-through),
--        JMP/CALL/INT/vector redirect, Jcc predicted (not taken, or by the bonus predictor), IRQ injection,
--        IN.PORT sample, shift mask and rotate amount.
--   X1 : X2/M/W forwarding muxes, rotator + one-carry-chain ALU,
--        CCR update.
--   X2 : LDD/STD address adder, SP read/update, Jcc resolution, flush.
--   M  : RAM Port B access (inputs registered at the X2->M edge), PC load for RET/RTI.
--   W  : register-file write, OUT.PORT write, CCR restore for RTI.
--
-- Generic PROG gives the initial memory image in simulation.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity top is
  generic (
    PROG               : mem_t   := MEM_ZERO;
    -- false: every Jcc is predicted not taken (the ranked build).
    -- true : 2-bit dynamic predictor (bonus); a Jcc predicted taken redirects in D.
    DYNAMIC_PREDICTION : boolean := false
  );
  port (
    clk      : in  std_logic;
    reset    : in  std_logic;
    intr_in  : in  std_logic;
    in_port  : in  std_logic_vector(31 downto 0);
    out_port : out std_logic_vector(31 downto 0);
    R_values : out reg_array_t;
    pc_out   : out std_logic_vector(31 downto 0);
    sp_out   : out std_logic_vector(31 downto 0);
    ccr_out  : out std_logic_vector(3 downto 0);
    halted   : out std_logic
  );
end entity top;

architecture rtl of top is

  -- ------------------------------------------------------------ Reset / Boot
  signal boot_busy : std_logic := '1';

  -- ------------------------------------------------------------ Fetch (F)
  signal current_pc       : word_t := WORD_ZERO;
  signal fetch_addr       : maddr_t := MADDR_ZERO;
  signal fetch_ok         : std_logic;
  signal fetch_consume    : std_logic;
  signal fetch_ram_enable : std_logic := '1';
  signal decode_enable    : std_logic;
  signal fetch_ram_data   : word_t := WORD_ZERO;
  signal instruction_word : word_t := WORD_ZERO;
  signal vec_fetch_next   : std_logic := '0';

  -- ------------------------------------------------------------ IF/D Bus
  signal ifd_in   : if_d_t := IF_D_NOP;
  signal if_d_reg : if_d_t := IF_D_NOP;

  -- ------------------------------------------------------------ Decode (D)
  signal opcode                    : opcode_t := (others => '0');
  signal f_rdst                    : raddr_t := "000";
  signal f_rs1                     : raddr_t := "000";
  signal f_rs2                     : raddr_t := "000";
  signal decode_is_real_instr      : std_logic := '0';
  signal decode_is_vector_word     : std_logic := '0';
  signal decode_inject_irq         : std_logic := '0';
  signal decode_is_swap            : std_logic := '0';
  signal ctrl_d                    : ctrl_t := CTRL_NOP;
  signal dx1_ctrl_d                : dx1_ctrl_t := DX1_CTRL_NOP;
  signal decode_read_addr_1        : raddr_t := "000";
  signal decode_fwd_sel_a          : std_logic_vector(1 downto 0) := "00";
  signal decode_fwd_sel_b          : std_logic_vector(1 downto 0) := "00";
  signal d_fwd_x2_we1              : std_logic := '0';
  signal d_fwd_m_we1               : std_logic := '0';
  signal d_fwd_w_we1               : std_logic := '0';
  signal decode_read_addr_2        : raddr_t := "000";
  signal decode_write_addr_1       : raddr_t := "000";
  signal rename_map                : rename_map_t := RENAME_MAP_RESET;
  signal decode_flow_redirects     : std_logic := '0';
  signal decode_is_jcc             : std_logic;
  signal decode_predict_taken      : std_logic := '0';
  signal decode_fetch_pc           : std_logic := '0';
  signal x2_predicted              : std_logic := '0';
  signal decode_operand_b          : word_t := WORD_ZERO;
  signal decode_aux                : word_t := WORD_ZERO;
  signal decode_is_in              : std_logic := '0';
  signal decode_is_shift           : std_logic := '0';
  signal decode_is_inc             : std_logic := '0';
  signal decode_is_iadd            : std_logic := '0';
  signal decode_shift_right        : std_logic := '0';
  signal decode_shift_nonzero      : std_logic := '0';
  signal decode_rot                : rot_t := ROT_NONE;
  signal dx1_ctrl_gated            : dx1_ctrl_t := DX1_CTRL_NOP;
  signal decode_special_target     : maddr_t := MADDR_ZERO;
  signal decode_use_special        : std_logic := '0';
  signal decode_branch_target      : maddr_t := MADDR_ZERO;
  signal decode_redirect_request   : std_logic := '0';
  signal regs                      : reg_array_t := (others => WORD_ZERO);

  -- ------------------------------------------------------------ D/X1 Bus
  signal dx1_in   : d_x1_t := D_X1_NOP;
  signal d_x1_reg : d_x1_t := D_X1_NOP;

  -- ------------------------------------------------------------ Execute-1 (X1)
  signal regfile_read_data_1                   : word_t := WORD_ZERO;
  signal regfile_read_data_2                   : word_t := WORD_ZERO;
  signal forwarded_operand_a                   : word_t := WORD_ZERO;
  signal forwarded_operand_b                   : word_t := WORD_ZERO;
  signal x2_fwd_we1                            : std_logic := '0';
  signal m_fwd_we1                             : std_logic := '0';
  signal m_is_load                             : std_logic := '0';
  signal alu_y                                 : word_t := WORD_ZERO;
  signal alu_z, alu_n, alu_c                   : std_logic := '0';
  signal ccr_zn_we                             : std_logic := '0';
  signal ccr_c_we                              : std_logic := '0';
  signal ccr_save                              : std_logic := '0';
  signal ccr_restore                           : std_logic := '0';
  signal ccr_clr                               : std_logic_vector(2 downto 0) := "000";
  signal ccr_val                               : std_logic_vector(3 downto 0) := "0000";

  -- ------------------------------------------------------------ X1/X2 Bus
  signal x1x2_in   : x1_x2_t := X1_X2_NOP;
  signal x1_x2_reg : x1_x2_t := X1_X2_NOP;

  -- ------------------------------------------------------------ Execute-2 (X2)
  signal execute2_base_12        : maddr_t := MADDR_ZERO;
  signal execute2_effective_addr : maddr_t := MADDR_ZERO;
  signal stack_pointer_value     : word_t := SP_RESET;
  signal stack_pointer_mem_addr  : maddr_t := SP_RESET(MEMINDEX-1 downto 0);
  signal execute2_mem_addr_12    : maddr_t := MADDR_ZERO;
  signal x2_sp_dec               : std_logic := '0';
  signal x2_sp_inc               : std_logic := '0';
  signal x2_mem_from_sp          : std_logic := '0';
  signal execute2_mem_write      : std_logic := '0';
  signal x2_branch_cond          : std_logic_vector(1 downto 0) := COND_NONE;
  signal mispredict              : std_logic := '0';
  signal branch_taken            : std_logic := '0';

  -- ------------------------------------------------------------ X2/M Bus
  signal x2m_in   : x2_m_t := X2_M_NOP;
  signal x2_m_reg : x2_m_t := X2_M_NOP;

  -- ------------------------------------------------------------ Memory (M)
  signal mem_ram_data        : word_t := WORD_ZERO;
  signal memory_stage_result : word_t := WORD_ZERO;

  -- ------------------------------------------------------------ M/W Bus
  signal mw_in   : m_w_t := M_W_NOP;
  signal m_w_reg : m_w_t := M_W_NOP;

  -- ------------------------------------------------------------ Write-Back (W)
  signal wb_reg_we : std_logic := '0';
  signal out_r     : word_t := WORD_ZERO;

  -- ------------------------------------------------------------ Hazard & Interrupts
  signal stall           : std_logic := '0';
  signal d_redirect      : std_logic := '0';
  signal w_load          : std_logic := '0';
  signal halted_i        : std_logic := '0';
  signal dx1_flush       : std_logic := '0';
  signal irq_drain       : std_logic;
  signal irq_block_fetch : std_logic;

begin

  -- =========================================================================
  -- 0. RESET / BOOT SEQUENCER
  -- =========================================================================
  u_reset_fsm : entity work.reset_fsm
    port map (
      clk       => clk,
      reset     => reset,
      boot_busy => boot_busy);

  -- =========================================================================
  -- 1. FETCH STAGE (F) & IF/D PIPELINE REGISTER
  -- =========================================================================
  u_pc_mux : entity work.pc_mux
    port map (
      pc_q      => current_pc(MEMINDEX-1 downto 0),
      w_target  => mem_ram_data(MEMINDEX-1 downto 0),
      x2_target => x1_x2_reg.result_1(MEMINDEX-1 downto 0),
      d_target  => decode_branch_target,
      sel_w     => w_load,
      sel_x2    => mispredict,
      sel_d     => d_redirect,
      fetch     => fetch_addr);

  u_pc : entity work.pc
    port map (
      clk   => clk,
      reset => reset,
      inc   => fetch_consume,
      fetch => fetch_addr,
      pc_q  => current_pc);

  -- The word being fetched is an INT/IRQ vector
  vec_fetch_next <= '1' when (d_redirect = '1' and
                              (ctrl_d.flow_op = FLOW_INT or ctrl_d.flow_op = FLOW_HW))
                    else '0';

  -- During IRQ drain nothing is consumed except an interrupt vector. A redirect
  -- still reaches the PC (PC <- target + 0), so the PC is the next unfetched
  -- instruction when the micro-op is injected.
  irq_block_fetch <= irq_drain and not vec_fetch_next;
  fetch_consume   <= fetch_ok and not irq_block_fetch;

  -- Fetch port of the unified RAM. The registered RAM output is the D-stage
  -- instruction word; a stall keeps it with the Port-A clock enable. A word
  -- that is read but not consumed enters D as invalid.
  decode_enable    <= not stall and not boot_busy;
  fetch_ram_enable <= not stall;
  instruction_word <= fetch_ram_data;

  ifd_in <= (
    is_valid            => fetch_consume,
    is_interrupt_vector => vec_fetch_next);

  u_if_d : entity work.if_d
    port map (
      clk   => clk,
      reset => reset,
      en    => decode_enable,
      flush => '0',
      d_in  => ifd_in,
      d_out => if_d_reg);

  -- =========================================================================
  -- 2. DECODE STAGE (D) & D/X1 PIPELINE REGISTER
  -- =========================================================================
  opcode <= instruction_word(31 downto 26);
  f_rdst <= instruction_word(25 downto 23);
  f_rs1  <= instruction_word(22 downto 20);
  f_rs2  <= instruction_word(19 downto 17);

  decode_is_real_instr  <= if_d_reg.is_valid and not if_d_reg.is_interrupt_vector;
  decode_is_vector_word <= if_d_reg.is_valid and if_d_reg.is_interrupt_vector;

  u_control : entity work.control
    port map (
      opcode   => opcode,
      valid    => decode_is_real_instr,
      inject   => decode_inject_irq,
      ctrl_raw => open,
      ctrl     => ctrl_d,
      dx1      => dx1_ctrl_d);

  -- SWAP exchanges two rename-map entries in D. Behind a conditional jump it
  -- first waits for the jump to be resolved (hazard_unit).
  decode_is_swap <= '1' when (decode_is_real_instr = '1' and opcode = OP_SWAP) else '0';

  PROC_RENAME : process (clk)
    variable idx_dst, idx_src : integer range 0 to 7;
    variable tmp              : raddr_t;
  begin
    if rising_edge(clk) then
      if reset = '1' then
        rename_map <= RENAME_MAP_RESET;
      elsif decode_is_swap = '1' and mispredict = '0' and stall = '0' then
        idx_dst := to_integer(unsigned(f_rdst));
        idx_src := to_integer(unsigned(f_rs1));
        tmp     := rename_map(idx_dst);
        rename_map(idx_dst) <= rename_map(idx_src);
        rename_map(idx_src) <= tmp;
      end if;
    end if;
  end process;

  decode_read_addr_1  <= rename_map(to_integer(unsigned(f_rdst))) when ctrl_d.read_port_1_uses_rdst = '1'
                    else rename_map(to_integer(unsigned(f_rs1)));
  -- LDD reads its base register (Rsrc field) on port 2, so that LDD and STD
  -- both deliver the base in operand B (no base mux in X2).
  decode_read_addr_2  <= rename_map(to_integer(unsigned(f_rs1))) when opcode = OP_LDD
                    else rename_map(to_integer(unsigned(f_rs2)));
  decode_write_addr_1 <= rename_map(to_integer(unsigned(f_rdst)));

  -- FLOW_JZ..FLOW_HW ("0001".."0111") all redirect in D and pass current_pc on aux
  decode_flow_redirects <= '1' when (ctrl_d.flow_op(3) = '0' and ctrl_d.flow_op /= FLOW_NONE) else '0';

  -- A Jcc that is predicted NOT taken lets fetch continue, and its target rides
  -- on aux (through the ALU) so X2 can redirect to it when the jump is taken.
  -- One predicted taken redirects in D like JMP, and carries the fall-through
  -- PC on aux instead, for X2 to return to when the prediction was wrong.
  decode_is_jcc <= '1' when (ctrl_d.flow_op = FLOW_JZ or ctrl_d.flow_op = FLOW_JN or ctrl_d.flow_op = FLOW_JC) else '0';

  static_bp : if not DYNAMIC_PREDICTION generate
    decode_predict_taken <= '0';
    x2_predicted         <= '0';
  end generate;

  dynamic_bp : if DYNAMIC_PREDICTION generate
    constant BHT_IDX : positive := 4;                    -- 16 two-bit counters
    signal p1, p2    : std_logic := '0';
    signal i1, i2    : std_logic_vector(BHT_IDX-1 downto 0) := (others => '0');
    signal upd       : std_logic;
    signal predict_i : std_logic;
  begin
    -- Read while the jump is in D, update when it resolves in X2 (the
    -- prediction and the table index travel with it through X1).
    upd <= '1' when x2_branch_cond /= COND_NONE else '0';
    u_bp : entity work.branch_predictor
      generic map (IDX => BHT_IDX)
      port map (
        clk => clk, reset => reset,
        rd_idx  => current_pc(BHT_IDX-1 downto 0),
        predict => predict_i,
        we      => upd,
        wr_idx  => i2,
        taken   => branch_taken);
    decode_predict_taken <= predict_i;
    process (clk)
    begin
      if rising_edge(clk) then
        p1 <= predict_i;                       p2 <= p1;
        i1 <= current_pc(BHT_IDX-1 downto 0);  i2 <= i1;
      end if;
    end process;
    x2_predicted <= p2;
  end generate;

  -- Non-register operand B: link PC, jump target, immediate, IN.PORT or shift mask.
  decode_is_in       <= '1' when opcode = OP_IN else '0';
  decode_is_shift    <= '1' when (opcode = OP_SHL or opcode = OP_SHR) else '0';
  decode_is_inc      <= '1' when opcode = OP_INC else '0';
  decode_is_iadd     <= '1' when opcode = OP_IADD else '0';
  decode_shift_right <= not opcode(0);            -- SHR = 010110, SHL = 010111

  u_imm_gen : entity work.imm_gen
    port map (
      pc      => current_pc,
      in_port => in_port,
      imm     => instruction_word(15 downto 0),
      use_pc  => decode_fetch_pc,
      is_in   => decode_is_in,
      is_sh   => decode_is_shift,
      is_inc  => decode_is_inc,
      is_iadd => decode_is_iadd,
      right   => decode_shift_right,
      aux     => decode_aux,
      rot     => decode_rot,
      sh_nz   => decode_shift_nonzero);

  -- D redirect target (12-bit RAM index). The vector word read from memory
  -- and the Jcc/JMP/CALL immediate are both instruction_word[11:0]; only the
  -- HW-IRQ (M[1]) and software-INT (M[2+index]) vector addresses are constants.
  decode_use_special    <= '1' when (decode_is_vector_word = '0' and ctrl_d.flow_op(3 downto 1) = "011") else '0';
  decode_special_target <= x"001" when ctrl_d.flow_op = FLOW_HW else
                           x"00" & "001" & instruction_word(16);  -- 2 + index
  decode_branch_target  <= decode_special_target when decode_use_special = '1' else
                           instruction_word(MEMINDEX-1 downto 0);

  decode_fetch_pc         <= decode_flow_redirects and (decode_predict_taken or not decode_is_jcc);
  decode_redirect_request <= decode_is_vector_word or decode_fetch_pc;

  wb_reg_we <= '1' when m_w_reg.control = W_REG else '0';

  u_regfile : entity work.regfile
    port map (
      clk      => clk,
      reset    => reset,
      ra1      => decode_read_addr_1,
      ra2      => decode_read_addr_2,
      rd1      => regfile_read_data_1,
      rd2      => regfile_read_data_2,
      wa1      => m_w_reg.write_addr_1,
      wd1      => m_w_reg.result_1,
      we1      => wb_reg_we,
      regs_out => regs);

  u_intr_fsm : entity work.intr_fsm
    port map (
      clk          => clk,
      reset        => reset,
      intr_in      => intr_in,
      front_busy   => if_d_reg.is_valid,
      halted       => halted_i,
      x1_op        => d_x1_reg.control.x2_op,
      x2_op        => x1_x2_reg.control,
      m_op         => x2_m_reg.control,
      w_op         => m_w_reg.control,
      boot_busy    => boot_busy,
      inject       => decode_inject_irq,
      calm         => open,
      drain        => irq_drain,
      intr_pending => open);

  u_hazard : entity work.hazard_unit
    port map (
      clk            => clk,
      reset          => reset,
      d_flow         => ctrl_d.flow_op,
      d_use_a        => ctrl_d.reads_operand_a,
      d_use_b        => ctrl_d.reads_operand_b,
      d_ra1          => decode_read_addr_1,
      d_ra2          => decode_read_addr_2,
      d_redirect_req => decode_redirect_request,
      d_is_swap      => decode_is_swap,
      x1_op          => d_x1_reg.control.x2_op,
      x1_wa1         => d_x1_reg.write_addr_1,
      x2_op          => x1_x2_reg.control,
      m_op           => x2_m_reg.control,
      mispredict     => mispredict,
      boot_busy      => boot_busy,
      stall          => stall,
      d_redirect     => d_redirect,
      w_load         => w_load,
      halted         => halted_i,
      dx1_flush      => dx1_flush,
      fetch_ok       => fetch_ok);

  decode_operand_b <= regfile_read_data_2 when ctrl_d.reads_operand_b = '1' else decode_aux;

  -- A shift by 0 keeps C: drop c_we (bit 0 of the ALU operation).
  process (dx1_ctrl_d, decode_is_shift, decode_shift_nonzero)
  begin
    dx1_ctrl_gated <= dx1_ctrl_d;
    dx1_ctrl_gated.alu_operation(0) <= dx1_ctrl_d.alu_operation(0) and
                                       (decode_shift_nonzero or not decode_is_shift);
  end process;

  dx1_in <= (
    control      => dx1_ctrl_gated,
    operand_a    => regfile_read_data_1,
    operand_b    => decode_operand_b,
    fwd_sel_a    => decode_fwd_sel_a,
    fwd_sel_b    => decode_fwd_sel_b,
    write_addr_1 => decode_write_addr_1,
    offset       => instruction_word(MEMINDEX-1 downto 0),
    rot          => decode_rot);

  u_d_x1 : entity work.d_x1
    port map (
      clk   => clk,
      reset => reset,
      en    => '1',
      flush => dx1_flush,
      d_in  => dx1_in,
      d_out => d_x1_reg);

  -- =========================================================================
  -- 3. EXECUTE-1 STAGE (X1) & X1/X2 PIPELINE REGISTER
  -- =========================================================================
  x2_fwd_we1 <= '1' when x1_x2_reg.control = X2_WB_ALU else '0';
  m_fwd_we1  <= '1' when (x2_m_reg.control = M_WB_ALU or x2_m_reg.control = M_WB_LOAD) else '0';
  m_is_load  <= '1' when x2_m_reg.control = M_WB_LOAD else '0';

  -- Forward selects are decided in D, one cycle early: the X1/X2/M stages
  -- never stall, so whatever is in X1/X2/M now is in X2/M/W next cycle.
  d_fwd_x2_we1 <= '1' when d_x1_reg.control.x2_op = X2_WB_ALU else '0';
  d_fwd_m_we1  <= '1' when (to_m_op(x1_x2_reg.control) = M_WB_ALU or
                            to_m_op(x1_x2_reg.control) = M_WB_LOAD) else '0';
  d_fwd_w_we1  <= '1' when to_w_op(x2_m_reg.control) = W_REG else '0';

  u_forward_sel : entity work.forward_unit
    port map (
      ra1     => decode_read_addr_1,
      ra2     => decode_read_addr_2,
      use_a   => ctrl_d.reads_operand_a,
      use_b   => ctrl_d.reads_operand_b,
      rf_a    => WORD_ZERO,
      rf_b    => WORD_ZERO,
      x2_we1  => d_fwd_x2_we1,
      x2_wa1  => d_x1_reg.write_addr_1,
      x2_res1 => WORD_ZERO,
      m_we1   => d_fwd_m_we1,
      m_wa1   => x1_x2_reg.write_addr_1,
      m_res1  => WORD_ZERO,
      w_we1   => d_fwd_w_we1,
      w_wa1   => x2_m_reg.write_addr_1,
      w_res1  => WORD_ZERO,
      fa      => open,
      fb      => open,
      sel_a   => decode_fwd_sel_a,
      sel_b   => decode_fwd_sel_b);

  -- X1 operand muxes driven by the registered selects
  with d_x1_reg.fwd_sel_a select forwarded_operand_a <=
    x1_x2_reg.result_1  when "01",
    memory_stage_result when "10",
    m_w_reg.result_1    when "11",
    d_x1_reg.operand_a  when others;
  with d_x1_reg.fwd_sel_b select forwarded_operand_b <=
    x1_x2_reg.result_1  when "01",
    memory_stage_result when "10",
    m_w_reg.result_1    when "11",
    d_x1_reg.operand_b  when others;

  u_alu : entity work.alu
    port map (
      a     => forwarded_operand_a,
      b     => forwarded_operand_b,
      fn    => d_x1_reg.control.alu_operation(7 downto 4),
      rot   => d_x1_reg.rot,
      sh    => d_x1_reg.control.alu_operation(2),
      right => d_x1_reg.control.alu_operation(3),
      y     => alu_y,
      z     => alu_z,
      n     => alu_n,
      c     => alu_c);

  -- On a mispredict X1 holds a wrong-path instruction: no flag write.
  ccr_zn_we   <= alu_updates_zn(d_x1_reg.control.alu_operation) and not mispredict;
  ccr_c_we    <= d_x1_reg.control.alu_operation(0) and not mispredict;
  ccr_save    <= '1' when x1_x2_reg.control = X2_ISR else '0';
  ccr_restore <= '1' when m_w_reg.control  = W_RTI  else '0';

  u_ccr : entity work.ccr
    port map (
      clk        => clk,
      reset      => reset,
      z_in       => alu_z,
      n_in       => alu_n,
      c_in       => alu_c,
      zn_we      => ccr_zn_we,
      c_we       => ccr_c_we,
      clr_mask   => ccr_clr,
      save       => ccr_save,
      restore    => ccr_restore,
      ccr_out    => ccr_val,
      shadow_out => open);

  x1x2_in <= (
    control      => d_x1_reg.control.x2_op,
    result_1     => alu_y,
    base_b       => forwarded_operand_b(MEMINDEX-1 downto 0),
    offset       => d_x1_reg.offset,
    write_addr_1 => d_x1_reg.write_addr_1);

  u_x1_x2 : entity work.x1_x2
    port map (
      clk   => clk,
      reset => reset,
      en    => '1',
      flush => mispredict,
      d_in  => x1x2_in,
      d_out => x1_x2_reg);

  -- =========================================================================
  -- 4. EXECUTE-2 STAGE (X2) & X2/M PIPELINE REGISTER
  -- =========================================================================
  execute2_base_12     <= x1_x2_reg.base_b;

  u_addr_adder : entity work.addr_adder
    port map (
      base   => execute2_base_12,
      offset => x1_x2_reg.offset,
      ea     => execute2_effective_addr);

  x2_sp_dec      <= '1' when (x1_x2_reg.control = X2_PUSH or x1_x2_reg.control = X2_ISR) else '0';
  x2_sp_inc      <= '1' when (x1_x2_reg.control = X2_RET  or x1_x2_reg.control = X2_POP or
                              x1_x2_reg.control = X2_RTI) else '0';
  x2_mem_from_sp <= x2_sp_dec or x2_sp_inc;

  u_sp : entity work.sp_unit
    port map (
      clk   => clk,
      reset => reset,
      dec   => x2_sp_dec,
      inc   => x2_sp_inc,
      sp    => stack_pointer_value,
      addr  => stack_pointer_mem_addr);

  execute2_mem_addr_12 <= stack_pointer_mem_addr when x2_mem_from_sp = '1'
                          else execute2_effective_addr;
  execute2_mem_write   <= '1' when (reset = '0' and
                                    (x1_x2_reg.control = X2_STD or x2_sp_dec = '1')) else '0';

  x2_branch_cond <= x1_x2_reg.control(1 downto 0) when x1_x2_reg.control(3 downto 2) = "11"
                    else COND_NONE;

  u_branch : entity work.branch_check
    port map (
      cond       => x2_branch_cond,
      ccr        => ccr_val,
      predicted  => x2_predicted,
      taken      => branch_taken,
      mispredict => mispredict,
      clr_mask   => ccr_clr);

  u_mem : entity work.data_mem
    generic map (
      INIT => PROG)
    port map (
      clk    => clk,
      addr_a => fetch_addr,
      en_a   => fetch_ram_enable,
      q_a    => fetch_ram_data,
      addr_b => execute2_mem_addr_12,
      we_b   => execute2_mem_write,
      din_b  => x1_x2_reg.result_1,
      q_b    => mem_ram_data);

  x2m_in <= (
    control      => to_m_op(x1_x2_reg.control),
    result_1     => x1_x2_reg.result_1,
    write_addr_1 => x1_x2_reg.write_addr_1);

  u_x2_m : entity work.x2_m
    port map (
      clk   => clk,
      reset => reset,
      en    => '1',
      flush => '0',
      d_in  => x2m_in,
      d_out => x2_m_reg);

  -- =========================================================================
  -- 5. MEMORY STAGE (M) & M/W PIPELINE REGISTER
  -- =========================================================================
  memory_stage_result <= mem_ram_data when m_is_load = '1' else x2_m_reg.result_1;

  mw_in <= (
    control      => to_w_op(x2_m_reg.control),
    result_1     => memory_stage_result,
    write_addr_1 => x2_m_reg.write_addr_1);

  u_m_w : entity work.m_w
    port map (
      clk   => clk,
      reset => reset,
      en    => '1',
      flush => '0',
      d_in  => mw_in,
      d_out => m_w_reg);

  -- =========================================================================
  -- 6. WRITE-BACK STAGE (W) & ARCHITECTURAL OUTPUTS
  -- =========================================================================
  PROC_OUT_PORT : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        out_r <= WORD_ZERO;
      elsif m_w_reg.control = W_OUT then
        out_r <= m_w_reg.result_1;
      end if;
    end if;
  end process;

  out_port <= out_r;
  R_values <= regs;
  pc_out   <= current_pc;
  sp_out   <= stack_pointer_value;
  ccr_out  <= ccr_val;
  halted   <= halted_i;

end architecture rtl;
