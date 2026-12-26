"""Shared command line and simulator invocation for all testbenches."""
import argparse
import shutil
import subprocess
from pathlib import Path


def arguments(description, *, fetch_only=False, pipeline=False, suite=False):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--seed", default=42, type=int)
    icarus = shutil.which("iverilog") and shutil.which("vvp")
    parser.add_argument("--sim", choices=["iverilog", "verilator"],
                        default="iverilog" if icarus else "verilator")
    parser.add_argument("--wave", action="store_true")
    if fetch_only:
        parser.add_argument("--mutant", action="store_true")
    else:
        parser.set_defaults(mutant=False)
        if suite:
            parser.add_argument("--mutations-only", action="store_true")
        elif pipeline:
            parser.add_argument("--core-only", action="store_true")
            parser.add_argument("--sweep", action="store_true",
                                help="also test the CPU on a fixed set of seeds")
        else:
            parser.add_argument("--decode-only", action="store_true")
    return parser.parse_args()


def simulate(backend, name, top, sources, options, trace):
    """Always require a fresh trace, including on a repeated VS Code run."""
    sim = Path("sim")
    trace.unlink(missing_ok=True)
    if backend == "iverilog":
        if not (shutil.which("iverilog") and shutil.which("vvp")):
            raise SystemExit("Icarus Verilog requires both iverilog and vvp on PATH.")
        out = str(sim / (name + ".vvp"))
        subprocess.run(["iverilog", "-g2012", "-Wall", "-s", top,
                        "-o", out, *sources], check=True)
        command = ["vvp", out]
    else:
        build = sim / (name + "_obj")
        verilator = shutil.which("verilator") or shutil.which("verilator-cli")
        if not verilator:
            raise SystemExit("Install Icarus Verilog with vvp, or Verilator 5 with make and g++.")
        subprocess.run([verilator, "--binary", "--timing", "--trace", "-j", "2",
                        "--top-module", top, "--Mdir", str(build), *sources],
                       stdout=subprocess.DEVNULL, check=True)
        command = [str(build / ("V" + top))]
    subprocess.run(command + options, check=True, timeout=30)
    if not trace.is_file():
        raise SystemExit(f"FAIL | {top} did not produce {trace}")
