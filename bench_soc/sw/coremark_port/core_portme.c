#include "core_portme.h"

#include <stdarg.h>

#include "coremark.h"
#include "uart.h"

#if VALIDATION_RUN
volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
#elif PERFORMANCE_RUN
volatile ee_s32 seed1_volatile = 0x0;
volatile ee_s32 seed2_volatile = 0x0;
volatile ee_s32 seed3_volatile = 0x66;
#elif PROFILE_RUN
volatile ee_s32 seed1_volatile = 0x8;
volatile ee_s32 seed2_volatile = 0x8;
volatile ee_s32 seed3_volatile = 0x8;
#endif
volatile ee_s32 seed4_volatile = ITERATIONS;
volatile ee_s32 seed5_volatile = 0;

ee_u32 default_num_contexts = 1;

static inline uint32_t read_mcycle(void) {
  uint32_t val;
  __asm__ volatile("csrr %0, mcycle" : "=r"(val));
  return val;
}

static inline uint32_t read_minstret(void) {
  uint32_t val;
  __asm__ volatile("csrr %0, minstret" : "=r"(val));
  return val;
}

static CORETIMETYPE start_cycle;
static CORETIMETYPE stop_cycle;
static uint32_t start_instret;
static uint32_t stop_instret;

void start_time(void) {
  start_instret = read_minstret();
  start_cycle = read_mcycle();
}

void stop_time(void) {
  stop_cycle = read_mcycle();
  stop_instret = read_minstret();
}

CORE_TICKS get_time(void) { return stop_cycle - start_cycle; }

secs_ret time_in_secs(CORE_TICKS ticks) { return ticks / 1000000u; }

void portable_init(core_portable *p, int *argc, char *argv[]) {
  (void)argc;
  (void)argv;
  p->portable_id = 1;
}

void portable_fini(core_portable *p) {
  uint32_t cyc = stop_cycle - start_cycle;
  uint32_t ins = stop_instret - start_instret;
  uint32_t cpi_x100 =
      (ins != 0) ? (cyc / ins) * 100u + ((cyc % ins) * 100u) / ins : 0;
  uint32_t cm_x1000 = 0;
  if (cyc != 0) {
    uint32_t num = ITERATIONS * 1000000u;
    uint32_t whole = num / cyc;
    uint32_t rem = num % cyc;
    cm_x1000 = whole * 1000u + (rem * 1000u) / cyc;
  }
  ee_printf("Luna2 cycles      : %u\n", cyc);
  ee_printf("Luna2 instret     : %u\n", ins);
  ee_printf("Luna2 CPI         : %u.%02u\n", cpi_x100 / 100u, cpi_x100 % 100u);
  ee_printf("Luna2 CoreMark/MHz: %u.%03u\n", cm_x1000 / 1000u,
            cm_x1000 % 1000u);
  p->portable_id = 0;
}

static void print_uint(uint32_t val, uint32_t base, int upper, int width,
                       char pad) {
  char buf[16];
  const char *digits = upper ? "0123456789ABCDEF" : "0123456789abcdef";
  int len = 0;
  if (val == 0) {
    buf[len++] = '0';
  } else {
    while (val != 0) {
      buf[len++] = digits[val % base];
      val /= base;
    }
  }
  while (len < width) {
    uart_putc(pad);
    width--;
  }
  while (len > 0) {
    uart_putc(buf[--len]);
  }
}

int ee_printf(const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  int count = 0;

  while (*fmt != '\0') {
    if (*fmt != '%') {
      uart_putc(*fmt++);
      count++;
      continue;
    }
    fmt++;
    char pad = ' ';
    if (*fmt == '0') {
      pad = '0';
      fmt++;
    }
    int width = 0;
    while (*fmt >= '0' && *fmt <= '9') {
      width = width * 10 + (*fmt - '0');
      fmt++;
    }
    if (*fmt == 'l') {
      fmt++;
    }
    switch (*fmt) {
    case 's': {
      const char *s = va_arg(ap, const char *);
      if (s == NULL) {
        s = "(null)";
      }
      while (*s != '\0') {
        uart_putc(*s++);
        count++;
      }
      break;
    }
    case 'c':
      uart_putc((char)va_arg(ap, int));
      count++;
      break;
    case 'd':
    case 'i': {
      int32_t v = va_arg(ap, int32_t);
      if (v < 0) {
        uart_putc('-');
        print_uint((uint32_t)(-v), 10u, 0, width > 0 ? width - 1 : 0, pad);
      } else {
        print_uint((uint32_t)v, 10u, 0, width, pad);
      }
      break;
    }
    case 'u':
      print_uint(va_arg(ap, uint32_t), 10u, 0, width, pad);
      break;
    case 'x':
    case 'p':
      print_uint(va_arg(ap, uint32_t), 16u, 0, width, pad);
      break;
    case 'X':
      print_uint(va_arg(ap, uint32_t), 16u, 1, width, pad);
      break;
    case '%':
      uart_putc('%');
      count++;
      break;
    default:
      uart_putc('%');
      uart_putc(*fmt);
      break;
    }
    if (*fmt != '\0') {
      fmt++;
    }
  }

  va_end(ap);
  return count;
}

void *memset(void *dst, int c, size_t n) {
  unsigned char *p = (unsigned char *)dst;
  while (n-- > 0) {
    *p++ = (unsigned char)c;
  }
  return dst;
}

void *memcpy(void *dst, const void *src, size_t n) {
  unsigned char *d = (unsigned char *)dst;
  const unsigned char *s = (const unsigned char *)src;
  while (n-- > 0) {
    *d++ = *s++;
  }
  return dst;
}

uint32_t __mulsi3(uint32_t a, uint32_t b) {
  uint32_t r = 0;
  while (b != 0) {
    if (b & 1u) {
      r += a;
    }
    a <<= 1;
    b >>= 1;
  }
  return r;
}

uint32_t __udivsi3(uint32_t n, uint32_t d) {
  if (d == 0) {
    return 0xFFFFFFFFu;
  }
  uint32_t q = 0;
  uint32_t r = 0;
  for (int i = 31; i >= 0; i--) {
    r = (r << 1) | ((n >> i) & 1u);
    if (r >= d) {
      r -= d;
      q |= (1u << i);
    }
  }
  return q;
}

uint32_t __umodsi3(uint32_t n, uint32_t d) {
  if (d == 0) {
    return n;
  }
  uint32_t r = 0;
  for (int i = 31; i >= 0; i--) {
    r = (r << 1) | ((n >> i) & 1u);
    if (r >= d) {
      r -= d;
    }
  }
  return r;
}

int32_t __divsi3(int32_t a, int32_t b) {
  int neg = (a < 0) ^ (b < 0);
  uint32_t ua = (a < 0) ? (0u - (uint32_t)a) : (uint32_t)a;
  uint32_t ub = (b < 0) ? (0u - (uint32_t)b) : (uint32_t)b;
  uint32_t q = __udivsi3(ua, ub);
  return neg ? -(int32_t)q : (int32_t)q;
}

int32_t __modsi3(int32_t a, int32_t b) {
  int neg = (a < 0);
  uint32_t ua = (a < 0) ? (0u - (uint32_t)a) : (uint32_t)a;
  uint32_t ub = (b < 0) ? (0u - (uint32_t)b) : (uint32_t)b;
  uint32_t r = __umodsi3(ua, ub);
  return neg ? -(int32_t)r : (int32_t)r;
}
