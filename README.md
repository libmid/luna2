# Luna2 RV32E Core IP

Luna2 is a low-power and low-area focused RV32E_Zicsr core with AHB5 instruction and data bus interfaces written in SystemVerilog.

![Luna2 Block Diagram](./doc/luna2.svg)
Note: My (obviously) failed attempt at creating a block diagram of the core. Don't use this for reference.

## Benchmarks & Area

| Config | CoreMark/MHz | Synth Area (Yosys PrePNR) |
| --- | ---: | ---: |
| `RV32E` | 0.806 (CPI 1.38) | 13.35 kGE |
| `RV32EC` *(planned)* | — | — |

*CoreMark compiled with `riscv64-unknown-elf-gcc 14.2.0 -O2` on `bench_soc`.

## Verification

- Full RV32E RISCOF compliance.
- Cocotb integration tests.

*NOTE: Thorough verification is largely missing, but correctness is assumed through riscof and cocotb integration tests.

*NOTE 2: Verilator unit tests are outdated (todo: remove them).

## Development History

This core is not a write from scratch, nor a pre-planned architecture. In a sense this is the rewrite of an old project of mine originally written in chisel, with lots of architectural decision deviations along the way. Many of the commits were correctness checked by AI and some scripts/testcases were generated with AI.
