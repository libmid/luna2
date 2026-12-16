FILE_LIST := rtl/luna_core.f
LINT_CONFIG := verif/lint/verilator.vlt
BUILD_DIR := build obj_dir
TESTS := alu regfile decoder branch ahb_if_master
SRCS := $(shell cat $(FILE_LIST))

.PHONY: lint test clean

lint:
	verilator --lint-only -Wall --sv $(LINT_CONFIG) -f $(FILE_LIST)

test:
	@set -e; for t in $(TESTS); do \
		mkdir -p build/$$t; \
		verilator --cc --exe --build --trace -j 0 --sv -Wall $(LINT_CONFIG) \
			-CFLAGS "-I$(CURDIR)/verif/common" \
			--top-module luna_$$t --Mdir build/$$t -f $(FILE_LIST) verif/unit/tb_$$t.cpp; \
		./build/$$t/Vluna_$$t; \
	done

clean:
	rm -rf $(BUILD_DIR)
