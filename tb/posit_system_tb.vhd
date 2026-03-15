library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function

entity posit_system_tb is
    -- No ports for the testbench entity
end entity posit_system_tb;

architecture Behavioral of posit_system_tb is

    -- Constants for the DUT generics
    constant C_DATA_WIDTH : natural := 8; -- Posit width
    constant C_EXP_WIDTH  : natural := 1; -- Exponent width

    -- Calculated constants for signal widths
    constant C_DEC_FRAC_LEN : natural := C_DATA_WIDTH - C_EXP_WIDTH - 2 + 1;
    constant C_CALC_FRAC_LEN: natural := C_DATA_WIDTH - C_EXP_WIDTH - 1;
    constant C_SCALE_VEC_LEN: natural := clogb2(C_DATA_WIDTH) + C_EXP_WIDTH; -- Length of vector is MSB index + 1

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
    constant CALC_INTERNAL_FRAC_WIDTH : natural := C_DATA_WIDTH - 2 - C_EXP_WIDTH + 1 + 2; -- Assuming C_GUARD_BITS = 2
    constant CALC_INTERNAL_GUARD_BITS : natural := 2;
    constant CALC_LATENCY : natural := CALC_INTERNAL_FRAC_WIDTH - CALC_INTERNAL_GUARD_BITS + 1 + 2; -- e.g., (8-2-1+1+2) - 2 + 1 = 8 - 2 + 1 = 7 for N=8,ES=1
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
            i_resetn                  => tb_rst,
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
            wait for CALC_LATENCY * CLK_PERIOD; -- Wait for calculation pipeline
        end procedure apply_and_wait;
    begin
        report "Starting Posit System Testbench (N=" & integer'image(C_DATA_WIDTH) & ", ES=" & integer'image(C_EXP_WIDTH) & ")";
        report "Calculator Latency: " & integer'image(CALC_LATENCY) & " cycles.";

        -- Reset sequence
        tb_rst <= '1';
        wait for CLK_PERIOD * 2.5;
        tb_rst <= '0';
        wait for CLK_PERIOD;

        -- Test case 1: Division: +1.0 / +0.5 = +2.0
        -- +1.0 (N=8,ES=1) -> "01000000" (S=0, R=0, E=0, F=00000)
        -- +0.5 (N=8,ES=1) -> "00100000" (S=0, R=-1, E=0, F=00000)
        -- Result +2.0 (N=8,ES=1) -> "01010000" (S=0, R=1, E=0, F=00000)
        -- Expected final sign: '0'
        -- Expected final scale (R=1,E=0 -> "0001"&"0"): "00010"
        -- Expected final frac (1.F for F=00000): "100000" (6-bit with implicit 1)
        report "Test Case 1: +1.0 / +0.5";
        apply_and_wait("01000000", "00100000", '1');
        assert tb_posit_result = "01100000" report "Test Case 1 Failed: Expected ""01100000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        -- Test case 2: Division: +4.0 / +2.0 = +2.0
        -- +4.0 (N=8,ES=1) -> "01100000" (S=0, R=1, E=0, F=00000)
        -- +2.0 (N=8,ES=1) -> "01010000" (S=0, R=1, E=0, F=00000)
        -- Result +2.0 (N=8,ES=1) -> "01010000" (S=0, R=1, E=0, F=00000)
        -- Expected final sign: '0'
        -- Expected final scale (R=1,E=0 -> "0001"&"0"): "00010"
        -- Expected final frac (1.F for F=00000): "100000"
        report "Test Case 2: +4.0 / +2.0";
        apply_and_wait("01110000", "01100000", '1');
        assert tb_posit_result = "01100000" report "Test Case 2 Failed: Expected ""01100000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        -- Test case 3: Square root: sqrt(+4.0) = +2.0
        -- +4.0 (N=8,ES=1) -> "01100000" (S=0, R=1, E=0, F=00000)
        -- Result +2.0 (N=8,ES=1) -> "01010000" (S=0, R=1, E=0, F=00000)
        -- Expected final sign: '0'
        -- Expected final scale (R=1,E=0 -> "0001"&"0"): "00010"
        -- Expected final frac (1.F for F=00000): "100000"
        report "Test Case 3: sqrt(+4.0)";
        apply_and_wait("01110000", "00000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "01100000" report "Test Case 3 Failed: Expected ""01100000"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        
        -- Test case 4: Division: -4.0 / +2.0 = -2.0
        -- -4.0 (N=8,ES=1) -> "10100000" (S=1, R=1, E=0, F=00000)
        -- +2.0 (N=8,ES=1) -> "01010000" (S=0, R=1, E=0, F=00000)
        -- Result -2.0 (N=8,ES=1) -> "10110000" (S=1, R=1, E=0, F=00000)
        -- Expected final sign: '1'
        -- Expected final scale (R=1,E=0 -> "0001"&"0"): "00010"
        -- Expected final frac (1.F for F=00000): "100000"
        report "Test Case 4: -4.0 / +2.0";
        apply_and_wait("10010000", "01100000", '1');
        assert tb_posit_result = "10100000" report "Test Case 4 Failed: Expected ""10100000"", Got " & slv_to_bin_string(tb_posit_result) severity error;


        -- Test case 5: Division: 1.5625 / 1.25
        -- 1.5625 (N=8,ES=1) -> "11001000" (S=0, R=1, E=0, F=10010)
        -- 1.25   (N=8,ES=1) -> "10100000" (S=0, R=0, E=0, F=10000)
        -- Result 1.25 (N=8,ES=1) -> "10100000" (S=0, R=0, E=0, F=10000)
        -- Expected final sign: '0'
        -- Expected final scale (R=0,E=0 -> "0000"&"0"): "00000"
        -- Expected final frac (1.F for F=10000): "100000" (6-bit with implicit 1)
        report "Test Case 5: 1.5625 / 1.25";
        apply_and_wait("01001001", "01000100", '1');
        assert tb_posit_result = "01000100" report "Test Case 5 Failed: Expected ""01000100"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        -- Test case 6: Square root: sqrt(1.5625)
        -- 1.5625 (N=8,ES=1) -> "11001000" (S=0, R=1, E=0, F=10010)
        -- Result 1.25 (N=8,ES=1) -> "10100000" (S=0, R=0, E=0, F=10000)
        -- Expected final sign: '0'
        -- Expected final scale (R=0,E=0 -> "0000"&"0"): "00000"
        -- Expected final frac (1.F for F=10000): "101000" (6-bit with implicit 1)
        report "Test Case 6: sqrt(1.5625)";
        apply_and_wait("01011001", "00000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "01000100" report "Test Case 6 Failed: Expected ""01000100"", Got " & slv_to_bin_string(tb_posit_result) severity error;        


        -- Test case 7: Square root: sqrt(1.9375)
        -- 1.9375 (N=8,ES=1) -> "01011111" (S=0, R=1, E=0, F=10010)
        -- Result 1.25 (N=8,ES=1) -> "10100000" (S=0, R=0, E=0, F=10000)
        -- Expected final sign: '0'
        -- Expected final scale (R=0,E=0 -> "0000"&"0"): "00000"
        -- Expected final frac (1.F for F=10000): "101000" (6-bit with implicit 1)
        report "Test Case 7: sqrt(1.5625)";
        apply_and_wait("01011111", "00000000", '0'); -- posit2 is don't care for sqrt in decoder/sign_scale path
        assert tb_posit_result = "01000110" report "Test Case 7 Failed: Expected ""01000110"", Got " & slv_to_bin_string(tb_posit_result) severity error;        


        -- Test case 8: Division: 1.9375 / 1.5625
        -- 1.9375 (N=8,ES=1) -> "01011111" (S=0, R=1, E=0, F=10010)
        -- Result 1.21875 (N=8,ES=1) -> "100111" (S=0, R=0, E=0, F=100111)
        -- Expected final sign: '0'
        -- Expected final scale (R=0,E=0 -> "0000"&"0"): "00000"
        -- Expected final frac (1.F for F=00111): "100111" (6-bit with implicit 1)
        report "Test Case 8: 1.9375 / 1.5625";
        apply_and_wait("01011111", "01011001", '1');
        assert tb_posit_result = "01000100" report "Test Case 8 Failed: Expected ""01000100"", Got " & slv_to_bin_string(tb_posit_result) severity error;

        report "All test cases finished." severity note;
        wait;
    end process stim_proc;

end Behavioral;