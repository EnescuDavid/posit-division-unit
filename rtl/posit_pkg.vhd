    library IEEE;
    use IEEE.STD_LOGIC_1164.ALL;
    use IEEE.NUMERIC_STD.ALL;

    package posit_pkg is
        -- =========================================================================
        -- == CONFIGURATION CONSTANTS
        -- =========================================================================
        -- Description: These constants can be modified to reconfigure the
        --              accelerator's parameters without changing the type
        --              definitions directly.

        -- PKG_DATA_WIDTH: Defines the bit width of a single posit operand.
        constant PKG_DATA_WIDTH : natural := 8;
        -- PKG_EXP_WIDTH: Defines the bit width of the exponent in the posit format.
        constant PKG_EXP_WIDTH  : natural := 1;

        -- PKG_N_OPERANDS: Defines the number of parallel operands the accelerator will process.
        constant PKG_N_OPERANDS : natural := 8;


        -- =========================================================================
        -- == CUSTOM TYPE DEFINITIONS
        -- =========================================================================
        -- Description: This section defines the custom array type to group all
        --              input operands into a single port.

        -- posit_array_t: An array of std_logic_vectors.
        -- Each element in the array represents one posit operand.
        type posit_array_t is array (0 to PKG_N_OPERANDS - 1) of std_logic_vector(PKG_DATA_WIDTH - 1 downto 0);


        -- ==========================================================================
        -- == FUNCTIONS
        -- ==========================================================================
        -- Description: This section contains utility functions that can be used
        --              throughout the design.
        
        impure function clogb2 (depth: in natural) return integer;
    
    end posit_pkg;

    package body posit_pkg is
        --  The following function calculates the address width based on specified RAM depth
        impure function clogb2( depth : natural) return integer is
            variable temp    : integer := depth;
            variable ret_val : integer := 0;
        begin
            while temp > 1 loop
                ret_val := ret_val + 1;
                temp    := temp / 2;
            end loop;
            return ret_val;
        end function;
    end package body posit_pkg;