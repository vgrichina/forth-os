# Wine µop replay on ARM64

This benchmark extracts Wine's deployed `$uop_fast` body from a local Wasm file supplied by the operator. The synthetic 4,096-record integer and x87 mixes run against the same 512 KiB initialized memory in Forth, Forth with the selected memory fusions, and WABT wasm2c. The runner checks the exit PC and the full memory checksum against Node for every timed sample. An isolated out-of-bounds check runs before warmup for all three backends.

## Prepare and run

Use Node.js, the local WABT 1.0.33 toolchain, Apple Clang and linker, QEMU ARM64, and external SIMDe 0.8.2 headers. `WABT_ROOT`, `CLANG`, `LD_CLASSIC` and `QEMU` can override tool locations. Supply the compiler under test, which must define `WF-MEMORY-FUSIONS`. The runner copies it into the output directory and records its SHA-256 alongside the input, replay, native image and payload hashes.

```sh
node tools/wasm-bench/phone-wine-uop.js prepare \
  --input /path/to/local/wine.wasm --compiler web/wasm.fth \
  --simde /path/to/simde-0.8.2 --out build/wine-uop
node tools/wasm-bench/phone-wine-uop.js emulate --out build/wine-uop --passes 8
```

The body is selected by fingerprint, with an optional `--function-index` assertion. The measured module has SHA-256 `b6b9dd60b65adaf463dad0efb66b6815df0c613cb605990b3d0841862b4f1e81`, and the body is function 1659. The replay is specific to that Wine body and its global layout. Preparation uses explicit wasm2c byte bounds and call-depth checks. Clang compiles for `arm64-apple-macos11`, `-march=armv8-a`, `-O2`, and `-ffp-contract=off`, with X25 through X28 reserved. It rejects native imports, dynamic linking, and relocations. The linked entry offsets and both Forth code lengths come from the generated code.

`--reps` defaults to 64 replays per timed sample. `--mask` defaults to `0x16`, the compiler's indexed 32-bit accesses, grouped record reads and checked word copies. Each pass runs all six workload/backend combinations. Adjacent passes reverse the order. Two warmup passes are excluded from the reported median and p10–p90 range. Memory and globals reset before each batch. Timing includes backend invocation overhead and excludes initialization and checksum calculation.

To reproduce the instruction-clock control, copy the four prepared artifacts into a separate output directory or prepare again, then add `--tcg`. This runs the Cortex-A53 TCG model. Default emulation uses ARM64 HVF. Both use the EL0 Forth box and the same checked native payload.

## Observed results

All 48 timed HVF rows and 24 TCG rows matched Node, plus their warmups. The integer exit PC and checksum were `0x34560` and `0xf6c7940a`. The mixed x87 exit PC and checksum were `0x3400c` and `0xf77c4a1b`.

| Capture | Workload | Forth base | Forth memory fusions | wasm2c explicit bounds |
| --- | --- | ---: | ---: | ---: |
| QEMU Cortex-A53 instruction-clock model | Integer | 43.51 | 41.26 | 67.46 |
| QEMU Cortex-A53 instruction-clock model | Mixed x87 and integer | 77.49 | 75.41 | 85.41 |
| Nexus 5X, first run | Integer | 64.61 | 53.08 | 115.74 |
| Nexus 5X, first run | Mixed x87 and integer | 105.44 | 102.23 | 137.98 |
| Nexus 5X, repeat | Integer | 56.38 | 53.07 | 115.73 |
| Nexus 5X, repeat | Mixed x87 and integer | 113.70 | 102.16 | 137.93 |

The table gives the median ns per µop record. The Cortex-A53 row uses a
virtual clock. The two physical runs used the 19.2 MHz Nexus timer, with
32 passes each. In the second run, the integer baseline ranged from
56.31 to 72.95 ns at the 10th and 90th percentiles. The optimized loop
ranged from 52.97 to 53.14 ns. The wider spread on the baseline makes
single-run percentage gains sensitive to scheduling.

The generated Forth word shrank from 42,544 to 41,348 bytes. Its source
is the same 18,488-byte Wasm function in both cases. The isolated test
module redirects the x87 state into the test memory. The generated
runner on the phone passed the out-of-bounds and recovery checks in
all three modes, and matched the reference in all 192 timed rows.

These timings exclude browser dispatch, rendering and GPU work. For
whole-game measurements on the phone see [the browser results](../../WINE-ENGINE.md).

## Physical validation

The handset command requires an existing named `tools/phone.js` reservation and an unused `WASM-BOX`. It transfers three replay artifacts to the phone's Web directory under names derived from the payload hash, opens a fresh EL0 box, and closes it after the run. It does not replace the installed compiler. Use the command only when holding the intended handset reservation.

```sh
node tools/phone.js lock BENCH
node tools/wasm-bench/phone-wine-uop.js phone --out build/wine-uop --lock BENCH --passes 32
node tools/phone.js unlock BENCH
```

A capture keeps the compiler, manifest, warmup log and timed log. Use the saved manifest to check a recorded run.

```sh
node tools/wasm-bench/phone-wine-uop.js report --manifest /path/to/manifest.json --log /path/to/results.log
```
