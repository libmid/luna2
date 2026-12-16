#pragma once

#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>

template <typename Dut> struct Sim {
  Dut *dut;
  VerilatedVcdC *trace;
  uint64_t sim_time;

  Sim(int argc, char **argv, const char *vcd_path)
      : dut(new Dut), trace(new VerilatedVcdC), sim_time(0) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);
    dut->trace(trace, 99);
    trace->open(vcd_path);
  }

  ~Sim() {
    if (trace) {
      trace->dump(sim_time);
      trace->close();
      delete trace;
    }
    delete dut;
  }

  Dut *operator->() const { return dut; }

  void eval_dump() {
    dut->eval();
    trace->dump(sim_time++);
  }

  void dump(uint64_t step_size) {
    trace->dump(sim_time);
    sim_time += step_size;
  }

  [[noreturn]] void fail(const char *fmt, ...) {
    std::va_list args;
    va_start(args, fmt);
    std::vfprintf(stderr, fmt, args);
    va_end(args);
    std::fputc('\n', stderr);
    if (trace) {
      trace->dump(sim_time);
      trace->close();
      delete trace;
      trace = nullptr;
    }
    delete dut;
    dut = nullptr;
    std::exit(1);
  }
};
