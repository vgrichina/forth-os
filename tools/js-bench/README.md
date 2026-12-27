# JavaScript engine comparison

Run from the repository root on the Apple ARM64 host.

```sh
node tools/js-bench/run.js
node tools/js-bench/run.js --engines mac,v8,jsc
node tools/js-bench/run.js --engines mac,qjs,v8,sm,jsc --rounds 1 --samples 3 --min-ms 10
```

The default run uses the native Forth browser on Apple Silicon and four JS shells on the same host. Each engine runs in a fresh process for each of three rounds. The order rotates every round. With `mac`, the benchmark runs inside a blank browser page using `performance.now()`. The timer excludes building Forth, starting the page, loading the script and checking the results. Run from a stable checkout with `TCG` unset. This mode uses neither QEMU nor HVF.

Select `arm` explicitly to reproduce the earlier HVF measurements. This mode snapshots the source in its run directory and uses the `test/js262.js` QEMU boot. Run `./build.sh` first if `build/bootvm64` is missing.

| Engine ID | Executable lookup | Override |
| --- | --- | --- |
| `mac` | Native cooperative page in `test/pageinside.js` | |
| `arm` | `qemu-system-aarch64` on `PATH` | |
| `qjs` | `qjs` on `PATH`, then `~/.jsvu/bin/quickjs` | `QJS` |
| `v8` | `d8` on `PATH`, then `~/.jsvu/bin/v8` | `D8` |
| `sm` | `sm` on `PATH`, then `~/.jsvu/bin/sm` | `SM` |
| `jsc` | `jsc` on `PATH`, then `~/.jsvu/bin/jsc`, then the macOS system shell | `JSC` |

Each engine runs `kernels.js` with the same deterministic inputs and checksums.

| Kernel | Work per invocation |
| --- | --- |
| `pixels` | Convert a 148×204 rectangle from BGRA to RGBA using row views and a preallocated destination |
| `direct` | 16,000 ordinary JS function calls with four arguments |
| `rest` | The same 16,000 calls and result through a rest parameter and `Function.prototype.apply` |
| `dispatch` | Execute 12,000 generated opcodes through a switch with an eight-register integer file |
| `properties` | Read and write 20,000 records with two shapes and an inherited property |

Each invocation contributes a deterministic checksum. The pixel check also hashes the complete output after each batch. Setup and that full pixel hash are outside the sample clock. The runner compares kernel identities and checksums across engines and fails on a mismatch.

Each kernel gets three warm invocations, then calibration doubles the batch size until two samples reach the requested duration or the size cap. Two more warm batches run at that size before the seven default measured batches. Batch length can differ by engine and round to account for clock resolution and throughput. The terminal table shows microseconds per single invocation, using the median of the round medians and the range of those medians. Raw batch times, repetition counts, within-round medians, median absolute deviations, executable versions, and the host and source revisions are written under `build/js-bench/run-*`. Keep `results.json` with any published numbers.

The host report is elapsed wall time. The QEMU guest uses Forth `TICKS` through a JS host function. Shells use `performance.now` where available and `Date.now` otherwise. The batch size reduces timer quantization, especially for QuickJS's millisecond clock. Scheduling, JIT tier changes and GC can still affect individual samples. The shell configurations use their defaults. This comparison covers the listed workloads on the named host. Device timing and full-browser frame rates require their own measurements.

## Native Mac and Nexus 5X baseline

The M1 ran the browser at `e63ba87`, V8 15.4.49 and JavaScriptCore from
WebKit r305473 on Darwin 23.6.0. Each entry is microseconds per invocation.
Brackets give the range across six processes. Each process ran seven
timed batches with a 60 ms target. All checksums agreed.

```sh
node tools/js-bench/run.js --engines jsc,v8,mac --rounds 6 --min-ms 60
```

| Workload | Forth JS | V8 | JavaScriptCore |
| --- | ---: | ---: | ---: |
| Pixels | 289.18 [262–471] | 41.65 [39–46] | 47.78 [44–62] |
| Direct | 184.14 [171–216] | 22.63 [22–25] | 25.64 [23–27] |
| Rest and apply | 381.10 [320–587] | 23.47 [22–26] | 25.26 [25–27] |
| Dispatch | 822.06 [750–1650] | 117.78 [112–155] | 113.87 [108–159] |
| Properties | 276.89 [249–567] | 63.55 [60–114] | 51.66 [46–65] |

Rest and apply costs 2.07 times the direct loop in Forth JS, compared
with 1.04 in V8 and 0.99 in JSC. Host load varied between rounds.
Compare changes on the same machine with interleaved controls.

The physical Nexus 5X ran the same fixture with browser code at
`f213d53` and QuickJS 2026-06-04. Here the unit is **milliseconds** per
invocation. Each engine ran three rounds of seven batches targeting
40 ms. All work counts and checksums matched.

| Workload | Forth JS | QuickJS |
| --- | ---: | ---: |
| Pixels | 5.936 | 49.756 |
| Direct | 3.682 | 26.287 |
| Rest and apply | 7.698 | 66.030 |
| Dispatch | 12.493 | 40.147 |
| Properties | 6.402 | 30.612 |

## Isolated phone browser box

With the phone booted to the Forth REPL, run the following commands in the repository root. Replace `WEB` with the name you use to hold the phone. The fixture runs inside a fresh blank page of the installed browser on each round. The script prints the capture path under `build/js-bench/phone-*`.

```sh
node tools/phone.js lock WEB
node tools/js-bench/phone.js WEB 3
node tools/phone.js unlock WEB
```

The serial link carries the fixture and the results. The phone computes elapsed time using browser `performance.now()`. For a same-device comparison, build the [native ARM64 QuickJS guest](phone-qjs/README.md) and save its `JSBENCH` lines in a separate log. Compare two sets of captures without starting a host runtime.

```sh
node tools/js-bench/report.js --compare forth.log -- quickjs.log
```

Either group can contain multiple files. The report checks the per-batch measurements, settings, work counts and checksums. Record the device and the build of both engines alongside your logs.

### Physical Nexus 5X results

The ARM64 browser ran in a temporary page template on the phone with the typed-array changes in `8432152`. The measurements preceded the separate signed-zero correction in `0f16457` and the native frame change in `47a1aab`. QuickJS 2026-06-04 ran in a separate Forth process with a minimal host and a private allocator. Forth compiled the JS and QuickJS interpreted it. Each engine used six fresh processes with seven timed batches per workload in each process and a 40 ms calibration target. The times below are medians of round medians in milliseconds per invocation and exclude setup and USB transfer.

| Workload | Forth | QuickJS | QuickJS time / Forth time |
| --- | ---: | ---: | ---: |
| 30,192 pixels | 8.162 | 49.760 | 6.10× |
| 16,000 direct calls | 11.939 | 26.288 | 2.20× |
| 16,000 rest and apply calls | 16.358 | 66.095 | 4.04× |
| 12,000 dispatch steps | 14.582 | 38.010 | 2.61× |
| 20,000 records of two shapes | 6.640 | 30.629 | 4.61× |

At `97f1d6d` dispatch took 18.174 ms and rest forwarding took 18.263 ms. The dispatch loop reads and writes typed arrays. The new code checks the live receiver, length and backing address before using the specialized instructions.

The same phone at `72f9b36` took 66.605 ms for rest and apply and 113.976 ms for the property workload across three rounds. These two kernels exercise forwarding without materializing the rest array and alternating between records with different layouts. Game response also depends on Wasm execution, event handling, graphics and presentation.

### Measuring ordinary calls

The `direct` workload calls `target.step(x, i & 15, 0x87654321, i)`. Its time
covers the entire loop including the lookup, argument expressions,
`this.bias`, the arithmetic and the return. The first call compiles each
function to ARM64. For two unknown operands, the compiler previously
sent XOR through the full runtime because both operands could be BigInts.
The new code checks the numeric tags and preserves a tagged result if
the slower operation returns a BigInt.

On the Nexus 5X, swapping just the ARM64 translator in a fresh browser
template gave these six-round medians using the same installed system.
The table uses milliseconds per invocation and seven timed batches per
round. The QuickJS column comes from a separate six-round capture on the
same phone.

| Workload | Before | Guarded numeric paths | QuickJS |
| --- | ---: | ---: | ---: |
| 30,192 pixels | 8.218 | 8.146 | 49.759 |
| 16,000 method calls | 11.861 | 3.948 | 26.292 |
| 16,000 rest and apply calls | 15.463 | 7.876 | 66.078 |
| 12,000 dispatch steps | 13.606 | 12.476 | 38.006 |
| 20,000 records | 6.666 | 6.638 | 30.629 |

To separate call costs, run the regular phone benchmark first, then
evaluate [call-paths.js](call-paths.js) in another blank page while still
holding the phone lock.

```sh
node tools/send.js -n WEB tools/js-bench/call-paths.js=/web/call-paths.js
node tools/phone.js run WEB -t 60 \
  'HEX S" https://example.invalid/calls/" PHONE-JS-PAGE' \
  'S" /web/call-paths.js" RESOLVE FETCH PHONE-JS-BOX @ S" SCRIPT>" PHONE-JS-WEB PHONE-JS-OK' \
  'PHONE-JS-CLOSE'
```

`JS-CALLS` gives median ns per iteration over 12 batches with rotating order.
Every workload must produce the same checksum. The direct method in this
smaller fixture took 695 ns before, 250 ns with only the bitwise change
and 229 ns with both bitwise and addition changes. Inline arithmetic
reading `target.bias` took about 99 ns in each version. Code layout and
the surrounding functions differ from the five-workload run.

### Property reads and row offsets

A second Nexus 5X trial used the same RAM image throughout. The installed
compiler, an alternative property lookup, and the same lookup with integer
multiplication each ran in fresh browser pages. The table shows medians
in milliseconds per invocation across five, three and five pages respectively.
Each page ran seven measured batches with the standard checksums.

| Workload | Installed | Property reads | Reads and multiplication |
| --- | ---: | ---: | ---: |
| 30,192 pixels | 8.062 | 8.084 | 5.930 |
| 16,000 direct calls | 3.950 | 3.661 | 3.661 |
| 16,000 rest and apply calls | 7.878 | 7.640 | 7.650 |
| 12,000 dispatch steps | 12.468 | 12.437 | 12.429 |
| 20,000 records | 6.642 | 6.401 | 6.400 |

Both ordinary property reads and method lookups now handle a slot on the
receiver, a cached prototype slot or a cached miss. The receiver's shape
must match. Prototype reads and misses also require an unchanged epoch.
The shorter call fixture measured 226 ns per direct iteration before and
207 ns with either lookup variant. A plain function took 161 ns in both.

In the pixel workload the width comes from an enclosing scope. Guarding
unknown numeric products as integers keeps the row offset usable by the
integer index and typed store paths. Overflow, negative zero and objects
still take the general path. Known doubles use floating-point operations.

[blit-paths.js](blit-paths.js) isolates a different loop with an explicit
integer width and an optional alpha-channel setting. Run it in place of
`call-paths.js` above. It checks every output byte before and after each
set of 12 passes over 16,384 pixels. `BLIT` lists microseconds per pass
for a missing setting, own true, own false and inherited true. The missing
case took 3.663 ms with the installed compiler and 3.369 ms with both
changes. This loop showed little sensitivity to the multiplication change.

### ARM64 bitwise maps

Using the counted loop in `web/jsarm.fth` reduced the Nexus 5X pixel
kernel from 5.935 ms to 1.100 ms. These are medians of two control and
three experimental browser processes running seven timed batches with
a 40 ms target. All five checksums and the full pixel hash agreed.

For `blit-paths.js`, alternating compilers on the same phone gave these
medians in microseconds per 16,384 pixels. The input array and options
are recreated in each fresh page.

| Compiler | Missing | Own true | Own false | Inherited true |
| --- | ---: | ---: | ---: | ---: |
| Control | 3365 | 3175 | 2870 | 3343 |
| Counted | 664 | 661 | 661 | 661 |
| Control | 3365 | 2982 | 2871 | 3343 |
| Counted | 663 | 658 | 659 | 660 |

The M1 ran the full five kernels six times per compiler, alternating
in ABBA order, with seven batches targeting 50 ms. The median for pixels
went from 325.80 to 92.18 microseconds. Host load varied considerably
between processes, especially for calls. Check the whole page separately
because painting, scheduling and the guest's work also contribute to
visible response time.

### Strict rest forwarding and the Mac shells

On the Nexus 5X, `21629e9` reused the incoming JS argument slots for
eligible strict calls through `apply`. In fresh browser pages, 16,000
forwarded calls went from 7.699 to 5.585 ms, saving 27.5%. The direct
method control took 3.683 and 3.682 ms. These are medians of two
`1be975d` and four `21629e9` pages, each measuring seven batches
targeting 40 ms. The checksums and work counts agreed.

The shorter `call-paths.js` fixture is sensitive to code placement.
Varying the starting address in four-byte steps over 32 fresh pages,
forwarding improved from 414–481 to 314–348 ns per iteration. Plain
function calls took 166–167 ns in the control. With forwarding enabled
they took 166–167 ns at most addresses and about 234 ns at nine of them.
Padding every generated function to eight bytes increased the number of
slow plain calls, so the compiler keeps its existing alignment.

The Apple M1 ran the native Forth browser at `21629e9`, V8 15.4.49 and
JavaScriptCore (WebKit revision 305473) on macOS Darwin 23.6.0. Values
are microseconds per workload, median of six fresh processes rotating
engine order. Each process timed seven batches targeting 60 ms. The
phone column is a separate physical-device measurement of the same work.

| Workload | Mac Forth | Mac V8 | Mac JSC | Nexus 5X Forth |
| --- | ---: | ---: | ---: | ---: |
| 30,192 pixels | 141.61 | 63.18 | 90.49 | 1,074 |
| 16,000 direct method calls | 418.49 | 30.11 | 40.36 | 3,682 |
| 16,000 forwarded calls | 540.06 | 30.20 | 38.89 | 5,585 |
| 12,000 dispatches | 1,754.29 | 160.13 | 191.43 | 12,498 |
| 20,000 records | 510.59 | 89.31 | 77.66 | 6,404 |

Host load varied substantially. Mac Forth's direct workload ranged from
253 to 1,260 µs across those six processes. A second set at `448b732`
with eleven batches targeting 20 ms measured 436.69, 31.29 and 49.40 µs
for direct calls, and 535.92, 30.04 and 46.17 µs for forwarding. The
largest difference to both shells was in calls. The
[Wasm replay](../wasm-bench/browser-wine-uop.md) measures a separate
workload inside the guest interpreter.

### Combining logs with host results

Import one or more raw phone logs alongside an existing host run without rerunning the host.

```sh
JS_PHONE_DEVICE='Nexus 5X Forth browser' JS_PHONE_BUILD=72f9b36 \
  node tools/js-bench/report.js build/js-bench/run-EXAMPLE/results.json phone-1.log phone-2.log phone-3.log
```

Set `JS_PHONE_CAPTURE` to a single raw capture path as an alternative to listing it on the command line. `run.js` also accepts that environment variable and saves a `combined.json` after its host rounds. The importer checks workload sizes and checksums against the host report and labels phone measurements as a separate physical-device row.
