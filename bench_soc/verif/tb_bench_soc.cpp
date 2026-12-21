#include <cstdint>
#include <cstdio>
#include <cstdlib>

#include "Vbench_soc_top.h"
#include "verilated.h"

constexpr uint32_t UART_CLK_DIV = 16u;
constexpr uint8_t EOT_BYTE = 0x04u;
constexpr uint64_t MAX_CYCLES = 100000000ULL;

int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);

  Vbench_soc_top *top = new Vbench_soc_top;
  top->clk_i = 0;
  top->rst_ni = 0;
  top->eval();

  for (int i = 0; i < 2; i++) {
    top->clk_i = 1;
    top->eval();
    top->clk_i = 0;
    top->eval();
  }
  top->rst_ni = 1;
  top->eval();

  bool rx_active = false;
  uint32_t rx_timer = 0;
  int rx_bit = 0;
  uint8_t rx_byte = 0;
  bool prev_tx = true;
  bool halted = false;
  uint64_t cycles = 0;

  for (cycles = 0; cycles < MAX_CYCLES && !halted; cycles++) {
    top->clk_i = 1;
    top->eval();

    bool cur_tx = (top->uart_tx_o != 0);
    if (!rx_active) {
      if (prev_tx && !cur_tx) {
        rx_active = true;
        rx_timer = UART_CLK_DIV + (UART_CLK_DIV / 2u) - 1u;
        rx_bit = 0;
        rx_byte = 0;
      }
    } else if (rx_timer > 0) {
      rx_timer--;
    } else {
      if (rx_bit < 8) {
        rx_byte |= static_cast<uint8_t>(cur_tx ? (1u << rx_bit) : 0u);
        rx_bit++;
        rx_timer = UART_CLK_DIV - 1u;
      } else {
        rx_active = false;
        if (rx_byte == EOT_BYTE) {
          halted = true;
        } else {
          std::putchar(rx_byte);
          std::fflush(stdout);
        }
      }
    }
    prev_tx = cur_tx;

    top->clk_i = 0;
    top->eval();
  }

  delete top;
  if (!halted) {
    std::fprintf(stderr, "Timeout after %llu cycles\n",
                 static_cast<unsigned long long>(cycles));
    return 2;
  }
  return 0;
}
