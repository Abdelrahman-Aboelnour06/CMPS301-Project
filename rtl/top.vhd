-------------------------------------------------------------------------------
-- top.vhd -- CMPS 301 six-stage pipelined processor.
--
--   F  : fetch address select, PC, RAM port A (synchronous read)
--   D  : decode, immediate / link / shift mask, forwarding decisions,
--        load-use stall, JMP / CALL / INT / predicted Jcc redirect
--   X1 : register read + forwarding, rotator, ALU, CCR write
--   X2 : load / store address, stack pointer, Jcc resolution and recovery
--   M  : RAM port B data, RET / RTI target
--   W  : register-file and OUT.PORT write
--
-- Generics
--   PROG               initial memory image (simulation)
--   DYNAMIC_PREDICTION false = static predict-taken (the ranked build),
--                      true  = 2-bit dynamic predictor (bonus)
--   USE_DSP_SHIFT      true  = one DSP block in the shifter (off: the project
--                      documents do not say whether this is acceptable)
--   RF_FALLING_WRITE   true  = R0-R7 written on the falling edge, mid-W;
--                      false = rising edge only, plus a W forwarding path
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;

entity top is
  generic (
    PROG               : mem_t   := MEM_ZERO;
    DYNAMIC_PREDICTION : boolean := false;
    USE_DSP_SHIFT      : boolean := false;
    RF_FALLING_WRITE   : boolean := true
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

  constant BHT_IDX : positive := 4;        -- 16 two-bit counters

  -- F
  signal fetch_addr, pc_q       : word_t;
  signal fetch_en, inc          : std_logic;

  -- D
  signal ir                     : word_t;                -- RAM port A output
  signal d                      : dec_t;
  signal d_valid, d_vector      : std_logic;
  signal boot                   : std_logic;
  signal hold, flush, inject    : std_logic;
  signal swap_2nd, sel_d        : std_logic;
  signal predict                : std_logic;
  signal d_ra, d_rb, d_wa       : raddr_t;
  signal hit_a, hit_b           : std_logic;
  signal sel_a, sel_b           : opsel_t;
  signal rd_vec                 : std_logic;
  signal vec_addr               : sel2_t;
  signal link                   : std_logic;
  signal d_aux                  : word_t;
  signal d_rot                  : rot_t;
  signal sh_nz, not_use_b       : std_logic;
  signal d_right                : std_logic;             -- SHR = 010110

  -- D/X1
  signal x1                     : dx1_ctl_t := DX1_CTL_NOP;
  signal x1_wa                  : raddr_t   := "000";
  signal x1_aux                 : word_t    := WORD_ZERO;
  signal x1_right               : std_logic := '0';
  signal x1_sela, x1_selb       : opsel_t   := OPSEL_ZERO;

  -- X1
  signal regs                   : reg_array_t;
  signal op_a, op_b, alu_y      : word_t;
  signal alu_z, alu_n, alu_c    : std_logic;
  signal zn_we, c_we, restore   : std_logic;
  signal flags                  : std_logic_vector(2 downto 0);

  -- X1/X2
  signal x2                     : x1x2_ctl_t := X1X2_CTL_NOP;
  signal x2_wa                  : raddr_t    := "000";
  signal x2_res                 : word_t     := WORD_ZERO;
  signal x2_base, x2_off        : maddr_t    := (others => '0');

  -- X2
  signal x2_predicted, taken    : std_logic;
  signal mispredict             : std_logic;
  signal mem_addr               : maddr_t;
  signal mem_we                 : std_logic;
  signal sp_q                   : word_t;

  -- X2/M, M
  signal m                      : x2m_ctl_t := X2M_CTL_NOP;
  signal m_wa                   : raddr_t   := "000";
  signal m_alu                  : word_t    := WORD_ZERO;
  signal m_ram                  : word_t;                -- RAM port B output
  signal m_res                  : word_t;
  signal m_ret                  : std_logic;

  -- M/W, W
  signal w                      : mw_ctl_t := MW_CTL_NOP;
  signal w_wa                   : raddr_t  := "000";
  signal w_res                  : word_t   := WORD_ZERO;
  signal out_r                  : word_t   := WORD_ZERO;

  attribute keep : boolean;
  attribute keep of link, d_ra  : signal is KEEP_LEVELS;

begin

  -- =========================================================================
  -- F: fetch address, PC; unified memory (port A fetch, port B data)
  -- =========================================================================
  u_pc : entity work.pc
    port map (
      clk       => clk,
      reset     => reset,
      sel_m     => m_ret,
      sel_x2    => mispredict,
      sel_d     => sel_d,
      m_target  => m_ram,
      x2_target => x2_res,
      d_target  => ir,
      d_vector  => d_vector,
      d_rd_vec  => rd_vec,
      vec_addr  => vec_addr,
      inc       => inc,
      fetch     => fetch_addr,
      pc_q      => pc_q);

  fetch_en <= not hold;                    -- a held D keeps its RAM output

  u_mem : entity work.data_mem
    generic map (INIT => PROG)
    port map (
      clk    => clk,
      addr_a => fetch_addr(MEMINDEX-1 downto 0),
      en_a   => fetch_en,
      q_a    => ir,
      addr_b => mem_addr,
      we_b   => mem_we,
      din_b  => x2_res,
      q_b    => m_ram);

  -- =========================================================================
  -- D
  -- =========================================================================
  u_control : entity work.control
    port map (opcode => ir(31 downto 26), d => d);

  -- Register fields: [25:23] Rdst, [22:20] Rsrc1, [19:17] Rsrc2.
  -- SWAP is issued as Rdst <- Rsrc1, then Rsrc1 <- (old) Rdst.
  -- LDD reads its base register on port B, like STD.
  d_ra <= ir(25 downto 23) when (d.a_rdst or swap_2nd) = '1' else ir(22 downto 20);
  d_rb <= ir(22 downto 20) when ir(31) = '1' and ir(28) = '0' else ir(19 downto 17);
  d_wa <= ir(22 downto 20) when swap_2nd = '1' else ir(25 downto 23);

  -- An empty slot selects aux too: the interrupt micro-op pushes it.
  not_use_b <= not (d.use_b and d_valid);

  u_fwd_a : entity work.forward_unit
    port map (
      ra    => d_ra, ext => d.is_in, no_x1 => swap_2nd,
      x1_we => x1.we, x1_wa => x1_wa,
      x2_we => x2.we, x2_wa => x2_wa,
      m_we  => m.we,  m_wa  => m_wa,
      hit_x1 => hit_a, sel => sel_a);

  u_fwd_b : entity work.forward_unit
    port map (
      ra    => d_rb, ext => not_use_b, no_x1 => '0',
      x1_we => x1.we, x1_wa => x1_wa,
      x2_we => x2.we, x2_wa => x2_wa,
      m_we  => m.we,  m_wa  => m_wa,
      hit_x1 => hit_b, sel => sel_b);

  u_hazard : entity work.hazard_unit
    port map (
      clk        => clk,
      reset      => reset,
      intr_in    => intr_in,
      d          => d,
      predict    => predict,
      hit_a      => hit_a,
      hit_b      => hit_b,
      x1_ld      => x1.ld,
      x1_cond    => x1.cond,
      mispredict => mispredict,
      m_ret      => m_ret,
      boot       => boot,
      valid      => d_valid,
      swap_2nd   => swap_2nd,
      hold       => hold,
      flush      => flush,
      inject     => inject,
      sel_d      => sel_d,
      vector     => d_vector,
      inc        => inc,
      halted     => halted);

  -- Vector address: M[1] for the hardware interrupt, M[2 + index] for INT.
  -- (A vector word in D is data: its upper bits must not be read as an opcode.)
  rd_vec      <= inject or (d.int and not d_vector);
  vec_addr(1) <= not inject;
  vec_addr(0) <= inject or ir(16);

  -- aux carries the PC for everything that may need to come back to it: the
  -- return address, or the fall-through address of a jump predicted taken. A
  -- jump predicted not taken carries its target instead.
  link <= not d_valid or d.jump or (d.is_jcc and predict);

  d_right <= not ir(26);

  u_imm : entity work.imm_gen
    port map (
      pc      => pc_q,
      imm     => ir(15 downto 0),
      use_pc  => link,
      is_sh   => d.is_sh,
      is_inc  => d.is_inc,
      is_iadd => d.is_iadd,
      right   => d_right,
      aux     => d_aux,
      rot     => d_rot,
      sh_nz   => sh_nz);

  PROC_D_X1 : process (clk)
  begin
    if rising_edge(clk) then
      x1.fn    <= d.fn;
      x1.rot   <= ROT_NONE;
      if d.is_sh = '1' then
        x1.rot <= d_rot;
      end if;
      x1.sh    <= d.is_sh;
      x1.zn_we <= d.zn_we;
      x1.c_we  <= d.c_we and (sh_nz or not d.is_sh);   -- shift by 0 keeps C
      x1.rti   <= d.rti;
      x1.isr   <= d.int;
      x1.cond  <= ir(27 downto 26) and (d.is_jcc & d.is_jcc);
      x1.we    <= d.we;
      x1.ld    <= d.ld;
      x1.outp  <= d.outp;
      x1.store <= d.store;
      x1.dec   <= d.dec;
      x1.inc   <= d.inc;
      if reset = '1' or flush = '1' then
        x1     <= DX1_CTL_NOP;
        x1.isr <= inject and not reset;    -- interrupt micro-op: push aux = PC
        x1.dec <= inject and not reset;
      end if;
      x1_wa    <= d_wa;
      x1_aux   <= d_aux;
      x1_right <= d_right;
      x1_sela  <= sel_a;
      x1_selb  <= sel_b;
    end if;
  end process;

  -- =========================================================================
  -- X1
  -- =========================================================================
  -- The registers are cleared by the registered "boot" state, not by the reset
  -- pin: it spans a whole clock period, so the falling-edge register file sees
  -- every reset that the rising-edge logic sees, however short the pulse.
  u_regfile : entity work.regfile
    generic map (FALLING_WRITE => RF_FALLING_WRITE)
    port map (
      clk => clk, reset => boot,
      we => w.we, wa => w_wa, wd => w_res, regs => regs);

  u_op_a : entity work.operand_mux
    generic map (W_BYPASS => not RF_FALLING_WRITE)
    port map (
      regs => regs, x2_res => x2_res, m_res => m_res, w_res => w_res,
      ext => in_port, sel => x1_sela, y => op_a);

  u_op_b : entity work.operand_mux
    generic map (W_BYPASS => not RF_FALLING_WRITE)
    port map (
      regs => regs, x2_res => x2_res, m_res => m_res, w_res => w_res,
      ext => x1_aux, sel => x1_selb, y => op_b);

  u_alu : entity work.alu
    generic map (USE_DSP_SHIFT => USE_DSP_SHIFT)
    port map (
      a => op_a, b => op_b, fn => x1.fn, rot => x1.rot,
      sh => x1.sh, right => x1_right,
      y => alu_y, z => alu_z, n => alu_n, c => alu_c);

  zn_we   <= x1.zn_we and not mispredict;
  c_we    <= x1.c_we  and not mispredict;
  restore <= x1.rti   and not mispredict;

  u_ccr : entity work.ccr
    port map (
      clk => clk, reset => reset,
      z => alu_z, n => alu_n, c => alu_c,
      zn_we => zn_we, c_we => c_we, cond => x2.cond,
      save => x2.isr, restore => restore, flags => flags);

  PROC_X1_X2 : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' or mispredict = '1' then
        x2 <= X1X2_CTL_NOP;
      else
        x2 <= (isr => x1.isr, cond => x1.cond, we => x1.we, ld => x1.ld,
               outp => x1.outp, store => x1.store, dec => x1.dec, inc => x1.inc);
      end if;
      x2_wa   <= x1_wa;
      x2_res  <= alu_y;
      x2_base <= op_b(MEMINDEX-1 downto 0);
      x2_off  <= x1_aux(MEMINDEX-1 downto 0);
    end if;
  end process;

  -- =========================================================================
  -- X2
  -- =========================================================================
  u_branch : entity work.branch_check
    port map (
      cond => x2.cond, flags => flags, predicted => x2_predicted,
      taken => taken, mispredict => mispredict);

  u_sp : entity work.sp_unit
    port map (
      clk => clk, reset => reset, dec => x2.dec, inc => x2.inc,
      base => x2_base, offset => x2_off, sp => sp_q, addr => mem_addr);

  mem_we <= (x2.store or x2.dec) and not reset;

  static_bp : if not DYNAMIC_PREDICTION generate
    predict      <= '1';                   -- conditional jumps predicted taken
    x2_predicted <= '1';
  end generate;

  dynamic_bp : if DYNAMIC_PREDICTION generate
    signal p1, p2 : std_logic := '1';
    signal i1, i2 : std_logic_vector(BHT_IDX-1 downto 0) := (others => '0');
    signal upd    : std_logic;
  begin
    upd <= to_sl(x2.cond /= COND_NONE);
    u_bp : entity work.branch_predictor
      generic map (IDX => BHT_IDX)
      port map (
        clk => clk, reset => reset,
        rd_idx => pc_q(BHT_IDX-1 downto 0), predict => predict,
        we => upd, wr_idx => i2, taken => taken);
    process (clk)
    begin
      if rising_edge(clk) then
        p1 <= predict;  i1 <= pc_q(BHT_IDX-1 downto 0);
        p2 <= p1;       i2 <= i1;
      end if;
    end process;
    x2_predicted <= p2;
  end generate;

  PROC_X2_M : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        m <= X2M_CTL_NOP;
      else
        m <= (we => x2.we, ld => x2.ld, outp => x2.outp);
      end if;
      m_wa  <= x2_wa;
      m_alu <= x2_res;
    end if;
  end process;

  -- =========================================================================
  -- M
  -- =========================================================================
  m_res <= m_ram when m.ld = '1' else m_alu;
  m_ret <= m.ld and not m.we;              -- RET / RTI: the RAM word is the PC

  PROC_M_W : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        w <= MW_CTL_NOP;
      else
        w <= (we => m.we, outp => m.outp);
      end if;
      w_wa  <= m_wa;
      w_res <= m_res;
    end if;
  end process;

  -- =========================================================================
  -- W (the register file is written by u_regfile)
  -- =========================================================================
  PROC_OUT_PORT : process (clk)
  begin
    if rising_edge(clk) then
      if reset = '1' then
        out_r <= WORD_ZERO;
      elsif w.outp = '1' then
        out_r <= w_res;
      end if;
    end if;
  end process;

  out_port <= out_r;
  R_values <= regs;
  pc_out   <= pc_q;
  sp_out   <= sp_q;
  ccr_out  <= '0' & flags;

end architecture rtl;
