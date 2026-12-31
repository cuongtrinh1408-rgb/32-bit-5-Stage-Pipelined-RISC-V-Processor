# 5-Stage Pipelined RISC-V Core with Forwarding & Hazard Detection

I built this 32-bit Verilog core after my [single-cycle RISC-V CPU](https://github.com/cuongtrinh1408-rgb/32-bit-Single-Cycle-RISC-V-Processor). It supports 15 RV32I instructions. The pipeline forwards results from EX/MEM and MEM/WB, stalls for one cycle on load-use hazards, and flushes younger instructions on taken branches.

I kept the original pipeline as a baseline. Across [16 test programs](docs/comparison.csv), forwarding cut data stalls from 239 to 22 and reduced the simulated cycle count by **18.1%** (1,198 to 981).

## How can a wrong ADD leave every register correct?

I used this [four-instruction program](tests/priority.hex) to see what a final register check would miss.

```asm
addi x1, x0, 9     # older x1 = 9
addi x1, x1, 4     # newer x1 = 13
add  x2, x1, x1    # should write 26
addi x2, x0, 0     # overwrite x2
```

When the ADD reaches the execute stage, EX/MEM holds the new value of `x1` (13) and MEM/WB still holds the old one (9). I deliberately reversed the [forwarding priority](rtl/rv32_forwarding_unit.v) in a second copy of the core. The [cycle checker](scripts/check_pipeline.py) flagged `forward_a` in **cycle 5**, when the faulty ADD used 9 for both operands and produced **18 instead of 26**.

![GTKWave showing the two ADD results, 26 and 18, followed by a write to x2 at 75 ns and a clear at 85 ns in both cores.](docs/waves/priority.png)

The bottom two rows in GTKWave show why the error disappears. At **75 ns** (cycle 7), the cores write 26 and 18 to `x2`. At **85 ns** (cycle 8), the last ADDI clears `x2` in both cores. The [cycle trace](docs/priority.csv) records both writes, but the final register values are identical.

Run `make mutation` to [reproduce the fault](scripts/check_suite.py) or `make view-priority` to open the [two cores in GTKWave](docs/results.md#forwarding-priority).

## What changed when I added forwarding

My [first pipeline](docs/pipeline.md) waited for writeback whenever a source register had a pending write. In the [current design](rtl/rv32_pipeline.v), each EX operand can take either blue path. EX/MEM gets priority for ALU results. Both versions share the WB-to-ID bypass.

![Five pipeline stages. Blue lines feed the operand multiplexers from EX/MEM and MEM/WB.](docs/rv32_datapath.svg)

A load is different. In [sum_branch](tests/sum_branch.hex), `lw x4, 0(x0)` loads 12 and the next instruction subtracts 5 from it. EX/MEM holds the address, 0. The [interlock](rtl/rv32_interlock.v) makes SUB wait one cycle for the value, 12.

<details>
<summary>See the load, the stall and the taken branch in GTKWave</summary>

![The load holds SUB for one cycle. SUB produces 7 and BEQ takes the branch.](docs/waves/sum_branch.png)

At 74 ns the SUB waits. At 84 ns EX is empty while memory returns 12. At 94 ns SUB gets 12 from MEM/WB and computes 7. BEQ then uses that 7 to skip a store that would have erased the 12.

Open this view with `make view`. The [timing notes](docs/forwarding.md#reproduce-the-15-cycle-example) include both runs.

</details>

## Where the cycles went

I compared two programs that each retire eight instructions. Forwarding saves seven cycles in `sum_branch` and none when the instructions are independent.

| Program | Baseline cycles | With forwarding | Data stalls |
| --- | ---: | ---: | ---: |
| `independent` | 12 | 12 | 0 → 0 |
| `sum_branch` | 22 | 15 | 8 → 1 |
| [All 16 programs, seed 42](docs/comparison.csv) | 1,198 | 981 | 239 → 22 |

I checked all 825 retired instructions in each version against a [Python reference model](scripts/rv32_ref.py). All five [module-level Yosys SAT checks](docs/results.md#formal-checks) passed, covering fetch, decode, execution, forwarding priority, and pipeline control.

Forwarding added [187 generic cells](docs/results.md#synthesis) in Yosys. I haven't measured clock frequency or execution time on hardware.

## Run it locally

With Python 3.8+, Make and Icarus Verilog installed, run these commands from the project root.

```sh
make core
make mutation
```

`make core` runs both pipelines against the reference model. `make mutation` tests the checker with two injected faults. **Ctrl+Shift+B** in VS Code also runs the fetch and decode tests.

<details>
<summary>Ubuntu / WSL setup and full regression</summary>

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog yosys gtkwave
make check
make sweep
```

`make check` includes five block-level formal checks and synthesis. `make sweep` repeats the comparison across [13 seeds](docs/seeds.csv). Only the GTKWave viewer needs a graphical session.

[Verification results](docs/results.md) · [CI workflow](.github/workflows/verify.yml) · [CPU testbench](tb/tb_pipeline.v)

</details>

## One assumption I'd change

The [testbench](tb/tb_pipeline.v) uses separate instruction and data memories with combinational reads. I'd like to delay the load response by one clock and check whether SUB still gets 12. The current pipeline assumes a fixed memory latency. It has no cache, interrupts or traps.

<details>
<summary>15 supported RV32I instructions</summary>

`ADD`, `SUB`, `ADDI`, `AND`, `OR`, `XOR`, `SLL`, `SRL`, `SRA`, `SLT`, `SLTU`, `LW`, `SW`, `BEQ` and `BNE`.

</details>

[Fetch](docs/fetch.md) · [Decode](docs/decode.md) · [Baseline pipeline](docs/pipeline.md) · [Forwarding](docs/forwarding.md) · [Editable diagram](docs/rv32_datapath.drawio)
