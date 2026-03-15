--=============================================================================
-- Library Declarations
--=============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all; -- For shift operations (shift_left, shift_right) and unsigned type
use ieee.math_real.all;



--=============================================================================
-- Entity Declaration: barrel_shifter
-- Description: A parametrized combinational barrel shifter implemented using
--              SHIFT_WIDTH stages (logarithmic structure). Each stage 'i'
--              conditionally shifts by 0 or 2^i bits based on shift_amount(i).
--              Implements Logical Shift Left (LSL) and Logical Shift Right (LSR).
-- Generics:
--   DATA_WIDTH  - Width of the input and output data buses.
-- Ports:
--   data_in      - Input data to be shifted.
--   shift_amount - Number of positions to shift. Each bit controls one stage.
--                  shift_amount(0) controls shift by 1 (2^0)
--                  shift_amount(1) controls shift by 2 (2^1)
--                  ...
--   shift_left_i - Overall direction control: '1' for left shift, '0' for right shift. (Renamed from shift_left)
--   data_out     - Output shifted data.
--=============================================================================
entity barrel_shifter is
    generic (
        G_DATA_WIDTH  : positive := 32 -- Default data width
    );
    port (
        i_data_in      : in  std_logic_vector(G_DATA_WIDTH-1 downto 0);
        -- Calculate width using the ceil_log2 function defined below
        i_shift_amount : in  std_logic_vector(integer(ceil(log2(real(G_DATA_WIDTH))))-1 downto 0);
        i_shift_left : in  std_logic; -- Renamed input port: '1' = Left, '0' = Right
        o_data_out     : out std_logic_vector(G_DATA_WIDTH-1 downto 0)
    );
    -- Helper function to calculate ceil(log2(N)) needed for shift_amount width
    -- This function needs to be declared before the architecture if used there,
    -- or placed in a package. Declaring here for self-containment.
    -- Note: VHDL 2008 has math_real.log2 and math_real.ceil, simplifying this.
    -- This implementation works for older VHDL standards.

end entity barrel_shifter;


--=============================================================================
-- Architecture Definition: rtl
-- Implements the staged barrel shifter logic.
--=============================================================================
architecture rtl of barrel_shifter is

    -- Calculate the number of stages required (width of shift_amount)
    constant SHIFT_WIDTH : natural := i_shift_amount'length; -- Get width from the port declaration

    -- Define a type for the array holding data between stages
    -- Size is SHIFT_WIDTH + 1:
    -- Index 0: Holds the initial input data.
    -- Index 1: Holds the output of the first stage.
    -- ...
    -- Index SHIFT_WIDTH: Holds the output of the last stage (final result).
    type stage_array_type is array (0 to SHIFT_WIDTH) of std_logic_vector(G_DATA_WIDTH-1 downto 0);

    -- Internal signal to hold data passing through the stages.
    signal stage_data : stage_array_type;

begin

    -- Assign the input data to the input of the first stage (stage 0)
    stage_data(0) <= i_data_in;

    -- Generate the shift stages using a generate statement
    -- The loop runs SHIFT_WIDTH times, creating SHIFT_WIDTH stages.
    shifter_stages_gen : for i in 0 to SHIFT_WIDTH-1 generate
        -- Calculate the fixed shift amount for this specific stage 'i' (2^i)
        -- Use 2**i for exponentiation.
        constant current_shift_val : natural := 2**i;

        -- Internal signals for clarity within the generate scope (optional but can help)
        signal shifted_left_result  : std_logic_vector(G_DATA_WIDTH-1 downto 0);
        signal shifted_right_result : std_logic_vector(G_DATA_WIDTH-1 downto 0);
        signal stage_input          : std_logic_vector(G_DATA_WIDTH-1 downto 0);

    begin
        -- Assign input for this stage
        stage_input <= stage_data(i);

        -- Perform the potential shifts for this stage
        -- Use unsigned type conversion for standard shift operations
        -- Use the VHDL standard function 'shift_left'
        shifted_left_result  <= std_logic_vector(shift_left(unsigned(stage_input), current_shift_val));
        -- Use the VHDL standard function 'shift_right'
        shifted_right_result <= std_logic_vector(shift_right(unsigned(stage_input), current_shift_val));

        -- Select the output for this stage based on shift_amount(i) and the direction input shift_left_i
        -- stage_data(i+1) gets the output of stage 'i'
        stage_data(i+1) <= shifted_left_result  when i_shift_amount(i) = '1' and i_shift_left = '1' else -- Shift left if bit is 1 and direction is left
                           shifted_right_result when i_shift_amount(i) = '1' and i_shift_left = '0' else -- Shift right if bit is 1 and direction is right
                           stage_input;  -- Pass through if shift_amount(i) is '0'

    end generate shifter_stages_gen;

    -- Assign the output of the final stage (index SHIFT_WIDTH) to the module output port.
    o_data_out <= stage_data(SHIFT_WIDTH);

end architecture rtl;