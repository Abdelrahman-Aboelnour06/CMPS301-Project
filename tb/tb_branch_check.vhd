-------------------------------------------------------------------------------
-- tb_branch_check.vhd -- directed self-checking testbench for branch_check
-- Every condition (COND_NONE="00", Z="01", N="10", C="11") against every flag
-- combination, clr_mask on taken Jcc, and reserved CCR bit 3 ignored.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cpu_pkg.all;
use work.tb_pkg.all;

entity tb_branch_check is
end entity tb_branch_check;

architecture sim of tb_branch_check is
  signal cond       : std_logic_vector(1 downto 0) := "00";
  signal ccr        : std_logic_vector(3 downto 0) := "0000";
  signal taken      : std_logic;
  signal mispredict : std_logic;
  signal clr_mask   : std_logic_vector(2 downto 0);
  signal predicted  : std_logic := '0';
begin
  dut : entity work.branch_check
    port map (cond => cond, ccr => ccr, predicted => predicted,
              taken => taken, mispredict => mispredict, clr_mask => clr_mask);

  stim : process
    variable errs     : natural := 0;
    variable f        : std_logic;
    variable exp_mask : std_logic_vector(2 downto 0);
  begin
    for cd in 0 to 3 loop
      for fl in 0 to 7 loop
        cond <= std_logic_vector(to_unsigned(cd, 2));
        ccr  <= '0' & std_logic_vector(to_unsigned(fl, 3));
        wait for 1 ns;
        case cd is
          when 1 => f := ccr(CCR_Z);
          when 2 => f := ccr(CCR_N);
          when 3 => f := ccr(CCR_C);
          when others => f := '0';
        end case;
        exp_mask := "000";
        if cd /= 0 and f = '1' then
          case cd is
            when 1 => exp_mask := "001";
            when 2 => exp_mask := "010";
            when 3 => exp_mask := "100";
            when others => exp_mask := "000";
          end case;
        end if;
        if cd /= 0 then
          check_sl(taken, f, "taken cond=" & integer'image(cd) &
                   " flags=" & integer'image(fl), errs);
          check_sl(mispredict, f, "mispredict cond=" & integer'image(cd) &
                   " flags=" & integer'image(fl), errs);
        else
          check_sl(taken, '0', "no jcc taken", errs);
          check_sl(mispredict, '0', "no jcc mispredict", errs);
        end if;
        check_eq(clr_mask, exp_mask, "clr_mask cond=" & integer'image(cd) &
                 " flags=" & integer'image(fl), errs);
        check_sl(taken xor mispredict, '0', "mispredict = taken", errs);
      end loop;
    end loop;
    -- reserved CCR bit 3 must not influence the result
    cond <= COND_Z; ccr <= "1000";
    wait for 1 ns;
    check_sl(mispredict, '0', "bit3 ignored", errs);
    check_eq(clr_mask, "000", "bit3 clr_mask", errs);
    -- predicted taken: mispredict = not taken (clr_mask does not depend on it)
    predicted <= '1';
    for cd in 1 to 3 loop
      for fl in 0 to 7 loop
        cond <= std_logic_vector(to_unsigned(cd, 2));
        ccr  <= '0' & std_logic_vector(to_unsigned(fl, 3));
        wait for 1 ns;
        check_sl(mispredict, not taken, "predicted taken: mispredict = not taken cond=" &
                 integer'image(cd) & " flags=" & integer'image(fl), errs);
      end loop;
    end loop;
    predicted <= '0';
    cond <= "00"; wait for 1 ns;
    predicted <= '1'; wait for 1 ns;
    check_sl(mispredict, '0', "no Jcc never mispredicts", errs);
    finish_tb("tb_branch_check", errs);
    wait;
  end process;
end architecture sim;
