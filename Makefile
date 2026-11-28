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
#   make regress            lint + unit + sweep (everything)
#   make lint               Verilator lint
#
# Debugging one program:
#   make run  PROG=tests/directed/hex/fib_test.hex   print every register write
#   make wave PROG=tests/directed/hex/fib_test.hex   dump build/wave.vcd
#
# Rebuilding the programs (needs a RISC-V GCC):
#   make hex                directed tests
#   make compliance-hex RISCV_TESTS=/path/to/riscv-tests
#   make random-hex SEEDS="1 2 3"

RTL = rtl/riscv_pkg.sv \
      rtl/pc_reg.sv \
      rtl/if_id_reg.sv \
      rtl/control.sv \
      rtl/regfile.sv \
      rtl/imm_gen.sv \
      rtl/branch_unit.sv \
      rtl/hazard_unit.sv \
      rtl/id_ex_reg.sv \
      rtl/alu_control.sv \
      rtl/alu.sv \
      rtl/forwarding_unit.sv \
      rtl/ex_mem_reg.sv \
      rtl/load_store_unit.sv \
      rtl/mem_wb_reg.sv \
      rtl/riscv_core.sv \
      rtl/instr_mem.sv \
      rtl/data_mem.sv \
      rtl/riscv_top.sv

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

SEEDS ?= $(shell seq 1 20)

# wait-state settings: <imem>_<dmem>
CONFIGS       ?= 0_0 2_3
SWEEP_CONFIGS  = 0_0 1_0 0_1 1_1 2_3 3_1

IVERILOG = iverilog -g2012
VVP      = vvp -n
RUN      = python3 scripts/run_tests.py

CROSS      ?= riscv64-unknown-elf-
CC          = $(CROSS)gcc
OBJCOPY     = $(CROSS)objcopy
OBJDUMP     = $(CROSS)objdump
CFLAGS      = -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -T tests/link.ld
RISCV_TESTS ?= ../../cva6/tmp/riscv-tests

PROG ?= tests/directed/hex/fib_test.hex

.PHONY: all unit directed compliance random test sweep regress lint run wave \
        hex compliance-hex random-hex clean
.SECONDARY:

all: unit test

# ------------------------------------------------------------ simulators

build build/unit build/directed build/rt build/random:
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

unit: $(addprefix build/unit/,$(UNIT_TESTS))
	@fail=0; \
	for t in $(UNIT_TESTS); do \
	  out=$$($(VVP) build/unit/$$t); \
	  echo "$$out" | grep -E "^(PASS|FAIL)|^  "; \
	  echo "$$out" | grep -q "^PASS" || fail=1; \
	done; \
	if [ $$fail -eq 0 ]; then echo "All unit tests passed."; else echo "Unit tests FAILED."; exit 1; fi

directed: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/directed/hex

compliance: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/riscv-tests/hex

random: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/random/hex

test: $(addprefix build/sim_w,$(CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/directed/hex tests/riscv-tests/hex tests/random/hex

sweep: $(addprefix build/sim_w,$(SWEEP_CONFIGS))
	$(RUN) $(addprefix --sim ,$^) tests/directed/hex tests/riscv-tests/hex tests/random/hex

regress: lint unit sweep

lint:
	verilator --lint-only -Wall --top-module riscv_top $(RTL)

run: build/sim_w0_0
	$(VVP) build/sim_w0_0 +HEX=$(PROG) +TRACE +STATS \
		$(if $(wildcard $(PROG:.hex=.data.hex)),+DHEX=$(PROG:.hex=.data.hex))

wave: build/sim_w0_0
	$(VVP) build/sim_w0_0 +HEX=$(PROG) +VCD \
		$(if $(wildcard $(PROG:.hex=.data.hex)),+DHEX=$(PROG:.hex=.data.hex))
	@echo "Waveform written to build/wave.vcd (open it with gtkwave)"

# ------------------------------------------------------------ programs

# elf -> <name>.hex (code) and <name>.data.hex (data, only if there is any)
define elf2hex
	$(OBJCOPY) -O binary -j .text $(1) $(1:.elf=.bin)
	python3 scripts/bin2hex.py $(1:.elf=.bin) $(2).hex
	$(OBJCOPY) -O binary -j .data $(1) $(1:.elf=.dbin)
	if [ -s $(1:.elf=.dbin) ]; then python3 scripts/bin2hex.py $(1:.elf=.dbin) $(2).data.hex; fi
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

clean:
	rm -rf build
