// A single Node thread runs all four candidates with the same Mac clocks.
// The generated Forth words have no calls. Their ABI is in mac-wine-uop.s.
#include <node_api.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#include "bench.h"
#include "replay.h"

typedef void (*word)(void);
extern void forth0(void), forth16(void);
extern uint64_t forth_run(void *, void *, void *, word);

#define CHECK(expr) do { if (!(expr)) { napi_throw_error(env, NULL, #expr); return NULL; } } while (0)
#define OK(expr) CHECK((expr) == napi_ok)

// sample(engine, memory, initialGlobals, exitPC, runV8) -> [wallNS, cpuNS]
// Engine 0 runs the JS wrapper once per sample. The wrapper loops in V8.
// Inputs are independent copies for each sample. Only the loop is timed.
static napi_value sample(napi_env env, napi_callback_info info) {
  napi_value args[5], result, value, receiver;
  size_t argc = 5, len;
  uint32_t engine, goal;
  void *data, *initial;
  OK(napi_get_cb_info(env, info, &argc, args, &receiver, NULL));
  CHECK(argc == 5);
  OK(napi_get_value_uint32(env, args[0], &engine));
  CHECK(engine <= 3);
  OK(napi_get_buffer_info(env, args[1], &data, &len));
  CHECK(len == MEMORY_BYTES);
  OK(napi_get_buffer_info(env, args[2], &initial, &len));
  CHECK(len == GLOBAL_BYTES);
  OK(napi_get_value_uint32(env, args[3], &goal));

  w2c_bench instance;
  wasm_rt_memory_t *memory = NULL;
  _Alignas(16) uint32_t globals[GLOBAL_BYTES / 4], act[0x3d8 / 4] = {0};
  word entry = engine == 2 ? forth0 : forth16;
  size_t clear = engine == 2 ? CLEAR_BASE : CLEAR_FUSED;
  if (engine == 1) {
    wasm2c_bench_instantiate(&instance);
    memory = w2c_bench_m(&instance);
    CHECK(memory->size == MEMORY_BYTES);
    memcpy(memory->data, data, MEMORY_BYTES);
  } else if (engine >= 2) {
    memcpy(globals, initial, GLOBAL_BYTES);
    // Both words must signal an out-of-range start before the timed run.
    act[0x158 / 4] = MEMORY_BYTES;
    act[0x160 / 4] = BUDGET;
    CHECK((forth_run(act, data, globals, entry) >> 32) == 0);
    memcpy(globals, initial, GLOBAL_BYTES);
    memset(act, 0, sizeof act);
  }
  uint64_t bad = 0;
  const uint64_t before = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID);
  const uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  if (engine == 0) {
    if (napi_call_function(env, receiver, args[4], 0, NULL, &value) != napi_ok) return NULL;
  } else if (engine == 1) {
    for (int i = 0; i < REPS; i++) bad |= w2c_bench_a(&instance, PC, BUDGET) ^ goal;
  } else {
    for (int i = 0; i < REPS; i++) {
      memset(act, 0, clear);
      act[0x158 / 4] = PC;
      act[0x160 / 4] = BUDGET;
      const uint64_t ret = forth_run(act, data, globals, entry);
      bad |= ret ^ ((UINT64_C(0xffffffff) << 32) | goal);
    }
  }
  const uint64_t wall = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start;
  const uint64_t cpu = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - before;
  if (engine == 0) {
    uint32_t error;
    OK(napi_get_value_uint32(env, value, &error));
    bad = error;
  } else if (engine == 1) {
    memcpy(data, memory->data, MEMORY_BYTES);
    wasm2c_bench_free(&instance);
  }
  CHECK(bad == 0);
  OK(napi_create_array_with_length(env, 2, &result));
  OK(napi_create_double(env, wall, &value));
  OK(napi_set_element(env, result, 0, value));
  OK(napi_create_double(env, cpu, &value));
  OK(napi_set_element(env, result, 1, value));
  return result;
}

static void finish(void *ignored) { wasm_rt_free(); }

NAPI_MODULE_INIT() {
  wasm_rt_init();
  OK(napi_add_env_cleanup_hook(env, finish, NULL));
  napi_value run;
  OK(napi_create_function(env, "sample", NAPI_AUTO_LENGTH, sample, NULL, &run));
  return run;
}
