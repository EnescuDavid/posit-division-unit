library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function


entity posit_div_root_simd is
    generic (
        G_DATA_WIDTH : integer := PKG_DATA_WIDTH;  -- Width of the posit data
        G_EXP_WIDTH  : integer := PKG_EXP_WIDTH;   -- Width of the exponent
        G_N_OPERANDS : integer := PKG_N_OPERANDS   -- Number of operands to process in parallel
    );
    port (
        i_clk                     : in std_logic;
        i_reset                   : in std_logic;

        i_op_type                 : in std_logic;  -- Operation type (e.g., division)
        i_posit1_raw              : in posit_array_t; -- Array of posits for the first operand
        i_posit2_raw              : in posit_array_t; -- Array of posits for the second operand

        o_posit_result            : out posit_array_t  -- Array of posits for the result
    );
end posit_div_root_simd;

architecture RTL of posit_div_root_simd is
    signal posit1_raw_reg : posit_array_t;
    signal posit2_raw_reg : posit_array_t;
    signal op_type_reg    : std_logic;

    signal posit_result    : posit_array_t;

begin
    -- Register inputs
    process(i_clk, i_reset)
    begin
        if i_reset = '1' then
            posit1_raw_reg <= (others => (others => '0'));
            posit2_raw_reg <= (others => (others => '0'));
            op_type_reg    <= '0';
        elsif rising_edge(i_clk) then
            -- Register the inputs
            posit1_raw_reg <= i_posit1_raw;
            posit2_raw_reg <= i_posit2_raw;
            op_type_reg    <= i_op_type;
        end if;
    end process;
    
    -- Instantiate the posit_div_root component for each operand
    gen_div_root: for i in 0 to G_N_OPERANDS - 1 generate
    begin
        posit_div_root_inst: entity work.posit_div_root
            generic map (
                G_DATA_WIDTH => G_DATA_WIDTH,
                G_EXP_WIDTH  => G_EXP_WIDTH
            )
            port map (
                i_clk          => i_clk,
                i_reset        => i_reset,
                i_op_type      => op_type_reg,
                i_posit1_raw   => posit1_raw_reg(i),
                i_posit2_raw   => posit2_raw_reg(i),
                o_posit_result => o_posit_result(i)
            );
    end generate;
        
end RTL;
