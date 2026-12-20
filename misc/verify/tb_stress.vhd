-------------------------------------------------------------------------------
-- tb_stress.vhd -- runs NCORE program images in parallel, one DUT each, and
-- writes a result file per program; verify/stress.py compares the results with
-- an independent ISA model. Not self-checking on its own.
--   <PREFIX><i>.hex : 4096 hex words          (input)
--   <PREFIX><i>.cfg : in_port  irq_cycle_1  irq_cycle_2   (-1 = none)
--   <PREFIX><i>.res : key/value lines, then the final memory image
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.cpu_pkg.all;

entity tb_stress is
  generic (
    PREFIX     : string  := "build/s";
    NCORE      : natural := 8;
    MAX_CYCLES : natural := 20000;
    DYNAMIC    : boolean := false;
    DSP        : boolean := false;
    FALLING    : boolean := true
  );
end entity tb_stress;

architecture sim of tb_stress is
  impure function load(name : string) return mem_t is
    file f     : text open read_mode is name;
    variable l : line;
    variable m : mem_t;
    variable w : word_t;
  begin
    for i in m'range loop
      readline(f, l); hread(l, w); m(i) := w;
    end loop;
    return m;
  end function;

  signal clk   : std_logic := '0';
  signal reset : std_logic := '1';
  signal done  : std_logic_vector(0 to NCORE-1) := (others => '0');
begin
  clk <= not clk after 5 ns when done /= (done'range => '1') else '0';
  reset <= '0' after 33 ns;                -- released between two rising edges

  g : for k in 0 to NCORE-1 generate
    constant BASE : string := PREFIX & integer'image(k);
    signal intr   : std_logic := '0';
    signal inp    : word_t := WORD_ZERO;
    signal outp, pco, spo : word_t;
    signal regs   : reg_array_t;
    signal ccr    : std_logic_vector(3 downto 0);
    signal halted : std_logic;
  begin
    dut : entity work.top
      generic map (PROG => load(BASE & ".hex"), DYNAMIC_PREDICTION => DYNAMIC,
                   USE_DSP_SHIFT => DSP, RF_FALLING_WRITE => FALLING)
      port map (clk => clk, reset => reset, intr_in => intr, in_port => inp,
                out_port => outp, R_values => regs, pc_out => pco, sp_out => spo,
                ccr_out => ccr, halted => halted);

    process
      alias valid  is << signal dut.d_valid     : std_logic >>;
      alias hold   is << signal dut.hold        : std_logic >>;
      alias misp   is << signal dut.mispredict  : std_logic >>;
      alias inject is << signal dut.inject      : std_logic >>;
      alias inc    is << signal dut.inc         : std_logic >>;
      alias fetch  is << signal dut.fetch_addr  : word_t >>;
      alias ram    is << signal dut.u_mem.ram   : mem_t >>;
      file cf, rf  : text;
      variable l   : line;
      variable w   : word_t;
      variable q1, q2 : integer;
      variable cyc, committed, miss, hlt_cyc : integer := 0;
      variable in_x1 : boolean := false;
      variable snap_pc, snap_out, snap_sp : word_t;
      variable snap_regs : reg_array_t;
      variable frozen : boolean := true;
      type cycles_t is array (0 to MEMDEPTH-1) of integer;
      variable last_fetch : cycles_t := (others => 0);
    begin
      file_open(cf, BASE & ".cfg", read_mode);
      readline(cf, l); hread(l, w); read(l, q1); read(l, q2); inp <= w;
      file_open(rf, BASE & ".res", write_mode);
      wait until reset = '0';
      while halted /= '1' and cyc < MAX_CYCLES loop
        -- one iteration = one clock period after reset release; cyc counts from 1
        cyc := cyc + 1;
        intr <= to_sl(cyc = q1 or cyc = q2);
        wait for 1 ns;                     -- settle (reset released at 33, edge at 35)
        if inject = '1' then
          write(l, "IRQ " & integer'image(committed + boolean'pos(in_x1)));
          writeline(rf, l);
        end if;
        if misp = '1' then miss := miss + 1; end if;
        if in_x1 and misp = '0' then committed := committed + 1; end if;
        in_x1 := valid = '1' and hold = '0' and misp = '0';
        -- latest cycle in which a given address was consumed on the fetch port
        if inc = '1' then
          last_fetch(to_integer(unsigned(fetch(MEMINDEX-1 downto 0)))) := cyc;
        end if;
        wait until rising_edge(clk);
        wait until falling_edge(clk);
      end loop;
      intr <= '0';
      if in_x1 then committed := committed + 1; end if;   -- the HLT itself
      -- Q&A 46/53: clocks from reset release until the correct-path HLT is on
      -- the instruction-memory port (PC has stopped at HLT + 1)
      hlt_cyc := last_fetch((to_integer(unsigned(pco(MEMINDEX-1 downto 0))) - 1) mod MEMDEPTH);
      for i in 1 to 12 loop
        wait until rising_edge(clk);
      end loop;
      wait for 7 ns;
      snap_pc := pco; snap_out := outp; snap_sp := spo; snap_regs := regs;
      -- halted state must hold; an interrupt while halted must be ignored
      intr <= '1'; wait until rising_edge(clk); wait for 1 ns; intr <= '0';
      for i in 1 to 12 loop
        wait until rising_edge(clk);
      end loop;
      wait for 7 ns;
      frozen := snap_pc = pco and snap_out = outp and snap_sp = spo and snap_regs = regs
                and halted = '1';
      write(l, "HALTED " & std_logic'image(halted)(2)); writeline(rf, l);
      write(l, "FROZEN " & integer'image(boolean'pos(frozen))); writeline(rf, l);
      write(l, "CYCLES " & integer'image(hlt_cyc)); writeline(rf, l);
      write(l, "COMMITTED " & integer'image(committed)); writeline(rf, l);
      write(l, "MISPREDICTS " & integer'image(miss)); writeline(rf, l);
      for i in 0 to 7 loop
        write(l, "R" & integer'image(i) & " " & to_hstring(regs(i))); writeline(rf, l);
      end loop;
      write(l, "SP "  & to_hstring(spo));  writeline(rf, l);
      write(l, "PC "  & to_hstring(pco));  writeline(rf, l);
      write(l, "OUT " & to_hstring(outp)); writeline(rf, l);
      write(l, "CCR " & to_hstring(ccr));  writeline(rf, l);
      write(l, string'("MEM")); writeline(rf, l);
      for i in 0 to MEMDEPTH-1 loop
        write(l, to_hstring(ram(i))); writeline(rf, l);
      end loop;
      file_close(rf);
      done(k) <= '1';
      wait;
    end process;
  end generate;
end architecture sim;
