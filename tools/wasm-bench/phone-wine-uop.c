#include "bench.c"

#if !WASM_RT_MEMCHECK_BOUNDS_CHECK || !WASM_RT_USE_STACK_DEPTH_COUNT
#error Explicit memory bounds and call depth checks are required
#endif

_Static_assert(sizeof(w2c_bench) <= WU_INSTANCE_BYTES, "instance exceeds reserved space");

uint32_t pw_execute(unsigned id, uint8_t *data, uint32_t size, const uint32_t *args) {
  if (size != WU_MEMORY_BYTES) wasm_rt_trap(WASM_RT_TRAP_OOB);
  w2c_bench *instance = (w2c_bench *)(data + size);
  if (id == 0) {
    init_globals(instance);
    instance->w2c_m.data = data;
    instance->w2c_m.size = size;
    instance->w2c_m.pages = size / 65536;
    instance->w2c_m.max_pages = instance->w2c_m.pages;
    return 0;
  }
  if (id != 1) wasm_rt_trap(WASM_RT_TRAP_UNREACHABLE);
  return w2c_bench_f0(instance, args[0], args[1]);
}
