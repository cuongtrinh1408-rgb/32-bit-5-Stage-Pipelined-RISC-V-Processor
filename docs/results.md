# Verification results

The [testbench](../tb/tb_pipeline.v) drives the processor through clock, reset, instruction data and load data. It records one row per active cycle. A [Python interpreter](../scripts/rv32_ref.py) executes the same machine words sequentially, without modeling pipeline timing.

The [checker](../scripts/check_pipeline.py) compares each valid EX, MEM and WB event to the next expected instruction at that stage. It checks both operand values, the ALU result, branch decision and target, memory transactions, retirement order and register writes. It also reconstructs the expected forwarding choices, stalls and slot transitions. At the end of each program it compares all 32 registers and 256 data words.

## Workload and measurement

Run `make check SIM=iverilog` for the default seed 42, then `make sweep SIM=iverilog` for the CPU comparison across 13 seeds. Both configurations passed on Icarus Verilog 12 (WebAssembly build) and Verilator 5.49. The two simulators produced identical per-cycle CPU CSVs at seed 42 and identical [per-seed totals](seeds.csv).

| Measured set | Retired per configuration | Baseline cycles | Forwarded cycles | Baseline stalls | Forwarded stalls |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Sum and branch](../tests/sum_branch.hex) | 8 | 22 | 15 | 8 | 1 |
| Eight independent instructions | 8 | 12 | 12 | 0 | 0 |
| [16 programs, seed 42](comparison.csv) | 825 | 1,198 | 981 | 239 | 22 |
| [13 runs of 16 programs](seeds.csv) | 10,729 | 15,428 | 12,690 | 2,973 | 235 |

Each row describes a complete measurement. The first two programs are part of every 16-program run. The sweep includes seed 42. Eight fixed programs repeat across the sweep, and each seed generates eight more programs. Each configuration also runs [eight additional directed tests](forwarding_tests.csv) per seed. Those tests check exact load-use stall counts and stay outside the table.

The [program generator](../scripts/programs.py) covers a backward loop, arithmetic boundary values, signed and unsigned comparisons, x0, branch recovery and an illegal instruction on a wrong path. The extra [hazard programs](../scripts/forwarding_cases.py) exercise both forwarding inputs, writer priority, stores, load dependencies and branch operands.

The cycle count includes fill and drain. It excludes reset and the empty stop check after the last retirement. Aggregate CPI is total cycles divided by retired instructions. At seed 42 the reduction is `(1198 - 981) / 1198 = 18.1%`. See the [baseline summary](baseline.csv) and the [forwarded timing guide](forwarding.md) to reproduce the example in GTKWave.

## Checking the checker

Run `make mutation` to reproduce both experiments. Only temporary copies of the design are changed. Simulation errors or a mismatch at an unexpected location fail the test.

### Forwarding priority

The [four-word program](../tests/priority.hex) writes 9 to x1, adds 4 to x1, doubles x1 into x2 and finally clears x2. A faulty copy of the [forwarding unit](../rtl/rv32_forwarding_unit.v) lets an older MEM/WB writer win when EX/MEM also matches.

| Cycle | Correct behavior | Injected fault |
| --- | --- | --- |
| 5 | Both selectors choose EX/MEM. ADD computes 13 + 13. | Both choose MEM/WB. ADD computes 9 + 9. |
| 7 | WB writes 26 to x2. | WB writes 18 to x2. |
| 8 | WB clears x2. | WB clears x2. |

The first discrepancy is `forward_a` at cycle 5, with selector 1 instead of 2. Both runs finish after eight cycles with identical registers and memory. The [side-by-side trace](priority.csv) records the selectors, ALU results and WB values in decimal. The [test driver](../scripts/check_suite.py) requires the expected first error, both write sequences and equal final snapshots.

### Fetch priority

The second fault prevents the PC from redirecting during a stall. Both versions clear the IF/ID valid bit, so checking validity alone misses the error. The [fetch checker](../scripts/check_fetch.py) requires the wrong PC at edge 6.

| Edge | [Original trace](trace.csv) | [Faulty trace](mutation.csv) |
| --- | --- | --- |
| 5 | PC 0x10, SW in IF/ID | Same |
| 6 | PC 0x14, slot invalid | PC 0x10, slot invalid |
| 7 | ADDI x3,x0,7 from 0x14 | ADDI x3,x0,-1 from 0x10 |

## Front-end simulation

The [fetch bench](../tb/tb_fetch.v) checks 16 directed and 1,000 random edges. Cases include reset, holds, redirect priority, a real NOP and address wraparound. The [decode checker](../scripts/check_frontend.py) compares 22 fields at each of 152 directed and 1,000 random edges. All 15 instructions reach ID/EX. The [trace excerpt](frontend.csv) includes a stall, a simultaneous redirect and stall, and a WB bypass to both operands.

Both isolated benches sample 1 ns after the edge. The CPU bench samples 1 ns before the edge so that each row shows the transactions about to occur.

## Formal checks

All five [Yosys](../Makefile) SAT jobs passed. Combinational jobs use arbitrary binary inputs. The two sequential jobs compare a predicted transition with the actual registers after one edge from an arbitrary defined state.

| Harness | Property |
| --- | --- |
| [Fetch](../formal/fetch_properties.v) | PC and IF/ID implement reset, redirect, hold and capture in priority order. |
| [Decode](../formal/decode_properties.v) | An independent mask table matches instruction legality, register indices, controls and immediate fields. |
| [Execute](../formal/execute_properties.v) | ALU results, branch target and decision, and store data agree with the reference expressions. |
| [Forwarding](../formal/forwarding_properties.v) | Both selectors prioritize the newest producer, block a matching load address and implement both interlock policies. |
| [Front-end control](../formal/control_properties.v) | Reset and redirect flush both younger slots. Holds preserve PC and IF/ID while clearing ID/EX. Bubbles have no side effects. Accepted operands respect x0 and both WB bypasses. |

The last job drives stall and redirect as independent inputs and uses the separately checked decoder for instruction legality. A separate trial disabling the second WB bypass produced a counterexample. The SAT jobs cover the listed properties. End-to-end instruction retirement is checked in simulation.

## Synthesis

The [synthesis script](../scripts/synth.ys) runs identical generic synthesis and structural checks on both versions of `rv32_pipeline`. Yosys 0.72 via YoWASP reported 6,869 generic cells for the baseline and 7,056 with forwarding. The difference is 187 cells. Tool versions and optimization choices can change these counts. The testbench memories are outside the synthesized design. No implementation target or timing constraints were used.

[Back to README](../README.md)
