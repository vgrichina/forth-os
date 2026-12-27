# Compiling all of berrry.wine before its first call

On a Nexus 5X, Forth prepared **18,739 Wasm bodies in 6.000 seconds**.
The 325 imported functions have no bodies in the module. JavaScript loads the
unmodified site and supplies its host functions. Forth visits the module at
the first bridge binding, before entering the first Wasm function.

```text
     19,064 functions
          |
          +-- 325 imports ------------------------> host
          |
          +-- 18,739 bodies --> WB-DECODE
                                  |
                                  +--  4,826 bounded native ARM64 words
                                  +-- 13,795 resumable ARM64 words
                                  +--    118 decoded for the Forth executor
                                  +--      0 skipped or failed
```

The pass builds anonymous entries in the regular browser tables. A caller
can suspend at an import, let the host work and resume at the saved site.
A loop that needs this capability goes through the resumable compiler.
The benchmark avoids installing a second, root-only copy of such a loop.
All of this takes place on the phone. There is no saved image of the
generated words and every fresh page pays its own compilation cost.

The timer covers the Forth loop, including compiler attempts, publication,
decoding and watchdog service. Download, JS parsing, table construction
and the game itself sit outside this interval.

| Metric | Nexus 5X |
| --- | ---: |
| Counter ticks at 19.2 MHz | 115,205,309 |
| Native function coverage | 99.37% |
| Native code, headers and alignment | 12,964,620 bytes |
| Additional decoded map space | 2,773,824 bytes |
| Free code space immediately after the pass | 11,028,688 bytes |

The decoded map occupies space in a separate allocation. The two byte
counts describe the material written and exclude other browser allocations.
With a 32 MiB browser dictionary the emulator completed the pass but later
ran out of code space. Both benchmark modes use a 40 MiB dictionary on a
fresh browser box, a larger share of the page area for code, a 20,480-entry
word table and a 20 MiB cap on resumable entries. Production defaults
stay unchanged.

## Whole module versus on demand

Both trials used the same RAM-booted image and a fresh page on the same
Nexus 5X. The eager trial ran first. The browser opened the public
`quake2_demo` route, showed the menu and started the Easy game. The
on-demand compiler had visited 1,553 functions at the menu and 1,644 by
the room. Both modes used the same ARM64 memory optimizations.

| Visible browser measurement | Whole module | On demand |
| --- | ---: | ---: |
| Start to menu on panel | 129.09 s | 132.11 s |
| Easy to room on panel | 416.00 s | 414.66 s |
| Complete WebGL readback intervals | 58 | 61 |
| Total window | 156.49 s | 160.67 s |
| Median interval | 2,482 ms | 2,456 ms |
| 95th percentile interval | 4,023 ms | 3,838 ms |
| Readbacks per second | 0.371 | 0.380 |
| Mean time in the GL port per interval | 14.71 ms | 15.02 ms |
| Mean draws per interval | 49.84 | 50.56 |
| GL rejects | 0 | 0 |

These are single runs. Readbacks measure browser output cadence. Some
results repeat the previous picture. A separate sparse pixel check saw
changes in 44 of 48 sampled submissions in the eager trial and 43 of 45
in the control. The readback counts cannot establish the visible frame rate.

On demand, only 82 entries reached the decoded executor while about
130 million reached native code during the measurement. A separate
8,192-sample timer profile in each mode found roughly 35% in compiled
Wasm, 19–20% in its dispatcher, 34–35% in Forth helpers and 5–6% each
in compiled JS and VM code. The eager build used about 10.5 MiB more
code space by the room. Keeping on-demand compilation saves that space
and gave comparable timings here.

## Reproduce

Run from the checkout root. The tool copies tracked working files to a new
directory under `build/`. Each invocation makes a separate tree. It checks
the insertion points and will stop if the compiler has changed.

```sh
bench=$(node tools/wasm-bench/whole-module.js --prepare)
(cd "$bench" && sh build.sh && sh phone/build.sh)
node test/wasm-whole-module.js
```

On a development Nexus already using the Forth USB REPL, boot the resulting
image in RAM. Connect to Wi-Fi in Forth OS. Open the browser house with
`HEX INCLUDE /web.fth` if it is not already loaded. Start with the viewer
closed and no prepared page.

```sh
node tools/phone.js lock WEB
node tools/phone.js boot WEB "$bench/build/nc.img"
# Once connected and the browser house is loaded
node tools/phone.js run WEB tools/show-app.fth tools/webgl-times.fth tools/wasm-bench/whole-phone.fth
node tools/phone.js run WEB 'HEX S" https://berrry.wine/?app=quake2_demo" -1 AW-OPEN'
node tools/phone.js run WEB -t 5 'HEX SHOW-APP'
```

`SHOW-APP` keeps the viewer open. Its short host wait expires while the
page runs. After the menu appears, use a separate REPL command to read
the counters. Keep the page alive until the read has completed.

```sh
node tools/phone.js run WEB 'HEX AW-INFO AW-CALLS AW-AOT WP.' > "$bench/build/phone-result.log"
node tools/wasm-bench/whole-module.js --report "$bench/build/phone-result.log"
node tools/phone.js run WEB 'HEX AW-CLOSE'
node tools/phone.js unlock WEB
```

For the control, use the same image and a fresh page. Pass `0` instead of
`-1` to `AW-OPEN` and omit `AW-AOT`. In hex, `AW-INFO` prints total functions,
imports, attempted compilations, standalone words, resumable words, decoded
bodies, remaining code bytes and errors. `AW-CALLS` prints decoded entries,
resumable entries, native leaf entries, host calls and errors. The counters
are cumulative. Subtract snapshots at both ends of a window. `WP.` and
`WPLIST` use decimal as described in [webgl-times.fth](../webgl-times.fth).

For offline emulation, use a local capture made with
[test/wine-home.js](../../test/wine-home.js) and the demo assets. Pass
`--eager` to enable the first large module automatically. This switch
applies to the first module bound with at least 256 defined functions on
a fresh page. The log parser rejects inconsistent or incomplete passes.

```sh
eager=$(node tools/wasm-bench/whole-module.js --prepare --eager)
fixture="$PWD/build/wine-quake2.json"
(cd "$eager" && sh build.sh && WINE_FIXTURE="$fixture" TIME=480 \
  node test/wine-home.js --quake2 --gameplay >build/result.log)
node tools/wasm-bench/whole-module.js --report "$eager/build/result.log"
```
