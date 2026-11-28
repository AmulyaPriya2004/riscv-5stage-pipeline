# Documentation

| Page | Contents |
|------|----------|
| [simulation_and_implementation.md](simulation_and_implementation.md) | **start here**: install the tools, run tests, waveforms, your own program, C programs (Hello World), Verilator, synthesis and FPGA steps |
| [performance.md](performance.md) | CPI counter, where the cycles go, branches in ID vs EX, memory wait states, ideas to make it faster |
| [instruction_set.md](instruction_set.md) | all 37 instructions: formats, encodings, operations, cycles, which tests check them, unsupported and pseudo-instructions |
| [architecture.md](architecture.md) | stages, datapath, every module and its ports, control signals, naming rules, memory map, limitations |
| [hazards.md](hazards.md) | forwarding, load-use stall, branches in ID, branch stalls, memory freeze, priority, with cycle diagrams |
| [memory_interface.md](memory_interface.md) | request / ready handshake, timing, byte lanes, memory models |
| [verification.md](verification.md) | unit tests, directed / compliance / random programs, checkers, coverage, mutation check |
| [development_log.md](development_log.md) | everything that was done, in order, with the reasons and problems found |

## Diagrams

All diagrams are in [images/](images/). They are drawn by
[diagrams/make_diagrams.py](diagrams/make_diagrams.py), so they can be updated together with the
design:

```sh
python3 docs/diagrams/make_diagrams.py
```

The colors are the same everywhere:

| Color | Meaning |
|-------|---------|
| green  | IF stage |
| gray   | ID stage |
| blue   | EX stage, forwarding wires |
| yellow | MEM stage |
| red    | WB stage, stall / flush signals |
| orange | control units (control, ALU control, hazard and forwarding unit) |
| purple | memories, write-back wire |
| dark   | pipeline registers |

| Diagram | File |
|---------|------|
| Pipeline overview | [images/pipeline_overview.svg](images/pipeline_overview.svg) |
| Full datapath | [images/datapath.svg](images/datapath.svg) |
| Top level | [images/top_level.svg](images/top_level.svg) |
| Module hierarchy | [images/module_hierarchy.svg](images/module_hierarchy.svg) |
| No hazard / forwarding / load-use | [timing_ideal](images/timing_ideal.svg), [timing_forwarding](images/timing_forwarding.svg), [timing_load_use](images/timing_load_use.svg) |
| Branches | [timing_branch](images/timing_branch.svg), [timing_branch_alu_stall](images/timing_branch_alu_stall.svg), [timing_branch_load_stall](images/timing_branch_load_stall.svg) |
| Memory | [memory_handshake](images/memory_handshake.svg), [timing_mem_wait](images/timing_mem_wait.svg) |
| Verification flow | [images/verification_flow.svg](images/verification_flow.svg) |
| Performance charts | [perf_cpi_breakdown](images/perf_cpi_breakdown.svg), [perf_wait_states](images/perf_wait_states.svg) (drawn by `make perf` / `scripts/perf_report.py`) |
