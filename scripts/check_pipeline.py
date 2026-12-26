"""Compare two pipeline configurations with the same architectural reference."""
import csv
import os
from copy import copy
from pathlib import Path

import check_fetch
import check_frontend
import rv32_ref
from programs import cases
from forwarding_cases import forwarding_cases
from simulator import arguments, simulate


def require(ok, message):
    if not ok:
        raise SystemExit("FAIL | " + message)


def load_traces(count, forwarding):
    traces = [[] for _ in range(count)]
    trace_path = "sim/pipeline.csv" if forwarding else "sim/baseline.csv"
    state_path = "sim/state.csv" if forwarding else "sim/basestate.csv"
    with open(trace_path, newline="") as f:
        for raw in csv.DictReader(f):
            try:
                row = {k: int(v, 10 if k in ("test", "cycle") else 16) for k, v in raw.items()}
            except (TypeError, ValueError):
                raise SystemExit(f"FAIL | X/Z or malformed pipeline row {raw}")
            index = row["test"]
            require(0 <= index < count, "unexpected program number")
            require(row["cycle"] == len(traces[index]) + 1, "missing or duplicated cycle")
            traces[index].append(row)
    with open(state_path, newline="") as f:
        states = list(csv.reader(f))
    require(len(states) == count, "missing final machine state")
    return traces, states


def source_indices(word):
    # The second source field contains immediate bits on ADDI and LW.
    rs1 = (word >> 15) & 31
    rs2 = (word >> 20) & 31 if (word & 127) in (51, 35, 99) else 0
    return rs1, rs2


def check_hazards(row, words, ex, mem, wb, forwarding, match):
    """Reconstruct dependencies from instruction words and architectural events."""
    wait = False
    if row["id_valid"] and not row["illegal"] and not row["redirect"]:
        pc = row["id_pc"]
        require(pc % 4 == 0 and pc // 4 < len(words), f"Unexpected ID PC 0x{pc:x}")
        sources = source_indices(words[pc // 4])
        producers = (ex,) if forwarding else (ex, mem)
        wait = any(e and e.rd and e.rd in sources and
                   (not forwarding or e.name == "LW") for e in producers)
    match("stall", wait)

    sources = source_indices(ex.word) if ex else (0, 0)
    for lane, rs in zip(("a", "b"), sources):
        select = 0
        if forwarding and rs:
            if mem and mem.rd == rs:
                require(mem.name != "LW", f"Load-use hazard reached EX at cycle {row['cycle']}")
                select = 2
            elif wb and wb.rd == rs:
                select = 1
        match("forward_" + lane, select)
    # The interpreter supplies actual operand values independently of bypass tags.
    match("src_a", ex.src_a if ex else 0)
    match("src_b", ex.src_b if ex else 0)


def check_case(name, words, trace, state, forwarding):
    events, regs, memory = rv32_ref.run(words)
    keys = ("ex_valid", "mem_valid", "retire")
    index = dict.fromkeys(keys, 0)
    stalls = redirects = 0
    previous = None
    for row in trace:
        def match(field, expected):
            got = row[field]
            require(got == expected, f"{name} cycle {row['cycle']} | {field} "
                    f"expected 0x{expected:08x}, got 0x{got:08x}")

        if previous is None:
            for field in ("pc", "id_valid", *keys):
                match(field, 0)
        else:
            p = previous
            held = p["stall"] or p["illegal"]
            next_pc = p["target"] if p["redirect"] else p["pc"] + (0 if held else 4)
            match("pc", next_pc)
            match("id_valid", not p["redirect"])
            if row["id_valid"]:
                match("id_pc", p["id_pc"] if held else p["pc"])
            match("ex_valid", p["id_valid"] and not (held or p["redirect"]))
            match("mem_valid", p["ex_valid"])
            match("retire", p["mem_valid"])
        if row["illegal"]:
            match("id_pc", len(words) * 4)
        if row["redirect"]:
            match("stall", 0)
        active = []
        for tag in keys:
            require(not row[tag] or index[tag] < len(events), f"{name} | extra {tag}")
            active.append(events[index[tag]] if row[tag] else None)
        check_hazards(row, words, *active, forwarding, match)
        stalls += row["stall"]
        redirects += row["redirect"]
        for key in keys:
            if not row[key]:
                for signal in {"ex_valid": ("redirect",), "mem_valid": ("re", "we"),
                               "retire": ("wb_we",)}[key]:
                    match(signal, 0)
                continue
            event = events[index[key]]
            index[key] += 1
            if key == "ex_valid":
                match("ex_pc", event.pc)
                match("ex_result", event.result)
                match("redirect", event.taken)
                if event.taken:
                    match("target", event.next_pc)
            elif key == "mem_valid":
                match("mem_pc", event.pc)
                match("re", event.name == "LW")
                match("we", event.name == "SW")
                match("addr", event.addr if event.addr is not None else 0)
                match("wdata", event.store)
                match("rdata", event.value if event.name == "LW" else 0)
            else:
                match("wb_pc", event.pc)
                match("wb_instr", event.word)
                match("wb_we", event.rd != 0)
                match("wb_rd", event.rd)
                match("wb_data", event.value)
        previous = row

    require(all(n == len(events) for n in index.values()), f"{name} | incomplete pipeline drain")
    require(len(state) == 289, f"{name} | incomplete register or memory snapshot")
    for i, (actual, expected) in enumerate(zip(state[1:], regs + memory)):
        label = f"x{i}" if i < 32 else f"mem[0x{4 * (i - 32):x}]"
        require(actual.lower() == f"{expected:08x}", f"{name} | wrong final {label}")
    if name == "independent":
        require(stalls == 0 and len(trace) == len(events) + 4, "unexpected independent stall")
    if name == "sum_branch":
        require((regs[3:7], memory[0]) == ([12, 12, 7, 42], 12), "bad sum_branch signature")
        expected = (8, 15, 1, 1) if forwarding else (8, 22, 8, 1)
        require((len(events), len(trace), stalls, redirects) == expected,
                "unexpected sum_branch timing")
    return [name, len(events), len(trace), stalls, redirects], {e.name for e in events}


def run_mode(args, programs, forwarding):
    sources = sorted(str(p) for p in Path("rtl").glob("*.v")) + ["tb/tb_pipeline.v"]
    if not forwarding:
        sources.append("tb/tb_baseline.v")
    name = "pipeline" if forwarding else "pipeline_base"
    top = "tb_pipeline" if forwarding else "tb_baseline"
    trace = Path("sim/pipeline.csv" if forwarding else "sim/baseline.csv")
    state = Path("sim/state.csv" if forwarding else "sim/basestate.csv")
    state.unlink(missing_ok=True)
    simulate(args.sim, name, top, sources, ["+wave"] if args.wave else [], trace)
    traces, states = load_traces(len(programs), forwarding)
    results, operations = [], set()
    for i, (program, words) in enumerate(programs):
        require(int(states[i][0]) == i, "wrong final-state program number")
        result, names = check_case(program, words, traces[i], states[i], forwarding)
        results.append(result)
        operations.update(names)
    require(len(operations) == 15, "missing instructions in retirement trace")
    return results, traces, states


def effects(trace):
    # Timing differs. Instruction order and externally visible effects must match.
    writes = [(r["wb_pc"], r["wb_instr"], r["wb_we"], r["wb_rd"], r["wb_data"])
              for r in trace if r["retire"]]
    memory = [(r["mem_pc"], r["re"], r["we"], r["addr"], r["wdata"], r["rdata"])
              for r in trace if r["re"] or r["we"]]
    return writes, memory


def report(filename, header, rows):
    with open("sim/" + filename, "w", newline="") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(header)
        writer.writerows(rows)


def run(args):
    Path("sim").mkdir(exist_ok=True)
    original = list(cases(args.seed))
    directed = list(forwarding_cases())
    n = len(original)
    programs = original + [(name, words) for name, words, _ in directed]
    with open("sim/programs.txt", "w") as f:
        for _, words in programs:
            print(len(words), file=f)
            for word in words:
                print(f"{word:08x}", file=f)

    before, base_traces, base_states = run_mode(args, programs, False)
    after, fast_traces, fast_states = run_mode(args, programs, True)
    comparison = []
    for i, (old, new) in enumerate(zip(before, after)):
        name = old[0]
        require(effects(base_traces[i]) == effects(fast_traces[i]),
                f"{name} | retirement or memory transactions changed")
        require(base_states[i] == fast_states[i], f"{name} | final state changed")
        require(old[1] == new[1] and old[4] == new[4], f"{name} | control flow changed")
        require(new[2] <= old[2] and new[3] <= old[3], f"{name} | additional stalls or cycles")
        comparison.append([name, new[1], old[2], new[2], old[3], new[3], old[2] - new[2]])
    for i, (name, _, expected_stalls) in enumerate(directed, start=n):
        require(after[i][3] == expected_stalls, f"{name} | incorrect load-use stall count")

    summary = ["program", "retired", "cycles", "data_stalls", "taken_branches"]
    columns = ["program", "retired", "baseline_cycles", "forwarded_cycles",
               "baseline_stalls", "forwarded_stalls", "saved_cycles"]
    report("baseline_summary.csv", summary, before[:n])
    report("summary.csv", summary, after[:n])
    report("comparison.csv", columns, comparison[:n])
    report("forwarding_tests.csv", columns, comparison[n:])

    # The extra directed cases exercise hazards outside the measured workload.
    retired, cycles0, cycles1, stalls0, stalls1, saved = [
        sum(row[j] for row in comparison[:n]) for j in range(1, 7)]
    print(f"PASS | 5-stage CPU | {n} programs | 15/15 instructions | {retired} retired")
    print(f"PASS | forwarding | {len(directed)}/{len(directed)} extra hazard tests")
    print(f"PASS | sum_branch | cycles {before[0][2]} -> {after[0][2]} | "
          f"stalls {before[0][3]} -> {after[0][3]} | mem[0]=12 x6=42")
    print(f"PASS | {n}-program comparison | cycles {cycles0} -> {cycles1} | "
          f"stalls {stalls0} -> {stalls1} | {100 * saved / cycles0:.1f}% fewer cycles")
    print(f"Report: sim/comparison.csv  Seed: {args.seed}  Simulator: {args.sim}")
    return retired, cycles0, cycles1, stalls0, stalls1, saved


def sweep(args):
    """Repeat the CPU comparison and leave the requested seed's traces in sim/."""
    seeds = [0, 1, 2, 7, 14, 17, 33, 69, 105, 179, 2027, 12648430]
    seeds = [s for s in seeds if s != args.seed] + [args.seed]
    rows = []
    Path("sim/seeds.csv").unlink(missing_ok=True)
    for seed in seeds:
        opts = copy(args)
        opts.seed = seed
        opts.wave = args.wave and seed == args.seed
        print(f"Running CPU checks at seed {seed}", flush=True)
        rows.append([seed, *run(opts)])
    report("seeds.csv", ["seed", "retired", "baseline_cycles", "forwarded_cycles",
                         "baseline_stalls", "forwarded_stalls", "saved_cycles"], rows)
    print(f"PASS | CPU sweep | {len(rows)} seeds | see sim/seeds.csv")


if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parents[1])
    options = arguments(__doc__, pipeline=True)
    if not options.core_only:
        check_fetch.run(options)
        check_frontend.run(options)
    if options.sweep:
        sweep(options)
    else:
        run(options)
