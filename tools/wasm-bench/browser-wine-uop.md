# Wine dispatch in the Forth browser and native shells

Use a local copy of the Wine Wasm module with the pinned
[`$uop_fast` body](phone-wine-uop.md). The script locates it by digest.
The Mac option runs a page of the Forth browser natively on Apple Silicon.
The shell options use the same [executable lookup](../js-bench/README.md)
as the JavaScript benchmarks. No hypervisor or emulator is involved.

```sh
node tools/wasm-bench/browser-wine-uop.js --input path/to/wine.wasm \
  --engines mac,v8,jsc --rounds 6
node test/wasm-browser-wine.js
```

For a phone run, use an existing `tools/phone.js` reservation and the
revision of the code running on the phone. The script transfers a
temporary HTML page and a replay script to the RAM disk, runs each
round in a fresh page and closes it. It uses the current browser build.

```sh
node tools/wasm-bench/browser-wine-uop.js --input path/to/wine.wasm \
  --engines phone --phone WEB --phone-build REVISION --rounds 3
```

Each engine runs the same generated file. Each timed batch calls one
export 512 times by default. Its Wasm wrapper makes one indirect call
per export to the original 18,488-byte function, which processes 4,096
synthetic records. The two input streams alternate order between
passes. Three untimed passes precede seven timed passes per workload.
The timer includes the JS loop, export and indirect dispatch. It excludes
loading, compilation at startup, restoring memory and hashing.

The runner checks the exit address on every invocation. After each batch
it compares a checksum over all 512 KiB with a Node reference run. The
Forth counters must also show two compiled calls per export, all indirect
calls chained after the first, no host imports and no page errors.
Times use the page or shell's `performance.now()` wall clock. The report
shows median nanoseconds per input record and the range of round medians.
Concurrent CPU use affects these numbers. They describe one loop and
exclude the rest of Wine, GPU work and presentation.

The directory printed at startup contains the generated script, raw
captures and `results.json` with revision, engine versions, checksums,
timings and counters. Keep the generated script local, since it embeds
the extracted Wasm function.
