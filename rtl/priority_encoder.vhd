library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.ALL;

entity priority_encoder is
    generic (
            G_DATA_WIDTH : natural := 8
         );
    port (
            i_data   : in std_logic_vector(G_DATA_WIDTH-1 downto 0);
            o_index  : out std_logic_vector(clogb2(G_DATA_WIDTH)-1 downto 0);
            o_vld    : out std_logic
         );
end priority_encoder;

architecture Behavioral of priority_encoder is
begin

    -- Generic priority encoder for finding the first '1' in the input number (indexing from the MSB to the LSB).
    ENCODER : process(i_data) is
    -- Variable used to calculate the correction factor (output of the encoder).
    variable v_tmp_index : integer;
    variable v_found : std_logic;
    begin
        -- If we don't find any 1's then the correction should be 0 because the input number is 0.
        o_index <= (others => '0');
        o_vld <= '0';
        v_tmp_index := 0;
        v_found := '0';
        -- Loop through the number as a vector.
        enc_loop: for i in G_DATA_WIDTH-1 downto 0 loop
            -- The highest index where the '1' is found in a number will be the correction facotor.
            -- Indices are relative to the fixed-point location (they are positive to the left and
            -- negative to the right).
            if (i_data(i)='1' and v_found='0') then
                v_tmp_index := G_DATA_WIDTH-1-i;
                v_found := '1';
                o_vld <= '1';
            end if;
            
            o_index <= std_logic_vector(to_signed(v_tmp_index, clogb2(G_DATA_WIDTH)));
        end loop enc_loop;
    end process ENCODER;
    
end Behavioral;
