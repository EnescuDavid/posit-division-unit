
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function
use IEEE.NUMERIC_STD.ALL;

entity posit_div_root is
    generic (
        G_DATA_WIDTH : integer := 8;  -- Width of the posit data
        G_EXP_WIDTH  : integer := 1   -- Width of the exponent
    );
    port (
        i_clk                     : in std_logic;
        i_reset                   : in std_logic;
        i_op_type                 : in std_logic;  -- Operation type (e.g., division)
        i_posit1_raw              : in std_logic_vector(G_DATA_WIDTH-1 downto 0);
        i_posit2_raw              : in std_logic_vector(G_DATA_WIDTH-1 downto 0);

        o_posit_result            : out std_logic_vector(G_DATA_WIDTH-1 downto 0)
    );
end posit_div_root;

architecture Behavioral of posit_div_root is

    signal posit1_raw_reg          : std_logic_vector(G_DATA_WIDTH-1 downto 0); -- Register for the first posit input
    signal posit2_raw_reg          : std_logic_vector(G_DATA_WIDTH-1 downto 0); -- Register for the second posit input
    signal op_type_reg             : std_logic;                                 -- Register for the operation type

    signal posit_result            : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal posit_result_reg        : std_logic_vector(G_DATA_WIDTH-1 downto 0); -- Register for the final result

    -- Latency for posit_div_root_calc
    -- C_FRAC_WIDTH_internal = 1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2)
    -- Latency = C_FRAC_WIDTH_internal - CALC_INTERNAL_GR_BITS
    constant CALC_INTERNAL_GUARD_BITS : natural := 2;
    constant CALC_INTERNAL_FRAC_WIDTH : natural := 1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2); -- Fraction part, including the leading '1.', excluding sign (1 bit) and exponent bits (ES bits) and regime (at least 2 bits wide)
    constant CALC_INTERNAL_GR_BITS : natural := 2; -- Guard and Round bits for internal calculations
    constant CALC_LATENCY : natural := CALC_INTERNAL_FRAC_WIDTH + CALC_INTERNAL_GR_BITS; -- Input regs + Div/Root Calc + Output Regs

    -- Calculated constants for signal widths
    constant C_DEC_FRAC_LEN : natural := 1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2); -- Fraction length from posit_decoder, e.g., 4 downto 0 for N=8,ES=1
    constant C_CALC_FRAC_LEN: natural := 1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2);
    constant C_SCALE_VEC_LEN: natural := clogb2(G_DATA_WIDTH) + G_EXP_WIDTH; -- Length of vector is MSB index + 1
 
    -- Output from posit_decoder 1
    signal op1_sign             : std_logic;
    signal op1_regime           : std_logic_vector(clogb2(G_DATA_WIDTH) downto 0);
    signal op1_exp              : std_logic_vector(G_EXP_WIDTH downto 0);
    signal op1_frac_from_decoder: std_logic_vector(C_DEC_FRAC_LEN-1 downto 0); -- e.g., 4 downto 0 for N=8,ES=1
    signal op1_zero             : std_logic;
    signal op1_nar              : std_logic;

    -- Output from posit_decoder 2
    signal op2_sign             : std_logic;
    signal op2_regime           : std_logic_vector(clogb2(G_DATA_WIDTH) downto 0);
    signal op2_exp              : std_logic_vector(G_EXP_WIDTH downto 0);
    signal op2_frac_from_decoder: std_logic_vector(C_DEC_FRAC_LEN-1 downto 0);
    signal op2_zero             : std_logic;
    signal op2_nar              : std_logic;
 
    type t_bit_pipeline is array (0 to CALC_LATENCY-1) of std_logic;
    signal op1_zero_reg         : t_bit_pipeline;
    signal op1_nar_reg          : t_bit_pipeline;
    signal op2_zero_reg         : t_bit_pipeline;
    signal op2_nar_reg          : t_bit_pipeline;

    -- Pipeline regs for the sign of the operand 1, needed for the final reconstruction,
    -- if sqrt of a negative number is requested, NaR should be the result
    signal op1_sign_reg         : t_bit_pipeline;


    -- Output from posit_sign_scale
    signal ss_o_sign            : std_logic;
    signal ss_o_scaling_factor  : std_logic_vector(C_SCALE_VEC_LEN downto 0);
    signal ss_o_shift_mantissa  : std_logic;

    type t_sign_array is array (0 to CALC_LATENCY-1) of std_logic;
    type t_scaling_factor_array is array (0 to CALC_LATENCY-1) of std_logic_vector(C_SCALE_VEC_LEN downto 0);
    
    signal scaling_factor_reg   : t_scaling_factor_array;
    signal sign_reg             : t_sign_array;

 
    -- Output from posit_div_root_calc
    signal calc_o_res_frac      : std_logic_vector(C_CALC_FRAC_LEN-1 downto 0);
    signal calc_o_grs           : std_logic_vector(2 downto 0); -- Guard, Round, Sticky bits
    signal calc_o_op_type       : std_logic; -- Operation type for Zero/NAR detection in the next stage

    -- Sign for posit_frac_normalize
    signal norm_o_out_frac      : std_logic_vector(C_CALC_FRAC_LEN-1 downto 0);
    signal norm_o_out_scale     : std_logic_vector(C_SCALE_VEC_LEN downto 0);
 
begin
    -- Register inputs
    REG_INPUTS: process(i_clk, i_reset)
    begin
        if (rising_edge(i_clk)) then
            if (i_reset = '1') then
                posit1_raw_reg <= (others => '0');
                posit2_raw_reg <= (others => '0');
                op_type_reg <= '0';
            else
                posit1_raw_reg <= i_posit1_raw;
                posit2_raw_reg <= i_posit2_raw;
                op_type_reg <= i_op_type;
            end if;
        end if;
    end process REG_INPUTS;

    -- Instantiate the first posit_decoder
    -- This decoder extracts the sign, regime, exponent, and fraction from the raw posit input
    DECODER1: entity work.posit_decoder
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_posit_raw => posit1_raw_reg,
            o_sign      => op1_sign,
            o_regime    => op1_regime,
            o_exp       => op1_exp,
            o_frac      => op1_frac_from_decoder,
            o_zero      => op1_zero,
            o_nar       => op1_nar
        );

    -- Instantiate the second posit_decoder
    DECODER2: entity work.posit_decoder
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_posit_raw => posit2_raw_reg,
            o_sign      => op2_sign,
            o_regime    => op2_regime,
            o_exp       => op2_exp,
            o_frac      => op2_frac_from_decoder,
            o_zero      => op2_zero,
            o_nar       => op2_nar
        );
    
    -- Pipeline registers for the sign of the first operand
    REG_OP1_SIGN_PIPELINE: for i in 0 to CALC_LATENCY-1 generate
        REG_STAGE: process(i_clk, i_reset)
        begin
            if (rising_edge(i_clk)) then
                if (i_reset = '1') then
                    op1_sign_reg(i) <= '0';
                else
                    if (i = 0) then
                        op1_sign_reg(i) <= op1_sign;
                    else
                        op1_sign_reg(i) <= op1_sign_reg(i-1);
                    end if;
                end if;
            end if;
        end process REG_STAGE;
    end generate REG_OP1_SIGN_PIPELINE;

    -- Add pipeline registers for zero and NAR flags
    REG_ZERO_NAR_PIPELINE: for i in 0 to CALC_LATENCY-1 generate
        REG_STAGE: process(i_clk, i_reset)
        begin
            if (rising_edge(i_clk)) then
                if (i_reset = '1') then
                    op1_zero_reg(i) <= '0';
                    op1_nar_reg(i) <= '0';
                    op2_zero_reg(i) <= '0';
                    op2_nar_reg(i) <= '0';
                else
                    if (i = 0) then
                        op1_zero_reg(i) <= op1_zero;
                        op1_nar_reg(i) <= op1_nar;
                        op2_zero_reg(i) <= op2_zero;
                        op2_nar_reg(i) <= op2_nar;
                    else
                        op1_zero_reg(i) <= op1_zero_reg(i-1);
                        op1_nar_reg(i) <= op1_nar_reg(i-1);
                        op2_zero_reg(i) <= op2_zero_reg(i-1);
                        op2_nar_reg(i) <= op2_nar_reg(i-1);
                    end if;
                end if;
            end if;
        end process REG_STAGE;
    end generate REG_ZERO_NAR_PIPELINE;

    -- Instantiate the posit_sign_scale unit
    SIGN_SCALE_INST: entity work.posit_sign_scale
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_op_type        => op_type_reg,
            i_op1_sign       => op1_sign,
            i_op1_regime     => op1_regime,
            i_op1_exp        => op1_exp,
            o_shift_manitssa => ss_o_shift_mantissa,
            i_op2_sign       => op2_sign,
            i_op2_regime     => op2_regime,
            i_op2_exp        => op2_exp,
            o_scaling_factor => ss_o_scaling_factor,
            o_sign           => ss_o_sign
        );
    
    -- Add pipeline registers for posit_sign_scale outputs
    REG_SIGNSCALE_PIPELINE: for i in 0 to CALC_LATENCY-1 generate
        REG_STAGE: process(i_clk, i_reset)
        begin
            if (rising_edge(i_clk)) then
                if (i_reset = '1') then
                    scaling_factor_reg(i) <= (others => '0');
                    sign_reg(i) <= '0';
                else
                    if (i = 0) then
                        scaling_factor_reg(i) <= ss_o_scaling_factor;
                        sign_reg(i) <= ss_o_sign;
                    else
                        scaling_factor_reg(i) <= scaling_factor_reg(i-1);
                        sign_reg(i) <= sign_reg(i-1);
                    end if;
                end if;
            end if;
        end process REG_STAGE;
    end generate REG_SIGNSCALE_PIPELINE;

    

    -- Instantiate posit_div_root_calc unit
    DIV_ROOT_CALC_INST: entity work.posit_div_root_calc
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_clk      => i_clk,
            i_reset    => i_reset,
            i_op_type  => op_type_reg,
            i_op1_frac => op1_frac_from_decoder,
            i_op2_frac => op2_frac_from_decoder,
            o_res_frac => calc_o_res_frac,
            o_grs      => calc_o_grs,
            o_op_type  => calc_o_op_type
        );

    -- Instantiate posit_frac_normalize unit
    FRAC_NORMALIZE_INST: entity work.posit_frac_normalize
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_in_frac        => calc_o_res_frac,
            o_out_frac       => norm_o_out_frac,
            i_scaling_factor => scaling_factor_reg(CALC_LATENCY-1),
            o_scaling_factor => norm_o_out_scale
        );


    --  Instantiate posit_reconstruct unit
    RECONSTRUCT_INST: entity work.posit_reconstruct
        generic map (
            G_DATA_WIDTH => G_DATA_WIDTH,
            G_EXP_WIDTH  => G_EXP_WIDTH
        )
        port map (
            i_op_type        => calc_o_op_type,

            i_sign           => sign_reg(CALC_LATENCY-1),  -- Use the last sign from the pipeline
            i_in_frac        => norm_o_out_frac,
            i_scaling_factor => norm_o_out_scale,
            i_grs            => calc_o_grs,  -- Guard, Round, Sticky bits

            i_op1_sign       => op1_sign_reg(CALC_LATENCY-1), -- Use the last sign from the pipeline
            i_op1_zero       => op1_zero_reg(CALC_LATENCY-1),
            i_op1_nar        => op1_nar_reg(CALC_LATENCY-1),
            i_op2_zero       => op2_zero_reg(CALC_LATENCY-1),
            i_op2_nar        => op2_nar_reg(CALC_LATENCY-1),

            o_posit          => posit_result 
        );

    -- Add output registers for the output of posit_reconstruct
    REG_RECONSTRUCT_OUTPUT: process (i_clk, i_reset)
    begin
        if (rising_edge(i_clk)) then
            if (i_reset = '1') then
                posit_result_reg <= (others => '0');
            else
                posit_result_reg <= posit_result;
            end if;
        end if;
    end process;

    -- Assign the final output
    o_posit_result <= posit_result_reg;

end Behavioral;
