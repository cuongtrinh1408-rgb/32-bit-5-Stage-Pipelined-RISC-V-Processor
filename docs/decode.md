# Decode and the ID/EX register

Start at [rv32_frontend.v](../rtl/rv32_frontend.v). The [fetch unit](fetch.md) supplies the PC and IF/ID registers. The four components below turn the IF/ID slot into an input for the execute stage.

| Component | What to inspect |
| --- | --- |
| [Decoder](../rtl/rv32_decode.v) | Valid combinations of opcode, funct3 and funct7. Unused source and destination indices become zero. |
| [Immediate generator](../rtl/rv32_imm_gen.v) | Sign extension for I, S and B formats. A B offset already includes the low zero bit. |
| [Register file](../rtl/rv32_regfile.v) | Two combinational read ports and a rising-edge write port. An explicit WB bypass handles a simultaneous read and write. |
| [ID/EX register](../rtl/id_ex_reg.v) | Data and controls travel together. Reset, redirect, stall or invalid input clears every output. |

![Front-end trace](frontend_trace.svg)

## Read three edges in GTKWave

Run `python3 scripts/check_frontend.py --wave`, open `sim/frontend.vcd` and select the signals under `tb_frontend`. Each cycle lasts 10 ns. Reset is edge 0 at 5 ns. The CSV samples 1 ns after each rising edge.

| Edge | Signals to inspect | Expected result |
| --- | --- | --- |
| 3 at 35 ns | `stall`, `pc`, `id_pc`, `id_instr`, `ex_valid` | PC stays at 0x08. ADD stays in ID at 0x04. ID/EX becomes invalid. |
| 6 at 65 ns | `redirect`, `stall`, `pc`, `id_valid`, `ex_valid`, `ex_mem_write` | The PC changes to 0x14. Both slots clear. SW cannot issue a write. |
| 10 at 105 ns | `wb_we`, `wb_rd`, `wb_data`, `ex_a`, `ex_b`, `ex_rd` | A write of 9 to x3 supplies both inputs of ADD. The destination is x5. |

This isolated test stops at the inputs of EX. On edge 4 the ADD may still see old register-file data. The [baseline](pipeline.md) waits for the pending value in WB. The [forwarded CPU](forwarding.md) handles the load-use hazard with one bubble. At edge 10 the isolated testbench supplies the write to x3 directly.

## Control conventions for EX

- `ex_valid` qualifies the slot. Downstream stages gate architectural effects with validity.
- `ex_a` and `ex_b` carry raw operands. `ex_alu_src_imm` selects the immediate for address calculations and ADDI. Preserve `ex_b` for SW data.
- `ex_branch` is 0 for sequential instructions, 1 for BEQ and 2 for BNE. Add the signed byte displacement to `ex_pc`. For example, 0x08 plus 12 gives 0x14.
- The register file uses synchronous reset to zero for deterministic tests. Writes to x0 have no effect. LW targeting x0 keeps its memory read enabled.
- All fields of a bubble in ID/EX are zero. A real NOP remains valid and has no write enable. The IF/ID register fills an invalid slot with the NOP encoding.
- A valid unsupported word holds PC and IF/ID and injects a bubble into ID/EX. Inspect `id_pc` for the faulting address. Reset or an older redirect clears the hold. No trap handler is implemented.

| ALU control in hex | Operation | ALU control in hex | Operation |
| --- | --- | --- | --- |
| 0 | ADD, ADDI, LW, SW | 8 | SUB, BEQ, BNE |
| 1 | SLL | 5 | SRL |
| 2 | SLT | D | SRA |
| 3 | SLTU | 6 | OR |
| 4 | XOR | 7 | AND |

## Verification method

The [Python driver](../scripts/check_frontend.py) encodes assembly operands and keeps the original operands as its reference. It models IF/ID, register state and the following ID/EX slot. The [testbench](../tb/tb_frontend.v) samples 22 output fields each edge. Random input words are port stimuli, so they can change even while the fetch PC is held.

The formal check compares the combinational decoder with [independent instruction masks](../formal/decode_properties.v) over the entire 32-bit input. A separate [front-end transition check](../formal/control_properties.v) covers the two pipeline registers, bubble controls, x0 and both same-edge WB bypasses. The simulation also tracks the register file across sequences of writes.

[RV32I specification](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) · [Encoding tables](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv-32-64g.html) · [Back to README](../README.md)
