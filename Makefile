FILE_LIST := rtl/luna_core.f
SOC_FILE_LIST := bench_soc/bench_soc.f
LINT_CONFIG := verif/lint/verilator.vlt
BUILD_DIR := build obj_dir
TESTS := alu regfile branch ahb_if_master
SRCS := $(shell cat $(FILE_LIST))
SOC_SRCS := $(shell cat $(SOC_FILE_LIST))
CPP_SRCS := $(wildcard verif/common/*.h verif/unit/*.cpp)
COREMARK_DIR := bench_soc/sw/coremark
COREMARK_PORT := bench_soc/sw/coremark_port
COREMARK_ITER ?= 1
COREMARK_SRCS := bench_soc/sw/crt0.S \
	$(COREMARK_PORT)/core_portme.c \
	$(wildcard $(COREMARK_DIR)/*.c)

.PHONY: lint lint-soc fmt test sim bench coremark riscof syn area sta pnr pnr-sta clean

lint:
	verilator --lint-only -Wall --sv $(LINT_CONFIG) -f $(FILE_LIST)

lint-soc:
	verilator --lint-only -Wall --sv $(LINT_CONFIG) -f $(FILE_LIST) -f $(SOC_FILE_LIST)

fmt:
	verible-verilog-format --inplace $(SRCS)
	verible-verilog-format --inplace $(SOC_SRCS)
	clang-format -i $(CPP_SRCS)
	uv format

test:
	@set -e; for t in $(TESTS); do \
		mkdir -p build/$$t; \
		verilator --cc --exe --build --trace -j 0 --sv -Wall $(LINT_CONFIG) \
			-CFLAGS "-I$(CURDIR)/verif/common" \
			--top-module luna_$$t --Mdir build/$$t -f $(FILE_LIST) verif/unit/tb_$$t.cpp; \
		./build/$$t/Vluna_$$t; \
	done

sim:
	uv run pytest -s verif/cocotb/test_core.py

coremark:
	mkdir -p build/soc
	verilator --cc --exe --build -j 0 --sv -Wall -O3 \
		$(LINT_CONFIG) --top-module bench_soc_top --Mdir build/soc \
		-f $(FILE_LIST) -f $(SOC_FILE_LIST) bench_soc/verif/tb_bench_soc.cpp
	riscv64-unknown-elf-gcc -march=rv32e_zicsr -mabi=ilp32e -O2 -ffreestanding -nostdlib \
		-DITERATIONS=$(COREMARK_ITER) -DPERFORMANCE_RUN=1 \
		-Ibench_soc/sw -I$(COREMARK_DIR) -I$(COREMARK_PORT) \
		-T bench_soc/sw/link.ld $(COREMARK_SRCS) \
		-o build/soc/coremark.elf
	riscv64-unknown-elf-size build/soc/coremark.elf
	riscv64-unknown-elf-objcopy -O binary build/soc/coremark.elf build/soc/coremark.bin
	python3 bench_soc/scripts/bin2hex.py build/soc/coremark.bin build/soc/coremark.hex
	./build/soc/Vbench_soc_top +hex=build/soc/coremark.hex

riscof:
	cd verif/riscof && riscof run --config=config.ini \
		--suite=riscv-arch-test/riscv-test-suite/ \
		--env=riscv-arch-test/riscv-test-suite/env \
		--no-browser

syn:
	mkdir -p build/syn
	sv2v $(SRCS) -w build/syn/luna_core.v
	yosys -q -l build/syn/synth.log -p "read_verilog build/syn/luna_core.v; script syn/synth.ys"

area: syn
	python3 syn/report_area.py build/syn/synth.log syn/pdk/gf180mcu_fd_sc_mcu7t5v0__tt_025C_5v00.lib

sta: syn
	sta -exit syn/sta.tcl

pnr-sta: syn
	librelane --dockerized --pdk gf180mcuD --to OpenROAD.STAPrePNR syn/openlane/config.json

pnr: syn
	librelane --dockerized --pdk gf180mcuD syn/openlane/config.json

clean:
	rm -rf $(BUILD_DIR)
