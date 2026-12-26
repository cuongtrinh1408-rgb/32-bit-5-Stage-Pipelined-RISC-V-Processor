"""Run the CPU regression and verify that the checker catches two known faults."""
import os
import shutil
from copy import copy
from pathlib import Path
from tempfile import TemporaryDirectory

import check_fetch
import check_frontend
import check_pipeline
from check_pipeline import check_case, load_traces, report, require
from programs import image
from simulator import arguments, simulate


def priority_run(backend, words, faulty):
    """Compile in isolation so neither build can overwrite the main test traces."""
    root = Path.cwd()
    with TemporaryDirectory(prefix="priority_", dir=root / "sim") as tmp:
        try:
            os.chdir(tmp)
            for folder in ("rtl", "tb", "sim"):
                Path(folder).mkdir()
            sources = sorted(root.glob("rtl/*.v")) + [root / "tb/tb_pipeline.v"]
            local = [p.relative_to(root) for p in sources]
            for src, dest in zip(sources, local):
                shutil.copyfile(src, dest)
            if faulty:
                unit = Path("rtl/rv32_forwarding_unit.v")
                text = unit.read_text()
                old = "else if (mem_writes && mem_dest == src)"
                new = "else if (mem_writes && mem_dest == src && !(wb_writes && wb_dest == src))"
                require(text.count(old) == 1, "update the forwarding mutation for this RTL revision")
                unit.write_text(text.replace(old, new))

            with open("sim/programs.txt", "w") as stream:
                print(len(words), file=stream)
                for word in words:
                    print(f"{word:08x}", file=stream)
            simulate(backend, "pipeline", "tb_pipeline", [str(p) for p in local],
                     [], Path("sim/pipeline.csv"))
            traces, states = load_traces(1, True)
            return traces[0], states[0]
        finally:
            os.chdir(root)


def check_priority(backend):
    Path("sim").mkdir(exist_ok=True)
    Path("sim/priority.csv").unlink(missing_ok=True)
    words = image("priority")
    good, state = priority_run(backend, words, False)
    check_case("priority", words, good, state, True)
    bad, faulty_state = priority_run(backend, words, True)

    # A compile error, unrelated checker failure or stale output must never pass.
    try:
        check_case("priority", words, bad, faulty_state, True)
    except SystemExit as exc:
        if str(exc) != "FAIL | priority cycle 5 | forward_a expected 0x00000002, got 0x00000001":
            raise
    else:
        raise SystemExit("FAIL | the forwarding priority fault escaped detection")

    require(len(good) == len(bad) == 8 and good[:4] == bad[:4], "unexpected priority timing")
    require(state == faulty_state, "the deliberate overwrite must mask the fault at the end")
    for trace, selector, result in ((good, 2, 26), (bad, 1, 18)):
        ex = trace[4]
        require((ex["forward_a"], ex["forward_b"], ex["ex_result"]) ==
                (selector, selector, result), "unexpected EX result in priority test")
        writes = [(r["cycle"], r["wb_data"]) for r in trace if r["wb_we"] and r["wb_rd"] == 2]
        require(writes == [(7, result), (8, 0)], "unexpected x2 write sequence")

    report("priority.csv",
           ["cycle", "good_sel_a", "bad_sel_a", "good_sel_b", "bad_sel_b",
            "good_ex_result", "bad_ex_result", "good_wb_rd", "bad_wb_rd",
            "good_wb_data", "bad_wb_data"],
           [[g["cycle"]] + [r[k] for k in ("forward_a", "forward_b", "ex_result",
                                          "wb_rd", "wb_data") for r in (g, b)]
            for g, b in zip(good, bad)])
    print("PASS | forwarding fault caught at cycle 5 | x2 wrote 26 vs 18 | both ended at 0")


def run(args):
    if not args.mutations_only:
        check_fetch.run(args)
        check_frontend.run(args)
        check_pipeline.run(args)
    negative = copy(args)
    negative.mutant = True
    negative.wave = False
    check_fetch.run(negative)
    check_priority(args.sim)
    print("PASS | 2/2 injected faults detected | see sim/mutation.csv and sim/priority.csv")


if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parents[1])
    run(arguments(__doc__, suite=True))
