
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function

entity posit_system_16_2_tb is
    -- No ports for the testbench entity
end entity posit_system_16_2_tb;

architecture Test of posit_system_16_2_tb is

    -- Constants for the DUT generics
    constant C_DATA_WIDTH : natural := 16; -- Posit width
    constant C_EXP_WIDTH  : natural := 1; -- Exponent width

    -- Clock and Reset
    signal tb_clk     : std_logic := '0';
    signal tb_rst     : std_logic := '0'; -- Active high reset

    -- Testbench signals for inputs
    signal tb_posit1_raw : std_logic_vector(C_DATA_WIDTH-1 downto 0) := (others => '0');
    signal tb_posit2_raw : std_logic_vector(C_DATA_WIDTH-1 downto 0) := (others => '0');
    signal tb_op_type    : std_logic := '0'; -- 0 = square root, 1 = division

    -- Outputs from the DUT
    signal tb_posit_result : std_logic_vector(C_DATA_WIDTH-1 downto 0);

    -- Clock period
    constant CLK_PERIOD : time := 10 ns;

    -- Latency for posit_div_root_calc
    -- C_FRAC_WIDTH_internal = G_DATA_WIDTH-2-G_EXP_WIDTH+1+C_GUARD_BITS
    -- C_GUARD_BITS_internal = 2
    -- Latency = C_FRAC_WIDTH_internal - C_GUARD_BITS_internal + 1
    constant CALC_INTERNAL_FRAC_WIDTH : natural := 1+(C_DATA_WIDTH-2-C_EXP_WIDTH-2);
    constant CALC_INTERNAL_GR_BITS : natural := 2;
    constant CALC_LATENCY : natural := CALC_INTERNAL_FRAC_WIDTH + CALC_INTERNAL_GR_BITS + 1; -- e.g., (8-2-1+1+2) - 2 + 1 = 8 - 2 + 1 = 7 for N=8,ES=1
    -- Helper function to convert std_logic_vector to binary string (VHDL-93 compatible)
    function slv_to_bin_string (slv : in std_logic_vector) return string is
        variable result : string(1 to slv'length); -- Use 1-based indexing for standard string
    begin
        if slv'length = 0 then
            return "";
        end if;

        if slv'ascending then -- True for (e.g. 0 to N-1)
            for i in 0 to slv'length - 1 loop
                result(i + 1) := std_logic'image(slv(slv'left + i))(2);
            end loop;
        else -- False for (e.g. N-1 downto 0)
            for i in 0 to slv'length - 1 loop
                result(i + 1) := std_logic'image(slv(slv'left - i))(2);
            end loop;
        end if;
        return result;
    end function slv_to_bin_string;

begin
    -- Clock generation process
    clk_gen_proc : process
    begin
        loop
            tb_clk <= '0';
            wait for CLK_PERIOD / 2;
            tb_clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
    end process clk_gen_proc;

    -- Instantiate the posit_div_root

    uut: entity work.posit_div_root
        generic map (
            G_DATA_WIDTH => C_DATA_WIDTH,
            G_EXP_WIDTH  => C_EXP_WIDTH
        )
        port map (
            i_clk                     => tb_clk,
            i_reset                   => tb_rst,
            i_op_type                 => tb_op_type,
            i_posit1_raw              => tb_posit1_raw,
            i_posit2_raw              => tb_posit2_raw,
            o_posit_result            => tb_posit_result
        );

    -- Stimulus process
    stim_proc: process
        procedure apply_and_wait (
            constant posit1 : in std_logic_vector(C_DATA_WIDTH-1 downto 0);
            constant posit2 : in std_logic_vector(C_DATA_WIDTH-1 downto 0);
            constant op_type: in std_logic
        ) is
        begin
            tb_posit1_raw <= posit1;
            tb_posit2_raw <= posit2;
            tb_op_type    <= op_type;
            wait for CLK_PERIOD; -- Allow decoders and sign_scale to settle, and calc input regs to latch
            wait for CALC_LATENCY * CLK_PERIOD + 3*CLK_PERIOD; -- Wait for calculation pipeline
        end procedure apply_and_wait;
    begin
        report "Starting Posit System Testbench (N=" & integer'image(C_DATA_WIDTH) & ", ES=" & integer'image(C_EXP_WIDTH) & ")";
        report "Calculator Latency: " & integer'image(CALC_LATENCY) & " cycles.";

        -- Reset sequence
        tb_rst <= '1';
        wait for CLK_PERIOD * 2.5;
        tb_rst <= '0';
        wait for CLK_PERIOD;


        report "Test Case 1: +1.0 / +0.5";
        apply_and_wait("0100000000000000", "0010000000000000", '1');
        assert tb_posit_result = "0110000000000000" report "Test Case 1 Failed: Expected ""0110000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 2: +4.0 / +2.0";
        apply_and_wait("0111000000000000", "0110000000000000", '1');
        assert tb_posit_result = "0110000000000000" report "Test Case 2 Failed: Expected ""0110000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 3: sqrt(+4.0)";
        apply_and_wait("0111000000000000", "0000000000000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "0110000000000000" report "Test Case 3 Failed: Expected ""0110000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 4: -4.0 / +2.0";
        apply_and_wait("1001000000000000", "0110000000000000", '1');
        assert tb_posit_result = "1010000000000000" report "Test Case 4 Failed: Expected ""1010000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 5: 1.5625 / 1.25";
        apply_and_wait("0100100100000000", "0100010000000000", '1');
        assert tb_posit_result = "0100010000000000" report "Test Case 5 Failed: Expected ""0100010000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 6: sqrt(1.5625)";
        apply_and_wait("0101100100000000", "0000000000000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "0100010000000000" report "Test Case 6 Failed: Expected ""0100010000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;        

        report "Test Case 7: sqrt(1.9375)";
        apply_and_wait("0101111100000000", "0000000000000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "0100011001000101" report "Test Case 7 Failed: Expected ""0100011001000101"", Got " & slv_to_bin_string(tb_posit_result) severity error;        

        report "Test Case 8: 1.9375 / 1.5625";
        apply_and_wait("0101111100000000", "0101100100000000", '1');
        assert tb_posit_result = "0100001111010111" report "Test Case 8 Failed: Expected ""0100001111010111"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 9: 1000.0 / 100.0";
        apply_and_wait("0111110111110100", "0111100100100000", '1');
        assert tb_posit_result = "0110101000000000" report "Test Case 9 Failed: Expected ""0110101000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 10: 0 / 1000.0";
        apply_and_wait("0000000000000000", "0111100100100000", '1');
        assert tb_posit_result = "0000000000000000" report "Test Case 10 Failed: Expected ""0000000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 11: 1000.0 / 0";
        apply_and_wait("0111110111110100", "0000000000000000", '1');
        assert tb_posit_result = "1000000000000000" report "Test Case 11 Failed: Expected ""1000000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 12: 0 / 0";
        apply_and_wait("0000000000000000", "0000000000000000", '1');
        assert tb_posit_result = "1000000000000000" report "Test Case 12 Failed: Expected ""1000000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 13: sqrt(-4.0)";
        apply_and_wait("1001000000000000", "0000000000000000", '0');
        assert tb_posit_result = "1000000000000000" report "Test Case 13 Failed: Expected ""1000000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "Test Case 14: sqrt(0)";
        apply_and_wait("0000000000000000", "0000000000000000", '0');
        assert tb_posit_result = "0000000000000000" report "Test Case 14 Failed: Expected ""0000000000000000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "All test cases finished." severity note;
        wait;
    end process stim_proc;

end Test;