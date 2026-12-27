# Native Apple Silicon replay of Wine's Wasm loop

This optional benchmark runs the same [Wine dispatch fixture](phone-wine-uop.md)
as the Nexus 5X harness. It uses a native arm64 Node process on macOS.
There is no virtual machine monitor or guest OS in this measurement.

```sh
node --no-liftoff --no-wasm-lazy-compilation tools/wasm-bench/mac-wine-uop.js \
  --input path/to/wine.wasm --simde path/to/simde
node test/wasm-mac-wine.js
```

Use a Wine module containing the pinned `$uop_fast` body. The fixture checks
its digest. This run used function 1659 with 18,488 bytes. The tool requires
Apple Clang, otool, Node headers, WABT with wasm2c and the SIMDe headers.
`WABT_ROOT` defaults to `/opt/homebrew/opt/wabt`. Set `NODE_INCLUDE` if
`node_api.h` isn't under the Node prefix in `include/node`. Output goes to a
new directory under `build/wasm-bench` including both disassemblies, the
extracted Wasm, generated C, all timed rows and checksums in `result.json`.
The phone and browser do not use this tooling.

## Measurement

```text
                   same Wine function and globals
                        /          |         \
               WebAssembly       wasm2c      web/wasm.fth
                   V8              C          ARM64 words
                    |            Clang        ABI adapter
                    |              |              |
                    +------- one Mac thread ------+
```

The Forth compiler runs offline in the project's JS-hosted Forth system.
Its native output is linked as executable text. The measured loop runs in
ARM64. macOS reserves x18 and uses x29 for its frame pointer. The adapter
moves the memory and globals base registers to x25 and x26. It checks the
disassembly and updates only the base field of each matching instruction.
The two words occupy 42,544 and 41,348 bytes, including their headers.

Every measured sample covers 256 calls on 4,096 synthetic records each.
The timer includes the entry wrapper and exit checks. Setup, compilation,
instance creation, copying inputs and verifying the output memory are
outside the timed region. Each pass varies the order. Four warmups precede
64 passes of both inputs on all four backends. Every call must return the
expected PC. Every sample must match the reference checksum of the full
512 KiB memory. The Forth adapter checks an out-of-bounds entry before
each timed sample. The wasm2c runtime uses explicit bounds checks.

## Apple M1 run

Node 24.21.0, V8 13.6.233.17, WABT 1.0.33, Apple Clang 16.0.0 at `-O2`
with contraction disabled, SIMDe 0.8.2. All 512 timed samples passed.
The replay module SHA-256 was
`4cbe02a606c6a5c7f1128298eb3da37f68cab0c321ccff2c52b9f5e61f34451a`.

| Engine | Integer CPU ns | Mixed x87 CPU ns | Integer elapsed ns | Mixed elapsed ns |
| --- | ---: | ---: | ---: | ---: |
| V8 TurboFan | 3.12 | 4.32 | 4.28 | 6.28 |
| wasm2c and Clang | 5.09 | 6.59 | 8.76 | 12.42 |
| Forth base | 5.06 | 7.95 | 8.99 | 15.55 |
| Forth memory fusions (0x16) | 5.08 | 8.08 | 7.73 | 13.24 |

Medians are nanoseconds per input record. The machine was heavily loaded.
Thread CPU time excludes time waiting to run. The scheduler could move
the thread between cores. Small differences are inconclusive here. In
particular, enabling memory fusions made little difference on this host.
These timings isolate one hot function and exclude the rest of the
emulator, JavaScript host callbacks, rendering and display work.
