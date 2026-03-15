library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity posit_div_root_calc_tb is
end posit_div_root_calc_tb;

architecture Behavioral of posit_div_root_calc_tb is

    -- DUT Generics
    constant G_DATA_WIDTH : natural := 16;
    constant G_EXP_WIDTH  : natural := 3;

    -- Calculated constant for fraction width
    constant C_FRAC_WIDTH : natural := G_DATA_WIDTH - 2 - G_EXP_WIDTH+1;

    -- Stimulus signals
    signal tb_clk         : std_logic := '0';
    signal tb_resetn      : std_logic := '1';
    signal tb_op_type     : std_logic := '1';
    signal tb_op1_frac    : std_logic_vector(C_FRAC_WIDTH - 1 downto 0) := (others => '0'); -- Initialize to zero
    signal tb_op2_frac    : std_logic_vector(C_FRAC_WIDTH - 1 downto 0) := (others => '0'); -- Initialize to zero

    -- Observed signal
    signal tb_o_res_frac  : std_logic_vector(C_FRAC_WIDTH - 1 downto 0);

    -- Clock period
    constant CLK_PERIOD : time := 10 ns;

begin

    -- Instantiate the Device Under Test (DUT)
    -- IMPORTANT: This instantiation assumes i_op1_frac and i_op2_frac
    -- in the DUT entity have been changed from 'out' to 'in'.
    DUT: entity work.posit_div_root_calc
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_clk => tb_clk,
            i_resetn => tb_resetn,  -- Active low reset
            i_op_type  => tb_op_type,
            i_op1_frac => tb_op1_frac,
            i_op2_frac => tb_op2_frac,
            o_res_frac => tb_o_res_frac
        );

    -- Clock generation process
    tb_clk <= not tb_clk after CLK_PERIOD / 2;

    -- Stimulus process
    stim_proc: process
    begin
        report "Starting posit_div_root_calc_tb...";
        tb_resetn <= '0';
        wait for 4*CLK_PERIOD;
        tb_resetn <= '1';
        wait for 4.5*CLK_PERIOD;

        -- Division: 1.5 / 1.25
        report "Test Case 1: Division 110000 / 101000";
        tb_op_type  <= '1'; -- Division
        tb_op1_frac <= "110000000000";
        tb_op2_frac <= "101000000000";
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "001100110011" report "Test Case 1 Failed! Expected 100110" severity error;

        -- Division: 1.375 / 1.125
        report "Test Case 2: Division 101100 / 100100";
        tb_op_type  <= '1'; -- Division
        tb_op1_frac <= "101100000000";
        tb_op2_frac <= "100100000000";
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "001110001000" report "Test Case 2 Failed! Expected 100111" severity error;


        -- Square Root: 1.5625
        report "Test Case 3: Square Root of 110010";
        tb_op_type  <= '0'; -- Square root
        tb_op1_frac <= "110010000000";
        tb_op2_frac <= "100000000000";
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "101000000000" report "Test Case 3 Failed! Expected 101000" severity error;
        
        -- Square Root: 1.25
        report "Test Case 5: Square Root of 101000";
        tb_op_type  <= '0'; -- Square root
        tb_op1_frac <= "101000000000"; 
        tb_op2_frac <= "100000000000"; -- Updated to match the new format
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "100011" report "Test Case 5 Failed! Expected 100011" severity error;

        -- Square Root: 1.0
        report "Test Case 6: Square Root of 100000";
        tb_op_type  <= '0'; -- Square root
        tb_op1_frac <= "100000000000"; -- Represents 9
        tb_op2_frac <= "100000000000"; -- op2_frac is used in the first step even for sqrt
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "100000000000" report "Test Case 6 Failed! Expected 100000" severity error;

        -- Square Root: 1.75
        report "Test Case 7: Square Root of 111000";
        tb_op_type  <= '0'; -- Square root
        tb_op1_frac <= "111000000000"; -- Represents 9
        tb_op2_frac <= "100000000000"; -- op2_frac is used in the first step even for sqrt
        wait for CLK_PERIOD;
        -- assert tb_o_res_frac = "101010" report "Test Case 7 Failed! Expected 101010" severity error;

        report "Testbench finished." severity note;
        wait;
    end process stim_proc;

end Behavioral;