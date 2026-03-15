# Architecture Overview

This document provides a high-level overview of the posit division/square root pipeline. For the full treatment including algorithm selection rationale, see Chapters 4-6 of the [thesis](../thesis/thesis.pdf).

## Pipeline Structure

The design is a fully pipelined, single-result-per-cycle (after initial fill) arithmetic unit. All combinational stages sit between registered boundaries, and the division core itself is pipelined one stage per quotient bit.

```
 Clock cycle:   0          1                    1..N-ES        N-ES+1       N-ES+2
            ┌────────┐ ┌────────────────────┐ ┌──────────┐ ┌───────────┐ ┌────────┐
  i_posit ──┤ Input  ├─┤ Decode + Sign/Scale├─┤ Div/Sqrt ├─┤ Norm +    ├─┤ Output ├── o_posit
            │  Reg   │ │ (combinational)    │ │  Core    │ │ Reconstruct│ │  Reg   │
            └────────┘ └────────────────────┘ └──────────┘ └───────────┘ └────────┘
                                                 N-ES-2
                                               pipeline
                                                stages
```

### Stage 1: Input Registration

Raw posit operands and the operation type (`i_op_type`) are registered on the rising clock edge. This provides clean timing for the downstream combinational decode logic.

### Stage 2: Decode + Sign/Scale (Combinational)

Two `posit_decoder` instances unpack each operand in parallel:
- **Sign extraction** from the MSB
- **Regime decoding** via `priority_encoder` (leading-one detection on the inverted/non-inverted regime field) followed by `barrel_shifter` to left-align the exponent and fraction fields
- **Zero/NaR detection** by comparing against the all-zeros and `1000...0` patterns

`posit_sign_scale` then computes:
- **Result sign:** `op1_sign XOR op2_sign` for division, `op1_sign` for square root
- **Scaling factor:** `(regime1 || exp1) - (regime2 || exp2)` for division, `(regime1 || exp1) >> 1` for square root

The scaling factor and sign are fed into pipeline registers that match the latency of the division core.

### Stage 3: Division/Square Root Core (Pipelined)

`posit_div_root_calc` implements a non-restoring digit-recurrence algorithm:

1. **Initialization:** The first partial remainder is `op1_frac - op2_frac`. The MSB (inverted) gives the first quotient bit.
2. **Iteration:** Each pipeline stage shifts the partial remainder left by one and either adds or subtracts the divisor, depending on the sign of the previous remainder. For square root, the divisor is dynamically updated from the accumulated quotient bits.
3. **Output:** After `1 + (N-1-ES-2) + 2` stages, the final quotient and GRS (guard, round, sticky) bits are available. The sticky bit is set if the final partial remainder is nonzero.

Each iteration stage is separated by a pipeline register, giving a throughput of one new result per clock cycle after the pipeline is filled.

### Stage 4: Fraction Normalize (Combinational)

`posit_frac_normalize` checks if the leading bit of the result fraction is zero (possible when the quotient is less than 1.0). If so, it shifts the fraction left by one and decrements the scaling factor by one.

### Stage 5: Reconstruct (Combinational)

`posit_reconstruct` rebuilds the posit bit encoding:

1. Decomposes the scaling factor back into regime value `k` and exponent bits `e`
2. Constructs the unsigned posit field: regime run + terminator + exponent + fraction
3. Applies GRS rounding (round-to-nearest-even): rounds up when `(LSB AND guard) OR (guard AND (round OR sticky))`
4. Applies two's complement if the result sign is negative
5. Overrides with zero or NaR for special cases (division by zero, NaR inputs, sqrt of negative)

### Stage 6: Output Registration

The final posit result is registered before driving `o_posit_result`.

## Total Latency

```
Total cycles = 1 (input reg) + [N - ES] (calc pipeline) + 1 (output reg) = N - ES + 2
```

| Configuration | Calc stages | Total latency |
|---------------|-------------|---------------|
| posit(8, 1)   | 7           | 9 cycles      |
| posit(16, 1)  | 15          | 17 cycles     |
| posit(32, 2)  | 30          | 32 cycles     |

## SIMD Architecture

`posit_div_root_simd` wraps `G_N_OPERANDS` (default: 8) independent `posit_div_root` instances. All lanes share:
- Clock and reset
- Operation type (`i_op_type`)

Each lane has independent data paths via the `posit_array_t` input/output arrays. The SIMD wrapper adds one additional input registration stage. All lanes produce results on the same cycle, giving `G_N_OPERANDS` results per clock after the pipeline fill latency.

## Pipeline Registers for Side Signals

The division core introduces `N - ES` cycles of latency. The sign, scaling factor, zero/NaR flags, and operand-1 sign (needed for sqrt-of-negative detection) must arrive at the reconstruct stage at the same time as the core's output. These signals pass through matched-length shift-register pipelines generated via VHDL `for...generate` constructs.
