# Wasm engine timings on Apple Silicon

Run from the repository root on Apple Silicon with Node, WABT, Clang, the jsvu shells, QuickJS and QEMU.

```sh
node tools/wasm-bench/timings.js
```

The runner writes `results.md`, `results.json` and the original engine logs in a fresh `build/wasm-bench/engines-*` directory. The Markdown table gives the median and p10–p90 elapsed nanoseconds per round. The JSON retains each trial, timer calibration, engine flags and fixture hashes.

The direct ARM64 runs cover V8 with TurboFan, SpiderMonkey with Ion and Baseline separately, JavaScriptCore with warmed BBQ/OMG tiering, and two wasm2c builds with guard pages or explicit bounds checks. A separate JSC diagnostic confirmed OMG compilation of all kernels and their helper. The runner probes QuickJS for a WebAssembly constructor. The installed QuickJS 2021-03-27 lacks one.

The Forth OS row runs standalone compiled ARM64 words in a QEMU HVF guest on the same Mac. Its timer reads the guest architectural counter. Guest elapsed time includes watchdog service and can vary with host scheduling. The local run measures these kernels and their calling paths only. For the physical Nexus 5X measurements, see the [paired runs against wasm2c](phone-wasm2c.md).

To include a fresh physical Nexus 5X capture from `capture.js`, set `WASM_PHONE_CAPTURE` to its JSON file. The runner checks the Wasm module, Forth compiler and phone benchmark source digests and compares the eight emitted code lengths with the guest. The phone table uses the capture's fixed 262,144 rounds per trial and its reported counter frequency.

```sh
WASM_PHONE_CAPTURE=build/wasm-bench/nexus60.json node tools/wasm-bench/timings.js
```

## Method

- Assemble the unchanged `kernels.wat` and use the inputs and expected values from `fixture.js`. Each invocation starts with the same accumulator seed. Check every return and compare the full 64 KiB of linear memory after each batch.
- Use three fresh processes for each configuration. Each process warms all eight kernels with two batches, then measures seven batches per kernel. Rotate and reverse the engine and kernel orders. A sample covers 4,194,304 rounds, with 64 to 1,024 invocations depending on the kernel.
- One dispatch round runs ADD, XOR and a guest jump. Other rounds cover one arithmetic step, one memory address, one scan element or one float pair. Timed work includes the caller, the accumulator reset and the return check. Module instantiation, initial memory copy, full memory comparison and printing are outside the timer.
- Shells use `performance.now()`, C uses `CLOCK_UPTIME_RAW`, and the Forth guest reports its counter frequency. Retain every sample and reject a sample shorter than 32 times the smallest positive clock delta observed in calibration. The displayed range is a spread of samples.

Use `D8`, `SM`, `JSC`, `QJS`, `WABT_ROOT`, `CLANG` or `QEMU` to select the corresponding installed tool. For a shorter check, set `WASM_TIMING_GROUPS`, `WASM_TIMING_TRIALS` or `WASM_TIMING_WARMUPS`. `WASM_TIMING_ROUNDS` changes the batch size and must be a multiple of 65,536. `WASM_TIMING_FORTH=0` runs only the direct configurations.
