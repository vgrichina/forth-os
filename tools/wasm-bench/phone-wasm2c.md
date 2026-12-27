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

Measured with the Forth compiler from `97f1d6d`, WABT 1.0.33 and Apple Clang 16.0.0. The Clang build allows jump tables. A second build with jump tables disabled produced similar results except for promoted dispatch. The Forth timings for that kernel varied enough to reverse the ordering.

32 paired trials, 19,200,000 Hz counter, 262,144 rounds per sample. Median ns per round (p10–p90).

| Kernel | Forth Wasm | wasm2c explicit bounds |
| --- | ---: | ---: |
| word_dispatch | 100.16 (100.06–100.21) | 187.87 (179.65–196.14) |
| packed_dispatch | 101.60 (101.59–101.64) | 156.79 (156.57–159.68) |
| promoted_dispatch | 94.96 (86.90–103.89) | 91.76 (91.76–91.76) |
| guarded_scan | 28.74 (28.71–28.75) | 21.78 (21.76–21.79) |
| arithmetic | 2.92 (2.92–2.92) | 3.03 (3.03–3.04) |
| call_step | 2.92 (2.92–2.92) | 4.38 (4.34–4.38) |
| dot | 34.32 (34.32–34.34) | 49.36 (49.35–49.39) |
| address | 38.13 (38.12–38.13) | 74.86 (74.75–74.86) |

## Measurement and runtime

- The original eight `kernels.wat` exports run through the same `WASM-RUN`, argument slots, memory fixture and result check. Native code and Forth-compiled code use the same 262,144 rounds per sample. Each pass pairs both backends for each kernel. On alternate passes, both orders reverse.
- Each sample times the call path, the accumulator reset and the return check. Instantiation, input memory copy and comparison of the final 64 KiB are outside the timer. The report uses the counter frequency emitted by the box and shows the median and p10–p90 in ns per round.
- Clang builds freestanding ARMv8-A code with WABT's explicit bounds and stack-depth checks enabled. The offline linker removes unused module-management functions. The loader checks that the linked image contains no unresolved symbols or runtime relocations and keeps the section layout for page-relative ARM instructions.
- The adapter gives the linked code a private C stack inside the box, preserves the Forth VM and floating-point state, and converts the linked runtime's traps to the usual `WASM-RUN` error. The host can still preempt the EL0 box. The C kernels execute without Forth's per-loop watchdog checkpoints, and each call is bounded by the fixed benchmark inputs.
