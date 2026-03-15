# Module Reference

Per-module interface documentation extracted from the VHDL source. All modules use `posit_pkg` for the `clogb2()` function and SIMD type definitions.

---

## posit_pkg

**File:** `rtl/posit_pkg.vhd`

Package containing global configuration constants, type definitions, and utility functions.

### Constants

| Constant | Default | Description |
|----------|---------|-------------|
| `PKG_DATA_WIDTH` | 8 | Posit bit width |
| `PKG_EXP_WIDTH` | 1 | Exponent field width |
| `PKG_N_OPERANDS` | 8 | Number of SIMD lanes |

### Types

- `posit_array_t` — Array of `PKG_N_OPERANDS` elements, each `std_logic_vector(PKG_DATA_WIDTH-1 downto 0)`. Used for SIMD input/output ports.

### Functions

- `clogb2(depth : natural) return integer` — Ceiling log-base-2. Used throughout the design to compute bit widths for regime counters and shift amounts.

---

## posit_div_root

**File:** `rtl/posit_div_root.vhd`

Top-level pipeline entity. Instantiates all submodules and manages pipeline registers for side signals (sign, scaling factor, zero/NaR flags).

### Generics

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `G_DATA_WIDTH` | integer | 8 | Posit bit width |
| `G_EXP_WIDTH` | integer | 1 | Exponent field width |

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_clk` | in | 1 | Clock |
| `i_reset` | in | 1 | Synchronous reset (active high) |
| `i_op_type` | in | 1 | `'1'` = division, `'0'` = square root |
| `i_posit1_raw` | in | `G_DATA_WIDTH` | First operand (dividend or radicand) |
| `i_posit2_raw` | in | `G_DATA_WIDTH` | Second operand (divisor; ignored for sqrt) |
| `o_posit_result` | out | `G_DATA_WIDTH` | Result posit |

---

## posit_div_root_simd

**File:** `rtl/posit_div_root_simd.vhd`

SIMD wrapper that instantiates `G_N_OPERANDS` parallel `posit_div_root` pipelines.

### Generics

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `G_DATA_WIDTH` | integer | `PKG_DATA_WIDTH` | Posit bit width |
| `G_EXP_WIDTH` | integer | `PKG_EXP_WIDTH` | Exponent field width |
| `G_N_OPERANDS` | integer | `PKG_N_OPERANDS` | Number of parallel lanes |

### Ports

| Port | Direction | Type | Description |
|------|-----------|------|-------------|
| `i_clk` | in | `std_logic` | Clock |
| `i_reset` | in | `std_logic` | Synchronous reset (active high) |
| `i_op_type` | in | `std_logic` | Operation type (shared across all lanes) |
| `i_posit1_raw` | in | `posit_array_t` | Array of first operands |
| `i_posit2_raw` | in | `posit_array_t` | Array of second operands |
| `o_posit_result` | out | `posit_array_t` | Array of results |

---

## posit_div_root_calc

**File:** `rtl/posit_div_root_calc.vhd`

Non-restoring digit-recurrence division/square root core. Produces one quotient bit per clock cycle. Includes guard bits for precision and outputs GRS bits for rounding.

### Generics

| Name | Type | Default |
|------|------|---------|
| `G_DATA_WIDTH` | natural | 8 |
| `G_EXP_WIDTH` | natural | 1 |

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_clk` | in | 1 | Clock |
| `i_reset` | in | 1 | Active-high reset |
| `i_op_type` | in | 1 | `'1'` = division, `'0'` = square root |
| `i_op1_frac` | in | `1+(N-1-ES-2)` | Operand 1 fraction (with implicit leading 1) |
| `i_op2_frac` | in | `1+(N-1-ES-2)` | Operand 2 fraction |
| `o_res_frac` | out | `1+(N-1-ES-2)` | Result fraction |
| `o_grs` | out | 3 | Guard, round, sticky bits |
| `o_op_type` | out | 1 | Delayed operation type for downstream zero/NaR logic |

### Internal Constants

- `C_GUARD_BITS = 2` — extra precision bits appended to fractions
- `C_GR_BITS = 2` — guard and round bit positions in the quotient
- Pipeline depth: `C_FRAC_WIDTH - C_GUARD_BITS + C_GR_BITS` stages

---

## posit_decoder

**File:** `rtl/posit_decoder.vhd`

Combinational posit unpacking. Extracts sign, regime, exponent, and fraction fields from a raw posit encoding. Uses `priority_encoder` for regime length detection and `barrel_shifter` for field alignment.

### Generics

| Name | Type | Default |
|------|------|---------|
| `G_DATA_WIDTH` | natural | 8 |
| `G_EXP_WIDTH` | natural | 1 |

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_posit_raw` | in | `G_DATA_WIDTH` | Raw posit input |
| `o_sign` | out | 1 | Sign bit |
| `o_regime` | out | `clogb2(N)+1` | Signed regime value |
| `o_exp` | out | `ES+1` | Exponent (zero-extended by 1 bit) |
| `o_frac` | out | `1+(N-1-ES-2)` | Fraction with implicit leading 1 |
| `o_zero` | out | 1 | Input is zero |
| `o_nar` | out | 1 | Input is NaR (Not a Real) |

### Decoding Steps

1. Two's complement the input if the sign bit is set (negative posits are stored in 2's complement)
2. Detect the regime sign from the second MSB
3. Count the regime run length using `priority_encoder` on the inverted/non-inverted regime field
4. Left-shift using `barrel_shifter` to align exponent and fraction to known bit positions
5. Extract exponent and fraction from the shifted result

---

## posit_sign_scale

**File:** `rtl/posit_sign_scale.vhd`

Combinational module that computes the result sign and combined scaling factor from decoded regime and exponent fields.

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_op_type` | in | 1 | `'0'` = sqrt, `'1'` = division |
| `i_op1_sign` | in | 1 | Operand 1 sign |
| `i_op1_regime` | in | `clogb2(N)+1` | Operand 1 regime |
| `i_op1_exp` | in | `ES+1` | Operand 1 exponent |
| `i_op2_sign` | in | 1 | Operand 2 sign |
| `i_op2_regime` | in | `clogb2(N)+1` | Operand 2 regime |
| `i_op2_exp` | in | `ES+1` | Operand 2 exponent |
| `o_scaling_factor` | out | `clogb2(N)+ES+1` | Combined regime+exponent scaling |
| `o_sign` | out | 1 | Result sign |
| `o_shift_manitssa` | out | 1 | LSB of operand 1 scaling factor (for sqrt mantissa alignment) |

### Scaling Factor Computation

- **Division:** `scaling_factor = (regime1 || exp1) - (regime2 || exp2)`
- **Square root:** `scaling_factor = (regime1 || exp1) >> 1` (arithmetic right shift)

---

## posit_frac_normalize

**File:** `rtl/posit_frac_normalize.vhd`

Combinational normalization. If the result fraction's MSB is `'0'` (quotient < 1.0), shifts the fraction left by 1 and decrements the scaling factor.

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_in_frac` | in | `1+(N-1-ES-2)` | Input fraction |
| `o_out_frac` | out | `1+(N-1-ES-2)` | Normalized fraction |
| `i_scaling_factor` | in | `clogb2(N)+ES+1` | Input scaling factor |
| `o_scaling_factor` | out | `clogb2(N)+ES+1` | Adjusted scaling factor |

---

## posit_reconstruct

**File:** `rtl/posit_reconstruct.vhd`

Combinational posit encoding reconstruction. Converts internal representation (sign, scaling factor, fraction, GRS) back into a posit bit vector.

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_op_type` | in | 1 | Operation type |
| `i_sign` | in | 1 | Result sign |
| `i_in_frac` | in | `1+(N-1-ES-2)` | Normalized fraction |
| `i_scaling_factor` | in | `clogb2(N)+ES+1` | Scaling factor |
| `i_grs` | in | 3 | Guard, round, sticky bits |
| `i_op1_sign` | in | 1 | Original operand 1 sign (for sqrt-of-negative detection) |
| `i_op1_zero` | in | 1 | Operand 1 is zero |
| `i_op1_nar` | in | 1 | Operand 1 is NaR |
| `i_op2_zero` | in | 1 | Operand 2 is zero |
| `i_op2_nar` | in | 1 | Operand 2 is NaR |
| `o_posit` | out | `G_DATA_WIDTH` | Reconstructed posit output |

### Reconstruction Steps

1. Decompose scaling factor into regime value `k` and exponent `e`
2. Determine regime run length and regime/terminator bits from sign of `k`
3. Pack fields bit-by-bit: regime run, terminator, exponent, fraction (MSB to LSB)
4. Apply GRS rounding (round-to-nearest-even)
5. Two's complement for negative results
6. Override with zero (`0x00`) or NaR (`0x80`) for special cases

---

## priority_encoder

**File:** `rtl/priority_encoder.vhd`

Combinational leading-one detector. Scans from MSB to LSB and outputs the index of the first `'1'` bit. Used by `posit_decoder` for regime run-length counting.

### Generics

| Name | Type | Default |
|------|------|---------|
| `G_DATA_WIDTH` | natural | 8 |

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_data` | in | `G_DATA_WIDTH` | Input vector |
| `o_index` | out | `clogb2(N)` | Index of first `'1'` (from MSB, 0-based) |
| `o_vld` | out | 1 | `'1'` if any bit is set |

---

## barrel_shifter

**File:** `rtl/barrel_shifter.vhd`

Combinational logarithmic barrel shifter with configurable direction. Implements `SHIFT_WIDTH = ceil(log2(G_DATA_WIDTH))` stages, where stage `i` conditionally shifts by `2^i` positions.

### Generics

| Name | Type | Default |
|------|------|---------|
| `G_DATA_WIDTH` | positive | 32 |

### Ports

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `i_data_in` | in | `G_DATA_WIDTH` | Input data |
| `i_shift_amount` | in | `ceil(log2(N))` | Shift amount (binary encoded) |
| `i_shift_left` | in | 1 | `'1'` = left shift, `'0'` = right shift |
| `o_data_out` | out | `G_DATA_WIDTH` | Shifted output |
