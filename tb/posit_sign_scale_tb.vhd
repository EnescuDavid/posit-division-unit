library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.ALL;

entity posit_sign_scale_tb is
end entity posit_sign_scale_tb;

architecture Behavioral of posit_sign_scale_tb is
    -- Constants
    constant C_DATA_WIDTH : natural := 8;
    constant C_EXP_WIDTH  : natural := 1;
    constant C_REGIME_WIDTH : natural := clogb2(C_DATA_WIDTH) + 1; -- Increased regime width
    constant C_SCALE_WIDTH : natural := C_REGIME_WIDTH + C_EXP_WIDTH;

    -- Signals
    signal tb_op_type      : std_logic;
    signal tb_op1_sign      : std_logic;
    signal tb_op1_regime    : std_logic_vector(C_REGIME_WIDTH - 1 downto 0); -- Adjusted index
    signal tb_op1_exp       : std_logic_vector(C_EXP_WIDTH downto 0);
    signal tb_shift_manitssa: std_logic;
    signal tb_op2_sign      : std_logic;
    signal tb_op2_regime    : std_logic_vector(C_REGIME_WIDTH - 1 downto 0); -- Adjusted index
    signal tb_op2_exp       : std_logic_vector(C_EXP_WIDTH downto 0);
    signal tb_scaling_factor : std_logic_vector(C_SCALE_WIDTH - 1 downto 0); -- Adjusted index
    signal tb_sign          : std_logic;

begin

    -- Instantiate the Unit Under Test (UUT)
    uut: entity work.posit_sign_scale
    generic map (
        G_DATA_WIDTH => C_DATA_WIDTH,
        G_EXP_WIDTH  => C_EXP_WIDTH
    )
    port map (
        i_op_type      => tb_op_type,
        i_op1_sign      => tb_op1_sign,
        i_op1_regime    => tb_op1_regime,
        i_op1_exp       => tb_op1_exp,
        o_shift_manitssa=> tb_shift_manitssa,
        i_op2_sign      => tb_op2_sign,
        i_op2_regime    => tb_op2_regime,
        i_op2_exp       => tb_op2_exp,
        o_scaling_factor => tb_scaling_factor,
        o_sign          => tb_sign
    );

    -- Testbench stimulus process
    stim_proc : process
    begin
        -- Report header
        report "-----------------------------------";
        report "-- Testing posit_sign_scale --";
        report "-----------------------------------";
        report "G_DATA_WIDTH = " & integer'image(C_DATA_WIDTH) & ", G_EXP_WIDTH = " & integer'image(C_EXP_WIDTH);
        report "C_REGIME_WIDTH = " & integer'image(C_REGIME_WIDTH);
        wait for 10 ns;

        -- Test case 1: Square root, positive operand (k=1, e=0)
        report "-- Test Case 1: Square Root, Positive Operand (k=1, e=0) --";
        tb_op_type <= '0';
        tb_op1_sign <= '0';
        tb_op1_regime <= std_logic_vector(to_signed(1, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op1_exp <= std_logic_vector(to_unsigned(0, C_EXP_WIDTH+1));
        wait for 10 ns;
        assert tb_sign = '0' report "Error: Square root sign incorrect (case 1)" severity error;
        assert tb_scaling_factor = "00001" report "Error: Square root scaling factor incorrect (case 1)" severity error;
        assert tb_shift_manitssa = '0' report "Error: Square root shift mantissa incorrect (case 1)" severity error;

        wait for 10 ns;
        
        -- Test case 2: Square root, negative operand (k=-2, e=1)
        report "-- Test Case 2: Square Root, Negative Operand (k=-2, e=1) --";
        tb_op_type <= '0';
        tb_op1_sign <= '1';
        tb_op1_regime <= std_logic_vector(to_signed(-2, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op1_exp <= std_logic_vector(to_unsigned(1, C_EXP_WIDTH+1));
        wait for 10 ns;
        assert tb_sign = '1' report "Error: Square root sign incorrect (case 2)" severity error;
        assert tb_scaling_factor = "01110"report "Error: Square root scaling factor incorrect (case 2)" severity error;
        assert tb_shift_manitssa = '1' report "Error: Square root shift mantissa incorrect (case 2)" severity error;

        wait for 10 ns;
        -- Test case 3: Division, positive / positive (k1=2, e1=0, k2=1, e2=1)
        report "-- Test Case 3: Division, Positive / Positive (k1=2, e1=0, k2=1, e2=1) --";
        tb_op_type <= '1';
        tb_op1_sign <= '0';
        tb_op1_regime <= std_logic_vector(to_signed(2, C_REGIME_WIDTH));
        tb_op1_exp <= std_logic_vector(to_signed(0, C_EXP_WIDTH+1));
        tb_op2_sign <= '0';
        tb_op2_regime <= std_logic_vector(to_signed(1, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op2_exp <= std_logic_vector(to_signed(1, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        wait for 10 ns;
        assert tb_sign = '0' report "Error: Division sign incorrect (case 3)" severity error;
        assert tb_scaling_factor = "00001" report "Error: Division scaling factor incorrect (case 3)" severity error;

        wait for 10 ns;
        -- Test case 4: Division, positive / negative (k1=-1, e1=1, k2=0, e2=0)
        report "-- Test Case 4: Division, Positive / Negative (k1=-1, e1=1, k2=1, e2=0) --";
        tb_op_type <= '1';
        tb_op1_sign <= '0';
        tb_op1_regime <= std_logic_vector(to_signed(-1, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op1_exp <= std_logic_vector(to_signed(1, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        tb_op2_sign <= '1';
        tb_op2_regime <= std_logic_vector(to_signed(1, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op2_exp <= std_logic_vector(to_signed(0, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        wait for 10 ns;
        assert tb_sign = '1' report "Error: Division sign incorrect (case 4)" severity error;
        assert tb_scaling_factor = "11101" report "Error: Division scaling factor incorrect (case 4)" severity error;

        wait for 10 ns;
        -- Test case 5: Division, negative / positive (k1=0, e1=1, k2=-3, e2=1)
        report "-- Test Case 5: Division, Negative / Positive (k1=0, e1=1, k2=-3, e2=1) --";
        tb_op_type <= '1';
        tb_op1_sign <= '1';
        tb_op1_regime <= std_logic_vector(to_signed(0, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op1_exp <= std_logic_vector(to_signed(1, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        tb_op2_sign <= '0';
        tb_op2_regime <= std_logic_vector(to_signed(-3, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op2_exp <= std_logic_vector(to_signed(1, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        wait for 10 ns;
        assert tb_sign = '1' report "Error: Division sign incorrect (case 5)" severity error;
        assert tb_scaling_factor = "00110" report "Error: Division scaling factor incorrect (case 5)" severity error;

        wait for 10 ns;
        -- Test case 6: Division, negative / negative (k1=-2, e1=0, k2=-2, e2=1)
        report "-- Test Case 6: Division, Negative / Negative (k1=-2, e1=0, k2=-2, e2=1) --";
        tb_op_type <= '1';
        tb_op1_sign <= '1';
        tb_op1_regime <= std_logic_vector(to_signed(-2, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op1_exp <= std_logic_vector(to_signed(0, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        tb_op2_sign <= '1';
        tb_op2_regime <= std_logic_vector(to_signed(-2, C_REGIME_WIDTH));  -- Fixed parenthesis;
        tb_op2_exp <= std_logic_vector(to_signed(1, C_EXP_WIDTH+1));  -- Fixed parenthesis;
        wait for 10 ns;
        assert tb_sign = '0' report "Error: Division sign incorrect (case 6)" severity error;
        assert tb_scaling_factor = "11111" report "Error: Division scaling factor incorrect (case 6)" severity error;



        report "-- End of Tests --";
        wait;
    end process stim_proc;

end architecture Behavioral;