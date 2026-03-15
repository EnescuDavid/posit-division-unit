library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.posit_pkg.all;  -- For clogb2 function

entity posit_reconstruct is
    generic (
        G_DATA_WIDTH   : natural := 8;
        G_EXP_WIDTH    : natural := 1
    );
    port (
        i_op_type        : in  std_logic; -- '0' for square root, '1' for division

        i_sign           : in  std_logic;
        i_in_frac        : in  std_logic_vector((1+(G_DATA_WIDTH-1-G_EXP_WIDTH-2))-1 downto 0);
        i_scaling_factor : in  std_logic_vector(clogb2(G_DATA_WIDTH) + G_EXP_WIDTH downto 0);
        i_grs            : in  std_logic_vector(2 downto 0); -- Guard, Round, Sticky bits

        i_op1_sign       : in  std_logic; -- Sign bit of operand 1
        i_op1_zero       : in  std_logic;
        i_op1_nar        : in  std_logic;
        i_op2_zero       : in  std_logic;
        i_op2_nar        : in  std_logic;
        
        -- Final reconstructed single posit output
        o_posit          : out std_logic_vector(G_DATA_WIDTH - 1 downto 0)
    );
end posit_reconstruct;

architecture Behavioral of posit_reconstruct is
    constant C_ZERO_UNSIGNED_POSIT : std_logic_vector(G_DATA_WIDTH - 2 downto 0) := (others => '0');
    constant C_NAR_VAL  : std_logic_vector(G_DATA_WIDTH-1 downto 0) := '1' & (G_DATA_WIDTH-2 downto 0 => '0');

    signal zero : std_logic;
    signal nar  : std_logic;
begin
    -- This process determines if the final posit should be zero or NAR
    ZERO_NAR_PROC: process(i_op1_zero, i_op1_nar, i_op2_zero, i_op2_nar, i_op_type, i_op1_sign)
        -- This process determines if the final posit should be zero or NAR
        variable v_zero : std_logic;
        variable v_nar  : std_logic;
    begin
        v_zero := '0';
        v_nar  := '0';

        case i_op_type is
            when '0' =>
                -- Square root operation
                if (i_op1_nar = '1' or i_op1_sign = '1') then
                    v_nar := '1';
                elsif (i_op1_zero = '1') then
                    v_zero := '1';
                end if;

            when '1' =>
                -- Division operation
                if (i_op1_nar = '1' or i_op2_nar = '1' or i_op2_zero = '1') then
                    v_nar := '1';
                elsif (i_op1_zero = '1') then
                    v_zero := '1';
                end if;
                
            when others =>
                v_zero := '0'; -- Default case, treat as zero
                v_nar := '0';
        end case;

        zero <= v_zero;
        nar  <= v_nar;
    
    end process ZERO_NAR_PROC;

    -- This single combinatorial process reconstructs the posit value.
    -- It is designed to be fully synthesizable.
    RECONSTRUCT_PROC: process(i_sign, i_in_frac, i_scaling_factor, zero, nar)
        -- The unsigned part of the posit (everything except the sign bit)
        variable v_unsigned_posit : std_logic_vector(G_DATA_WIDTH - 2 downto 0);
        -- The integer value of the regime (k)
        variable v_regime_val_k   : integer;
        -- The unsigned value of the exponent (e)
        variable v_exp_val_e      : unsigned(G_EXP_WIDTH - 1 downto 0);
        -- The number of bits in the regime's run of identical bits
        variable v_regime_run_len : natural;
        -- The repeating bit in the regime ('1' for k>=0, '0' for k<0)
        variable v_regime_bit     : std_logic;
        -- The terminating bit of the regime
        variable v_term_bit       : std_logic;
        -- A pointer to the current bit position being written in v_unsigned_posit
        variable v_ptr            : integer;

        variable v_guard_bit      : std_logic;
        variable v_round_bit      : std_logic;
        variable v_sticky_bit     : std_logic;

        variable v_round_needed   : std_logic; -- Flag to indicate if rounding is needed
    begin
        -- Handle special cases first, as they are highest priority
        if nar = '1' then
            o_posit <= C_NAR_VAL;
        elsif zero = '1' then
            o_posit <= (others => '0');
        else
            -- 1. Deconstruct the scaling factor into regime (k) and exponent (e) values
            v_exp_val_e := unsigned(i_scaling_factor(G_EXP_WIDTH - 1 downto 0));
            v_regime_val_k := to_integer(signed(i_scaling_factor(i_scaling_factor'left downto G_EXP_WIDTH)));

            -- 2. Determine regime parameters based on the sign of k
            if v_regime_val_k >= 0 then
                v_regime_run_len := v_regime_val_k + 1;
                v_regime_bit := '1';
                v_term_bit   := '0';
            else -- k < 0
                v_regime_run_len := -v_regime_val_k;
                v_regime_bit := '0';
                v_term_bit   := '1';
            end if;

            -- 3. Build the unsigned part of the posit bit-by-bit from MSB to LSB.
            --    All 'for' loops use static (constant) ranges to ensure synthesizability.
            --    The logic inside the loops determines which bits to place.
            v_ptr := G_DATA_WIDTH - 2; -- Start at the MSB of the unsigned part
            v_unsigned_posit := (others => '0'); -- Default assignment to pad unused LSBs

            -- Place regime run bits. Loop up to the maximum possible run length.
            for i in 0 to G_DATA_WIDTH - 2 loop
                if i < v_regime_run_len then
                    if v_ptr >= 0 then
                        v_unsigned_posit(v_ptr) := v_regime_bit;
                        v_ptr := v_ptr - 1;
                    end if;
                end if;
            end loop;

            -- Place regime terminating bit
            if v_ptr >= 0 then
                v_unsigned_posit(v_ptr) := v_term_bit;
                v_ptr := v_ptr - 1;
            end if;

            -- Place exponent bits (if any)
            if G_EXP_WIDTH > 0 then
                for i in G_EXP_WIDTH - 1 downto 0 loop
                    if v_ptr >= 0 then
                        v_unsigned_posit(v_ptr) := v_exp_val_e(i);
                        v_ptr := v_ptr - 1;
                    end if;
                end loop;
            end if;

            -- Place fraction bits
            for i in i_in_frac'left-1 downto i_in_frac'right loop
                if v_ptr >= 0 then
                    v_unsigned_posit(v_ptr) := i_in_frac(i);
                    v_ptr := v_ptr - 1;
                end if;
            end loop;

            -- 4. Handle Guard, Round, and Sticky bits
            v_guard_bit  := i_grs(2); -- Guard bit
            v_round_bit  := i_grs(1); -- Round bit
            v_sticky_bit := i_grs(0); -- Sticky bit

            v_round_needed := (v_unsigned_posit(0) and v_guard_bit) or (v_guard_bit and (v_round_bit or v_sticky_bit));
            v_unsigned_posit := std_logic_vector(unsigned(v_unsigned_posit) + unsigned(C_ZERO_UNSIGNED_POSIT(C_ZERO_UNSIGNED_POSIT'left downto 1) & v_round_needed));

            -- 4. Final assembly: apply sign and two's complement if necessary
            if i_sign = '0' then
                -- For positive posits, just prepend the '0' sign bit
                o_posit <= '0' & v_unsigned_posit;
            else -- i_sign = '1'
                -- For negative posits, take the two's complement of the entire positive bit pattern
                o_posit <= std_logic_vector(unsigned(not ('0' & v_unsigned_posit)) + 1);
            end if;
        end if;
    end process RECONSTRUCT_PROC;

end Behavioral;
