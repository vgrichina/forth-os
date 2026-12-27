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

## Measurements

At `448b732`, the Apple M1 ran six rounds of each engine in rotating
order. The Nexus 5X ran three rounds with the same browser sources
(`21629e9` loaded in RAM). The default 512 calls per batch produced
checksums 4140274698 and 1733759083. Each Forth page reported 20,480
compiled calls, 10,239 chains, zero host imports and zero errors.

| Nanoseconds per record | Integer | Mixed x87 and integer |
| --- | ---: | ---: |
| M1 Forth browser | 7.14 [4.16–11.44] | 11.83 [6.34–20.72] |
| M1 V8 15.4.49 | 2.41 [2.20–2.64] | 3.37 [3.06–3.93] |
| M1 JSC WebKit 305473 | 2.95 [2.31–5.17] | 4.97 [3.40–15.75] |
| Nexus 5X Forth browser | 57.53 [57.52–57.54] | 108.48 [108.32–111.46] |

Host contention was substantial, especially for Forth and JSC. Use
the ranges when estimating speedups. In a [phone game profile](../../WINE-ENGINE.md#public-quake-ii-after-the-counted-pixel-loop)
this one dispatch function accounted for 9.44% of page samples.
