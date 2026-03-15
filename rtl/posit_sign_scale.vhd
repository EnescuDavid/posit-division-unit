library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function
use IEEE.NUMERIC_STD.ALL;

entity posit_sign_scale is
    generic (
        G_DATA_WIDTH   : natural := 8;
        G_EXP_WIDTH    : natural := 1
    );
    port (
        i_op_type      : in  std_logic; -- 0 = square root, 1 = div

        i_op1_sign      : in std_logic;
        i_op1_regime    : in std_logic_vector(clogb2(G_DATA_WIDTH) downto 0); -- should be signed
        i_op1_exp       : in std_logic_vector(G_EXP_WIDTH downto 0);
        o_shift_manitssa: out std_logic;

        i_op2_sign      : in std_logic;
        i_op2_regime    : in std_logic_vector(clogb2(G_DATA_WIDTH) downto 0); -- should be signed
        i_op2_exp       : in std_logic_vector(G_EXP_WIDTH downto 0);

        o_scaling_factor : out std_logic_vector(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 0);
        o_sign          : out std_logic
    );
end posit_sign_scale;

architecture Behavioral of posit_sign_scale is
    signal scaling_factor_1 : std_logic_vector(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 0);
    signal scaling_factor_2 : std_logic_vector(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 0);

begin

    -- Result sign calculation
    PROC_SIGN_CALC: process(i_op_type, i_op1_sign, i_op2_sign)
    begin
        case i_op_type is
            when '0' => -- Square root
                o_sign <= i_op1_sign;
            when '1' => -- Division
                o_sign <= i_op1_sign xor i_op2_sign;
            when others =>
                o_sign <= '0'; -- Default case, should not occur
        end case;
    end process PROC_SIGN_CALC;

    -- Scaling factor calculation
    GEN_NO_EXP: if G_EXP_WIDTH = 0 generate
        scaling_factor_1 <= i_op1_regime;
        scaling_factor_2 <= i_op2_regime;
    end generate GEN_NO_EXP;
    
    GEN_EXP: if G_EXP_WIDTH > 0 generate
        scaling_factor_1 <= i_op1_regime & i_op1_exp(G_EXP_WIDTH-1 downto 0);
        scaling_factor_2 <= i_op2_regime & i_op2_exp(G_EXP_WIDTH-1 downto 0);
    end generate GEN_EXP;

    PROC_SCALE_CALC: process(i_op_type, scaling_factor_1, scaling_factor_2)
    begin
        case i_op_type is
            when '0' => -- Square root
                o_scaling_factor <= '0' & scaling_factor_1(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 1); -- Shift right by 1
            when '1' => -- Division
                o_scaling_factor <= std_logic_vector(signed(scaling_factor_1) - signed(scaling_factor_2));
            when others =>
                o_scaling_factor <= (others => '0'); -- Default case, should not occur
        end case;
    end process PROC_SCALE_CALC;
    -- Shift mantissa calculation
    o_shift_manitssa <= scaling_factor_1(0);
end Behavioral;
