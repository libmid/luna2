#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <vector>

#include "Vluna_core_top.h"
#include "verilated.h"

namespace {
constexpr uint32_t BASE_ADDR = 0x80000000u;
constexpr uint32_t MEM_SIZE = 32u * 1024u * 1024u;
constexpr uint32_t MAX_CYCLES = 500000u;

uint32_t read_word(const std::vector<uint8_t> &mem, uint32_t addr) {
  if (addr < BASE_ADDR || (addr - BASE_ADDR + 3u) >= MEM_SIZE) {
    return 0u;
  }
  uint32_t off = (addr - BASE_ADDR) & ~3u;
  return static_cast<uint32_t>(mem[off]) |
         (static_cast<uint32_t>(mem[off + 1u]) << 8) |
         (static_cast<uint32_t>(mem[off + 2u]) << 16) |
         (static_cast<uint32_t>(mem[off + 3u]) << 24);
}

void write_mem(std::vector<uint8_t> &mem, uint32_t addr, uint32_t size,
               uint32_t wdata) {
  if (addr < BASE_ADDR || (addr - BASE_ADDR + 3u) >= MEM_SIZE) {
    return;
  }
  uint32_t off = addr - BASE_ADDR;
  if (size == 0u) {
    uint32_t byte_lane = addr & 3u;
    mem[off] = static_cast<uint8_t>((wdata >> (8u * byte_lane)) & 0xFFu);
  } else if (size == 1u) {
    uint32_t half_lane = (addr >> 1u) & 1u;
    uint32_t val = (wdata >> (16u * half_lane)) & 0xFFFFu;
    uint32_t aligned = off & ~1u;
    mem[aligned] = static_cast<uint8_t>(val & 0xFFu);
    mem[aligned + 1u] = static_cast<uint8_t>((val >> 8) & 0xFFu);
  } else {
    uint32_t aligned = off & ~3u;
    mem[aligned] = static_cast<uint8_t>(wdata & 0xFFu);
    mem[aligned + 1u] = static_cast<uint8_t>((wdata >> 8) & 0xFFu);
    mem[aligned + 2u] = static_cast<uint8_t>((wdata >> 16) & 0xFFu);
    mem[aligned + 3u] = static_cast<uint8_t>((wdata >> 24) & 0xFFu);
  }
}
} // namespace

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  if (argc < 6) {
    std::fprintf(stderr,
                 "Usage: %s <bin> <tohost_hex> <begin_sig_hex> <end_sig_hex> "
                 "<out_sig>\n",
                 argv[0]);
    return 1;
  }

  const char *bin_path = argv[1];
  uint32_t tohost_addr =
      static_cast<uint32_t>(std::strtoul(argv[2], nullptr, 16));
  uint32_t begin_sig =
      static_cast<uint32_t>(std::strtoul(argv[3], nullptr, 16));
  uint32_t end_sig = static_cast<uint32_t>(std::strtoul(argv[4], nullptr, 16));
  const char *sig_path = argv[5];

  std::vector<uint8_t> mem(MEM_SIZE, 0);
  std::ifstream bin_file(bin_path, std::ios::binary);
  if (!bin_file) {
    std::fprintf(stderr, "Failed to open %s\n", bin_path);
    return 1;
  }
  bin_file.read(reinterpret_cast<char *>(mem.data()), MEM_SIZE);

  Vluna_core_top *top = new Vluna_core_top;
  top->clk_i = 0;
  top->rst_ni = 0;
  top->irq_soft_i = 0;
  top->irq_timer_i = 0;
  top->irq_ext_i = 0;
  top->i_hready_i = 1;
  top->i_hresp_i = 0;
  top->i_hrdata_i = 0;
  top->d_hready_i = 1;
  top->d_hresp_i = 0;
  top->d_hrdata_i = 0;
  top->eval();

  for (int i = 0; i < 2; i++) {
    top->clk_i = 1;
    top->eval();
    top->clk_i = 0;
    top->eval();
  }
  top->rst_ni = 1;
  top->eval();

  bool i_pending = false;
  uint32_t i_addr = 0;
  bool d_pending = false;
  bool d_write = false;
  uint32_t d_addr = 0;
  uint32_t d_size = 0;
  bool halted = false;

  for (uint32_t cyc = 0; cyc < MAX_CYCLES && !halted; cyc++) {
    bool next_i_pending = (top->i_htrans_o == 2);
    uint32_t next_i_addr = top->i_haddr_o;
    bool next_d_pending = (top->d_htrans_o == 2);
    bool next_d_write = (top->d_hwrite_o != 0);
    uint32_t next_d_addr = top->d_haddr_o;
    uint32_t next_d_size = top->d_hsize_o;

    top->clk_i = 1;
    top->eval();

    if (d_pending && d_write) {
      uint32_t wdata = top->d_hwdata_o;
      write_mem(mem, d_addr, d_size, wdata);
      if (d_addr == tohost_addr && wdata != 0u) {
        halted = true;
      }
    }

    i_pending = next_i_pending;
    i_addr = next_i_addr;
    d_pending = next_d_pending;
    d_write = next_d_write;
    d_addr = next_d_addr;
    d_size = next_d_size;

    top->i_hrdata_i = i_pending ? read_word(mem, i_addr) : 0u;
    top->d_hrdata_i = (d_pending && !d_write) ? read_word(mem, d_addr) : 0u;
    top->eval();

    top->clk_i = 0;
    top->eval();
  }

  FILE *sig_file = std::fopen(sig_path, "w");
  if (!sig_file) {
    std::fprintf(stderr, "Failed to open %s\n", sig_path);
    delete top;
    return 1;
  }
  for (uint32_t addr = begin_sig; addr < end_sig; addr += 4u) {
    std::fprintf(sig_file, "%08x\n", read_word(mem, addr));
  }
  std::fclose(sig_file);
  delete top;
  return halted ? 0 : 2;
}
