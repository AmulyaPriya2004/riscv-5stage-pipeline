#!/usr/bin/env python3
# Draws all diagrams of the documentation into docs/images/*.svg
#
#   python3 docs/diagrams/make_diagrams.py
#
# Edit the coordinates here and run it again when the design changes.

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from svg import (Drawing, STAGE, DATA, CONTROL, FORWARD, BRANCH, WRITEBK, HAZARD,
                 UNIT_FILL, UNIT_LINE, MEM_FILL, MEM_LINE)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "images")


# ======================================================================
# 1. Full datapath (like Figure 4.62 of the book, with colors per stage)
# ======================================================================

def datapath():
    d = Drawing(1500, 905)
    d.text(750, 30, "Five-stage RISC-V pipeline: datapath and control", 20, weight="bold")

    # ---- stage backgrounds and pipeline registers ----
    d.stage(20,   55, 270, 775, "IF",  "IF : Instruction Fetch")
    d.stage(312,  55, 338, 775, "ID",  "ID : Decode / Register Read")
    d.stage(672,  55, 338, 775, "EX",  "EX : Execute")
    d.stage(1032, 55, 218, 775, "MEM", "MEM : Memory")
    d.stage(1272, 55, 208, 775, "WB",  "WB : Write Back")
    for x, name in [(290, "IF/ID"), (650, "ID/EX"), (1010, "EX/MEM"), (1250, "MEM/WB")]:
        d.pipe_reg(x, 105, 22, 710, name)

    # ---- wires (drawn first so blocks sit on top) ----

    # IF
    d.line([(66, 440), (85, 440)])                                   # mux -> PC
    d.line([(135, 440), (165, 440)])                                 # PC -> imem
    d.line([(150, 440), (150, 360), (190, 360), (190, 329)])         # PC -> +4
    d.line([(150, 440), (150, 650), (290, 650)])                     # PC -> IF/ID
    d.dot(150, 440)
    d.line([(190, 285), (190, 262), (32, 262), (32, 415), (40, 415)])  # pc+4 -> mux
    d.text(110, 252, "pc + 4", 11, color="#444444")
    d.line([(275, 440), (290, 440)])                                 # imem -> IF/ID
    d.text(282, 470, "instr", 10, color="#444444", rotate=-90)

    # ID: decode
    d.line([(312, 207), (335, 207)])                                 # -> control
    d.line([(312, 410), (345, 410)])                                 # rs1
    d.line([(312, 450), (345, 450)])                                 # rs2
    d.text(327, 400, "rs1", 10, color="#444444")
    d.text(327, 440, "rs2", 10, color="#444444")
    d.line([(312, 582), (345, 582)])                                 # -> imm gen
    d.line([(445, 207), (520, 207)])                                 # control -> 0 mux
    d.line([(504, 228), (520, 228)])
    d.text(497, 228, "0", 12, weight="bold")
    d.line([(544, 210), (650, 210)])                                 # control -> ID/EX
    d.text(598, 198, "WB, M, EX", 10, color="#444444")
    d.line([(470, 420), (650, 420)])                                 # read data 1
    d.line([(470, 480), (650, 480)])                                 # read data 2
    d.line([(495, 420), (495, 292), (545, 292)])                     # rd1 -> compare mux
    d.line([(510, 480), (510, 334), (545, 334)])                     # rd2 -> compare mux
    d.dot(495, 420)
    d.dot(510, 480)
    d.line([(565, 298), (585, 298)])
    d.line([(565, 340), (585, 340)])
    d.line([(455, 582), (650, 582)])                                 # imm -> ID/EX
    d.line([(505, 582), (505, 615), (540, 615)])                     # imm -> target adder
    d.dot(505, 582)
    d.line([(312, 650), (650, 650)])                                 # pc -> ID/EX
    d.line([(522, 650), (522, 640), (540, 640)])                     # pc -> target adder
    d.dot(522, 650)
    d.text(330, 640, "pc", 10, color="#444444")

    # branch / jump target back to the PC mux
    d.line([(610, 627), (628, 627), (628, 805), (24, 805), (24, 465), (40, 465)], BRANCH, 2.2)
    d.text(330, 795, "branch / jump target (decided in ID, 1 cycle penalty)", 12,
           color=BRANCH, weight="bold", halo=True)
    # taken -> PC mux select and hazard unit
    d.line([(630, 320), (640, 320), (640, 100), (53, 100), (53, 395)], BRANCH, 1.8, dash="6,4")
    d.line([(640, 140), (565, 140)], BRANCH, 1.8, dash="6,4")
    d.dot(640, 140, BRANCH)
    d.text(345, 92, "taken (branch condition true, or jal / jalr)", 11, color=BRANCH,
           weight="bold", halo=True)

    # hazard unit outputs
    d.line([(335, 128), (110, 128), (110, 410)], HAZARD, 1.8, dash="6,4")
    d.text(205, 120, "PCWrite", 11, color=HAZARD, weight="bold", halo=True)
    d.line([(335, 152), (312, 152)], HAZARD, 1.8, dash="6,4")
    d.text(255, 160, "IF.Flush,\nIF/IDWrite", 10, color=HAZARD, weight="bold", halo=True)
    d.line([(532, 165), (532, 180)], HAZARD, 1.8, dash="6,4")
    d.text(588, 176, "bubble", 10, color=HAZARD, weight="bold", halo=True)
    d.line([(672, 122), (565, 122)], HAZARD, 1.6, dash="6,4")
    d.text(762, 122, "ID/EX.MemRead, rd, RegWrite\nEX/MEM.MemRead, rd\nmemory ready",
           10, color=HAZARD, halo=True)

    # EX
    d.line([(672, 410), (695, 410)])                                 # rs1 -> ForwardA mux
    d.line([(672, 485), (695, 485)])                                 # rs2 -> ForwardB mux
    d.line([(719, 423), (755, 423)])                                 # -> srcA mux
    d.line([(719, 498), (755, 498)])                                 # -> ALUSrc mux
    d.line([(737, 498), (737, 620), (1010, 620)])                    # store data
    d.dot(737, 498)
    d.text(880, 610, "store data (rs2)", 10, color="#444444")
    d.line([(672, 582), (745, 582), (745, 515), (755, 515)])         # imm -> ALUSrc mux
    d.text(690, 594, "imm", 10, color="#444444")
    d.line([(744, 383), (744, 398), (755, 398)])
    d.text(744, 375, "pc, 0", 9, color="#444444")
    d.line([(779, 415), (805, 415)])                                 # -> ALU a
    d.line([(779, 500), (805, 500)])                                 # -> ALU b
    d.line([(672, 212), (800, 212)])                                 # ALUOp -> ALU control
    d.text(736, 200, "ALUOp, funct3, funct7", 10, color="#444444")
    d.line([(850, 235), (850, 400)], CONTROL, 1.8, dash="6,4")       # ALU control -> ALU
    d.line([(870, 465), (910, 465)])                                 # ALU -> link mux
    d.line([(895, 485), (910, 485)])
    d.text(883, 495, "pc+4", 9, color="#444444")
    d.line([(934, 465), (1010, 465)])                                # -> EX/MEM
    d.text(972, 455, "result", 10, color="#444444")

    # forwarding unit control
    d.line([(707, 675), (707, 527)], CONTROL, 1.8, dash="6,4")       # ForwardB
    d.line([(725, 675), (725, 460), (707, 460), (707, 452)], CONTROL, 1.8, dash="6,4")  # ForwardA
    d.line([(672, 700), (712, 700)], CONTROL, 1.6, dash="6,4")
    d.text(697, 688, "rs1, rs2", 9, color=CONTROL)
    d.line([(1010, 700), (925, 700)], CONTROL, 1.6, dash="6,4")
    d.text(968, 688, "rd, RegWrite", 9, color=CONTROL)

    # MEM
    d.line([(1032, 465), (1075, 465)])                               # address
    d.text(1056, 455, "addr", 10, color="#444444")
    d.line([(1045, 465), (1045, 360), (1250, 360)])                  # ALU result bypasses memory
    d.dot(1045, 465)
    d.text(1150, 350, "ALU result", 10, color="#444444")
    d.line([(1032, 620), (1060, 620), (1060, 500), (1075, 500)])     # write data
    d.text(1062, 632, "wdata", 10, color="#444444")
    d.line([(1140, 520), (1140, 570)])                               # rdata -> LSU
    d.line([(1205, 592), (1250, 592)])                               # load data -> MEM/WB
    d.text(1228, 582, "load", 10, color="#444444")

    # forwarding data paths (blue)
    d.line([(1045, 360), (1045, 255), (530, 255), (530, 304), (545, 304)], FORWARD, 2)
    d.line([(530, 304), (530, 346), (545, 346)], FORWARD, 2)
    d.dot(1045, 360, FORWARD)
    d.dot(530, 304, FORWARD)
    d.text(790, 246, "forward EX/MEM -> ID (branch compare)", 11, color=FORWARD,
           weight="bold", halo=True)
    d.line([(1045, 465), (1045, 745), (683, 745), (683, 432), (695, 432)], FORWARD, 2)
    d.line([(683, 507), (695, 507)], FORWARD, 2)
    d.dot(683, 507, FORWARD)
    d.line([(1420, 455), (1420, 745), (1045, 745)], FORWARD, 2)
    d.dot(1045, 745, FORWARD)
    d.dot(1420, 745, FORWARD)
    d.text(1000, 758, "forward EX/MEM -> EX  and  MEM/WB -> EX", 11, color=FORWARD,
           weight="bold", halo=True)

    # WB
    d.line([(1272, 360), (1300, 360), (1300, 430), (1320, 430)])
    d.line([(1272, 592), (1306, 592), (1306, 480), (1320, 480)])
    d.line([(1348, 455), (1420, 455)], arrow=False)
    d.line([(1420, 455), (1420, 785), (330, 785), (330, 500), (345, 500)], WRITEBK, 2.2)
    d.dot(1420, 455)
    d.text(880, 776, "write back: rd, RegWrite, data", 12, color=WRITEBK, weight="bold",
           halo=True)

    # ---- blocks ----
    # IF
    d.mux(40, 395, 26, 90)
    d.box(85, 410, 50, 60, "PC", "#ffffff", STAGE["IF"][1])
    d.box(160, 285, 60, 44, "+4", "#ffffff", STAGE["IF"][1])
    d.box(165, 390, 110, 100, "Instruction\nmemory", MEM_FILL, MEM_LINE, size=13)

    # ID
    d.box(335, 110, 230, 55, "Hazard detection unit", UNIT_FILL, UNIT_LINE, size=13,
          sub="load-use / branch stalls, flush, mem wait")
    d.box(335, 185, 110, 45, "Control", UNIT_FILL, UNIT_LINE)
    d.mux(520, 180, 24, 60)
    d.box(345, 380, 125, 150, "Registers", "#ffffff", STAGE["ID"][1], size=14)
    d.text(357, 500, "write", 9, anchor="start", color=WRITEBK)
    d.mux(545, 280, 20, 36, label="", size=8)
    d.mux(545, 322, 20, 36, label="", size=8)
    d.box(585, 285, 45, 70, "=", "#ffffff", STAGE["ID"][1], size=22)
    d.box(345, 560, 110, 45, "Imm Gen", "#ffffff", STAGE["ID"][1])
    d.box(540, 605, 70, 44, "+", "#ffffff", STAGE["ID"][1], size=16, sub="target")

    # EX
    d.mux(695, 395, 24, 56)
    d.mux(695, 470, 24, 56)
    d.text(707, 385, "FwdA", 9, color=CONTROL, weight="bold")
    d.text(707, 537, "FwdB", 9, color=CONTROL, weight="bold")
    d.mux(755, 385, 24, 60)
    d.mux(755, 470, 24, 60)
    d.text(767, 456, "srcA", 9, color="#444444")
    d.text(767, 541, "ALUSrc", 9, color="#444444")
    d.box(800, 190, 100, 45, "ALU control", UNIT_FILL, UNIT_LINE)
    d.alu(805, 390, 65, 150, "#ffffff", STAGE["EX"][1])
    d.mux(910, 430, 24, 70)
    d.text(922, 512, "link", 9, color="#444444")
    d.box(712, 675, 213, 50, "Forwarding unit", UNIT_FILL, UNIT_LINE)

    # MEM
    d.box(1075, 400, 130, 120, "Data\nmemory", MEM_FILL, MEM_LINE, size=14)
    d.box(1075, 570, 130, 45, "Load/store unit", "#ffffff", STAGE["MEM"][1], size=12,
          sub="byte lanes, sign ext.")

    # WB
    d.mux(1320, 410, 28, 90)
    d.text(1334, 512, "MemtoReg", 10, color="#444444")

    # ---- legend ----
    y = 860
    d.text(30, y - 24, "Wires:", 12, anchor="start", weight="bold")
    d.legend_line(30, y, DATA, "data")
    d.legend_line(130, y, FORWARD, "forwarding")
    d.legend_line(270, y, BRANCH, "branch / jump")
    d.legend_line(420, y, WRITEBK, "write back")
    d.legend_line(560, y, CONTROL, "control", dash="6,4")
    d.legend_line(680, y, HAZARD, "stall / flush", dash="6,4")
    d.text(860, y - 24, "Blocks:", 12, anchor="start", weight="bold")
    d.legend_chip(860, y, UNIT_FILL, UNIT_LINE, "control units")
    d.legend_chip(990, y, MEM_FILL, MEM_LINE, "memories (in riscv_top)")
    d.legend_chip(1180, y, "#455a64", "#263238", "pipeline register")
    d.legend_chip(860, y + 26, "#ffffff", DATA, "datapath")

    d.save(os.path.join(OUT, "datapath.svg"))


# ======================================================================
# 2. Simple overview of the five stages
# ======================================================================

def overview():
    d = Drawing(1300, 400)
    d.text(650, 28, "Pipeline overview", 20, weight="bold")

    stages = [
        ("IF",  "Fetch",     ["PC register", "instruction memory", "pc + 4"]),
        ("ID",  "Decode",    ["control unit", "register file read", "immediate generator",
                              "branch compare + target", "hazard detection"]),
        ("EX",  "Execute",   ["forwarding muxes", "ALU control", "ALU", "jal/jalr link value"]),
        ("MEM", "Memory",    ["data memory access", "byte enables", "load sign extension"]),
        ("WB",  "Write back", ["MemtoReg mux", "register file write"]),
    ]
    x = 30
    w = 205
    for i, (name, title, items) in enumerate(stages):
        fill, line = STAGE[name]
        d.rect(x, 60, w, 190, fill, line, 2, rx=10)
        d.rect(x, 60, w, 34, line, line, 0, rx=10)
        d.rect(x, 80, w, 14, line, line, 0, rx=0)
        d.text(x + w / 2, 77, f"{name}  {title}", 15, weight="bold", color="#ffffff")
        for k, item in enumerate(items):
            d.text(x + 16, 116 + k * 24, "- " + item, 12, anchor="start")
        if i < 4:
            d.pipe_reg(x + w + 8, 60, 22, 190, ["IF/ID", "ID/EX", "EX/MEM", "MEM/WB"][i])
            d.line([(x + w, 155), (x + w + 8, 155)])
            d.line([(x + w + 30, 155), (x + w + 43, 155)])
        x += w + 43

    # feedback paths
    d.line([(378, 250), (378, 290), (132, 290), (132, 252)], BRANCH, 2.2)
    d.text(255, 302, "branch / jump target (1 cycle penalty)", 11, color=BRANCH, weight="bold")
    d.line([(1150, 250), (1150, 330), (378, 330), (378, 252)], WRITEBK, 2.2)
    d.text(764, 342, "write back to the register file", 11, color=WRITEBK, weight="bold")
    d.line([(890, 250), (890, 300), (640, 300), (640, 252)], FORWARD, 2.2)
    d.line([(1140, 250), (1140, 312), (660, 312), (660, 252)], FORWARD, 2.2)
    d.text(900, 278, "forwarding EX/MEM -> EX", 10, color=FORWARD, weight="bold", halo=True)
    d.text(1010, 322, "forwarding MEM/WB -> EX", 10, color=FORWARD, weight="bold", halo=True)

    d.text(650, 375, "Single issue, in order. Forwarding, load-use stall, branch stalls and flush "
           "are handled by the forwarding unit and the hazard detection unit.", 12,
           color="#444444")
    d.save(os.path.join(OUT, "pipeline_overview.svg"))


# ======================================================================
# 3. Top level: core and the two memories
# ======================================================================

def top_level():
    d = Drawing(1000, 470)
    d.text(500, 26, "Top level (riscv_top)", 20, weight="bold")
    d.rect(20, 50, 960, 395, "#fafafa", "#9e9e9e", 1.5, rx=12, dash="8,5")
    d.text(40, 70, "riscv_top", 14, anchor="start", weight="bold", color="#616161")

    # core with colored stages inside
    d.rect(330, 95, 340, 300, "#ffffff", "#37474f", 2, rx=10)
    d.text(500, 117, "riscv_core", 16, weight="bold")
    names = ["IF", "ID", "EX", "MEM", "WB"]
    for i, n in enumerate(names):
        fill, line = STAGE[n]
        d.rect(345 + i * 63, 135, 58, 210, fill, line, 1.5, rx=6)
        d.text(345 + i * 63 + 29, 240, n, 14, weight="bold", color=line)
    d.text(500, 370, "5-stage pipeline", 12, color="#555555")

    # memories
    d.box(30, 150, 185, 150, "instr_mem", MEM_FILL, MEM_LINE, size=15,
          sub="WAIT_STATES = IMEM_WAIT")
    d.box(785, 150, 185, 150, "data_mem", MEM_FILL, MEM_LINE, size=15,
          sub="WAIT_STATES = DMEM_WAIT")

    d.line([(345, 195), (215, 195)], STAGE["IF"][1], 2.2)
    d.text(272, 175, "imem_req\nimem_addr", 11, color="#333333")
    d.line([(215, 260), (345, 260)], STAGE["IF"][1], 2.2)
    d.text(272, 282, "imem_rdata\nimem_ready", 11, color="#333333")

    d.line([(655, 195), (785, 195)], STAGE["MEM"][1], 2.2)
    d.text(720, 160, "dmem_req, dmem_we\ndmem_be, dmem_addr\ndmem_wdata", 10, color="#333333")
    d.line([(785, 260), (655, 260)], STAGE["MEM"][1], 2.2)
    d.text(720, 282, "dmem_rdata\ndmem_ready", 11, color="#333333")

    d.line([(500, 40), (500, 95)], DATA, 2)
    d.text(520, 60, "clk, rst", 12, anchor="start")
    d.text(500, 425, "The testbench loads programs into the memories with $readmemh.  "
           "Both ports use the same req / ready handshake.", 12, color="#555555")
    d.save(os.path.join(OUT, "top_level.svg"))


# ======================================================================
# 4. Module hierarchy
# ======================================================================

def hierarchy():
    d = Drawing(1320, 520)
    d.text(660, 26, "Module hierarchy (instance : module)", 20, weight="bold")

    d.box(570, 50, 180, 44, "riscv_top", "#ffffff", "#37474f", size=15)
    d.box(120, 140, 200, 44, "u_imem : instr_mem", MEM_FILL, MEM_LINE, size=13)
    d.box(560, 140, 200, 44, "u_core : riscv_core", "#ffffff", "#37474f", size=13)
    d.box(1000, 140, 200, 44, "u_dmem : data_mem", MEM_FILL, MEM_LINE, size=13)
    for cx in (220, 660, 1100):
        d.line([(660, 94), (660, 115), (cx, 115), (cx, 140)], DATA, 1.6)

    groups = [
        ("IF",  ["u_pc : pc_reg", "u_if_id : if_id_reg"]),
        ("ID",  ["u_control : control", "u_regfile : regfile", "u_imm_gen : imm_gen",
                 "u_branch : branch_unit", "u_hazard : hazard_unit", "u_id_ex : id_ex_reg"]),
        ("EX",  ["u_forward : forwarding_unit", "u_alu_control : alu_control", "u_alu : alu",
                 "u_ex_mem : ex_mem_reg"]),
        ("MEM", ["u_lsu : load_store_unit", "u_mem_wb : mem_wb_reg"]),
        ("WB",  ["MemtoReg mux", "(inside riscv_core)"]),
    ]
    x = 30
    w = 240
    for name, items in groups:
        fill, line = STAGE[name]
        d.rect(x, 240, w, 220, fill, line, 1.8, rx=8)
        d.rect(x, 240, w, 28, line, line, 0, rx=8)
        d.rect(x, 256, w, 12, line, line, 0, rx=0)
        d.text(x + w / 2, 254, f"{name} stage", 13, weight="bold", color="#ffffff")
        for k, item in enumerate(items):
            plain = item.startswith("(") or item.startswith("MemtoReg")
            if not plain:
                d.rect(x + 12, 280 + k * 29, w - 24, 24, "#ffffff", line, 1.2, rx=4)
            d.text(x + w / 2, 292 + k * 29, item, 12, color="#222222" if not plain else "#555555")
        d.line([(660, 184), (660, 215), (x + w / 2, 215), (x + w / 2, 240)], DATA, 1.6)
        x += w + 15

    d.text(660, 490, "riscv_pkg (package): opcodes, ALUOp / ALU codes, mux encodings, NOP "
           "- imported by the modules above", 12, color="#555555")
    d.save(os.path.join(OUT, "module_hierarchy.svg"))


# ======================================================================
# 5. Pipeline timing diagrams
# ======================================================================

CELL_W = 64
CELL_H = 34
ROW_GAP = 8


def timing(name, title, rows, ncycles, arrows=(), notes=(), label_w=200):
    """rows: list of (instruction text, [(cycle, stage, mode), ...])
    mode: None, "stall", "wait", "flush" or "bubble"
    arrows: list of ((row, cycle), (row, cycle), color, label, x_offset)"""
    width = label_w + ncycles * CELL_W + 40
    top = 78
    height = top + len(rows) * (CELL_H + ROW_GAP) + 30 + len(notes) * 20
    d = Drawing(width, height)
    d.text(width / 2, 26, title, 17, weight="bold")

    x0 = label_w + 20
    for c in range(1, ncycles + 1):
        d.text(x0 + (c - 0.5) * CELL_W, 58, f"{c}", 12, color="#555555", weight="bold")
    d.text(label_w + 10, 58, "cycle", 12, anchor="end", color="#555555")

    def cell_xy(row, cycle):
        return x0 + (cycle - 1) * CELL_W, top + row * (CELL_H + ROW_GAP)

    for r, (instr, cells) in enumerate(rows):
        y = top + r * (CELL_H + ROW_GAP)
        d.text(label_w + 5, y + CELL_H / 2, instr, 13, anchor="end",
               color="#222222" if not instr.startswith("(") else "#888888")
        for cycle, stage, mode in cells:
            cx, cy = cell_xy(r, cycle)
            if mode == "bubble":
                d.rect(cx + 2, cy, CELL_W - 4, CELL_H, "#f5f5f5", "#bdbdbd", 1.2, rx=5, dash="4,3")
                d.text(cx + CELL_W / 2, cy + CELL_H / 2, "nop", 11, color="#9e9e9e", italic=True)
                continue
            fill, line = STAGE[stage]
            if mode == "flush":
                d.rect(cx + 2, cy, CELL_W - 4, CELL_H, "#ffcdd2", HAZARD, 2, rx=5)
                d.text(cx + CELL_W / 2, cy + CELL_H / 2 - 7, stage, 12, weight="bold", color=HAZARD)
                d.text(cx + CELL_W / 2, cy + CELL_H / 2 + 8, "flushed", 9, color=HAZARD)
            elif mode in ("stall", "wait", "frozen"):
                col = HAZARD if mode == "stall" else MEM_LINE
                d.rect(cx + 2, cy, CELL_W - 4, CELL_H, fill, col, 2, rx=5, dash="5,3")
                d.text(cx + CELL_W / 2, cy + CELL_H / 2 - 7, stage, 12, weight="bold", color=line)
                d.text(cx + CELL_W / 2, cy + CELL_H / 2 + 8, mode, 9, color=col, weight="bold")
            else:
                d.rect(cx + 2, cy, CELL_W - 4, CELL_H, fill, line, 1.5, rx=5)
                d.text(cx + CELL_W / 2, cy + CELL_H / 2, stage, 13, weight="bold", color=line)

    # arrows are marked with a numbered badge, the notes below explain them
    for (r1, c1), (r2, c2), color, label, xo in arrows:
        ax, ay = cell_xy(r1, c1)
        bx, by = cell_xy(r2, c2)
        if c1 == c2:
            sx = ax + CELL_W / 2 + xo
            d.line([(sx, ay + CELL_H - 4), (sx, by + 4)], color, 2.4)
            d.badge(sx + 14 * (1 if xo >= 0 else -1), ay + CELL_H + 6, label, color)
        else:
            gx = ax + CELL_W            # run along the gap between the columns
            d.line([(ax + CELL_W - 6, ay + CELL_H / 2), (gx, ay + CELL_H / 2),
                    (gx, by + CELL_H / 2), (bx + 4, by + CELL_H / 2)], color, 2.4)
            d.badge(gx, (ay + by) / 2 + CELL_H / 2, label, color)

    ny = top + len(rows) * (CELL_H + ROW_GAP) + 16
    for k, note in enumerate(notes):
        d.text(30, ny + k * 20, note, 12, anchor="start", color="#444444")
    d.save(os.path.join(OUT, name))


def run(first, stages=("IF", "ID", "EX", "MEM", "WB")):
    return [(first + i, s, None) for i, s in enumerate(stages)]


def timing_diagrams():
    timing("timing_ideal.svg", "No hazards: one instruction finishes every cycle",
           [("add  x1, x2, x3", run(1)),
            ("sub  x4, x5, x6", run(2)),
            ("and  x7, x8, x9", run(3)),
            ("or   x10, x11, x12", run(4)),
            ("xor  x13, x14, x15", run(5))],
           9,
           notes=["After the pipeline is full (cycle 5) one instruction finishes every cycle (CPI = 1)."])

    timing("timing_forwarding.svg", "Forwarding: the result is used before it is written back",
           [("add  x1, x2, x3", run(1)),
            ("sub  x4, x1, x5", run(2)),
            ("and  x6, x1, x7", run(3)),
            ("or   x8, x1, x9", run(4))],
           8,
           arrows=[((0, 4), (1, 4), FORWARD, "1", 0),
                   ((0, 5), (2, 5), FORWARD, "2", -12),
                   ((0, 5), (3, 5), WRITEBK, "3", 12)],
           notes=["(1) sub gets x1 from EX/MEM (ForwardA = 10).",
                  "(2) and gets x1 from MEM/WB (ForwardA = 01).",
                  "(3) or reads x1 in ID in the same cycle it is written: the register file passes it through.",
                  "No stall is needed in any of these cases."])

    timing("timing_load_use.svg", "Load-use hazard: one stall cycle",
           [("lw   x1, 0(x2)", run(1)),
            ("add  x3, x1, x4", [(2, "IF", None), (3, "ID", None), (4, "ID", "stall"),
                                 (5, "EX", None), (6, "MEM", None), (7, "WB", None)]),
            ("(bubble)", [(4, "EX", "bubble"), (5, "MEM", "bubble"), (6, "WB", "bubble")]),
            ("or   x5, x6, x7", [(3, "IF", None), (4, "IF", "stall"), (5, "ID", None),
                                 (6, "EX", None), (7, "MEM", None), (8, "WB", None)])],
           9,
           arrows=[((0, 5), (1, 5), FORWARD, "1", 0)],
           notes=["Cycle 3: the hazard unit sees a load in EX whose rd is a source of the instruction in ID.",
                  "PC and IF/ID hold for one cycle and a bubble (nop) goes into EX.",
                  "(1) In cycle 5 the loaded value is forwarded from MEM/WB."])

    timing("timing_branch.svg", "Taken branch: decided in ID, one instruction flushed",
           [("beq  x1, x2, L", run(1)),
            ("next instr (pc+4)", [(2, "IF", "flush"), (3, "ID", "bubble"), (4, "EX", "bubble"),
                                   (5, "MEM", "bubble"), (6, "WB", "bubble")]),
            ("L: target instr", run(3))],
           8,
           arrows=[((0, 2), (2, 3), BRANCH, "1", 0)],
           notes=["Cycle 2: the comparator in ID finds the branch taken. IF.Flush turns the instruction fetched",
                  "in the same cycle into a nop. (1) The PC loads the target. Penalty: 1 cycle (also for jal / jalr)."])

    timing("timing_branch_alu_stall.svg", "Branch right after the instruction that writes its operand",
           [("addi x1, x1, -1", run(1)),
            ("bne  x1, x0, L", [(2, "IF", None), (3, "ID", "stall"), (4, "ID", None),
                                (5, "EX", None), (6, "MEM", None), (7, "WB", None)]),
            ("(bubble)", [(4, "EX", "bubble"), (5, "MEM", "bubble"), (6, "WB", "bubble")]),
            ("next instr (pc+4)", [(3, "IF", "stall"), (4, "IF", "flush")]),
            ("L: target instr", run(5))],
           9,
           arrows=[((0, 4), (1, 4), FORWARD, "1", 0),
                   ((1, 4), (4, 5), BRANCH, "2", 0)],
           notes=["Cycle 3: addi is still in EX, its result does not exist yet, so the branch waits one cycle.",
                  "(1) Cycle 4: the result is forwarded from EX/MEM into the comparator in ID.",
                  "(2) The branch is taken: the PC loads the target and the instruction in IF is flushed."])

    timing("timing_branch_load_stall.svg", "Branch right after a load of its operand: two stall cycles",
           [("lw   x1, 0(x2)", run(1)),
            ("beq  x1, x0, L", [(2, "IF", None), (3, "ID", "stall"), (4, "ID", "stall"),
                                (5, "ID", None), (6, "EX", None), (7, "MEM", None), (8, "WB", None)]),
            ("(bubble)", [(4, "EX", "bubble"), (5, "MEM", "bubble"), (6, "WB", "bubble")]),
            ("(bubble)", [(5, "EX", "bubble"), (6, "MEM", "bubble"), (7, "WB", "bubble")]),
            ("next instr (pc+4)", [(3, "IF", "stall"), (4, "IF", "stall"), (5, "IF", "flush")]),
            ("L: target instr", run(6))],
           10,
           arrows=[((0, 5), (1, 5), WRITEBK, "1", 0),
                   ((1, 5), (5, 6), BRANCH, "2", 0)],
           notes=["Cycle 3: the load is in EX (stall). Cycle 4: the load is in MEM, its data only arrives at the",
                  "end of the cycle (stall). (1) Cycle 5: the value is written back and read through the",
                  "register file. (2) The branch is taken and the PC loads the target."])

    timing("timing_mem_wait.svg", "Data memory with 2 wait states: the whole pipeline freezes",
           [("lw   x1, 0(x2)", [(1, "IF", None), (2, "ID", None), (3, "EX", None),
                                (4, "MEM", "wait"), (5, "MEM", "wait"), (6, "MEM", None), (7, "WB", None)]),
            ("add  x3, x4, x5", [(2, "IF", None), (3, "ID", None), (4, "EX", "frozen"),
                                 (5, "EX", "frozen"), (6, "EX", None), (7, "MEM", None), (8, "WB", None)]),
            ("sub  x6, x7, x8", [(3, "IF", None), (4, "ID", "frozen"), (5, "ID", "frozen"),
                                 (6, "ID", None), (7, "EX", None), (8, "MEM", None), (9, "WB", None)]),
            ("xor  x9, x10, x11", [(4, "IF", "frozen"), (5, "IF", "frozen"), (6, "IF", None),
                                   (7, "ID", None), (8, "EX", None), (9, "MEM", None), (10, "WB", None)])],
           10,
           notes=["Cycles 4 and 5: the data memory has req = 1 but ready = 0. The hazard unit holds PC and all",
                  "pipeline registers (frozen). In cycle 6 ready = 1, the load data is taken and everything moves on."])


# ======================================================================
# 6. Memory handshake waveform
# ======================================================================

def memory_waveform():
    cw = 92                 # cycle width
    x0 = 150
    n = 7
    d = Drawing(x0 + n * cw + 40, 470)
    d.text((x0 + n * cw) / 2 + 60, 26, "Memory handshake (data memory, WAIT_STATES = 2)", 17,
           weight="bold")

    # shade the cycles
    for c in range(n):
        x = x0 + c * cw
        kind = ["wait", "wait", "done", "wait", "wait", "done", ""][c]
        if kind:
            fill = "#ede4f7" if kind == "wait" else "#dff3d6"
            d.rect(x, 55, cw, 330, fill, fill, 0, rx=0)
            d.text(x + cw / 2, 400, kind, 12, weight="bold",
                   color=MEM_LINE if kind == "wait" else BRANCH)
        d.text(x + cw / 2, 48, str(c + 1), 12, color="#555555", weight="bold")
    d.text(x0 - 10, 48, "cycle", 12, anchor="end", color="#555555")
    for c in range(n + 1):
        d.line([(x0 + c * cw, 55), (x0 + c * cw, 385)], "#cfcfcf", 1, dash="3,4", arrow=False)

    def name(y, s):
        d.text(x0 - 15, y, s, 13, anchor="end", weight="bold")

    def bit(y, values, color=DATA):
        hi, lo = y - 14, y + 14
        pts = []
        for c, v in enumerate(values):
            lvl = hi if v else lo
            pts += [(x0 + c * cw, lvl), (x0 + (c + 1) * cw, lvl)]
        d.line(pts, color, 2, arrow=False)

    def bus(y, values, color=DATA):
        c = 0
        while c < len(values):
            v = values[c]
            k = c
            while k + 1 < len(values) and values[k + 1] == v:
                k += 1
            xa, xb = x0 + c * cw, x0 + (k + 1) * cw
            if v is None:
                d.line([(xa, y), (xb, y)], "#9e9e9e", 1.5, arrow=False)
            else:
                d.polygon([(xa + 5, y - 13), (xb - 5, y - 13), (xb, y), (xb - 5, y + 13),
                           (xa + 5, y + 13), (xa, y)], "#ffffff", color, 1.6)
                d.text((xa + xb) / 2, y, v, 12, weight="bold")
            c = k + 1

    # clock
    name(80, "clk")
    pts = []
    for c in range(n):
        x = x0 + c * cw
        pts += [(x, 94), (x, 66), (x + cw / 2, 66), (x + cw / 2, 94), (x + cw, 94)]
    d.line(pts, DATA, 1.8, arrow=False)

    name(130, "req");   bit(130, [1, 1, 1, 1, 1, 1, 0])
    name(175, "we");    bit(175, [0, 0, 0, 1, 1, 1, 0])
    name(220, "addr");  bus(220, ["A0", "A0", "A0", "A1", "A1", "A1", None])
    name(265, "wdata"); bus(265, [None, None, None, "W1", "W1", "W1", None])
    name(310, "ready"); bit(310, [0, 0, 1, 0, 0, 1, 0], BRANCH)
    name(355, "rdata"); bus(355, [None, None, "D0", None, None, None, None], BRANCH)

    d.text(40, 430, "Read: the core keeps req and addr stable until ready. rdata is valid in the cycle where "
           "ready = 1 (cycle 3).", 12, anchor="start", color="#444444")
    d.text(40, 450, "Write: the data is written at the clock edge at the end of the ready cycle (cycle 6). "
           "With WAIT_STATES = 0, ready comes in the same cycle as req.", 12, anchor="start",
           color="#444444")
    d.save(os.path.join(OUT, "memory_handshake.svg"))


# ======================================================================
# 7. Verification flow
# ======================================================================

def verification():
    d = Drawing(1320, 650)
    d.text(660, 28, "Verification flow", 20, weight="bold")

    # ---- program level ----
    d.rect(15, 50, 1290, 375, "#f7fbff", "#90caf9", 1.5, rx=10)
    d.text(30, 70, "Program level (whole core)", 14, anchor="start", weight="bold", color=FORWARD)

    d.box(35, 95, 230, 70, "Directed tests", STAGE["IF"][0], STAGE["IF"][1], size=14,
          sub="8 hand-written .S files")
    d.box(35, 185, 230, 70, "riscv-tests rv32ui", STAGE["EX"][0], STAGE["EX"][1], size=14,
          sub="38 official compliance tests")
    d.box(35, 275, 230, 80, "gen_random_test.py", MEM_FILL, MEM_LINE, size=14,
          sub="random program + RV32I model\n-> self-checking .S (20 seeds)")
    d.box(35, 365, 230, 50, "C programs", STAGE["WB"][0], STAGE["WB"][1], size=14,
          sub="hello.c, c_test.c + crt0, printf")

    d.box(320, 175, 190, 90, "RISC-V GCC", "#ffffff", DATA, size=14,
          sub="link.ld, objcopy,\nbin2hex.py")
    for y in (130, 220, 315, 390):
        d.line([(265, y), (290, y), (290, 220), (320, 220)], DATA, 1.8)
    d.box(560, 175, 150, 90, "hex files", "#ffffff", DATA, size=14,
          sub=".hex  (code)\n.data.hex  (data)")
    d.line([(510, 220), (560, 220)], DATA, 2)

    # tb_top
    d.rect(760, 85, 300, 320, "#ffffff", "#37474f", 2, rx=10)
    d.text(910, 105, "tb_top", 15, weight="bold")
    d.box(785, 125, 250, 70, "riscv_top (DUT)", "#ffffff", DATA, size=13,
          sub="core + instr_mem + data_mem\nIMEM_WAIT / DMEM_WAIT")
    checks = [("TOHOST: result when the store retires", STAGE["WB"]),
              ("memory protocol + reset checks", (UNIT_FILL, UNIT_LINE)),
              ("x0, byte enables, valid bits", (UNIT_FILL, UNIT_LINE)),
              ("PERF + hazard counters", STAGE["EX"])]
    for k, (label, (f, l)) in enumerate(checks):
        d.box(785, 210 + k * 46, 250, 36, label, f, l, size=12, weight="normal")
    d.line([(710, 220), (760, 220)], DATA, 2)

    d.box(1110, 120, 175, 95, "run_tests.py", "#ffffff", DATA, size=14,
          sub="6 wait-state builds\n(0/0 1/0 0/1 1/1 2/3 3/1)\nruns in parallel")
    d.line([(1060, 167), (1110, 167)], DATA, 2)
    d.box(1110, 260, 175, 95, "Summary", STAGE["IF"][0], STAGE["IF"][1], size=14,
          sub="exactly one result line\nconsole compared byte for byte\n+ reset and negative tests")
    d.line([(1197, 215), (1197, 260)], DATA, 2)

    d.text(420, 400, "make test  /  make sweep  /  make regress", 13, color=FORWARD, weight="bold")

    # ---- unit level ----
    d.rect(15, 440, 1290, 195, "#fffaf2", "#ffcc80", 1.5, rx=10)
    d.text(30, 460, "Unit level (one testbench per module)  -  make unit", 14, anchor="start",
           weight="bold", color=CONTROL)
    tbs = [("tb_alu", "EX"), ("tb_alu_control", "EX"), ("tb_forwarding_unit", "EX"),
           ("tb_control", "ID"), ("tb_imm_gen", "ID"), ("tb_branch_unit", "ID"),
           ("tb_hazard_unit", "ID"), ("tb_regfile", "ID"), ("tb_load_store_unit", "MEM"),
           ("tb_pipeline_regs", None), ("tb_memory", "mem")]
    for k, (tb, st) in enumerate(tbs):
        col = k % 6
        row = k // 6
        if st == "mem":
            f, l = MEM_FILL, MEM_LINE
        elif st is None:
            f, l = "#cfd8dc", "#455a64"
        else:
            f, l = STAGE[st]
        d.box(35 + col * 210, 480 + row * 52, 195, 38, tb, f, l, size=12)
    d.text(35, 600, "Directed corner cases + random inputs against reference models  "
           "(about 55,000 checks).", 12, anchor="start", color="#444444")
    d.box(1085, 532, 195, 60, "Mutation check", "#ffebee", HAZARD, size=13,
          sub="21 injected bugs, all caught")
    d.save(os.path.join(OUT, "verification_flow.svg"))


def main():
    os.makedirs(OUT, exist_ok=True)
    datapath()
    overview()
    top_level()
    hierarchy()
    timing_diagrams()
    memory_waveform()
    verification()
    print("diagrams written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
