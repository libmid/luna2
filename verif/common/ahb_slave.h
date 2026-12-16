#pragma once

#include <cstddef>
#include <cstdint>
#include <cstdio>

struct AhbSlave {
  using ReadFn = uint32_t (*)(uint32_t);
  using ErrFn = bool (*)(uint32_t);

  bool pending = false;
  uint32_t addr = 0;
  bool prev_stalled = false;
  uint8_t prev_htrans = 0;
  uint32_t prev_haddr = 0;
  ReadFn read_fn = default_read;
  ErrFn err_fn = default_err;

  static uint32_t default_read(uint32_t addr) {
    return (addr ^ 0xa5a50000u) + 0x13572468u;
  }

  static bool default_err(uint32_t addr) {
    return (addr & 0xffu) == 0xfcu;
  }

  void reset() {
    pending = false;
    addr = 0;
    prev_stalled = false;
    prev_htrans = 0;
    prev_haddr = 0;
  }

  uint32_t rdata() const { return pending ? read_fn(addr) : 0u; }

  uint8_t hresp() const { return (pending && err_fn(addr)) ? 1u : 0u; }

  bool check_if_protocol(bool rst_n, uint8_t htrans, uint32_t haddr,
                         uint8_t hsize, uint8_t hburst, uint8_t hprot,
                         uint8_t hwrite, char *err_buf, size_t err_len) const {
    if (!rst_n) {
      return true;
    }
    if (hsize != 2 || hburst != 0 || hprot != 2 || hwrite != 0 ||
        (htrans != 0 && htrans != 2)) {
      std::snprintf(err_buf, err_len,
                    "[FAIL] AHB5 attr mismatch size=%u burst=%u prot=%u wr=%u trans=%u",
                    hsize, hburst, hprot, hwrite, htrans);
      return false;
    }
    if (prev_stalled && (htrans != prev_htrans || haddr != prev_haddr)) {
      std::snprintf(err_buf, err_len,
                    "[FAIL] AHB5 address phase changed during wait state: "
                    "htrans=%u(exp %u) haddr=0x%08x(exp 0x%08x)",
                    htrans, prev_htrans, haddr, prev_haddr);
      return false;
    }
    return true;
  }

  void on_posedge(bool rst_n, bool hready, uint8_t htrans, uint32_t haddr) {
    if (!rst_n) {
      reset();
      return;
    }
    if (hready) {
      pending = (htrans == 2);
      addr = haddr;
    }
    prev_stalled = (htrans == 2) && !hready;
    prev_htrans = htrans;
    prev_haddr = haddr;
  }
};
