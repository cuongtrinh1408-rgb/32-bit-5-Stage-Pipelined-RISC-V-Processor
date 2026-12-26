"""Build a fetch trace and check every post-edge result against a small model."""
import csv
import os
import random
from pathlib import Path
from typing import NamedTuple

from simulator import arguments, simulate


class Inputs(NamedTuple):
    rst: int = 0
    stall: int = 0
    redirect: int = 0
    target: int = 0
    rom: int = 1
    word: int = 0


# The testbench injects stall and redirect. Decode and EX come in later steps.
DIRECTED = [
    Inputs(rst=1),                         #  0 reset
    Inputs(),                              #  1 LW
    Inputs(),                              #  2 ADD
    Inputs(stall=1),                       #  3 hold ADD while waiting for LW
    Inputs(),                              #  4 BEQ
    Inputs(),                              #  5 wrong-path SW in ID
    Inputs(stall=1, redirect=1, target=20), #  6 redirect must win
    Inputs(),                              #  7 target ADDI
    Inputs(),                              #  8 a real NOP must be valid
    Inputs(redirect=1, target=0),          #  9 backward redirect
    Inputs(stall=1),                       # 10 hold a bubble
    Inputs(),                              # 11 fetch again at zero
    Inputs(rst=1, stall=1, redirect=1, target=16),
    Inputs(redirect=1, target=0xfffffffc),
    Inputs(rom=0, word=0x00100113),        # 14 PC wraps to zero
    Inputs(rst=1, redirect=1, target=4),
]
RANDOM_EDGES = 1000
MASK = 0xffffffff
NOP = 0x00000013


def stimuli(seed):
    rng = random.Random(seed)
    yield from DIRECTED
    for _ in range(RANDOM_EDGES):
        yield Inputs(int(rng.randrange(32) == 0), rng.randrange(2), rng.randrange(2),
                     rng.getrandbits(30) << 2, 0, rng.getrandbits(32))


def expected(rows):
    lines = Path("tests/redirect.hex").read_text().splitlines()
    tokens = (line.split("//")[0].strip() for line in lines)
    words = [int(token, 16) for token in tokens if token]
    pc, slot = 0, (0, 0, NOP)
    for row in rows:
        if row.rst or row.redirect:
            pc = 0 if row.rst else row.target
            slot = (0, 0, NOP)
        elif not row.stall:
            word = words[pc // 4] if row.rom else row.word
            slot = (1, pc, word)
            pc = (pc + 4) & MASK
        yield (pc, *slot)


def check_trace(path, rows, mutant):
    with path.open(newline="") as stream:
        trace = list(csv.DictReader(stream))
    if len(trace) != len(rows):
        raise SystemExit(f"FAIL | {len(trace)} trace rows, expected {len(rows)}")
    for cycle, (row, want) in enumerate(zip(trace, expected(rows))):
        if int(row["cycle"]) != cycle:
            raise SystemExit(f"FAIL | missing or reordered edge {cycle}")
        for key, value in zip(("pc", "id_valid", "id_pc", "id_instr"), want):
            try:
                actual = int(row[key], 16)
            except ValueError:
                raise SystemExit(f"FAIL | edge {cycle} | {key} has X/Z or invalid bits")
            if actual == value:
                continue
            msg = f"edge {cycle} | {key} expected 0x{value:08x}, got 0x{actual:08x}"
            if mutant and (cycle, key, value, actual) == (6, "pc", 20, 16):
                print("PASS | caught priority mutation | " + msg)
                return
            raise SystemExit("FAIL | " + msg)
    if mutant:
        raise SystemExit("FAIL | the deliberate priority error escaped detection")
    print(f"PASS | IF + IF/ID | {len(DIRECTED)} directed + {RANDOM_EDGES} random edges")


def run(args):
    sim = Path("sim")
    sim.mkdir(exist_ok=True)
    rows = list(stimuli(args.seed))
    with (sim / "vectors.txt").open("w") as stream:
        for s in rows:
            print(s.rst, s.stall, s.redirect, f"{s.target:08x}", s.rom,
                  f"{s.word:08x}", file=stream)

    fetch = Path("rtl/rv32_fetch.v")
    options = []
    if args.mutant:
        # Corrupt only a temporary copy. Leave the good trace available for diffing.
        source = fetch.read_text()
        old = "else if (redirect)"
        if source.count(old) != 1:
            raise SystemExit("FAIL | update the mutation point for this RTL revision")
        fetch = sim / "bad_fetch.v"
        fetch.write_text(source.replace(old, "else if (redirect && !stall)"))
        options.append("+mutant")
    if args.wave:
        options.append("+wave")

    design = ["rtl/if_id_reg.v", str(fetch), "tb/tb_fetch.v"]
    name = "bad" if args.mutant else "fetch"
    path = sim / ("mutation.csv" if args.mutant else "trace.csv")
    simulate(args.sim, name, "tb_fetch", design, options, path)
    check_trace(path, rows, args.mutant)
    print(f"Trace: {path}  Seed: {args.seed}  Simulator: {args.sim}")


if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parents[1])
    run(arguments(__doc__, fetch_only=True))
