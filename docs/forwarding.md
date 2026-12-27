# Forwarding and load-use hazards

The [top module](../rtl/rv32_pipeline.v) defaults to `FORWARDING=1`. The [baseline wrapper](../tb/tb_baseline.v) sets the parameter to zero and reuses the same CPU and testbench. Both modes keep the WB-to-ID register-file bypass.

## Choosing the two operands

The [forwarding unit](../rtl/rv32_forwarding_unit.v) chooses a source independently for each input. The multiplexers sit before the ALU chooses its immediate. This placement lets SW use the forwarded register value as store data while it uses the immediate to compute the address. The branch comparator sees the same two forwarded operands.

| Selector | Data source | When it wins |
| --- | --- | --- |
| 2 | EX/MEM ALU result | The newest valid producer writes this nonzero register and is an ALU operation. |
| 1 | MEM/WB writeback | WB writes the source register and no newer producer owns it. |
| 0 | ID/EX register operand | The source is x0, unused, invalid or already available from the register file. |

If two older instructions write x1, the consumer needs the younger value. The `newest_writer` test writes 9, adds 4 and then adds x1 to itself. Both selectors must choose EX/MEM to produce 26. The [fault-injection test](../tests/priority.hex) adds a fourth instruction that overwrites the result, so a final-state comparison alone would miss this error.

## Why one stall remains

For a load, EX/MEM contains an address. The data becomes available in MEM/WB at the next edge. The [interlock](../rtl/rv32_interlock.v) therefore holds PC and IF/ID for exactly one cycle when the instruction in ID reads the nonzero destination of an LW in EX. It clears ID/EX and lets the load proceed. A load match also blocks selection of an older WB value for that register.

Store data is consumed in EX in this design. An immediately dependent LW followed by SW needs one bubble. An LW targeting x0 still reads memory and cannot create a data stall. The decoder zeroes unused source indices, preventing a false match with an immediate field.

## Reproduce the 15-cycle example

Run `make view` from the project root or select **Terminal → Run Task → RISC-V: Inspect sum_branch in GTKWave** in VS Code. This optional task requires Make, Python, Icarus Verilog, VVP and a graphical session. On Ubuntu or WSL with GUI support, install the viewer with `sudo apt-get install gtkwave`.

The task regenerates both CPU traces and opens `sim/pipeline.vcd` with 19 signals under `tb_pipeline.dut`. The [layout](waves/sum_branch.gtkw) uses picoseconds internally and the [display settings](waves/gtkwaverc) show nanoseconds. The task copies the layout into `sim/` before opening it, so a local save leaves the published view intact.

[Full-size GTKWave capture](waves/sum_branch.png) · [Program](../tests/sum_branch.hex) · [Cycle trace](sum_branch_forwarded.csv)

The capture used Icarus Verilog 12.0 and GTKWave 3.3.121. PC and target signals are hexadecimal. The data buses and selectors are decimal. Read `target` only when `redirect` is high.

| Marker | Sample | What to check |
| --- | ---: | --- |
| Stall | 74 ns | LW at `0x10` is in EX. SUB at `0x14` reads x4, so `stall = 1`. |
| Bubble | 84 ns | The fetch PC remains at `0x18` and ID still holds SUB. EX is invalid while `dmem_re = 1` returns 12. |
| SUB | 94 ns | MEM/WB supplies 12 through `forward_a = 1`. SUB subtracts 5 and produces 7. |
| BEQ | 104 ns | EX/MEM supplies 7 through `forward_a = 2`. Both operands equal 7. At 105 ns the PC changes to `0x24` and the two younger slots clear. |

The marker times match the [CSV](sum_branch_forwarded.csv), sampled 1 ns before each rising edge. Cycle 1 ends at 15 ns. For the baseline, open `sim/baseline.vcd` and select `tb_baseline.baseline.dut`. The two configurations have different timings.

| Cycle | Rising edge | Expected behavior |
| --- | --- | --- |
| 5 | 55 ns | ADD at 0x08 selects A = 1 and B = 2. The values are 7 and 5. |
| 6 | 65 ns | SW takes 12 from EX/MEM through operand B. |
| 7 | 75 ns | SW writes 12 to address zero. LW is in EX. SUB waits in ID. |
| 8 | 85 ns | LW reads 12 in MEM. EX holds a bubble. |
| 9 | 95 ns | SUB takes 12 from MEM/WB and subtracts 5. |
| 10 | 105 ns | BEQ sees the forwarded 7, compares it to 7 and redirects to 0x24. The load-use bubble reaches WB. |
| 15 | 155 ns | The final ADDI writes 42 to x6. Memory word zero is still 12. |

A taken branch flushes both younger slots. It overrides any stall and never cancels an older write. The two configurations both retire eight instructions with a two-cycle refill after BEQ. Their data stalls differ by seven cycles.

![The same sequence of instructions at writeback before and after forwarding.](forwarding.svg)

## Reading the reports

| Generated file | Contents |
| --- | --- |
| `sim/comparison.csv` | Matched cycle and stall counts on the original 16 programs |
| `sim/forwarding_tests.csv` | Eight extra directed cases, excluded from benchmark totals |
| `sim/baseline.csv`, `sim/pipeline.csv` | All cycles, including selectors and resolved operands |
| `sim/basestate.csv`, `sim/state.csv` | All 32 registers and 256 memory words after each program drains |
| `sim/synth_baseline.rpt`, `sim/synth_forwarding.rpt` | Generic cell counts from the two Yosys runs after `make synth` |

Cycle counts include fill and drain, exclude reset and exclude the final empty stop check. Aggregate CPI divides total cycles by total retired instructions. A cycle reduction does not establish elapsed time on hardware. Both designs would need timing analysis on the same implementation target.

[Back to README](../README.md)
