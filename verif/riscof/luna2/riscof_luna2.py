import logging
import os
import shutil
import subprocess

import riscof.utils as utils
from riscof.pluginTemplate import pluginTemplate

logger = logging.getLogger()


class luna2(pluginTemplate):
    __model__ = "luna2"
    __version__ = "0.1.0"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        config = kwargs.get("config")
        if config is None:
            logger.error("Config node for luna2 missing.")
            raise SystemExit(1)
        self.num_jobs = str(config["jobs"] if "jobs" in config else 4)
        self.pluginpath = os.path.abspath(config["pluginpath"])
        self.isa_spec = os.path.abspath(config["ispec"])
        self.platform_spec = os.path.abspath(config["pspec"])
        self.repo_root = os.path.abspath(
            os.path.join(self.pluginpath, "..", "..", "..")
        )
        self.build_dir = os.path.join(self.repo_root, "build", "riscof")
        self.dut_exe = os.path.join(self.build_dir, "Vluna_core_top")
        self.target_run = not ("target_run" in config and config["target_run"] == "0")

    def initialise(self, suite, work_dir, archtest_env):
        self.work_dir = work_dir
        self.suite_dir = suite
        self.compile_cmd = (
            "riscv64-unknown-elf-gcc -march={0} -mabi=ilp32e "
            "-static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles -g "
            "-T "
            + self.pluginpath
            + "/env/link.ld "
            + "-I "
            + self.pluginpath
            + "/env/ "
            + "-I "
            + archtest_env
            + " {1} -o {2} {3}"
        )

    def build(self, isa_yaml, platform_yaml):
        for tool in (
            "verilator",
            "riscv64-unknown-elf-gcc",
            "riscv64-unknown-elf-objcopy",
            "riscv64-unknown-elf-nm",
        ):
            if shutil.which(tool) is None:
                logger.error(tool + ": executable not found.")
                raise SystemExit(1)

        os.makedirs(self.build_dir, exist_ok=True)
        sim_cpp = os.path.join(self.pluginpath, "sim_main.cpp")
        file_list = os.path.join(self.repo_root, "rtl", "luna_core.f")
        lint_cfg = os.path.join(self.repo_root, "verif", "lint", "verilator.vlt")
        cmd = [
            "verilator",
            "--cc",
            "--exe",
            "--build",
            "-j",
            "0",
            "--sv",
            "-Wall",
            lint_cfg,
            "-GRESET_PC=32'h80000000",
            "--top-module",
            "luna_core_top",
            "--Mdir",
            self.build_dir,
            "-f",
            file_list,
            sim_cpp,
        ]
        subprocess.run(cmd, cwd=self.repo_root, check=True)

    def runTests(self, testList):
        makefile_path = os.path.join(self.work_dir, "Makefile." + self.name[:-1])
        if os.path.exists(makefile_path):
            os.remove(makefile_path)
        make = utils.makeUtil(makefilePath=makefile_path)
        make.makeCommand = "make -k -j" + self.num_jobs

        for testname in testList:
            testentry = testList[testname]
            test = testentry["test_path"]
            test_dir = testentry["work_dir"]
            elf = "my.elf"
            bin_file = "my.bin"
            sig_file = os.path.join(test_dir, self.name[:-1] + ".signature")
            compile_macros = " -D" + " -D".join(testentry["macros"])
            cmd = self.compile_cmd.format(
                testentry["isa"].lower(), test, elf, compile_macros
            )

            if self.target_run:
                simcmd = (
                    "riscv64-unknown-elf-objcopy -O binary {0} {1} && "
                    "TOHOST=$$(riscv64-unknown-elf-nm {0} | awk '/ tohost$$/{{print $$1}}') && "
                    "BSIG=$$(riscv64-unknown-elf-nm {0} | awk '/ begin_signature$$/{{print $$1}}') && "
                    "ESIG=$$(riscv64-unknown-elf-nm {0} | awk '/ end_signature$$/{{print $$1}}') && "
                    "{2} {1} $$TOHOST $$BSIG $$ESIG {3}"
                ).format(elf, bin_file, self.dut_exe, sig_file)
            else:
                simcmd = 'echo "NO RUN"'

            execute = "@cd {0}; {1}; {2};".format(test_dir, cmd, simcmd)
            make.add_target(execute)

        make.execute_all(self.work_dir)
        if not self.target_run:
            raise SystemExit(0)
