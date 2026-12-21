#ifndef BENCH_SOC_UART_H
#define BENCH_SOC_UART_H

#include <stdint.h>

#define UART_BASE 0x10000000u
#define UART_TXDATA (*(volatile uint32_t *)(UART_BASE + 0x00u))
#define UART_STATUS (*(volatile uint32_t *)(UART_BASE + 0x04u))

static inline void uart_putc(char c) {
  while (UART_STATUS)
    ;
  UART_TXDATA = (uint32_t)c;
}

static inline void uart_puts(const char *s) {
  while (*s != '\0') {
    uart_putc(*s++);
  }
}

#endif
