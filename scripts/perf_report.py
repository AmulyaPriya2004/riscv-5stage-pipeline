#!/usr/bin/env python3
# Performance report from the CSV written by run_tests.py --csv.
#
#   perf_report.py build/perf.csv [--images docs/images] [-o build/perf_report.md]
#
# Prints Markdown tables (CPI, where the lost cycles go, CPI against memory
# wait states, branches in ID against EX) and draws two SVG charts.

import argparse
import csv
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "diagrams"))
from svg import Drawing   # noqa: E402

# programs shown one by one, and suites shown as a total
PROGRAMS = [("c", "hello"), ("c", "c_test"), ("directed", "fib_test"), ("directed", "sort_test")]
SUITES   = [("riscv-tests", "compliance (38 programs)"), ("random", "random (20 programs)")]

GROUPS = ["load_use", "branch_stall", "flush", "mem_freeze"]
GROUP_NAMES = {"load_use": "load-use stall", "branch_stall": "branch stall",
               "flush": "flush (taken branch / jump)", "mem_freeze": "memory freeze"}

# validated categorical palette (slots 1-5), see the README of docs/
COLORS = {"base": "#257de0", "load_use": "#f47230", "branch_stall": "#00b894",
          "flush": "#f2a600", "mem_freeze": "#ee7fac"}
LINE_COLORS = ["#257de0", "#f47230", "#00b894", "#f2a600"]
TEXT, TEXT2, GRID = "#191919", "#666666", "#e3e3e3"

FILL = 3   # cycles before the first instruction finishes (pipeline fill, measured)


def load(path):
    rows = []
    with open(path) as f:
        for r in csv.DictReader(f):
            for k in ["imem_wait", "dmem_wait", "cycles", "instret"] + GROUPS:
                r[k] = int(r[k])
            rows.append(r)
    return rows


def total(rows):
    t = defaultdict(int)
    for r in rows:
        for k in ["cycles", "instret"] + GROUPS:
            t[k] += r[k]
    t["runs"] = len(rows)
    return t


def select(rows, imem, dmem, suite=None, program=None):
    return [r for r in rows if r["imem_wait"] == imem and r["dmem_wait"] == dmem
            and (suite is None or r["suite"] == suite)
            and (program is None or r["program"] == program)]


def entries(rows, imem, dmem):
    """(label, totals) for the programs and suites in the report."""
    out = []
    for suite, prog in PROGRAMS:
        sel = select(rows, imem, dmem, suite, prog)
        if sel:
            out.append((prog, total(sel)))
    for suite, label in SUITES:
        sel = select(rows, imem, dmem, suite)
        if sel:
            out.append((label, total(sel)))
    return out


def cpi(t):
    return t["cycles"] / t["instret"]


# ------------------------------------------------------------------ tables

def table_cpi(rows):
    lines = ["| Program | Cycles | Instructions | CPI | Load-use | Branch stall | Flush | Lost cycles |",
             "|---------|-------:|-------------:|----:|---------:|-------------:|------:|------------:|"]
    for label, t in entries(rows, 0, 0):
        lost = sum(t[g] for g in GROUPS)
        lines.append(f"| {label} | {t['cycles']:,} | {t['instret']:,} | {cpi(t):.3f} | "
                     f"{t['load_use']:,} | {t['branch_stall']:,} | {t['flush']:,} | "
                     f"{100 * lost / t['cycles']:.1f} % |")
    return "\n".join(lines)


def table_cpi_parts(rows):
    lines = ["| Program | CPI | = 1 | + load-use | + branch stall | + flush | + fill |",
             "|---------|----:|----:|-----------:|---------------:|--------:|-------:|"]
    for label, t in entries(rows, 0, 0):
        n = t["instret"]
        lines.append(f"| {label} | {cpi(t):.3f} | 1 | {t['load_use'] / n:.3f} | "
                     f"{t['branch_stall'] / n:.3f} | {t['flush'] / n:.3f} | "
                     f"{FILL * t['runs'] / n:.3f} |")
    return "\n".join(lines)


def table_waits(rows, waits):
    header = "| Program | " + " | ".join(f"{i}/{d}" for i, d in waits) + " |"
    lines = [header, "|---------|" + "|".join("----:" for _ in waits) + "|"]
    labels = [label for label, _ in entries(rows, 0, 0)]
    for label in labels:
        vals = []
        for i, d in waits:
            t = dict(entries(rows, i, d)).get(label)
            vals.append(f"{cpi(t):.2f}" if t else "-")
        lines.append(f"| {label} | " + " | ".join(vals) + " |")
    return "\n".join(lines)


def table_branch_ex(rows):
    # With branches decided in EX: a taken branch / jump flushes 2 instructions
    # instead of 1, and there are no branch stalls (only the load-use stall).
    lines = ["| Program | Branch in ID (measured) | Branch in EX (estimated) | Difference |",
             "|---------|------------------------:|-------------------------:|-----------:|"]
    for label, t in entries(rows, 0, 0):
        ex = t["cycles"] - t["branch_stall"] + t["flush"]
        lines.append(f"| {label} | {t['cycles']:,} | {ex:,} | "
                     f"{100 * (ex - t['cycles']) / t['cycles']:+.1f} % |")
    return "\n".join(lines)


def accounting(rows):
    rest = [r["cycles"] - r["instret"] - sum(r[g] for g in GROUPS) for r in rows]
    return min(rest), max(rest)


# ------------------------------------------------------------------ charts

def chart_breakdown(rows, path):
    data = entries(rows, 0, 0)
    left, right, top = 200, 90, 96
    bar_h, gap = 26, 18
    plot_w = 560
    xmax = 1.6
    height = top + len(data) * (bar_h + gap) + 50
    d = Drawing(left + plot_w + right, height)
    d.text(20, 24, "Where the cycles go (no memory wait states)", 16, anchor="start",
           weight="bold", color=TEXT)
    d.text(20, 44, "CPI split into 1 cycle per instruction plus the cycles lost to each kind of hazard",
           12, anchor="start", color=TEXT2)

    # legend (one row, above the plot)
    lx = 20
    for key, name in [("base", "1 per instruction")] + [(g, GROUP_NAMES[g]) for g in GROUPS[:3]]:
        d.rect(lx, 62, 12, 12, COLORS[key], COLORS[key], 0, rx=2)
        d.text(lx + 18, 68, name, 12, anchor="start", color=TEXT)
        lx += 34 + len(name) * 6.6

    def xpos(v):
        return left + v / xmax * plot_w

    # recessive grid + axis labels
    for k in range(0, 9):
        v = k * 0.2
        x = xpos(v)
        d.line([(x, top - 6), (x, height - 46)], GRID, 1, arrow=False)
        d.text(x, height - 34, f"{v:.1f}", 11, color=TEXT2)
    d.text(left + plot_w / 2, height - 14, "cycles per instruction (CPI)", 12, color=TEXT2)

    for k, (label, t) in enumerate(data):
        y = top + k * (bar_h + gap)
        n = t["instret"]
        parts = [("base", 1 + FILL * t["runs"] / n)] + [(g, t[g] / n) for g in GROUPS[:3]]
        x = xpos(0)
        for key, v in parts:
            w = v / xmax * plot_w
            if w > 2.5:
                d.rect(x, y, w - 2, bar_h, COLORS[key], COLORS[key], 0, rx=2)   # 2px gap between parts
            x += w
        d.text(left - 10, y + bar_h / 2, label, 12, anchor="end", color=TEXT)
        d.text(x + 6, y + bar_h / 2, f"{cpi(t):.2f}", 12, anchor="start", weight="bold", color=TEXT)
    d.save(path)


def chart_waits(rows, path):
    progs = [label for label, _ in entries(rows, 0, 0)][1:5]   # hello is tiny, leave it out
    panels = [("instruction memory wait states", [(w, 0) for w in range(4)]),
              ("data memory wait states", [(0, w) for w in range(4)])]
    pw, ph = 330, 230
    left, top = 60, 110
    gapx = 170
    width = left + 2 * pw + gapx + 40
    d = Drawing(width, top + ph + 70)
    d.text(20, 24, "CPI against memory wait states", 16, anchor="start", weight="bold", color=TEXT)
    d.text(20, 44, "Left: only the instruction memory is slow. Right: only the data memory is slow.",
           12, anchor="start", color=TEXT2)

    lx = 20
    for k, name in enumerate(progs):
        d.line([(lx, 70), (lx + 18, 70)], LINE_COLORS[k], 2, arrow=False)
        d.text(lx + 24, 70, name, 12, anchor="start", color=TEXT)
        lx += 40 + len(name) * 6.6

    ymax = 6.0
    for p, (title, waits) in enumerate(panels):
        x0 = left + p * (pw + gapx)

        def X(w):
            return x0 + w / 3 * pw

        def Y(v):
            return top + ph - v / ymax * ph

        d.text(x0 + pw / 2, top - 16, title, 12, weight="bold", color=TEXT)
        for v in range(0, 7):
            d.line([(x0, Y(v)), (x0 + pw, Y(v))], GRID, 1, arrow=False)
            d.text(x0 - 8, Y(v), str(v), 11, anchor="end", color=TEXT2)
        for w in range(4):
            d.text(X(w), top + ph + 16, str(w), 11, color=TEXT2)
        d.text(x0 + pw / 2, top + ph + 38, "wait states", 12, color=TEXT2)
        d.text(x0 - 40, top + ph / 2, "CPI", 12, color=TEXT2, rotate=-90)

        ends = []
        for k, name in enumerate(progs):
            pts = []
            for w, (i, dd) in enumerate(waits):
                t = dict(entries(rows, i, dd)).get(name)
                if t:
                    pts.append((X(w), Y(cpi(t)), cpi(t)))
            d.line([(px, py) for px, py, _ in pts], LINE_COLORS[k], 2, arrow=False)
            for px, py, _ in pts:
                d.parts.append(f'<circle cx="{px}" cy="{py}" r="4.5" fill="{LINE_COLORS[k]}" '
                               f'stroke="#ffffff" stroke-width="2"/>')
            ends.append([pts[-1][1], pts[-1][2], name])
        # value labels at the line ends, spread so they do not overlap
        ends.sort()
        for a in range(1, len(ends)):
            if ends[a][0] - ends[a - 1][0] < 14:
                ends[a][0] = ends[a - 1][0] + 14
        for ly, v, name in ends:
            d.text(X(3) + 10, ly, f"{v:.2f}", 11, anchor="start", color=TEXT)
    d.save(path)


# ------------------------------------------------------------------ main

def main():
    ap = argparse.ArgumentParser(description="performance report")
    ap.add_argument("csv")
    ap.add_argument("--images", help="folder for the SVG charts")
    ap.add_argument("-o", "--output", help="also write the Markdown report to this file")
    args = ap.parse_args()

    rows = load(args.csv)
    lo, hi = accounting(rows)
    waits = [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1), (0, 2), (0, 3), (1, 1), (2, 2), (3, 3)]

    report = "\n\n".join([
        f"Runs in the CSV: {len(rows)}. Cycle accounting check: cycles - instructions - lost "
        f"cycles = {lo} .. {hi} for every run (the pipeline fill).",
        "### CPI without wait states\n\n" + table_cpi(rows),
        "### CPI split into its parts\n\n" + table_cpi_parts(rows),
        "### CPI against wait states (instruction / data memory)\n\n" + table_waits(rows, waits),
        "### Branches decided in ID (this design) against EX (estimate)\n\n" + table_branch_ex(rows),
    ])
    print(report)
    if args.output:
        with open(args.output, "w") as f:
            f.write(report + "\n")
    if args.images:
        chart_breakdown(rows, os.path.join(args.images, "perf_cpi_breakdown.svg"))
        chart_waits(rows, os.path.join(args.images, "perf_wait_states.svg"))
        print(f"\nCharts written to {args.images}")


if __name__ == "__main__":
    main()
