# Baseline pipeline

This page describes the configuration with `FORWARDING=0`. The [forwarding guide](forwarding.md) covers the default core.

![Full 22-cycle timing before forwarding](sum_branch.svg)

Start in [rv32_pipeline.v](../rtl/rv32_pipeline.v). The processor expects the instruction at byte address `pc` and a data word for an active load. The [testbench](../tb/tb_pipeline.v) provides two independent 1 KiB arrays. Reads are combinational, writes occur on the rising edge, and reset is synchronous and active high. Programs must keep accesses within the arrays and align addresses to four bytes.

## Follow the value 12

Open `sim/baseline.vcd` in GTKWave, expand `tb_baseline.baseline.dut` and add `pc`, `id_pc`, `stall`, `ex_pc`, `ex_result`, `redirect`, `target`, `dmem_we`, `dmem_re`, `dmem_wdata`, `wb_we`, `wb_rd` and `wb_data`. Use hexadecimal for the buses.

The first program begins after the reset edge at 5 ns. The [CSV](sum_branch.csv) samples each cycle 1 ns **before** its rising edge. Cycle 1 ends at 15 ns. The two earlier unit benches use post-edge snapshots.

| Cycle | Rising edge | What to look for |
| --- | --- | --- |
| 4–5 | 45–55 ns | ADD waits for x1 and x2. The PC holds at 0x0C. |
| 6 | 65 ns | WB supplies x2 directly to the ID read port. ADD enters ID/EX. |
| 7 | 75 ns | The ALU produces 0x0C. The dependent SW waits in ID. |
| 9 | 95 ns | The register file writes 12 to x3. SW captures this value. |
| 11 | 115 ns | The store writes 12 to address zero. |
| 12–13 | 125–135 ns | LW reads 12 in MEM and writes it to x4 in WB. |
| 14 | 145 ns | SUB computes 12 minus 5, producing 7. |
| 17 | 175 ns | BEQ compares two 7s. Its own PC plus 12 gives 0x24. |
| 22 | 225 ns | The instruction at 0x24 writes 42 to x6. |

## Why the stalls are necessary

In the baseline, the [interlock](../rtl/rv32_interlock.v) compares the two source indices in ID against valid writers in EX and MEM. It ignores x0. Unused source fields are already zeroed by the decoder. A match freezes the PC and IF/ID while ID/EX receives a bubble. Older instructions keep advancing. A writer in WB supplies the new data to ID on that same edge through the register file bypass.

For the example, ADD, SW, SUB and BEQ each wait two cycles. The default build adds EX/MEM and MEM/WB forwarding into the ALU, branch comparator and store path. The [baseline](baseline.csv) records the timing before those changes.

## EX, MEM and WB

- The ALU uses the low five bits of a shift count. SRA preserves the sign. SLT compares signed values and SLTU compares unsigned values.
- Store addressing uses the immediate as the ALU's second operand. Store data comes from the unmodified second register operand.
- A taken BEQ or BNE in EX overrides a younger data stall. It clears IF/ID and ID/EX while the branch and any older memory operation continue.
- `dmem_we` commits a store in MEM. A load supplies `dmem_rdata` to MEM/WB. A load targeting x0 still performs the read.
- At each rising edge, `retire_valid` marks a completed instruction and `wb_we` marks a register update. Stores and branches retire without writing registers. Count retirement only once, even when a store performed its write in the preceding cycle.

## How the test ends

A zero word follows each program in instruction memory. The decoder flags this unsupported encoding and holds it in ID. Older instructions continue through EX, MEM and WB. The bench stops once those stages are empty and checks that the blocked instruction is at the end of the image. This is a test convention. The core has no architectural halt instruction or trap handler.

[RV32I reference](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) · [Results](results.md) · [Back to README](../README.md)
