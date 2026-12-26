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

Run `python3 -u scripts/check_pipeline.py --wave` and open `sim/pipeline.vcd` in GTKWave. Under `tb_pipeline.dut` add `stall`, `ex_pc`, `forward_a`, `forward_b`, `src_a`, `src_b`, `ex_result`, `redirect`, `target`, `wb_we` and `wb_data`. In the baseline VCD, the corresponding scope is `tb_baseline.baseline.dut`. The CSV samples 1 ns before each rising edge. In the first program, cycle 1 ends at 15 ns.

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
