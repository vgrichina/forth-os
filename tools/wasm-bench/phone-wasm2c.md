# wasm2c in a Forth OS benchmark box

Build and verify from the repository root on Apple Silicon with the existing WABT, Clang, Apple `ld-classic` and QEMU installation.

```sh
node tools/wasm-bench/phone-wasm2c.js --hvf
```

This writes `build/phone-wasm2c/pwasm.fth` and `pwasm.bin`. Passing `--hvf` checks the same payload in standalone Forth and in a fresh EL0 WASM-BOX. The EL0 check uses `WASM-SEND`, `WASM>`, and `WASM-COPY`. Both check the eight results and the full linear memory for each backend, trap recovery, and a store that must remain visible after a subsequent trap. The local build directory also contains `el0.log`, `arm64.log` and `manifest.json`.

## Physical phone procedure

Use the REPL of a booted Forth OS phone. Stop the foreground browser benchmark first. Run the commands below at the repository root, replacing `WEB` with your USB lock name.

```sh
node tools/phone.js lock WEB
node tools/wasm-bench/phone-wasm2c.js --phone WEB 32
node tools/phone.js unlock WEB
```

The runner builds the same reference image, transfers it and the current `web/wasm.fth` to temporary RAM files and opens a fresh process. It refuses to reuse an existing Wasm process. It checks results and traps, runs two warmup pairs and then 32 measured pairs. For shorter checks use any even count from 2 to 64. It saves the compiler source, manifest, warmup log, full capture and table under `build/phone-wasm2c/phone-*`. The paired samples run on the phone CPU. The USB connection carries commands and results. Recompute the table from an existing log using the following command.

```sh
node tools/wasm-bench/phone-wasm2c.js --read build/phone-wasm2c/phone-EXAMPLE/results.log
```

## Physical Nexus 5X results

Measured on the Nexus 5X with the Forth compiler from `4a8f2a8`, WABT 1.0.33 and Apple Clang 16.0.0 with jump tables enabled. The `guarded_scan` loop fell from 31 to 19 ARM64 instructions and from 28.74 to 17.10 ns per round. The compiler now combines a load with its consumer, a shift with its arithmetic operation and pairs of comparisons with a conditional compare. The memory range and watchdog checks still run.

The range of `promoted_dispatch` crosses the Clang median. Previous runs reversed the ordering. These kernels isolate compiler behavior and exclude the browser's import handling, GL calls and frame presentation.

32 paired trials, 19,200,000 Hz counter, 262,144 rounds per sample. Median ns per round (p10–p90).

| Kernel | Forth Wasm | wasm2c explicit bounds |
| --- | ---: | ---: |
| word_dispatch | 100.21 (100.08–101.37) | 187.86 (179.65–196.21) |
| packed_dispatch | 101.60 (101.60–101.63) | 156.77 (156.60–158.68) |
| promoted_dispatch | 87.17 (86.33–103.76) | 91.76 (91.76–91.76) |
| guarded_scan | 17.10 (17.03–17.19) | 21.78 (21.75–21.80) |
| arithmetic | 2.92 (2.92–2.92) | 3.03 (3.03–3.04) |
| call_step | 2.92 (2.92–2.96) | 4.38 (4.34–4.38) |
| dot | 34.34 (34.33–34.35) | 49.37 (49.36–49.40) |
| address | 38.13 (38.13–38.13) | 74.83 (74.79–74.87) |

## Measurement and runtime

- The original eight `kernels.wat` exports run through the same `WASM-RUN`, argument slots, memory fixture and result check. Native code and Forth-compiled code use the same 262,144 rounds per sample. Each pass pairs both backends for each kernel. On alternate passes, both orders reverse.
- Each sample times the call path, the accumulator reset and the return check. Instantiation, input memory copy and comparison of the final 64 KiB are outside the timer. The report uses the counter frequency emitted by the box and shows the median and p10–p90 in ns per round.
- Clang builds freestanding ARMv8-A code with WABT's explicit bounds and stack-depth checks enabled. The offline linker removes unused module-management functions. The loader checks that the linked image contains no unresolved symbols or runtime relocations and keeps the section layout for page-relative ARM instructions.
- The adapter gives the linked code a private C stack inside the box, preserves the Forth VM and floating-point state, and converts the linked runtime's traps to the usual `WASM-RUN` error. The host can still preempt the EL0 box. The C kernels execute without Forth's per-loop watchdog checkpoints, and each call is bounded by the fixed benchmark inputs.
