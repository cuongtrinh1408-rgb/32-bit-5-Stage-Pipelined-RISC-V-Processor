# 32-bit five-stage RISC-V processor

An in-order Verilog core implementing 15 RV32I instructions. One parameter switches between a pipeline that waits for pending writes and one that forwards results to the execute stage. On the same 16 programs at seed 42, forwarding reduced the cycle count by **18.1%**. Both configurations retired the same 825 instructions with identical register writes and memory transactions.

[Top-level RTL](rtl/rv32_pipeline.v) · [Testbench](tb/tb_pipeline.v) · [Python reference](scripts/rv32_ref.py) · [Verification results](docs/results.md) · [Editable diagram](docs/rv32_datapath.drawio)

![Five pipeline stages with branch recovery, a load-use interlock, two forwarding paths and a WB-to-ID bypass](docs/rv32_datapath.svg)

The [forwarding unit](rtl/rv32_forwarding_unit.v) selects each EX operand independently. A matching ALU result in EX/MEM takes priority over MEM/WB. A load in EX/MEM only has its address, so the [interlock](rtl/rv32_interlock.v) inserts one bubble before an immediate consumer. A taken branch in EX overrides the hold and flushes both younger instructions.

## Run the design

Install Python 3.8+ and Icarus Verilog with VVP. The tests use the Python standard library and include their own instruction images and encoders. On Ubuntu or WSL, the following commands also install the tools for formal checks and synthesis.

```sh
sudo apt-get update
sudo apt-get install -y python3 iverilog make yosys
```

Open the folder containing the Makefile in VS Code and press **Ctrl+Shift+B**, or run the same [verification suite](scripts/check_suite.py) from the terminal.

```sh
python3 -u scripts/check_suite.py --wave
```

The default task runs the fetch and decode tests, compares both CPU configurations, then deliberately introduces two faults in separate copies of the RTL. A passing run includes these lines.

```text
PASS | 5-stage CPU | 16 programs | 15/15 instructions | 825 retired
PASS | forwarding | 8/8 extra hazard tests
PASS | sum_branch | cycles 22 -> 15 | stalls 8 -> 1 | mem[0]=12 x6=42
PASS | 16-program comparison | cycles 1198 -> 981 | stalls 239 -> 22 | 18.1% fewer cycles
PASS | forwarding fault caught at cycle 5 | x2 wrote 26 vs 18 | both ended at 0
PASS | 2/2 injected faults detected | see sim/mutation.csv and sim/priority.csv
```

Open `sim/pipeline.vcd` and `sim/baseline.vcd` in GTKWave to inspect the first program. The [waveform guide](docs/forwarding.md) lists the signals and rising edges to examine. Git ignores generated files under `sim/`.

## What forwarding changes

| Seed 42, 16 programs | Baseline | Forwarding |
| --- | ---: | ---: |
| Instructions retired | 825 | 825 |
| Cycles | 1,198 | 981 |
| Data stall cycles | 239 | 22 |
| Cycles per retired instruction | 1.452 | 1.189 |

The pipeline saved 217 cycles by eliminating 217 data stalls. The [per-program comparison](docs/comparison.csv) includes fill and drain. It excludes the [eight directed hazard cases](docs/forwarding_tests.csv). Across [13 seeds](docs/seeds.csv), the reduction ranged from 15.9% to 19.1% on this workload.

Generic synthesis in Yosys 0.72 reported 6,869 cells for the baseline and 7,056 with forwarding, an increase of 2.7%. The memories are external. Clock frequency, physical area, power and elapsed time on hardware remain unmeasured.

### Follow a value through the pipeline

The [example program](tests/sum_branch.hex) adds 7 and 5. In cycle 5 the ADD gets 7 from MEM/WB and 5 from EX/MEM. A store writes 12 and a load reads it back. The dependent SUB waits one cycle, then BEQ uses its result to skip a store that would have erased the 12.

![Writeback timing of eight instructions. Forwarding reduces the run from 22 to 15 cycles.](docs/forwarding.svg)

[Baseline trace](docs/sum_branch.csv) · [Forwarded trace](docs/sum_branch_forwarded.csv) · [Why the last stall remains](docs/forwarding.md#why-one-stall-remains)

## Verification

The [checker](scripts/check_pipeline.py) compares EX operands and results, memory accesses, instruction retirement and final state against an instruction-level interpreter. Timing checks also cover bubbles, redirects and forwarding selectors.

One [four-instruction test](tests/priority.hex) illustrates why the cycle trace matters. Reversing forwarding priority changes an ADD result from 26 to 18. The next instruction clears the destination in both runs. Only checking the final register contents would miss the wrong write. See the [cycle-by-cycle comparison](docs/priority.csv).

| Command | What it runs |
| --- | --- |
| `make test` | Fetch, decode and both pipeline configurations |
| `make wave` | The same simulations with VCD output |
| `make core SEED=17` | CPU comparison with a different random seed |
| `make mutation` | Two deliberate faults in fetch and forwarding |
| `make formal` | Five Yosys SAT checks on individual blocks and front-end control |
| `make synth` | Generic synthesis and structural checks for both configurations |
| `make check` | Simulations, both fault tests, formal checks and synthesis |
| `make sweep` | CPU comparison across 13 seeds with the default settings |

The [GitHub Actions workflow](.github/workflows/verify.yml) runs `make check` and `make sweep` with Icarus, then compares the generated CSVs with the published results. To use Verilator 5 locally, run `make test SIM=verilator` with Make and a C++ compiler installed.

## Scope and implementation

- **ISA subset** — `ADD`, `SUB`, `ADDI`, `AND`, `OR`, `XOR`, `SLL`, `SRL`, `SRA`, `SLT`, `SLTU`, `LW`, `SW`, `BEQ` and `BNE`.
- **Memory** — The core uses separate instruction and data ports with word-aligned byte addresses, combinational reads and rising-edge stores. The testbench supplies two 1 KiB memories.
- **Control** — Reset is synchronous and active high. An unsupported instruction holds ID while older instructions drain. The bench uses a trailing zero word to stop. Traps, interrupts, caches and memory wait states are outside the design.
- **Configurations** — Set `FORWARDING=0` for the baseline or keep the default `FORWARDING=1`. Both use the same [register file](rtl/rv32_regfile.v) with a WB-to-ID bypass.

[Fetch](docs/fetch.md) · [Decode](docs/decode.md) · [Baseline pipeline](docs/pipeline.md) · [Forwarding](docs/forwarding.md) · [Related single-cycle processor](https://github.com/cuongtrinh1408-rgb/32-bit-Single-Cycle-RISC-V-Processor)
