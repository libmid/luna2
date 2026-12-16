#include "Vluna_ahb_if_master.h"
#include "ahb_slave.h"
#include "tb_sim.h"
#include <cstdint>
#include <cstdio>
#include <deque>
#include <random>

struct RespItem {
  uint32_t data;
  bool err;
};

static void step(Sim<Vluna_ahb_if_master> &sim, AhbSlave &slave,
                 std::deque<RespItem> &expected_queue, bool rst_n,
                 bool req_valid, uint32_t req_addr, bool flush, bool resp_ready,
                 bool hready_in) {
  sim->clk_i = 0;
  sim->rst_ni = rst_n ? 1 : 0;
  sim->req_valid_i = req_valid ? 1 : 0;
  sim->req_addr_i = req_addr;
  sim->flush_i = flush ? 1 : 0;
  sim->resp_ready_i = resp_ready ? 1 : 0;
  sim->hready_i = hready_in ? 1 : 0;
  sim->hrdata_i = slave.rdata();
  sim->hresp_i = slave.hresp();
  sim->eval();

  char err_buf[256];
  if (!slave.check_if_protocol(rst_n, sim->htrans_o, sim->haddr_o, sim->hsize_o,
                               sim->hburst_o, sim->hprot_o, sim->hwrite_o,
                               err_buf, sizeof(err_buf))) {
    sim.fail("%s", err_buf);
  }

  if (rst_n && sim->resp_valid_o) {
    if (expected_queue.empty()) {
      sim.fail("[FAIL] Unexpected resp_valid data=0x%08x err=%u",
               sim->resp_data_o, sim->resp_err_o);
    }
    const RespItem &exp = expected_queue.front();
    if (sim->resp_data_o != exp.data || sim->resp_err_o != (exp.err ? 1 : 0)) {
      sim.fail("[FAIL] resp mismatch data=0x%08x(exp 0x%08x) err=%u(exp %u)",
               sim->resp_data_o, exp.data, sim->resp_err_o, exp.err ? 1 : 0);
    }
  }

  bool do_req = rst_n && !flush && req_valid && (sim->req_ready_o != 0);
  bool do_pop = rst_n && !flush && (sim->resp_valid_o != 0) && resp_ready;
  uint8_t cur_htrans = sim->htrans_o;
  uint32_t cur_haddr = sim->haddr_o;

  sim.dump(5);

  sim->clk_i = 1;
  sim->eval();
  sim.dump(5);

  if (!rst_n) {
    expected_queue.clear();
  } else if (flush) {
    expected_queue.clear();
  } else {
    if (do_pop) {
      expected_queue.pop_front();
    }
    if (do_req) {
      expected_queue.push_back(
          {AhbSlave::default_read(req_addr), AhbSlave::default_err(req_addr)});
    }
  }
  slave.on_posedge(rst_n, hready_in, cur_htrans, cur_haddr);

  sim->clk_i = 0;
  sim->eval();
}

int main(int argc, char **argv) {
  Sim<Vluna_ahb_if_master> sim(argc, argv,
                               "build/ahb_if_master/ahb_if_master.vcd");
  AhbSlave slave;
  std::deque<RespItem> expected_queue;

  for (int i = 0; i < 3; i++) {
    step(sim, slave, expected_queue, false, false, 0, false, false, true);
  }

  uint32_t pc = 0x000000f0u;
  for (int i = 0; i < 8; i++) {
    bool req_v = (i < 6);
    step(sim, slave, expected_queue, true, req_v, pc, false, true, true);
    if (req_v && sim->req_ready_o) {
      pc += 4;
    }
  }
  while (!expected_queue.empty()) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }

  pc = 0x00000200u;
  for (int i = 0; i < 8; i++) {
    step(sim, slave, expected_queue, true, true, pc, false, false, true);
    if (sim->req_ready_o) {
      pc += 4;
    }
  }
  for (int i = 0; i < 10; i++) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }
  if (!expected_queue.empty()) {
    sim.fail("[FAIL] Queue not drained after backpressure test");
  }

  pc = 0x00000400u;
  for (int i = 0; i < 16; i++) {
    bool hready_in = (i % 3 == 0);
    step(sim, slave, expected_queue, true, i < 10, pc, false, true, hready_in);
    if (i < 10 && sim->req_ready_o) {
      pc += 4;
    }
  }
  while (!expected_queue.empty()) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }

  step(sim, slave, expected_queue, true, true, 0x00000800u, false, true, true);
  step(sim, slave, expected_queue, true, true, 0x00000804u, false, true, true);
  step(sim, slave, expected_queue, true, true, 0x00000808u, true, true, true);
  pc = 0x00001000u;
  for (int i = 0; i < 6; i++) {
    step(sim, slave, expected_queue, true, i < 4, pc, false, true, true);
    if (i < 4 && sim->req_ready_o) {
      pc += 4;
    }
  }
  while (!expected_queue.empty()) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }

  step(sim, slave, expected_queue, true, true, 0x00001400u, false, true, true);
  step(sim, slave, expected_queue, true, true, 0x00001404u, false, true, false);
  step(sim, slave, expected_queue, true, true, 0x00001408u, true, true, false);
  step(sim, slave, expected_queue, true, true, 0x00002000u, false, true, false);
  step(sim, slave, expected_queue, true, true, 0x00002000u, false, true, true);
  pc = 0x00002000u;
  for (int i = 0; i < 8; i++) {
    step(sim, slave, expected_queue, true, i < 4, pc, false, true, true);
    if (i < 4 && sim->req_ready_o) {
      pc += 4;
    }
  }
  while (!expected_queue.empty()) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }

  std::mt19937 rng(1);
  pc = 0x00003000u;
  for (int cycle = 0; cycle < 5000; cycle++) {
    bool flush = (rng() % 40) == 0;
    bool req_valid = (rng() % 4) != 0;
    bool resp_ready = (rng() % 3) != 0;
    bool hready_in = (rng() % 3) != 0;
    step(sim, slave, expected_queue, true, req_valid, pc, flush, resp_ready,
         hready_in);
    if (flush) {
      pc = (rng() & 0x000ffffcu);
    } else if (req_valid && sim->req_ready_o) {
      pc += 4;
    }
  }
  for (int cycle = 0; cycle < 32 && !expected_queue.empty(); cycle++) {
    step(sim, slave, expected_queue, true, false, 0, false, true, true);
  }
  if (!expected_queue.empty()) {
    sim.fail("[FAIL] Randomized drain incomplete");
  }

  std::printf("ahb_if_master: PASS\n");
  return 0;
}
