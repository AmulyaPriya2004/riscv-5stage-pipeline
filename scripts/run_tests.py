#!/usr/bin/env python3
# Run test programs on one or more simulator builds and print a summary.
#
#   run_tests.py --sim build/sim_w0_0 --sim build/sim_w2_3 tests/directed/hex tests/random/hex
#
# Every <name>.hex is loaded into instruction memory. If <name>.data.hex
# exists it is loaded into data memory. The hazard counters printed by the
# testbench (+STATS) are added up over all runs, so you can see that every
# forwarding path, stall and flush was really used.
#
# A simulator can be an Icarus build (run with vvp) or a Verilator binary
# (run directly).
#
# If a program has an expected-output file (<name>.expected next to the hex
# folder, used by the C programs), every line in it must appear in the
# simulator output exactly as often as in the file.
#
# --csv FILE writes cycles, instructions, CPI and the lost-cycle groups of
# every run to a CSV file (used by scripts/perf_report.py).

import argparse
import csv
import glob
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

COUNTERS = [
    ("fwd_ex_mem",   "forward EX/MEM -> EX"),
    ("fwd_ex_wb",    "forward MEM/WB -> EX"),
    ("fwd_id",       "forward EX/MEM -> ID (branch)"),
    ("load_use",     "load-use stall"),
    ("br_stall_ex",  "branch stall, ALU result in EX"),
    ("br_stall_mem", "branch stall, load in MEM"),
    ("flush",        "IF.Flush (taken branch / jump)"),
    ("imem_wait",    "instruction memory wait cycles"),
    ("dmem_wait",    "data memory wait cycles"),
]


def find_programs(paths):
    programs = []
    for p in paths:
        if os.path.isdir(p):
            files = sorted(glob.glob(os.path.join(p, "*.hex")))
        else:
            files = [p]
        programs += [f for f in files if not f.endswith(".data.hex")]
    return programs


def run_one(sim, program):
    with open(sim, "rb") as f:
        is_vvp = f.read(2) == b"#!"         # Icarus output starts with "#! .../vvp"
    cmd = (["vvp", "-n", sim] if is_vvp else [sim]) + [f"+HEX={program}", "+STATS"]
    data = program[:-len(".hex")] + ".data.hex"
    if os.path.exists(data):
        cmd.append(f"+DHEX={data}")
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=900).stdout
    except subprocess.TimeoutExpired:
        out = ""

    result = next((l for l in out.splitlines() if l.startswith(("PASS", "FAIL"))), None)
    if result is None:
        result = f"FAIL  {program}  (simulator gave no result)"
    expected = os.path.join(os.path.dirname(os.path.dirname(program)),
                            os.path.basename(program)[:-len(".hex")] + ".expected")
    if os.path.exists(expected) and result.startswith("PASS"):
        lines = out.splitlines()
        want = open(expected).read().splitlines()
        wrong = [w for w in set(want) if lines.count(w) != want.count(w)]
        if wrong:
            result = result.replace("PASS", "FAIL", 1) + f"  [output differs: {wrong[0]!r}]"
    checker_errors = sum(1 for l in out.splitlines() if l.startswith("ERROR"))
    if checker_errors:
        result = result.replace("PASS", "FAIL", 1) + f"  [{checker_errors} checker errors]"
    stats = {}
    perf = {}
    for line in out.splitlines():
        if line.startswith("STATS"):
            stats = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", line)}
        if line.startswith("PERF"):
            perf = {k: v for k, v in re.findall(r"(\w+)=([\d.]+)", line)}
    waits = re.search(r"imem wait (\d+), dmem wait (\d+)", result)
    if waits and perf:
        perf["imem_wait"], perf["dmem_wait"] = waits.group(1), waits.group(2)
    return sim, program, result.startswith("PASS"), result, stats, perf


def main():
    parser = argparse.ArgumentParser(description="run test programs on the core")
    parser.add_argument("--sim", action="append", required=True, help="compiled simulator (can be given more than once)")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    parser.add_argument("-v", "--verbose", action="store_true", help="print every result")
    parser.add_argument("--csv", help="write performance numbers of every run to this file")
    parser.add_argument("paths", nargs="+", help="hex files or folders with hex files")
    args = parser.parse_args()

    programs = find_programs(args.paths)
    if not programs:
        print("no programs found")
        return 1

    jobs = [(s, p) for s in args.sim for p in programs]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = list(pool.map(lambda j: run_one(*j), jobs))

    # ---- results ----
    suites = {}
    failed = []
    totals = {name: 0 for name, _ in COUNTERS}
    for sim, program, ok, line, stats, perf in results:
        suite = os.path.dirname(os.path.dirname(program)) or os.path.dirname(program)
        key = (suite, os.path.basename(sim))
        passed, total = suites.get(key, (0, 0))
        suites[key] = (passed + ok, total + 1)
        if not ok:
            failed.append(f"{os.path.basename(sim):12s} {line}")
        if args.verbose:
            print(f"{os.path.basename(sim):12s} {line}")
        for name in totals:
            totals[name] += stats.get(name, 0)

    print()
    print(f"{'suite':28s} {'simulator':14s} {'passed':>10s}")
    print("-" * 54)
    for (suite, sim), (passed, total) in sorted(suites.items()):
        mark = "" if passed == total else "   <-- FAIL"
        print(f"{suite:28s} {sim:14s} {passed:>4d} / {total:<4d}{mark}")

    print()
    print("Hazard coverage (summed over all runs):")
    for name, text in COUNTERS:
        note = "" if totals[name] > 0 else "   <-- never happened"
        print(f"  {text:34s} {totals[name]:>10d}{note}")

    if args.csv:
        fields = ["suite", "program", "simulator", "imem_wait", "dmem_wait", "cycles", "instret",
                  "cpi", "load_use", "branch_stall", "flush", "mem_freeze"]
        with open(args.csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            for sim, program, ok, line, stats, perf in results:
                if not perf:
                    continue
                row = {k: perf.get(k, "") for k in fields}
                row["suite"] = os.path.basename(os.path.dirname(os.path.dirname(program)))
                row["program"] = os.path.basename(program)[:-len(".hex")]
                row["simulator"] = os.path.basename(sim)
                w.writerow(row)
        print(f"\nPerformance numbers written to {args.csv}")

    print()
    if failed:
        print(f"{len(failed)} of {len(results)} runs FAILED:")
        for f in failed:
            print("  " + f)
        return 1
    print(f"All {len(results)} runs passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
