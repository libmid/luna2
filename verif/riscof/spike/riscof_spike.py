import logging
import os
import shutil

import riscof.utils as utils
from riscof.pluginTemplate import pluginTemplate

logger = logging.getLogger()


class spike(pluginTemplate):
    __model__ = "spike"
    __version__ = "1.1.0"

    def __init__(self, *args, **kwargs):
        sclass = super().__init__(*args, **kwargs)
        config = kwargs.get("config")
        if config is None:
            logger.error("Config node for spike missing.")
            raise SystemExit(1)
        self.num_jobs = str(config["jobs"] if "jobs" in config else 4)
        self.pluginpath = os.path.abspath(config["pluginpath"])
        self.spike_exe = os.path.join(
            config["PATH"] if "PATH" in config else "", "spike"
        )
        self.isa_spec = os.path.abspath(config["ispec"]) if "ispec" in config else ""
        self.platform_spec = (
            os.path.abspath(config["pspec"]) if "pspec" in config else ""
        )
        self.make = config["make"] if "make" in config else "make"
        return sclass

    def initialise(self, suite, work_dir, archtest_env):
        self.suite = suite
        self.work_dir = work_dir
        self.objdump_cmd = "riscv64-unknown-elf-objdump -D {0} > {2};"
        self.compile_cmd = (
            "riscv64-unknown-elf-gcc -march={0} -mabi=ilp32e "
            "-static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles "
            "-T "
            + self.pluginpath
            + "/env/link.ld "
            + "-I "
            + self.pluginpath
            + "/env/ "
            + "-I "
            + archtest_env
        )

    def build(self, isa_yaml, platform_yaml):
        ispec = utils.load_yaml(isa_yaml)["hart0"]
        self.xlen = "64" if 64 in ispec["supported_xlen"] else "32"
        # Tests are still compiled with rv32e so the i here doesnt matter
        self.isa = "rv32i_zicsr"
        for tool in (
            "riscv64-unknown-elf-gcc",
            "riscv64-unknown-elf-objdump",
            self.spike_exe,
            self.make,
        ):
            if shutil.which(tool) is None:
                logger.error(tool + ": executable not found.")
                raise SystemExit(1)

    def runTests(self, testList, cgf_file=None, header_file=None):
        makefile_path = os.path.join(self.work_dir, "Makefile." + self.name[:-1])
        if os.path.exists(makefile_path):
            os.remove(makefile_path)
        make = utils.makeUtil(makefilePath=makefile_path)
        make.makeCommand = self.make + " -j" + self.num_jobs
        for file in testList:
            testentry = testList[file]
            test = testentry["test_path"]
            test_dir = testentry["work_dir"]
            test_name = test.rsplit("/", 1)[1][:-2]
            elf = "ref.elf"

            execute = "@cd " + test_dir + ";"
            compile_cmd = (
                self.compile_cmd.format(testentry["isa"].lower())
                + " "
                + test
                + " -o "
                + elf
                + " -D"
                + " -D".join(testentry["macros"])
                + ";"
            )
            execute += compile_cmd
            execute += self.objdump_cmd.format(elf, self.xlen, "ref.disass")
            sig_file = os.path.join(test_dir, self.name[:-1] + ".signature")
            execute += (
                self.spike_exe
                + " --isa={0} +signature={1} +signature-granularity=4 {2} > {3}.log 2>&1;".format(
                    self.isa, sig_file, elf, test_name
                )
            )
            make.add_target(execute)
        make.execute_all(self.work_dir)
