# Memory interface

The core has two memory ports: one for instructions (used in IF) and one for data (used in MEM).
Both use the same simple request / ready handshake, so the memories can take as many cycles as
they need.

![Top level](images/top_level.svg)

## Signals

| Signal | Dir (core) | Instruction port | Data port | Description |
|--------|-----------|:---:|:---:|-------------|
| `req`   | out | `imem_req`   | `dmem_req`   | request is valid |
| `addr`  | out | `imem_addr`  | `dmem_addr`  | byte address |
| `we`    | out | -            | `dmem_we`    | 1 = write |
| `be`    | out | -            | `dmem_be`    | byte enables (bit i = byte lane i) |
| `wdata` | out | -            | `dmem_wdata` | write data, already on the right byte lanes |
| `rdata` | in  | `imem_rdata` | `dmem_rdata` | read data (whole word), valid when `ready` is high |
| `ready` | in  | `imem_ready` | `dmem_ready` | the request is done in this cycle |

## Rules

1. The core raises `req` and keeps `addr`, `we`, `be` and `wdata` stable until it sees `ready`.
2. The memory raises `ready` when it is done.
   - Read: `rdata` is valid in that same cycle, and only then (the memory models here return the
     garbage value `0xBADBAD00` in every other cycle, so the tests check that the core respects this).
   - Write: the data is written at the clock edge at the end of that cycle.
3. With zero wait states `ready` comes in the same cycle as `req`.
4. If `req` is high again in the next cycle, that is a new request.
5. Reset cancels a waiting request. While reset is high the core sends no data request.

![Memory handshake](images/memory_handshake.svg)

## What the core does while waiting

While `req && !ready` on either port, the hazard unit freezes the whole pipeline: PC, IF/ID,
ID/EX, EX/MEM and MEM/WB all keep their values. That way the request stays stable (rule 1) and
nothing else changes either.

![Memory wait](images/timing_mem_wait.svg)

**A finished access is kept, not repeated.** The two memories work at the same time, so one can
finish while the pipeline is still frozen because of the other one:

- **Data side** (`dmem_done`, `dmem_rdata_q` in `riscv_core.sv`): if the data access finishes while
  the instruction memory is still waiting, the MEM stage remembers it, does not send it again, and
  keeps the load data until the pipeline moves on. Without this, a finished store was sent again
  in every frozen cycle. For RAM that is harmless, but the console printed every character up to
  three times with wait states; the C Hello World test found it.
- **Instruction side** (`fetch_done`, `fetch_instr_q`): if a fetch finishes while IF/ID is held
  (a stall, or the data memory is still waiting), the instruction is kept and not fetched again.
  Fetching twice gives the same instruction, so this is about speed, not correctness: it saves
  8.5-13 % of the cycles of `fib_test` with 1-3 instruction wait states (see
  [performance.md](performance.md)).

## Simulation devices

Two addresses in the data memory range are watched by the testbench (`tb_top.sv`):

| Address | Name | A store here ... |
|---------|------|------------------|
| `0x0FF8` | CONSOLE | prints the low byte as a character (used by `printf` in the C programs). Needs byte enable 0 |
| `0x0FFC` | TOHOST | ends the program: 1 = pass, `(n << 1) \| 1` = check `n` failed. Must be written with `sw` (all 4 byte enables) |

## Byte lanes

`load_store_unit.sv` does the byte placement, so the memory only has to look at the byte enables.

| Store | `addr[1:0]` | `dmem_be` | `dmem_wdata` |
|-------|:-----------:|:---------:|--------------|
| `sb`  | 0 / 1 / 2 / 3 | 0001 / 0010 / 0100 / 1000 | the byte copied to all 4 lanes |
| `sh`  | 0 / 2 | 0011 / 1100 | the half copied to both halves |
| `sw`  | 0 | 1111 | the word |

For loads, the memory returns the whole word and the core shifts the addressed byte/half down and
sign extends (`lb`, `lh`) or zero extends (`lbu`, `lhu`) it. Misaligned accesses are not supported.

## Memory models

`instr_mem.sv` and `data_mem.sv` are simple models used for simulation:

- `DEPTH` words (1024 = 4 KB). Only address bits `[11:2]` are used.
- `WAIT_STATES`: a counter (a full integer, so any value works) counts the cycles a request has
  waited, `ready = req && (count == WAIT_STATES)`. The counter starts again after `ready` or when
  `req` goes low.
- Reads are combinational in the ready cycle; in every other cycle `rdata` is `0xBADBAD00` on
  purpose. Writes use the byte enables.
- The testbench fills them with `$readmemh`.

`riscv_top.sv` connects the core to both models. Its parameters `IMEM_WAIT` and `DMEM_WAIT` set the
wait states, and the test flow runs every program with six settings:
`0/0, 1/0, 0/1, 1/1, 2/3, 3/1` (instruction / data).

## How it is checked

- `tb_memory` checks the ready timing for 0, 2, 3 and 256 wait states, that the counter restarts
  when `req` drops, garbage read data outside the ready cycle, byte enables, and that nothing is
  written before `ready`.
- `tb_top` has a protocol checker: if a request was waiting in the last cycle, it must still be
  there with the same address (and data for writes). A broken stall makes it print
  `ERROR: data request changed while waiting`.
- `make sweep` runs all 68 programs with all six wait-state settings.
- `tb_top` also checks that a kept fetch is not requested again, and that there is no data
  request while reset is high. `make reset-test` resets the core in the middle of programs.
- The C programs compare their printed output with an expected file, so a store that happens twice
  (a doubled character) makes them fail.
