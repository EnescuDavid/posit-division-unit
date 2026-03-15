library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function
use IEEE.NUMERIC_STD.ALL;

entity posit_div_root_calc is
    generic (
        G_DATA_WIDTH : natural := 8;
        G_EXP_WIDTH    : natural := 1
    );
    port (
        i_clk          : in  std_logic; -- Clock signal
        i_reset        : in  std_logic; -- Reset signal, active low

        i_op_type      : in  std_logic; -- 0 = square root, 1 = div
        o_op_type      : out std_logic; -- for Zero/NAR detection in the next stage

        i_op1_frac     : in std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0); -- Fraction part, including the leading '1.', excluding sign (1 bit) and exponent bits (ES bits) and regime (at least 2 bits wide)
        i_op2_frac     : in std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0);

        o_res_frac     : out std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0); -- Result fraction part
        o_grs          : out std_logic_vector(2 downto 0) -- Guard, Round, and Sticky bits
    );
end posit_div_root_calc;

architecture Behavioral of posit_div_root_calc is
    constant C_GUARD_BITS       : natural := 2; -- Guard bits for the division operation, can be adjusted based on precision requirements
    constant C_FRAC_WIDTH       : natural := (1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))+C_GUARD_BITS; -- Fraction width including guard bits, one bit wider than the original fraction width to accommodate the 1.M sicentific notation representation
    constant C_GR_BITS          : natural := 2; -- Guard and Round bits

    -- Create a constant vector of zeros for padding
    constant C_ZERO_PADDING     : std_logic_vector(C_GUARD_BITS - 1 downto 0) := (others => '0');

    constant C_ZERO_INPUT       : std_logic_vector(C_FRAC_WIDTH-C_GUARD_BITS-2 downto 0) := (others => '0'); -- width = input_data_width-1
    constant C_ONE_SCIENTIFIC   : std_logic_vector(C_FRAC_WIDTH-1 downto 0) := C_ZERO_PADDING & "1" & C_ZERO_INPUT; -- One in scientific notation, with guard bits included

    signal op_type_reg  : std_logic_vector(0 to C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1); -- Register for the operation type, initialized to one
    signal op1_frac_reg : std_logic_vector(C_FRAC_WIDTH-1 downto 0); -- Register for the first operand fraction, initialized to one in scientific notation
    signal op2_frac_reg : std_logic_vector(C_FRAC_WIDTH-1 downto 0); -- Register for the second operand fraction, initialized to one in scientific notation

    type t_frac_array is array (0 to C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1) of unsigned(C_FRAC_WIDTH-1 downto 0); -- one bit wider than the fraction width to accommodate the introduced sign bit
    
    signal partial_reminder     : t_frac_array;
    signal partial_reminder_reg : t_frac_array; -- Pipeline registers for the partial reminder

    signal divisor              : t_frac_array;
    signal divisor_reg          : t_frac_array; -- Pipeline registers for the divisor

    type t_quotient_array is array (0 to C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1) of std_logic_vector(C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1 downto 0); -- Quotient type
    signal quotient             : t_quotient_array := (others => (others => '0')); -- Initialize quotient with zeros
    signal quotient_reg         : t_quotient_array; -- Pipeline registers for the quotient

    
begin

    INPUT_REG: process(i_clk, i_reset)
    begin
        if (rising_edge(i_clk)) then

            if (i_reset = '1') then
                op_type_reg(0) <= '1'; -- Initialize operation type register to one (division operation)
                op1_frac_reg <= (others => '0');
                op2_frac_reg <= (others => '0');
            else
                op_type_reg(0) <= i_op_type; -- Register the operation type
                op1_frac_reg <= C_ZERO_PADDING & i_op1_frac; -- Register the first operand fraction with padding
                op2_frac_reg <= C_ZERO_PADDING & i_op2_frac; -- Register the second operand fraction with padding
            end if;
        end if;
    end process INPUT_REG;

    partial_reminder(0) <= unsigned(op1_frac_reg) - unsigned(op2_frac_reg); -- Initialize the first partial reminder;

    quotient(0)(quotient(0)'left) <= not partial_reminder(0)(partial_reminder(0)'left); -- inverted sign bit of partial reminder
    quotient(0)(quotient(0)'left-1 downto 0) <= (others => '0'); -- Initialize the rest of the quotient bits to zero

    PROC_FIRST_DIVISOR: process(op_type_reg(0), op2_frac_reg, quotient(0))
        variable v_divisor : std_logic_vector(C_FRAC_WIDTH-1 downto 0);
    begin
        if (op_type_reg(0) = '1') then
            v_divisor := op2_frac_reg; -- Division operation, use the second operand as the divisor
        else
            if (quotient(0)(C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1) = '1') then
                v_divisor(v_divisor'left downto v_divisor'left-C_GUARD_BITS-2) := C_ZERO_PADDING & "101"; -- Set to a specific value for square root operation
                v_divisor(v_divisor'left-C_GUARD_BITS-3 downto 0) := (others => '0'); -- Fill the rest with zeros
            else
                v_divisor(v_divisor'left downto v_divisor'left-C_GUARD_BITS-2) := C_ZERO_PADDING & "011"; -- Set to a specific value for other cases
                v_divisor(v_divisor'left-C_GUARD_BITS-3 downto 0) := (others => '0'); -- Fill the rest with zeros
            end if;

            v_divisor := v_divisor(v_divisor'left-1 downto 0) & '0'; -- Shift left by 1

            
        end if;

        divisor(0) <= unsigned(v_divisor); -- Update the divisor for the first iteration
    end process PROC_FIRST_DIVISOR;

    REG_STAGE_0: process(i_clk, i_reset)
    begin
        if (rising_edge(i_clk)) then
            if (i_reset = '1') then
                partial_reminder_reg(0) <= (others => '0'); -- Reset partial reminder registers to zero
                divisor_reg(0) <= (others => '0'); -- Reset divisor registers to zero
                quotient_reg(0) <= (others => '0'); -- Reset quotient registers to zero
            else
                partial_reminder_reg(0) <= partial_reminder(0); -- Register the current partial reminder
                divisor_reg(0) <= divisor(0); -- Register the current divisor
                quotient_reg(0) <= quotient(0); -- Register the current quotient
            end if;
        end if;
    end process REG_STAGE_0;

    REG_PIPELINE: for i in 1 to C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1 generate
        REG_STAGE: process(i_clk, i_reset)
        begin
            if (rising_edge(i_clk)) then
                if (i_reset = '1') then
                    op_type_reg(i) <= '1'; -- Initialize operation type register to one (division operation)
                    partial_reminder_reg(i) <= (others => '0'); -- Reset partial reminder registers to zero
                    divisor_reg(i) <= (others => '0'); -- Reset divisor registers to zero
                    quotient_reg(i) <= (others => '0'); -- Reset quotient registers to zero
                else
                    op_type_reg(i) <= op_type_reg(i-1); -- Register the operation type from the previous stage
                    partial_reminder_reg(i) <= partial_reminder(i); -- Register the current partial reminder
                    divisor_reg(i) <= divisor(i); -- Register the current divisor
                    quotient_reg(i) <= quotient(i); -- Register the current quotient
                end if;
            end if;
        end process REG_STAGE;
    end generate REG_PIPELINE;


    GEN_QUOTIENT: for i in 1 to C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1 generate
        PROC_GEN_QUOTIENT: process(partial_reminder_reg(i-1), divisor_reg(i-1), quotient_reg(i-1), op_type_reg(i))
            variable v_partial_reminder_temp : unsigned(C_FRAC_WIDTH-1 downto 0);
            variable v_new_divisor : unsigned(C_FRAC_WIDTH-1+2+C_GR_BITS downto 0); -- additional 2 bits for the new divisor to accommodate the 2 bits added repeatedly during the sq 
            variable v_new_quotient_bit : std_logic;
            variable v_new_quotient : std_logic_vector(C_FRAC_WIDTH-C_GUARD_BITS+C_GR_BITS-1 downto 0);
        begin
            if (partial_reminder_reg(i-1)(C_FRAC_WIDTH-1) = '0') then
                v_partial_reminder_temp := (partial_reminder_reg(i-1)(C_FRAC_WIDTH-2 downto 0) & '0') - divisor_reg(i-1);
                
            else
                v_partial_reminder_temp := (partial_reminder_reg(i-1)(C_FRAC_WIDTH-2 downto 0) & '0') + divisor_reg(i-1);
            end if;
            

            v_new_quotient_bit := not v_partial_reminder_temp(C_FRAC_WIDTH-1); -- inverted MSB of partial reminder
            partial_reminder(i) <= v_partial_reminder_temp;

            if (op_type_reg(i) = '1') then
                v_new_divisor := divisor_reg(i-1) & "0000"; -- division operation, keep the divisor the same
            
            else -- square root operation
                v_new_divisor := unsigned(std_logic_vector'(C_ZERO_PADDING & quotient_reg(i-1) & "00")); -- square root operation, use the quotient as the new divisor
                if (v_new_quotient_bit = '1') then
                    v_new_divisor(C_FRAC_WIDTH-C_GUARD_BITS-1+C_GR_BITS-i+2 downto C_FRAC_WIDTH-C_GUARD_BITS-1+C_GR_BITS-i) := "101";
                else
                    v_new_divisor(C_FRAC_WIDTH-C_GUARD_BITS-1+C_GR_BITS-i+2 downto C_FRAC_WIDTH-C_GUARD_BITS-1+C_GR_BITS-i) := "011";
                end if;

                v_new_divisor := v_new_divisor(v_new_divisor'left-1 downto 0) & '0'; -- Shift left by 1
            end if;

            divisor(i) <= v_new_divisor(v_new_divisor'left downto 4); -- Update the divisor for the next iteration
            v_new_quotient := quotient_reg(i-1);
            v_new_quotient(v_new_quotient'left-i) := v_new_quotient_bit; -- Set the new quotient bit
            quotient(i) <= v_new_quotient; -- Update the quotient for the next iteration
        end process PROC_GEN_QUOTIENT;
    end generate GEN_QUOTIENT;

    o_res_frac <= quotient_reg(quotient_reg'right)(C_FRAC_WIDTH-C_GUARD_BITS-1+C_GR_BITS downto C_GR_BITS); -- Output the final quotient as the result fraction

    o_grs(o_grs'left downto o_grs'right+1) <= quotient_reg(quotient_reg'right)(C_GR_BITS-1 downto 0); -- Output the guard, round, and sticky bits from the last quotient register
    o_grs(o_grs'right) <= '1' when partial_reminder_reg(partial_reminder_reg'right) /= 0 else '0'; -- Set the sticky bit to '0' as per the design requirement

    o_op_type <= op_type_reg(op_type_reg'right); -- Output the operation type for Zero/NAR detection in the next stage

end Behavioral;
