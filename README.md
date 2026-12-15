# CMOS Booth–Dadda Multiplier

Multiplication is a fundamental operation in digital signal processing, neural-network accelerators, and embedded computing, where arithmetic circuits must balance latency, energy consumption, and silicon area. MULT8 explores these trade-offs through a custom 8×8 signed multiplier implemented in 45 nm CMOS (GPDK045). The fully combinational design produces a 16-bit two’s-complement result and covers transistor-level design, physical implementation, and post-layout characterization.

## Architecture and Circuit Design

```mermaid
flowchart LR
    B["B[7:0]"] --> ENC["Radix-4 Booth encoders ×4"]
    A["A[7:0]"] --> PP["Partial-product rows ×4"]
    ENC -->|"X1, X2, NEG"| PP
    PP -->|"45-bit matrix"| DADDA["Dadda reduction"]
    DADDA -->|"u, v: 16 bits each"| RCA["16-bit RCA"]
    RCA --> P["P[15:0]"]
```

*Multiplier datapath: Booth recoding, partial-product generation, Dadda compression, and final addition.*

Radix-4 Booth encoding halves the partial-product count from eight to four. Each encoder generates control signals for selecting 0, ±A, or ±2A through AOI22 and XNOR2 logic. Sign-extension elimination reduces the size of the reduction network.

A Dadda tree compresses the resulting 45-bit matrix using 15 full adders and 10 half adders. A 16-bit ripple-carry adder completes the multiplication, limiting circuit area and complexity.

Full-swing static CMOS supports reduced-voltage operation, while buffered encoder outputs drive the partial-product rows.

<p align="center">
  <img src="figures/mult8-schematic.png" alt="Top-level MULT8 schematic" width="100%"><br>
  <em>Top-level MULT8 schematic</em>
</p>

<details>
<summary>Block-level schematics</summary>

<table>
<tr>
<td width="50%" align="center"><img src="figures/booth-encoder-schematic.png" alt="Radix-4 Booth encoder" width="100%"><br><em>Radix-4 Booth encoder</em></td>
<td width="50%" align="center"><img src="figures/partial-product-bit-schematic.png" alt="Partial-product bit circuit (AOI22 and XNOR2)" width="100%"><br><em>Partial-product bit circuit (AOI22 and XNOR2)</em></td>
</tr>
</table>

<p align="center">
  <img src="figures/partial-product-row-schematic.png" alt="Partial-product row" width="70%"><br>
  <em>Partial-product row</em>
</p>

<p align="center">
  <img src="figures/dadda-schematic.png" alt="Dadda reduction tree" width="100%"><br>
  <em>Dadda reduction tree</em>
</p>

<p align="center">
  <img src="figures/rca-schematic.png" alt="16-bit ripple-carry adder" width="100%"><br>
  <em>16-bit ripple-carry adder</em>
</p>

</details>

## Physical Design

The complete design contains 1,920 transistors within an 85.48 × 28.02 µm boundary. All blocks and the top-level layout pass DRC and LVS, with coupled-RC parasitics extracted using Quantus.

<p align="center">
  <img src="figures/mult8-layout.png" alt="Complete MULT8 layout" width="100%"><br>
  <em>Complete MULT8 layout — 85.48 × 28.02 µm</em>
</p>

## Performance Characterization

Post-layout Spectre simulations characterize critical-path delay, switching energy, and voltage scaling using automated input-vector generation and measurement scripts.

At 1.1 V, the worst measured path propagates from a Booth encoder through the partial-product and Dadda networks to the final adder.

<table>
<tr>
<td width="50%" align="center"><img src="figures/critical-path-timing.png" alt="Worst measured propagation delay" width="100%"><br><em>Worst measured propagation delay</em></td>
<td width="50%" align="center"><img src="figures/voltage-scaling.png" alt="Energy-delay trade-off across supply voltages" width="100%"><br><em>Energy-delay trade-off across supply voltages</em></td>
</tr>
</table>

| Metric | Result |
| --- | ---: |
| Worst measured propagation delay | 1.680 ns |
| Maximum measured energy | 620.1 fJ |
| Layout area | 2,395 µm² |
| Lowest tested functional supply | 0.7 V |
| Output settling time (including glitches) | 1.797 ns |
| Delay at 1.0 V | 2.130 ns |

Reducing the supply from 1.1 V to 0.7 V lowers the energy of the nominal worst-delay transition by approximately 60%, at the expense of propagation delay.

All results are from extracted-layout simulations; reduced-voltage functionality was verified for the tested vectors.
