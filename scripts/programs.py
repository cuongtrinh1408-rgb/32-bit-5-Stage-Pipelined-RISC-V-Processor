"""Short independent, dependent, branch and randomized programs for the core."""
from pathlib import Path
from random import Random

from check_frontend import ins, R_FORMAT


def image(name):
    lines = Path("tests", name + ".hex").read_text().splitlines()
    return [int(line.split()[0], 16) for line in lines if line.split("//")[0].strip()]


def cases(seed):
    yield "sum_branch", image("sum_branch")
    # Eight independent instructions show one retirement per cycle after fill.
    yield "independent", [ins("ADDI", rd=i, imm=i * 5).word for i in range(1, 9)]
    alu = [ins("ADDI", rd=1, imm=-8), ins("ADDI", rd=2, imm=1),
           ins("ADDI", rd=3, imm=33), ins("ADDI", rd=4, imm=31)]
    alu += [ins(name, 1, 3, i) for i, name in enumerate(R_FORMAT, 5)]
    # Shift by 31, overflow at 0x80000000 and compare signed to unsigned.
    alu += [ins("SLL", 2, 4, 15), ins("SUB", 15, 2, 16), ins("ADD", 15, 15, 17),
            ins("SRA", 15, 4, 18), ins("SRL", 15, 4, 19), ins("SLL", 15, 0, 20),
            ins("SLT", 15, 2, 21), ins("SLTU", 15, 2, 22), ins("ADDI", rd=23, imm=-2048)]
    yield "alu_edges", [op.word for op in alu]
    loop = [ins("ADDI", rd=1, imm=4), ins("ADDI", rd=2, imm=0),
            ins("ADD", 2, 1, 2), ins("ADDI", 1, rd=1, imm=-1),
            ins("BNE", 1, 0, imm=-8), ins("BEQ", 2, 0, imm=8),
            ins("SW", 0, 2, imm=4), ins("LW", 0, rd=3, imm=4)]
    yield "backward_loop", [op.word for op in loop]
    mem = [ins("ADDI", rd=1, imm=1024), ins("ADDI", rd=2, imm=-1),
           ins("SW", 1, 2, imm=-4), ins("LW", 1, rd=0, imm=-4),
           ins("LW", 1, rd=3, imm=-4), ins("SW", 0, 3),
           ins("LW", rd=4), ins("ADD", 4, 3, 0), ins("ADD", 0, 0, 5)]
    yield "load_store_x0", [op.word for op in mem]
    # The wrong-path ADD depends on x1 in MEM. Redirect must override the wait.
    yield "redirect_priority", [op.word for op in (
        ins("ADDI", rd=1, imm=19), ins("BEQ", 0, 0, imm=12),
        ins("ADD", 1, 1, 2), ins("SW", 0, 1), ins("ADDI", 1, rd=3, imm=1))]
    # A wrong-path unsupported word must be squashed. An older store still commits.
    yield "wrong_path_illegal", [ins("ADDI", rd=1, imm=7).word, ins("SW", 0, 1).word,
                                 ins("BNE", 1, 0, imm=12).word, 0xffffffff,
                                 ins("SW", 0, 0).word, ins("LW", rd=2).word]
    # Use the first milestone's image without its terminal self-branch.
    yield "fetch_replay", image("redirect")[:-1]

    rng = Random(seed)
    for case in range(8):
        words = [ins("ADDI", rd=i, imm=rng.randrange(-2048, 2048)).word for i in range(1, 9)]
        for _ in range(88):
            a, b, d = rng.randrange(9), rng.randrange(9), rng.randrange(9)
            name = rng.choice(list(R_FORMAT) + ["ADDI"] * 4 + ["SW", "LW"] * 3 + ["BEQ", "BNE"])
            if name in ("LW", "SW"):
                op = ins(name, 0, b, d, 4 * rng.randrange(16))
            elif name in ("BEQ", "BNE"):
                op = ins(name, a, b, imm=8)
            else:
                op = ins(name, a, b, d, rng.randrange(-2048, 2048))
            words.append(op.word)
        words.append(ins("ADD", 1, 2, 31).word)
        yield f"random_{case}", words
