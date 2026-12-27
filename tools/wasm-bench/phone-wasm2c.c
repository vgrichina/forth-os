#include "bench.h"

#if !WASM_RT_MEMCHECK_BOUNDS_CHECK || !WASM_RT_USE_STACK_DEPTH_COUNT
#error Explicit memory bounds and call depth checks are required
#endif

// The Forth frame owns the fixed-size linear memory. The original Wasm
// module declares exactly one page and has no data or start section.
uint32_t pw_execute(unsigned id, uint8_t *data, uint32_t size,
                    const uint32_t *args) {
  if (size != 65536) wasm_rt_trap(WASM_RT_TRAP_OOB);
  w2c_bench instance = { .w2c_memory = {
    .data = data, .size = size, .pages = 1, .max_pages = 1,
  }};
  switch (id) {
    case 0: return w2c_bench_word_dispatch(&instance, args[0], args[1]);
    case 1: return w2c_bench_packed_dispatch(&instance, args[0], args[1]);
    case 2: return w2c_bench_promoted_dispatch(&instance, args[0], args[1]);
    case 3: return w2c_bench_guarded_scan(&instance, args[0], args[1], args[2], args[3]);
    case 4: return w2c_bench_arithmetic(&instance, args[0], args[1], args[2], args[3]);
    case 5: return w2c_bench_call_step(&instance, args[0], args[1], args[2], args[3]);
    case 6: return w2c_bench_dot(&instance, args[0], args[1]);
    case 7: return w2c_bench_address(&instance, args[0], args[1]);
    default: wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
  }
}
