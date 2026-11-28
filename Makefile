# Five-stage RISC-V core
#
# Running tests (only Icarus Verilog + Python needed):
#   make                    unit tests + all programs (no wait states and imem 2 / dmem 3)
#   make unit               unit testbench for every RTL module
#   make directed           hand-written assembly tests
#   make compliance         official riscv-tests (rv32ui)
#   make random             random self-checking programs
#   make test               directed + compliance + random
#   make sweep              all programs with 6 different wait-state settings
#   make reset-test         directed, compliance and C programs with a reset in the middle
#   make negative           programs that must FAIL (checks the test flow itself)
#   make regress            lint + unit + sweep + reset-test + negative
#   make lint               Verilator lint
#
# Debugging one program:
#   make run  PROG=tests/directed/hex/fib_test.hex   print every register write
#   make wave PROG=tests/directed/hex/fib_test.hex   dump build/wave.vcd
#
# C programs (prints go to the simulator window):
#   make hello              run Hello World written in C
#   make c                  run all C programs (output is checked)
#   make c-hex              rebuild them (needs a RISC-V GCC)
#
# Performance:
#   make perf               CPI of all programs with 16 wait-state settings,
#                           tables in build/perf_report.md, charts in docs/images
#
# Second simulator (needs Verilator 5):
#   make verilator          all programs on Verilator builds
#
# Synthesis (needs Yosys with the slang frontend, e.g. pip install yowasp-yosys):
#   make synth              generic gate-level synthesis of riscv_core + statistics
#   make synth-xilinx       mapping to Xilinx 7-series LUTs / flip-flops
#
# Rebuilding the programs (needs a RISC-V GCC):
#   make hex                directed tests
#   make compliance-hex RISCV_TESTS=/path/to/riscv-tests
#   make random-hex SEEDS="1 2 3"

# RTL files in compile order (the package first). The same list is used by
# iverilog -c rtl/files.f and verilator -f rtl/files.f.
RTL = $(shell cat rtl/files.f)

# the core without the memory models (what you would put on an FPGA / chip)
CORE_RTL = $(filter-out rtl/instr_mem.sv rtl/data_mem.sv rtl/riscv_top.sv,$(RTL))

UNIT_TESTS = tb_alu tb_alu_control tb_control tb_imm_gen tb_branch_unit \
             tb_forwarding_unit tb_hazard_unit tb_load_store_unit tb_regfile \
             tb_pipeline_regs tb_memory

DIRECTED = alu_test forward_test load_use_test branch_test branch_hazard_test \
           mem_test fib_test sort_test

# rv32ui tests, all except fence_i (needs self-modifying code, which separate
# instruction and data memories cannot do)
COMPLIANCE = simple add addi and andi auipc beq bge bgeu blt bltu bne jal jalr \
             lb lbu lh lhu lw lui or ori sb sh sw sll slli slt slti sltiu sltu \
             sra srai srl srli sub xor xori

C_PROGS = hello c_test

# programs that must fail, see tests/negative/README.md
NEG_C   = fake_pass wrong_output extra_output
NEG_ASM = tohost_byte timeout

# cycle after which make reset-test resets the core again
RESET_POINTS = 3 7 13 29 41 97

SEEDS ?= $(shell seq 1 20)

# wait-state settings: <imem>_<dmem>
CONFIGS       ?= 0_0 2_3
SWEEP_CONFIGS  = 0_0 1_0 0_1 1_1 2_3 3_1
PERF_CONFIGS   = $(foreach i,0 1 2 3,$(foreach d,0 1 2 3,$(i)_$(d)))

IVERILOG = iverilog -g2012
VVP      = vvp -n
RUN      = python3 scripts/run_tests.py
VERILATOR = verilator
YOSYS    ?= yowasp-yosys

CROSS      ?= riscv64-unknown-elf-
CC          = $(CROSS)gcc
OBJCOPY     = $(CROSS)objcopy
OBJDUMP     = $(CROSS)objdump
CFLAGS      = -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -T tests/link.ld
C_CFLAGS    = -march=rv32i -mabi=ilp32 -O2 -ffreestanding -nostdlib -nostartfiles -mno-relax \
              -Wall -Wextra --param=min-pagesize=0 -T tests/c/link.ld
RISCV_TESTS ?= riscv-tests

PROG ?= tests/directed/hex/fib_test.hex

.PHONY: all unit directed compliance random c hello test sweep reset-test negative regress perf lint run wave \
        verilator synth synth-xilinx hex compliance-hex random-hex c-hex negative-hex clean
.SECONDARY:

all: unit test

# ------------------------------------------------------------ simulators

build build/unit build/directed build/rt build/random build/c build/negative:
	mkdir -p $@

# build/sim_w2_3 = imem 2 wait states, dmem 3 wait states
build/sim_w%: $(RTL) tb/tb_top.sv | build
	$(IVERILOG) -s tb_top -o $@ \
		-P tb_top.IMEM_WAIT=$(word 1,$(subst _, ,$*)) \
		-P tb_top.DMEM_WAIT=$(word 2,$(subst _, ,$*)) \
		$(RTL) tb/tb_top.sv

build/unit/%: tb/unit/%.sv $(RTL) | build/unit
	$(IVERILOG) -s $* -o $@ $(RTL) $<

# ------------------------------------------------------------ tests

# A unit test passes only if the simulator exits normally, prints exactly one
# result line, that line is PASS, and there is no error message.
unit: $(addprefix build/unit/,$(UNIT_TESTS))
	@fail=0; \
	for t in $(UNIT_TESTS); do \
	  out=$$($(VVP) build/unit/$$t 2>&1); code=$$?; \
	  echo "$$out" | grep -E "^(PASS|FAIL|ERROR|FATAL)|^  "; \
	  results=$$(echo "$$out" | grep -cE "^(PASS|FAIL)"); \
	  if [ $$code -ne 0 ] || [ $$results -ne 1 ] || ! echo "$$out" | grep -q "^PASS" || \
	     echo "$$out" | grep -qE "^(ERROR|FATAL)"; then \
	    echo "  $$t: not passed (exit code $$code, $$results result lines)"; fail=1; \
	  fi; \
	done; \
	if [ $$fail -eq 0 ]; then echo "All unit tests passed."; else echo "Unit tests FAILED."; exit 1; fi

# make run / wave / hello end with an error (exit status 1) if the program does not pass
CHECK_LOG = code=$$?; grep -v "Not enough words\|finish called" build/one.log; \
            [ $$code -eq 0 ] && [ $$(grep -c "^PASS" build/one.log) -eq 1 ] && \
            ! grep -qE "^(FAIL|ERROR|FATAL)" build/one.log

directed: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/directed/hex

compliance: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/riscv-tests/hex

random: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/random/hex

c: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/c/hex

hello: build/sim_w0_0
	@$(VVP) build/sim_w0_0 +HEX=tests/c/hex/hello.hex +DHEX=tests/c/hex/hello.data.hex > build/one.log 2>&1; \
		$(CHECK_LOG)

SUITES = tests/directed/hex tests/riscv-tests/hex tests/random/hex tests/c/hex

test: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) $(SUITES)

sweep: $(addprefix build/sim_w,$(SWEEP_CONFIGS))
	$(RUN) $(addprefix --sim ,$^) $(SUITES)

reset-test: build/sim_w0_0 build/sim_w2_3
	@for n in $(RESET_POINTS); do \
	  printf "reset after %3s cycles: " $$n; \
	  $(RUN) --plusargs "+RESET_AT=$$n" --sim build/sim_w0_0 --sim build/sim_w2_3 \
	         tests/directed/hex tests/riscv-tests/hex tests/c/hex > build/reset_$$n.log || \
	    { echo; tail -20 build/reset_$$n.log; exit 1; }; \
	  tail -1 build/reset_$$n.log; \
	done

negative: build/sim_w0_0 build/sim_w2_3
	$(RUN) --expect-fail --plusargs "+MAX_CYCLES=2000" --sim build/sim_w0_0 --sim build/sim_w2_3 \
		tests/negative/hex
	@echo "Self-test of the TOHOST check: an unknown (X) byte enable must fail"
	$(RUN) --expect-fail --expect-reason "TOHOST was not written with sw" --plusargs "+SELFTEST_BE_X" \
		--sim build/sim_w0_0 tests/riscv-tests/hex/simple.hex

regress: lint unit sweep reset-test negative

perf: $(addprefix build/sim_w,$(PERF_CONFIGS))
	$(RUN) $(addprefix --sim ,$^) --csv build/perf.csv $(SUITES) > build/perf_runs.log || \
		{ tail -30 build/perf_runs.log; exit 1; }
	@tail -1 build/perf_runs.log
	python3 scripts/perf_report.py build/perf.csv --programs $(SUITES) --configs "$(PERF_CONFIGS)" \
		--images docs/images -o build/perf_report.md

lint:
	$(VERILATOR) --lint-only -Wall --top-module riscv_top $(RTL)

# ------------------------------------------------------------ Verilator

# build/vsim_w2_3 = Verilator build with imem 2 / dmem 3 wait states
build/vsim_w%: $(RTL) tb/tb_top.sv | build
	$(VERILATOR) --binary --timing -j 0 -Wno-fatal -Wno-lint -Wno-style --top-module tb_top \
		-GIMEM_WAIT=$(word 1,$(subst _, ,$*)) -GDMEM_WAIT=$(word 2,$(subst _, ,$*)) \
		--Mdir build/verilator_w$* -o ../vsim_w$* $(RTL) tb/tb_top.sv > build/verilator_w$*.log

verilator: $(addprefix build/vsim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) $(SUITES)

# ------------------------------------------------------------ synthesis

synth: | build
	$(YOSYS) -q -l build/synth.log -p "read_slang --threads 1 $(CORE_RTL) --top riscv_core; \
		synth -top riscv_core -flatten; check -assert; tee -o build/synth_stat.txt stat"
	@grep -E "cells|DFF|wire bits" build/synth_stat.txt
	@echo "Full report: build/synth_stat.txt"

synth-xilinx: | build
	$(YOSYS) -q -l build/synth_xilinx.log -p "read_slang --threads 1 $(CORE_RTL) --top riscv_core; \
		synth_xilinx -top riscv_core -flatten; tee -o build/synth_xilinx_stat.txt stat"
	@grep -E "cells|LUT|FD|CARRY|MUXF" build/synth_xilinx_stat.txt
	@echo "Full report: build/synth_xilinx_stat.txt"

run: build/sim_w0_0
	@$(VVP) build/sim_w0_0 +HEX=$(PROG) +TRACE +STATS \
		$(if $(wildcard $(PROG:.hex=.data.hex)),+DHEX=$(PROG:.hex=.data.hex)) > build/one.log 2>&1; \
		$(CHECK_LOG)

wave: build/sim_w0_0
	@$(VVP) build/sim_w0_0 +HEX=$(PROG) +VCD \
		$(if $(wildcard $(PROG:.hex=.data.hex)),+DHEX=$(PROG:.hex=.data.hex)) > build/one.log 2>&1; \
		$(CHECK_LOG)
	@echo "Waveform written to build/wave.vcd (open it with gtkwave)"

# ------------------------------------------------------------ programs

# elf -> <name>.hex (code) and <name>.data.hex (data, only if there is any)
define elf2hex
	$(OBJCOPY) -O binary -j .text $(1) $(1:.elf=.bin)
	python3 scripts/bin2hex.py $(1:.elf=.bin) $(2).hex
	$(OBJCOPY) -O binary -j .data $(1) $(1:.elf=.dbin)
	if [ -s $(1:.elf=.dbin) ]; then python3 scripts/bin2hex.py $(1:.elf=.dbin) $(2).data.hex; \
	else rm -f $(2).data.hex; fi
	$(OBJDUMP) -d $(1) > $(1:.elf=.dump)
endef

hex: $(patsubst %,tests/directed/hex/%.hex,$(DIRECTED))

build/directed/%.elf: tests/directed/%.S tests/directed/macros.h tests/link.ld | build/directed
	$(CC) $(CFLAGS) -Itests/directed -o $@ $<

tests/directed/hex/%.hex: build/directed/%.elf
	$(call elf2hex,$<,tests/directed/hex/$*)

compliance-hex: $(patsubst %,tests/riscv-tests/hex/%.hex,$(COMPLIANCE))

build/rt/%.elf: $(RISCV_TESTS)/isa/rv32ui/%.S tests/riscv-tests/env/riscv_test.h tests/link.ld | build/rt
	$(CC) $(CFLAGS) -Itests/riscv-tests/env -I$(RISCV_TESTS)/isa/macros/scalar -o $@ $<

tests/riscv-tests/hex/%.hex: build/rt/%.elf
	$(call elf2hex,$<,tests/riscv-tests/hex/$*)

random-hex: $(patsubst %,tests/random/hex/random_%.hex,$(SEEDS))

tests/random/random_%.S: scripts/gen_random_test.py
	python3 scripts/gen_random_test.py --seed $* -o $@

build/random/%.elf: tests/random/%.S tests/directed/macros.h tests/link.ld | build/random
	$(CC) $(CFLAGS) -Itests/directed -o $@ $<

tests/random/hex/%.hex: build/random/%.elf
	$(call elf2hex,$<,tests/random/hex/$*)

c-hex: $(patsubst %,tests/c/hex/%.hex,$(C_PROGS))

build/c/%.elf: tests/c/%.c tests/c/crt0.S tests/c/console.c tests/c/console.h tests/c/link.ld | build/c
	$(CC) $(C_CFLAGS) -o $@ tests/c/crt0.S tests/c/console.c $< -lgcc

tests/c/hex/%.hex: build/c/%.elf
	$(call elf2hex,$<,tests/c/hex/$*)

negative-hex: $(patsubst %,tests/negative/hex/%.hex,$(NEG_C) $(NEG_ASM))

build/negative/%.elf: tests/negative/%.c tests/c/crt0.S tests/c/console.c tests/c/console.h tests/c/link.ld | build/negative
	$(CC) $(C_CFLAGS) -Itests/c -o $@ tests/c/crt0.S tests/c/console.c $< -lgcc

build/negative/%.elf: tests/negative/%.S tests/link.ld | build/negative
	$(CC) $(CFLAGS) -o $@ $<

tests/negative/hex/%.hex: build/negative/%.elf
	$(call elf2hex,$<,tests/negative/hex/$*)

clean:
	rm -rf build
