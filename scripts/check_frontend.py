"""Run IF and ID checks. The model starts from assembly operands, not RTL fields."""
import csv
import os
import random
from pathlib import Path
from typing import NamedTuple

import check_fetch
from simulator import arguments, simulate

MASK = (1 << 32) - 1
R_FORMAT = {
    "ADD": 0x00000033, "SUB": 0x40000033, "SLL": 0x00001033, "SLT": 0x00002033,
    "SLTU": 0x00003033, "XOR": 0x00004033, "SRL": 0x00005033, "SRA": 0x40005033,
    "OR": 0x00006033, "AND": 0x00007033,
}
ALU = dict(ADD=0, SLL=1, SLT=2, SLTU=3, XOR=4, SRL=5, OR=6, AND=7, SUB=8,
           SRA=13, ADDI=0, LW=0, SW=0, BEQ=8, BNE=8)
RANDOM_EDGES = 1000


class Op(NamedTuple):
    name: str
    word: int
    rs1: int = 0
    rs2: int = 0
    rd: int = 0
    imm: int = 0


def ins(name, rs1=0, rs2=0, rd=0, imm=0):
    """Encode each operation and retain its original high-level operands."""
    a, b, d = rs1 << 15, rs2 << 20, rd << 7
    if name in R_FORMAT:
        return Op(name, R_FORMAT[name] | a | b | d, rs1, rs2, rd)
    if name in ("ADDI", "LW"):
        base = 0x13 if name == "ADDI" else 0x2003
        word = base | a | d | ((imm & 4095) << 20)
        return Op(name, word, rs1, 0, rd, imm)
    if name == "SW":
        word = 0x2023 | a | b | ((imm & 31) << 7) | ((imm & 0xfe0) << 20)
        return Op(name, word, rs1, rs2, 0, imm)
    if name not in ("BEQ", "BNE") or imm % 2:
        raise ValueError("Expected a supported branch and an even byte displacement")
    word = (0x63 if name == "BEQ" else 0x1063) | a | b
    word |= ((imm & 0x1000) << 19) | ((imm & 0x800) >> 4)
    word |= ((imm & 0x7e0) << 20) | ((imm & 0x1e) << 7)
    return Op(name, word, rs1, rs2, 0, imm)


NOP = ins("ADDI")


class Edge(NamedTuple):
    op: Op = NOP
    rst: int = 0
    stall: int = 0
    target: int = -1   # -1 means no redirect. Address zero is a valid target.
    wb: int = -1       # -1 disables WB. Writing x0 explicitly is a separate test.
    data: int = 0


def directed():
    # Replay the first milestone. A stall holds ADD in ID and bubbles EX.
    program = [ins("LW", rd=1), ins("ADD", 1, 1, 2), ins("BEQ", 2, 2, imm=12),
               ins("SW", 0, 2), ins("ADDI", rd=3, imm=-1),
               ins("ADDI", rd=3, imm=7), NOP, ins("BEQ")]
    hex_words = [int(x.split()[0], 16) for x in Path("tests/redirect.hex").read_text().splitlines()
                 if x.strip() and not x.lstrip().startswith("//")]
    if [x.word for x in program] != hex_words:
        raise SystemExit("FAIL | directed program differs from tests/redirect.hex")
    yield Edge(rst=1)
    yield Edge(program[0])
    yield Edge(program[1])
    yield Edge(program[2], stall=1)
    yield Edge(program[2])
    yield Edge(program[3], wb=1, data=7)
    yield Edge(program[4], stall=1, target=20)
    yield Edge(program[5], wb=2, data=14)
    yield Edge(program[6])
    yield Edge(ins("ADD", 3, 3, 5))
    yield Edge(ins("ADDI", 0, rd=0, imm=-1), wb=3, data=9)  # Both reads bypass.
    yield Edge(ins("LW", rd=0, imm=-4), wb=0, data=MASK)
    yield Edge(ins("SW", 3, 3, imm=-16))
    yield Edge(ins("BNE", 2, 1, imm=-8))
    yield Edge(ins("SRA", 3, 1, 31))
    yield Edge(ins("SLTU", 0, 3, 4))

    # Write and read every register. Distinct data makes port swaps visible.
    for i in range(32):
        yield Edge(wb=i, data=0x5a000001 + 0x101 * i)
    for i in range(32):
        yield Edge(ins("ADD", i, 31 - i, (i + 1) % 32))
    for name in R_FORMAT:
        yield Edge(ins(name, 31, 2, 7))
    for name in ("ADDI", "LW", "SW", "BEQ", "BNE"):
        limits = (-4096, -2, 0, 2048, 4094) if name in ("BEQ", "BNE") else (-2048, -1, 0, 31, 2047)
        for offset in limits:
            yield Edge(ins(name, 1, 2, 9, offset))

    # Hold a valid slot for two edges and allow older writes to complete.
    yield Edge(ins("ADD", 11, 12, 13))
    yield Edge(NOP, stall=1, wb=11, data=123)
    yield Edge(NOP, stall=1, wb=12, data=456)
    yield Edge(NOP)
    yield Edge(NOP, target=0, wb=11, data=789)
    yield Edge(ins("ADD", 11, 0, 1))
    yield Edge(NOP)
    # Unsupported encodings remain in ID until redirect or reset.
    for word in (0, 0xffffffff, 0x022081b3, 0x40001033, 0x0000006f,
                 0x00000003, 0x00001023, 0x00004063, 0x00006013):
        yield Edge(Op("BAD", word))
        yield Edge(ins("SW", 1, 2))
        yield Edge(NOP, target=0)
    yield Edge(NOP, rst=1, stall=1, target=8, wb=3, data=0xdeadbeef)
    yield Edge(ins("SUB", 3, 11, 1))
    yield Edge(NOP)


def randomized(seed):
    rng = random.Random(seed)
    for _ in range(RANDOM_EDGES):
        name = rng.choice(list(ALU))
        off = rng.randrange(-2048, 2048) * (2 if name in ("BEQ", "BNE") else 1)
        op = ins(name, rng.randrange(32), rng.randrange(32), rng.randrange(32), off)
        target = rng.getrandbits(30) * 4 if rng.randrange(8) == 0 else -1
        yield Edge(op, int(rng.randrange(64) == 0), int(rng.randrange(5) == 0),
                   target, rng.choice([-1, rng.randrange(32)]), rng.getrandbits(32))


def reference(rows):
    pc, id_pc, slot = 0, 0, None
    regs = [0] * 32
    for row in rows:
        # Updating the Python array first models WB-to-ID bypass on this edge.
        if row.rst:
            regs = [0] * 32
        elif row.wb > 0:
            regs[row.wb] = row.data
        x = [0] * 15
        issued = None
        if row.rst or row.target >= 0:
            pc, id_pc, slot = (0 if row.rst else row.target), 0, None
        elif not row.stall and not (slot and slot.name == "BAD"):
            if slot:
                s, issued = slot, slot.name
                x = [1, id_pc, s.word, s.rs1, s.rs2, s.rd, regs[s.rs1], regs[s.rs2],
                     s.imm & MASK, ALU[issued], issued in ("ADDI", "LW", "SW"),
                     s.rd != 0, issued == "LW", issued == "SW", {"BEQ": 1, "BNE": 2}.get(issued, 0)]
            id_pc, slot, pc = pc, row.op, (pc + 4) & MASK
        visible = slot or NOP
        front = [pc, slot is not None, id_pc, visible.word, visible.name == "BAD",
                 visible.rs1, visible.rs2]
        yield issued, front + x


def check(path, rows):
    seen = set()
    with path.open(newline="") as file:
        reader = csv.reader(file)
        keys = next(reader)[1:]
        trace = list(reader)
    if len(trace) != len(rows) or len(keys) != 22:
        raise SystemExit("FAIL | unexpected trace length or format")
    for i, (actual, (issued, values)) in enumerate(zip(trace, reference(rows))):
        if len(actual) != 23 or int(actual[0]) != i:
            raise SystemExit(f"FAIL | malformed or missing row at edge {i}")
        for key, got, want in zip(keys, actual[1:], values):
            try:
                value = int(got, 16)
            except ValueError:
                raise SystemExit(f"FAIL | edge {i} | {key} contains X/Z or invalid bits")
            if value != want:
                raise SystemExit(f"FAIL | edge {i} | {key} expected 0x{want:08x}, got 0x{value:08x}")
        if issued:
            seen.add(issued)
    if seen != set(ALU):
        raise SystemExit(f"FAIL | missing operations {set(ALU) - seen}")
    print(f"PASS | ID + ID/EX | {len(seen)}/15 instructions | "
          f"{len(rows) - RANDOM_EDGES} directed + {RANDOM_EDGES} random edges")


def run(args):
    sim = Path("sim")
    sim.mkdir(exist_ok=True)
    rows = list(directed()) + list(randomized(args.seed))
    with (sim / "frontend_vectors.txt").open("w") as stream:
        for row in rows:
            print(row.rst, row.stall, int(row.target >= 0), f"{max(row.target, 0):08x}",
                  int(row.wb >= 0), f"{max(row.wb, 0):02x}", f"{row.data:08x}",
                  f"{row.op.word:08x}", file=stream)
    files = ["rv32_fetch", "if_id_reg", "rv32_imm_gen", "rv32_decode",
             "rv32_regfile", "id_ex_reg", "rv32_frontend"]
    sources = [f"rtl/{file}.v" for file in files] + ["tb/tb_frontend.v"]
    path = sim / "frontend.csv"
    simulate(args.sim, "frontend", "tb_frontend", sources, ["+wave"] if args.wave else [], path)
    check(path, rows)
    print(f"Trace: {path}  Seed: {args.seed}  Simulator: {args.sim}")


if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parents[1])
    options = arguments(__doc__)
    if not options.decode_only:
        check_fetch.run(options)
    run(options)
