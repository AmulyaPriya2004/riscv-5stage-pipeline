#!/usr/bin/env python3
# Run test programs on one or more simulator builds and print a summary.
#
#   run_tests.py --sim build/sim_w0_0 --sim build/sim_w2_3 tests/directed/hex tests/random/hex
#
# Every <name>.hex is loaded into instruction memory. If <name>.data.hex
# exists it is loaded into data memory.
#
# A run passes only if all of these hold:
#   - the program (and its data file) exist
#   - the simulator exits normally and prints no error message
#   - its output has exactly one result line, and it starts with PASS
#   - the console output (written to its own file, so a program cannot fake
#     the result line) is exactly <name>.expected (next to the hex folder),
#     or empty if there is no such file
#
# A simulator can be an Icarus build (run with vvp) or a Verilator binary
# (run directly).
#
#   --plusargs "+RESET_AT=20"  extra options for every run
#   --expect-fail              the programs are meant to FAIL (tests of the test flow).
#                              Each one must fail for the reason in <name>.reason
#                              (next to the hex folder), after a normal simulator run.
#   --expect-reason TEXT       the reason for programs without a .reason file
#   --csv FILE                 write the PERF numbers of every run to a CSV file
#                              (used by scripts/perf_report.py)
#
# The hazard counters printed by the testbench (+STATS) are added up over all
# runs, so you can see that every forwarding path, stall and flush was used.

import argparse
import csv
import glob
import os
import re
import subprocess
import sys
import tempfile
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

PERF_FIELDS = ["cycles", "instret", "cpi", "fill", "load_use", "branch_stall", "flush", "mem_freeze"]


def find_programs(paths):
    programs = []
    for p in paths:
        if os.path.isdir(p):
            files = sorted(glob.glob(os.path.join(p, "*.hex")))
        else:
            files = [p]
        programs += [f for f in files if not f.endswith(".data.hex")]
    return programs


def side_file(program, ext):
    """<name><ext> in the folder above the hex folder (sources live there)."""
    name = os.path.basename(program)[:-len(".hex")]
    return os.path.join(os.path.dirname(os.path.dirname(program)), name + ext)


def is_error(line):
    """Error messages of the testbench, Icarus or Verilator."""
    return (line.startswith(("ERROR", "%Error", "FATAL")) or "Unable to open" in line
            or ("$readmem" in line and "not found" in line))


def run_one(sim, program, plusargs):
    if not os.path.exists(program):
        return sim, program, "FAIL", f"FAIL  {program}  [program file not found]", {}, {"result": "FAIL"}
    with open(sim, "rb") as f:
        is_vvp = f.read(2) == b"#!"         # Icarus output starts with "#! .../vvp"

    fd, console = tempfile.mkstemp(prefix="console_", suffix=".txt")
    os.close(fd)
    cmd = (["vvp", "-n", sim] if is_vvp else [sim]) + \
          [f"+HEX={program}", f"+CONSOLE={console}", "+STATS"] + plusargs
    data = program[:-len(".hex")] + ".data.hex"
    if os.path.exists(data):
        cmd.append(f"+DHEX={data}")

    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
        out, err, code = proc.stdout, proc.stderr, proc.returncode
    except (subprocess.TimeoutExpired, OSError) as e:
        out, err, code = "", str(e), -1
    with open(console, "rb") as f:
        printed = f.read()
    os.remove(console)

    # --- verdict ---
    lines = out.splitlines()
    results = [l for l in lines if l.startswith(("PASS", "FAIL"))]
    run_problems = []                        # the simulation itself did not run properly
    if code != 0:
        run_problems.append(f"simulator exit code {code}")
    if len(results) != 1:
        run_problems.append(f"{len(results)} result lines instead of 1")
    errors = [l for l in lines + err.splitlines() if is_error(l)]
    problems = list(run_problems)
    if errors:
        problems.append(f"{len(errors)} error messages, first: {errors[0].strip()[:80]}")
    result = results[0] if results else f"FAIL  {program}"

    exp = side_file(program, ".expected")
    want = open(exp, "rb").read() if os.path.exists(exp) else b""
    if printed != want:
        problems.append("console output differs from " +
                        (os.path.basename(exp) if want else "empty (no .expected file)"))

    passed = result.startswith("PASS") and not problems
    if problems:
        result = result.replace("PASS", "FAIL", 1) + "  [" + "; ".join(problems) + "]"

    # with +RESET_AT: did the reset happen before the program ended?
    status = "PASS" if passed else "FAIL"
    if passed and any(a.startswith("+RESET_AT=") for a in plusargs):
        if "RESET applied=1" not in out:
            status = "SKIP"
            result = result.replace("PASS", "SKIP", 1) + "  [program ended before the reset]"

    # --- numbers ---
    stats, perf = {}, {}
    for line in lines:
        if line.startswith("STATS"):
            stats = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", line)}
        if line.startswith("PERF"):
            perf = {k: v for k, v in re.findall(r"(\w+)=([\d.]+)", line)}
    waits = re.search(r"imem wait (\d+), dmem wait (\d+)", result)
    if waits:
        perf["imem_wait"], perf["dmem_wait"] = waits.group(1), waits.group(2)
    perf["result"] = status
    perf["run_ok"] = not run_problems
    return sim, program, status, result, stats, perf


def main():
    parser = argparse.ArgumentParser(description="run test programs on the core")
    parser.add_argument("--sim", action="append", required=True,
                        help="compiled simulator (can be given more than once)")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--plusargs", default="", help="extra options for every run")
    parser.add_argument("--expect-fail", action="store_true",
                        help="the programs are meant to fail (tests of the test flow)")
    parser.add_argument("--expect-reason", default="",
                        help="failure reason for programs without a .reason file")
    parser.add_argument("-v", "--verbose", action="store_true", help="print every result")
    parser.add_argument("--csv", help="write performance numbers of every run to this file")
    parser.add_argument("paths", nargs="+", help="hex files or folders with hex files")
    args = parser.parse_args()

    programs = find_programs(args.paths)
    if not programs:
        print("no programs found")
        return 1
    plusargs = args.plusargs.split()

    jobs = [(s, p) for s in args.sim for p in programs]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        results = list(pool.map(lambda j: run_one(j[0], j[1], plusargs), jobs))

    # ---- results ----
    suites = {}
    failed = []
    totals = {name: 0 for name, _ in COUNTERS}
    skipped = 0
    for sim, program, status, line, stats, perf in results:
        if args.expect_fail:
            # must fail for its own reason, after a simulation that really ran
            rf = side_file(program, ".reason")
            reason = open(rf).read().strip() if os.path.exists(rf) else args.expect_reason
            ok = status == "FAIL" and perf.get("run_ok") and reason != "" and reason in line
            if status == "FAIL" and not ok:
                line += f"  [expected the reason '{reason}']"
        else:
            ok = status in ("PASS", "SKIP")
            skipped += status == "SKIP"
        suite = os.path.dirname(os.path.dirname(program)) or os.path.dirname(program)
        key = (suite, os.path.basename(sim))
        good, total = suites.get(key, (0, 0))
        suites[key] = (good + ok, total + 1)
        if not ok:
            failed.append(f"{os.path.basename(sim):12s} {line}")
        if args.verbose:
            print(f"{os.path.basename(sim):12s} {line}")
        for name in totals:
            totals[name] += stats.get(name, 0)

    print()
    word = "failed as expected" if args.expect_fail else "passed"
    print(f"{'suite':28s} {'simulator':14s} {word:>10s}")
    print("-" * 54)
    for (suite, sim), (good, total) in sorted(suites.items()):
        mark = "" if good == total else "   <-- FAIL"
        print(f"{suite:28s} {sim:14s} {good:>4d} / {total:<4d}{mark}")

    if not args.expect_fail:
        print()
        print("Hazard coverage (summed over all runs):")
        for name, text in COUNTERS:
            note = "" if totals[name] > 0 else "   <-- never happened"
            print(f"  {text:34s} {totals[name]:>10d}{note}")

    if args.csv:
        fields = ["suite", "program", "simulator", "result", "imem_wait", "dmem_wait"] + PERF_FIELDS
        with open(args.csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields)
            w.writeheader()
            for sim, program, status, line, stats, perf in results:
                row = {k: perf.get(k, "") for k in fields}
                row["suite"] = os.path.basename(os.path.dirname(os.path.dirname(program)))
                row["program"] = os.path.basename(program)[:-len(".hex")]
                row["simulator"] = os.path.basename(sim)
                w.writerow(row)
        print(f"\nPerformance numbers written to {args.csv}")

    print()
    if failed:
        what = "did not fail" if args.expect_fail else "FAILED"
        print(f"{len(failed)} of {len(results)} runs {what}:")
        for f in failed:
            print("  " + f)
        return 1
    if args.expect_fail:
        print(f"All {len(results)} runs failed for the expected reason.")
    elif skipped:
        print(f"All {len(results) - skipped} runs passed "
              f"({skipped} more skipped: the program ended before the reset).")
    else:
        print(f"All {len(results)} runs passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
