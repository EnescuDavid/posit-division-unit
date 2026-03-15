library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity priority_decoder_tb is
-- Testbench has no ports
end entity priority_decoder_tb;

architecture sim of priority_decoder_tb is

    -- Signals to connect to the priority encoder
    signal input_s  : std_logic_vector(7 downto 0);
    signal output_s : std_logic_vector(2 downto 0);
    signal valid_s : std_logic;

    -- Clock period
    constant clk_period : time := 10 ns;

begin

    -- Instantiate the priority encoder
    DUT: entity priority_encoder
        generic map (
            G_DATA_WIDTH => 8
        )
        port map (
            i_data  => input_s,
            o_index => output_s,
            o_vld   => valid_s
        );

        -- Test process
    stim_proc: process
    begin
        report "Starting Priority Encoder Testbench";

        -- Test case 1: All inputs inactive
        input_s <= "00000000";
        wait for clk_period;
        assert (valid_s = '0') report "Test case 1 failed: some input detected as active" severity error;

        -- Test case 2: Lowest index active (assuming lowest index has highest priority)
        input_s <= "00000001";
        wait for clk_period;
        assert (valid_s = '1' and output_s = "111") report "Test case 2 failed: Input(7) active" severity error;

        -- Test case 3: A middle index active (assuming lowest index has highest priority)
        input_s <= "00000100";
        wait for clk_period;
        assert (valid_s = '1' and output_s = "101") report "Test case 3 failed: Input(5) active" severity error;

        -- Test case 4: Highest index active (assuming lowest index has highest priority)
        input_s <= "10000000";
        wait for clk_period;
        assert (valid_s = '1' and output_s = "000") report "Test case 4 failed: Input(0) active" severity error;
        
       	input_s <= "00000000";
        wait for clk_period;
        assert (valid_s = '0') report "Test case 5 failed: some input detected as active" severity error;

        -- Test case 5: Multiple inputs active (assuming lowest index has highest priority)
        input_s <= "00101010"; -- Inputs 7, 5, 3, 1 are active
        wait for clk_period;
        -- If lowest index has highest priority, bit 1 should be selected
        assert (valid_s = '1' and output_s = "000") report "Test case 6 failed: Multiple inputs, lowest index priority expected" severity error;

        -- Test case 6: Multiple inputs active (different set)
        input_s <= "01100000"; -- Inputs 6, 5 are active
        wait for clk_period;
        -- If lowest index has highest priority, bit 5 should be selected
        assert (valid_s = '1' and output_s = "001") report "Test case 7 failed: Multiple inputs, lowest index priority expected" severity error;


        report "Testbench finished.";
        -- End simulation
        wait;
    end process stim_proc;

end architecture sim;