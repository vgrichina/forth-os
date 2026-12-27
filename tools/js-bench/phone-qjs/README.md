# Native QuickJS benchmark on Forth OS ARM64

This builds the common [JS benchmark](../README.md) with QuickJS 2026-06-04
running as Cortex-A53-targeted ARM64 code inside a fresh Forth OS EL0 process.
The embedding uses unmodified QuickJS sources with the engine’s direct
dispatch, a private emmalloc heap, pure math and string functions from
Zig’s musl sources, and the ARM monotonic counter for `performance.now`.

## Build from local sources

Use a locally unpacked, unmodified QuickJS 2026-06-04 source tree, Zig 0.13.0,
and Python 3.8 or newer. The build uses the musl and emmalloc C sources bundled
with Zig and creates the payload and loader in the ignored build directory.
It does not download dependencies.

From the repository root, with `QUICKJS_SOURCE` set to the unpacked tree:

```sh
python3 tools/js-bench/phone-qjs/build.py "$QUICKJS_SOURCE"
```

Use `--zig` or `ZIG` for a Zig installation outside `PATH`. Use `--out` for
a separate artifact directory and `--jobs` to set build parallelism.

## Verify under QEMU

Use Node.js and `qemu-system-aarch64` with a current Forth `build/virt.img`.
The normal repository build creates this image. Pass `--image` for another
compatible image or set `QEMU` to select the executable.

```sh
node tools/js-bench/phone-qjs/emulate.js
node tools/js-bench/phone-qjs/emulate.js --tcg --reference "$JS_BENCH_REFERENCE"
```

The optional reference is a `results.json` or `combined.json` from the
common JS benchmark. The emulator executes the exact generated phone loader,
checks that the isolated box is released, and validates the benchmark report.
Use `--tcg` for Cortex-A53 emulation. On Apple ARM64 the default is HVF. Use a
separate `--out` with `build.py --quick` and `emulate.js` for a shorter run.

## Run on a booted Forth OS phone

Use the phone’s normal USB REPL lock and temporary RAM filesystem. The phone
image needs `BROWSER-INSIDE` and its usual message and transfer vocabulary
available at the outer REPL. Set `LOCK` to the USB lock you hold. These
commands load the default full benchmark built above.

```sh
node tools/send.js -n "$LOCK" \
  build/js-bench/phone-qjs/payload.bin=/web/native-qjs.bin \
  build/js-bench/phone-qjs/load.fth=/web/native-qjs.fth

node tools/phone.js run "$LOCK" -t 40 \
  'HEX S" /web/native-qjs.fth" RESOLVE FETCH EVALUATE' \
  'NQ-ONE NQ-BOX @ .' > build/js-bench/quickjs-phone-1.log
```

The output has a `JSBENCH` line followed by a zero box handle. Repeat
`NQ-ONE NQ-BOX @ .` alone for a new process and sample round. Use the generated
loader and payload from the same build. The loader uses its own Forth
process, closes it after the run and leaves the result line in the REPL.
Capture the phone model and current Forth build with the output.

## Reading the results

Each round uses the same five kernels, work counts and deterministic checks
as the browser and shell runs. The full benchmark uses seven samples and a
40 ms calibration target per kernel. It excludes payload transfer, box setup,
script loading and warmup. Keep emulated runs and runs on physical hardware
in separately labeled rows. Use the report tool to pair a QuickJS capture with the host report.

```sh
JS_PHONE_DEVICE='Nexus 5X native QuickJS 2026-06-04' \
  node tools/js-bench/report.js "$JS_BENCH_REFERENCE" build/js-bench/quickjs-phone-1.log
```

This is a computational guest with a bounded private stack and allocator.
It runs the fixed trusted fixture with a limited C host interface. It uses
Forth’s existing page protections and the isolated dictionary for code.
The embedding has a synthetic UTC clock, no operating-system modules and no
worker threads. The allocator and compilation flags are part of the
comparison. These measurements cover the listed workloads without measuring
browser integration or full-site frame rates.
