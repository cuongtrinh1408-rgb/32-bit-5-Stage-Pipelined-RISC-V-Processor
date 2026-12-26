"""Instruction-level reference for the 15-operation subset. No pipeline timing."""
from typing import NamedTuple, Optional

MASK = 0xffffffff
R_OPS = {
    (0, 0): "ADD", (32, 0): "SUB", (0, 1): "SLL", (0, 2): "SLT",
    (0, 3): "SLTU", (0, 4): "XOR", (0, 5): "SRL", (32, 5): "SRA",
    (0, 6): "OR", (0, 7): "AND",
}
OTHER = {(19, 0): "ADDI", (3, 2): "LW", (35, 2): "SW", (99, 0): "BEQ", (99, 1): "BNE"}


class Event(NamedTuple):
    pc: int
    word: int
    name: str
    rd: int
    value: int
    result: int
    addr: Optional[int]
    store: int
    taken: bool
    next_pc: int
    src_a: int
    src_b: int


def signed(x, bits=32):
    sign = 1 << (bits - 1)
    return (x ^ sign) - sign


def run(words):
    regs, data, events = [0] * 32, [0] * 256, []
    pc = 0
    while pc != 4 * len(words):
        if pc % 4 or pc >= len(words) * 4 or len(events) >= 1024:
            raise ValueError(f"Bad PC or nonterminating program at 0x{pc:08x}")
        word = words[pc // 4]
        opcode, f3, f7 = word & 127, (word >> 12) & 7, word >> 25
        name = R_OPS.get((f7, f3)) if opcode == 51 else OTHER.get((opcode, f3))
        if name is None:
            raise ValueError(f"Unsupported instruction 0x{word:08x} at 0x{pc:08x}")
        a, b = regs[(word >> 15) & 31], regs[(word >> 20) & 31]
        rd = (word >> 7) & 31 if opcode in (51, 19, 3) else 0
        offset = signed(word >> 20, 12)
        next_pc, taken, addr, store = pc + 4, False, None, 0
        if opcode == 51:
            n = b % 32
            result = {
                "ADD": a + b, "SUB": a - b, "XOR": a ^ b, "OR": a | b,
                "AND": a & b, "SLL": a << n, "SRL": a >> n, "SRA": signed(a) >> n,
                "SLT": int(signed(a) < signed(b)), "SLTU": int(a < b),
            }[name]
        elif name == "ADDI":
            result = a + offset
        elif name in ("LW", "SW"):
            if name == "SW":
                offset = signed((f7 << 5) | ((word >> 7) & 31), 12)
            result = addr = (a + offset) & MASK
            if addr % 4 or addr >= len(data) * 4:
                raise ValueError(f"Bad address 0x{addr:08x} at PC 0x{pc:08x}")
            if name == "SW":
                store = data[addr // 4] = b
        else:
            result = a - b
            taken = (a == b) if name == "BEQ" else (a != b)
            if taken:
                disp = ((word >> 31) << 12) | (((word >> 7) & 1) << 11)
                disp |= (((word >> 25) & 63) << 5) | (((word >> 8) & 15) << 1)
                next_pc = (pc + signed(disp, 13)) & MASK
        result &= MASK
        value = data[addr // 4] if name == "LW" else result
        if rd:
            regs[rd] = value
        # I-format instructions have no register operand B.
        source_b = b if opcode in (51, 35, 99) else 0
        events.append(Event(pc, word, name, rd, value, result, addr, store,
                            taken, next_pc, a, source_b))
        pc = next_pc
    return events, regs, data
