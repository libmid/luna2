FILE_LIST := rtl/luna_core.f
LINT_CONFIG := verif/lint/verilator.vlt
BUILD_DIR := build obj_dir
SRCS := $(shell cat $(FILE_LIST))

.PHONY: lint clean

lint:
	verilator --lint-only -Wall --sv $(LINT_CONFIG) -f $(FILE_LIST)

clean:
	rm -rf $(BUILD_DIR)
