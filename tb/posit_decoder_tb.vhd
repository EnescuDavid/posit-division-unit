library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
-- Assuming clogb2 function is available if needed by the constants below,
-- or replace with calculated values.
-- use work.posit_pkg.all; -- Uncomment if clogb2 is defined here

entity posit_decoder_tb is
    -- No ports for the testbench entity
end entity posit_decoder_tb;

architecture test of posit_decoder_tb is

    -- Constants for the DUT generics
    constant C_N  : natural := 8; -- Data Width (e.g., posit<8, ES>)
    constant C_ES : natural := 1; -- Exponent Width
    -- Calculate Log Width based on N (adjust if clogb2 function is not available)
    -- Example: clogb2(8) = 3.
    constant C_LOG_N : natural := 3; -- clogb2(C_N);
    constant C_LOG_WIDTH : natural := C_LOG_N; -- Width for regime count index
    -- Note: DUT output o_regime has width G_LOG_WIDTH + 1 for the sign

    -- Testbench Signals
    signal tb_clk       : std_logic := '0';
    signal tb_rst       : std_logic := '0';
    signal tb_posit_in  : std_logic_vector(C_N-1 downto 0) := (others => '0');
    signal tb_sign      : std_logic;
    signal tb_regime    : std_logic_vector(C_LOG_WIDTH downto 0);
    signal tb_exp       : std_logic_vector(C_ES downto 0);
    signal tb_frac      : std_logic_vector(C_N - 2 - C_ES - 1 downto 0); -- Now 7 bits (6 downto 0)
    signal tb_zero      : std_logic;
    signal tb_nar       : std_logic;

    -- Clock period
    constant CLK_PERIOD : time := 10 ns;

    -- Helper function to convert std_logic_vector to string (VHDL-93 compatible)
    function slv_to_string (slv : in std_logic_vector) return string is
        variable result : string(1 to slv'length);
    begin
        if slv'length = 0 then
            return "";
        end if;
        for i in slv'range loop
            result(i - slv'left + 1) := std_logic'image(slv(i))(2); -- Get the character from 'X'
        end loop;
        return result;
    end function slv_to_string;


begin

    -- Instantiate the Device Under Test (DUT)
    DUT : entity work.posit_decoder
        generic map (
            G_DATA_WIDTH => C_N,
            G_EXP_WIDTH  => C_ES
        )
        port map (
            i_posit_raw => tb_posit_in,
            o_sign      => tb_sign,
            o_regime    => tb_regime,
            o_exp       => tb_exp,
            o_frac      => tb_frac,
            o_zero      => tb_zero,
            o_nar       => tb_nar
        );

    -- Clock generation process
    clk_proc : process
    begin
        loop
            tb_clk <= '0';
            wait for CLK_PERIOD / 2;
            tb_clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
    end process clk_proc;

    -- Stimulus and Checking Process
    stim_proc : process
        -- Helper procedure to apply stimulus and wait
        procedure apply_stimulus (
            constant posit_val : in std_logic_vector(C_N-1 downto 0)
        ) is
        begin
            tb_posit_in <= posit_val;
            wait for CLK_PERIOD; -- Wait one clock cycle for outputs to settle
        end procedure apply_stimulus;

        -- Helper procedure to check outputs
        procedure check_outputs (
            constant test_name      : in string;
            constant exp_zero       : in std_logic;
            constant exp_nar        : in std_logic;
            constant exp_sign       : in std_logic := '0';
            constant exp_regime_val : in integer  := 0;
            constant exp_exp_val    : in std_logic_vector(C_ES-1 downto 0) := (others => '0');
            constant exp_frac_val   : in std_logic_vector(C_N - 2 - C_ES - 1 downto 0) := (others => '0')
        ) is
            variable expected_regime_slv : std_logic_vector(C_LOG_WIDTH downto 0);
        begin
            expected_regime_slv := std_logic_vector(to_signed(exp_regime_val, C_LOG_WIDTH + 1));

            assert tb_zero = exp_zero report test_name & ": Zero flag mismatch. Expected " & std_logic'image(exp_zero) & ", Got " & std_logic'image(tb_zero) severity error;
            assert tb_nar = exp_nar report test_name & ": NaR flag mismatch. Expected " & std_logic'image(exp_nar) & ", Got " & std_logic'image(tb_nar) severity error;

            if exp_zero = '0' and exp_nar = '0' then
                assert tb_sign = exp_sign report test_name & ": Sign mismatch. Expected " & std_logic'image(exp_sign) & ", Got " & std_logic'image(tb_sign) severity error;
                assert tb_regime = expected_regime_slv report test_name & ": Regime mismatch. Expected " & slv_to_string(expected_regime_slv) & ", Got " & slv_to_string(tb_regime) severity error;
                if C_ES > 0 then
                    assert tb_exp(C_ES-1 downto 0) = exp_exp_val report test_name & ": Exponent mismatch. Expected " & slv_to_string(exp_exp_val) & ", Got " & slv_to_string(tb_exp(C_ES-1 downto 0)) severity error;
                end if;
                assert tb_frac = exp_frac_val report test_name & ": Fraction mismatch. Expected " & slv_to_string(exp_frac_val) & ", Got " & slv_to_string(tb_frac) severity error;
            end if;
            wait for CLK_PERIOD / 4;
        end procedure check_outputs;

    begin
        report "Starting Posit Decoder Testbench (N=" & integer'image(C_N) & ", ES=" & integer'image(C_ES) & ")";

        tb_rst <= '1';
        wait for CLK_PERIOD * 2;
        tb_rst <= '0';
        wait for CLK_PERIOD;

        apply_stimulus(x"00");
        check_outputs("Zero", exp_zero => '1', exp_nar => '0');

        apply_stimulus(x"80");
        check_outputs("NaR", exp_zero => '0', exp_nar => '1');

        apply_stimulus(x"40");
        check_outputs("Plus One", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "00000");

        apply_stimulus(x"60"); -- 0x60 = 01100000 -> 1010 0000
        check_outputs("Plus Four", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 1, exp_exp_val => "0", exp_frac_val => "00000");

        apply_stimulus(x"20");
        check_outputs("Plus Quarter", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => -1, exp_exp_val => "0", exp_frac_val => "00000");

        apply_stimulus(x"70");
        check_outputs("Plus Sixteen", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 2, exp_exp_val => "0", exp_frac_val => "00000");

        apply_stimulus(x"10");
        check_outputs("Plus Sixteenth", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => -2, exp_exp_val => "0", exp_frac_val => "00000");

        apply_stimulus(x"50");
        check_outputs("Plus 1.5", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "1", exp_frac_val => "00000");

        apply_stimulus(x"48");
        check_outputs("Plus 1.25", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "10000");

        apply_stimulus(x"A0");
        check_outputs("Minus Four", exp_zero => '0', exp_nar => '0', exp_sign => '1', exp_regime_val => 1, exp_exp_val => "0", exp_frac_val => "00000");
        

        apply_stimulus(x"E0"); -- 0xA0 = 1 01 00000
        check_outputs("Minus Quarter", exp_zero => '0', exp_nar => '0', exp_sign => '1', exp_regime_val => -1, exp_exp_val => "0", exp_frac_val => "00000");


        -- New Test Cases with Fractions
        report "--- Starting New Fraction Test Cases ---";

        -- Test +1.125 (k=0, E=0, F=001) -> Posit: 0100 0010 (x"42")
        -- Regime 01 (k=0), Exp 0, Frac field 0010. Expected o_frac = 0010000
        apply_stimulus(x"42");
        check_outputs("+1.125", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "00100");

        -- Test +0.875 (k=-1, E=1, F=110) -> Posit: 0011 1100 (x"3C")
        -- Regime 001 (k=-1), Exp 1, Frac field 1100. Expected o_frac = 1100000
        apply_stimulus(x"3C");
        check_outputs("+0.875", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => -1, exp_exp_val => "1", exp_frac_val => "11000");

        -- Test +6.5 (k=1, E=0, F=101) -> Posit: 0110 0101 (x"65")
        -- Regime 011 (k=1), Exp 0, Frac field 101. Expected o_frac = 1010000
        apply_stimulus(x"65");
        check_outputs("+6.5", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 1, exp_exp_val => "0", exp_frac_val => "10100");

        -- Test -1.125 (Two's complement of x"42" = 01000010 -> 10111101 + 1 = 10111110 = x"BE")
        apply_stimulus(x"BE");
        check_outputs("-1.125", exp_zero => '0', exp_nar => '0', exp_sign => '1', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "00100");

        -- Test Smallest positive fraction with k=0, E=0 (1 + 2^-4 = 1.0625) -> Posit: 0100 0001 (x"41")
        -- Regime 01 (k=0), Exp 0, Frac field 0001. Expected o_frac = 0001000
        apply_stimulus(x"41");
        check_outputs("+1.0625 (min frac k0,E0)", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "00010");

        -- Test Max fraction with k=0, E=0 (1.9375) -> Posit: 0100 1111 (x"4F")
        -- Regime 01 (k=0), Exp 0, Frac field 1111. Expected o_frac = 1111000
        apply_stimulus(x"4F");
        check_outputs("+1.9375 (max frac k0,E0)", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 0, exp_exp_val => "0", exp_frac_val => "11110");

        -- Test Max fraction for k=-1, E=1 (0.96875) -> Posit: 0011 1111 (x"3F")
        -- Regime 001 (k=-1), Exp 1, Frac field 1111. Expected o_frac = 1111000
        apply_stimulus(x"3F");
        check_outputs("+0.96875 (max frac k-1,E1)", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => -1, exp_exp_val => "1", exp_frac_val => "11110");

        -- Test a number with regime run of zeros and some fraction
        -- +1/4 * (1 + 1/2) = 0.25 * 1.5 = 0.375
        -- k=-1 (regime 001), E=0 (exp 0), F=1000 (actual frac 100)
        -- Posit: 0 | 01 | 0 | 1000 -> 00101000 (x"28")
        apply_stimulus(x"28");
        check_outputs("+0.375", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => -1, exp_exp_val => "0", exp_frac_val => "10000");

        -- Test a number with regime run of ones and some fraction
        -- +4 * (1 + 1/4) = 4 * 1.25 = 5.0
        -- k=1 (regime 011), E=0 (exp 0), F=010 (actual frac 01)
        -- Posit: 0 | 110 | 0 | 010 -> 01100010 (x"62")
        apply_stimulus(x"62");
        check_outputs("+5.0", exp_zero => '0', exp_nar => '0', exp_sign => '0', exp_regime_val => 1, exp_exp_val => "0", exp_frac_val => "01000");


        report "Testbench finished." severity note;
        wait;

    end process stim_proc;

end architecture test;