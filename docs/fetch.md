# Instruction fetch and IF/ID

The instruction memory returns a 32-bit word combinationally for a byte address. The front end has no memory wait-state protocol. The rising edge samples the instruction from the **old** PC while the PC register moves to the next address. Addresses wrap at 32 bits. The caller supplies a four-byte-aligned branch target.

![Timing of the isolated fetch stage](fetch_trace.svg)

## Two PCs in one cycle

On the second edge after reset, the memory supplies the ADD at address `0x04`. After that edge, `pc` already requests `0x08` while `id_pc` still belongs to the ADD at `0x04`. Using the fetch PC when decoding this instruction would associate it with the next word.

The [fetch stage](../rtl/rv32_fetch.v) owns the PC. The [IF/ID register](../rtl/if_id_reg.v) owns the instruction, its PC and the valid bit. Both use a synchronous active-high reset.

| Highest-priority input at the edge | New fetch PC | New IF/ID slot |
| --- | --- | --- |
| `rst` | Zero | Invalid |
| `redirect` | `redirect_pc` | Invalid |
| `stall` | Hold | Hold all 65 bits |
| None | Old PC + 4 | Valid, old PC and corresponding word |

Reset and redirect set the invalid slot to PC zero and the NOP encoding. Downstream stages must gate writes, exceptions and retirement on validity.

## Integration with decode and the execute stage

- The externally driven stall holds the PC and IF/ID and injects an invalid slot into ID/EX. The load must continue toward memory.
- The external redirect clears IF/ID and ID/EX. At that point two younger instructions can be in flight. Clearing IF/ID alone would still let the store in ID progress.
- Compute a branch target from the PC carried with the branch plus its signed byte displacement. In the [example](../tests/redirect.hex), `0x08 + 12 = 0x14`.
- Use retirement events when comparing the pipeline to the single-cycle CPU. Bubbles and wrong-path words cannot count as retired instructions.

The isolated fetch testbench drives these control inputs directly. Follow the same signals in [the ID/EX trace](decode.md) and [the integrated pipeline](pipeline.md).

[RV32I reference](https://docs.riscv.org/reference/isa/v20260120/unpriv/rv32.html) · [Back to README](../README.md)
