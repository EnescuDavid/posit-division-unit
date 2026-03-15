library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.all;  -- Include the clogb2 function

entity posit_decoder is
    generic (
        G_DATA_WIDTH : natural := 8;
        G_EXP_WIDTH  : natural := 1
    );
    port (
        i_posit_raw : in  std_logic_vector(G_DATA_WIDTH-1 downto 0);

        o_sign      : out std_logic;
        o_regime    : out std_logic_vector(clogb2(G_DATA_WIDTH) downto 0);
        o_exp       : out std_logic_vector(G_EXP_WIDTH downto 0);
        o_frac      : out std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0); -- Fraction part, excluding sign and exponent bits and regime is at least 2 bits wide, and one bit is the leading one for scientific notation

        o_zero : out std_logic;
        o_nar  : out std_logic
    );
end posit_decoder;

architecture Behavioral of posit_decoder is
    -- Constants
    constant ZERO_VAL : std_logic_vector(G_DATA_WIDTH-1 downto 0) := (others => '0');
    constant NAR_VAL  : std_logic_vector(G_DATA_WIDTH-1 downto 0) := '1' & (G_DATA_WIDTH-2 downto 0 => '0');

    signal posit_raw            : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal posit_2nd_cpl        : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    
    -- Preprocessing signals
    signal regime_inverted      : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal lod_detector_input   : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal regime_sign			: std_logic;
    signal regime_count_full    : std_logic_vector(clogb2(G_DATA_WIDTH)-1 downto 0);
    signal regime_count_raw     : std_logic_vector(clogb2(G_DATA_WIDTH) downto 0);
    signal regime_count         : signed(clogb2(G_DATA_WIDTH) downto 0);
    signal regime_value			: signed(clogb2(G_DATA_WIDTH) downto 0);
    signal valid_detection      : std_logic;

    signal shift_input         : std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal shifted_value        : std_logic_vector(G_DATA_WIDTH-1 downto 0);

begin
    -- Compute 2's complement
    posit_2nd_cpl <= std_logic_vector(unsigned(not i_posit_raw) + 1);

    posit_raw <= posit_2nd_cpl when i_posit_raw(G_DATA_WIDTH-1) = '1' else i_posit_raw;

    -- Check for zero and NAR conditions
    o_zero <= '1' when i_posit_raw = ZERO_VAL else '0';
    o_nar  <= '1' when i_posit_raw = NAR_VAL else '0';

    -- Extract sign bit
    o_sign <= i_posit_raw(G_DATA_WIDTH-1);
    
    -- Extract regime sign from second MSB
    regime_sign <= posit_raw(G_DATA_WIDTH-2);
    
    -- Prepare data for leading one detection
    regime_inverted <= (not posit_raw) when regime_sign = '1' else posit_raw;
    
    -- Append regime sign XOR 0 to maintain proper edge detection
    lod_detector_input <= regime_inverted(G_DATA_WIDTH-2 downto 0) & (regime_sign xor '0');
    
    -- Instantiate leading one detector
    LEADING_ONE_DETECTOR : entity work.priority_encoder
        generic map(
            G_DATA_WIDTH => G_DATA_WIDTH
        )
        port map(
            i_data => lod_detector_input,
            o_index => regime_count_full,
            o_vld => valid_detection
        );
    
    -- Handle invalid detection (set all bits to '1' if no valid bit found)
    regime_count_raw <= (others => '1') when valid_detection = '0' else ('0' & regime_count_full);
    regime_count <= signed(regime_count_raw);
    
    -- Calculate final regime value based on regime sign
    -- Subtract 1 when regime sign is '1', otherwise keep value
    regime_value <= regime_count - 1 when regime_sign = '1' else -regime_count;

    o_regime <= std_logic_vector(regime_value);


    
    -- Left shift data to extract exponent and mantissa
    BARREL_SHIFTER : entity work.barrel_shifter
        generic map(
            G_DATA_WIDTH => G_DATA_WIDTH
        )
        port map(
            i_data_in => posit_raw,
            i_shift_amount => std_logic_vector(unsigned(regime_count_raw(clogb2(G_DATA_WIDTH)-1 downto 0)) + 2),  -- Shift amount is regime count + 1 for the sign bit
            i_shift_left => '1',  -- Left shift
            o_data_out => shifted_value
        );
    
    -- Extract exponent from the shifted data
    GEN_NO_EXP: if (G_EXP_WIDTH = 0) generate
        o_exp <= (others => '0');  -- No exponent bits
    end generate GEN_NO_EXP;
    
    GEN_EXP: if (G_EXP_WIDTH > 0) generate
        o_exp <= '0' & shifted_value(G_DATA_WIDTH-1 downto G_DATA_WIDTH-G_EXP_WIDTH);
    end generate GEN_EXP;
    
    -- Extract mantissa from the shifted data
    o_frac <= "1" & shifted_value(G_DATA_WIDTH-G_EXP_WIDTH-1 downto 3); -- 3 LSB bits are excluded, they are used to compensate for the least number regime bits

end Behavioral;