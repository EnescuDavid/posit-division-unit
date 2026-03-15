library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function
use IEEE.NUMERIC_STD.ALL;

entity posit_frac_normalize is
    generic (
        G_DATA_WIDTH   : natural := 8;
        G_EXP_WIDTH    : natural := 1
    );
    port (
        i_in_frac      : in  std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0);
        o_out_frac     : out std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0);

        i_scaling_factor : in std_logic_vector(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 0);
        o_scaling_factor : out std_logic_vector(clogb2(G_DATA_WIDTH)+G_EXP_WIDTH downto 0)
    );
end posit_frac_normalize;

architecture Behavioral of posit_frac_normalize is


begin

    PROC_CORRECT_FRAC: process(i_in_frac, i_scaling_factor)
    begin
        -- Initialize outputs
        o_out_frac <= i_in_frac;
        o_scaling_factor <= i_scaling_factor;

        -- Check if the input fraction is zero
        if (i_in_frac(i_in_frac'left) = '0') then
            o_scaling_factor <= std_logic_vector(signed(i_scaling_factor) - 1);
            o_out_frac <= i_in_frac(i_in_frac'left downto 1) & '0'; -- Shift left by 1);
        end if;
    end process PROC_CORRECT_FRAC;

end Behavioral;
