# Wasm loops on ARM64

For a full berrry.wine module, see the [whole-module benchmark](whole-module.md).
Use the [browser replay](browser-wine-uop.md) to compare one Wine loop
in the native Forth browser, the phone browser, V8 and JavaScriptCore.
For a replay of Wine’s full `$uop_fast` function on synthetic inputs, see the
[Nexus 5X benchmark against wasm2c](phone-wine-uop.md) and the
[native Apple Silicon comparison with V8 and wasm2c](mac-wine-uop.md).
For smaller loops, see the [paired Nexus 5X runs against wasm2c](phone-wasm2c.md)
and the [Apple Silicon engine comparison](timings.md). The [JavaScript comparison](../js-bench/README.md)
uses separate JS workloads and includes a native QuickJS build on the phone.
To profile a running browser page, use the [ARM64 timer sampler](page-sample.md).
To compare time running a page with gaps between its turns, use the [scheduler probe](page-schedule.md).
To measure calls between JS and Wasm, see [the phone callback benchmark](callbacks.md).

The browser and the standalone Forth interface both compile eligible Wasm
functions into native Forth words. A function starts with a NATIVE header
and contains ARM64 code. The generated arithmetic loop in this benchmark
has no calls, loads, stores or JS work on its inner path.

```text
                            Wasm i32 locals       Forth word on ARM64
  x = (x + step) ^ mask     get x, step, add      add  w1,  w15, w13
                            get mask, xor         eor  w15, w1,  w12
  repeat while --n          tee n, br_if          subs w16, w16, #1
                                                  b.ne loop
```

W16 counts only the iterations that fit before the next watchdog deadline.
The original count holds the remaining work. Preparing a batch, spilling on
a yield, resuming and checking the zero-trip case all take extra code outside
this four-instruction loop. The complete optimized arithmetic word is 200
bytes, up from 116. A loop that reads its counter in the body keeps the
ordinary per-entry check.

## Phone results

Nexus 5X running Forth OS. The table shows median nanoseconds per round
across 32 paired trials of `468d42a` and `1459d7d`. The rightmost column
counts static instructions in the highlighted loop regions. Switches
include alternative handlers. A particular path executes a subset of them.

| Round | Before | After | Speedup | ARM64 before / after |
| --- | ---: | ---: | ---: | ---: |
| Arithmetic | 18.55 | 2.91 | 6.37x | 15 / 4 |
| Arithmetic via helper | 26.41 | 2.91 | 9.06x | 21 / 4 |
| Word dispatch | 354.26 | 100.22 | 3.54x | 148 / 65 |
| Packed dispatch | 277.02 | 97.74 | 2.83x | 127 / 71 |
| Local accumulator | 179.94 | 83.08 | 2.17x | 79 / 47 |
| Address calculation | 135.99 | 38.08 | 3.57x | 77 / 31 |
| Segmented scan | 61.31 | 28.69 | 2.14x | 45 / 31 |
| Float dot product | 81.26 | 34.21 | 2.38x | 46 / 19 |

Each dispatch round runs ADD, XOR and a guest jump. Other rounds cover
one arithmetic step, one address, one scan element or one float pair.
The synthetic input shapes follow the ToyVM experiments in
`wine-assembly/tools/toyvm/uop-wasm.js`. Moving the accumulator to a
local assumes the destination register is known. See the
[Wine engine notes](../../WINE-ENGINE.md) for actual application measurements.

The hand-written arithmetic control took 2.61 ns per step without a
watchdog. An ordinary Forth `FOR ... NEXT` word took 16.49 ns. The
Wasm-generated word and the hand control both run four instructions
in the steady state. Their loop setup and service costs differ.

The 19.2 MHz counter covers 262,144 rounds per sample. The harness runs
both compilers inside a single private process, alternates which goes
first and reverses the kernel order. Transfer, initialization and compilation
are outside the timer. The timer includes calls, resetting the guest
accumulator and comparing the result in each invocation. Each compiled
entry and the hand control start on a 64-byte boundary. The eight
optimized words in a live browser page matched all 2,564 bytes captured
from the standalone compiler.

Placement matters on this CPU. Across separate runs, an earlier version
of the local-accumulator loop with identical indirect dispatch instructions
ranged from about 92 to 134 ns. Repositioning the same arithmetic loop in
four-byte steps changed its time from about 4.22 to 2.91 ns when the first
arithmetic instruction landed on an eight-byte boundary. Repeat paired
measurements when changing layout. The report shows p10, median and p90
and retains every trial in the selected capture.

### Calling from the browser

The JS test runs 1,000 calls with four numerical arguments, one arithmetic
round each. The medians below include the JS loop. Each sample checks its
final value against a single long Wasm invocation outside the timer. These
were separate, five-run measurements. The large variant appends 248
unused bodies to cross the 256-function threshold.

| Module | Baseline | Arithmetic ms | Via helper ms |
| --- | --- | ---: | ---: |
| 9 functions, ahead of time | `dd69091` | 24.51 to 3.18 | 24.60 to 3.16 |
| 257 functions, on demand | `bad4b30` | 14.73 to 3.60 | 14.74 to 3.71 |

The optimized build is `1459d7d`. An eligible integer export enters a
compiled word directly. JS conversions that can run user code keep the
original wrapper. Large modules retain a distinct entry for a loop called
from another Wasm function so that nested calls share the watchdog budget.
The browser tests cover both entries, shared memory views after growth,
separate instances, callback reentry and traps.

### Calling through a Wasm table

The third browser fixture puts the eight kernels behind `call_indirect`.
The call happens once per invocation. The loops themselves are unchanged.
This exercises the register convention used by separately compiled browser
functions, including their watchdog continuations.

In this path, `WB-FLY` has the activation address in X27. Passing it
directly frees X22 for the last valid starting address of a four-byte
access. The limit is the memory size minus four, computed in 64 bits
on each entry. The signed comparison against a zero-extended address
rejects every address when the memory is empty. For a load at offset zero
the inline bounds check changes as follows.

```text
    Before                                After
    adds  w16, w1, #4                     cmp   x22, w1, uxtw
    ccmp  w16, w23, #2, lo                b.lt  trap
    b.hi  trap
    ldr   w1, [x18, w1, uxtw]             ldr   w1, [x18, w1, uxtw]
```

Nexus 5X, median ns per round, with the same JS compiler in both
versions. Four fresh browser processes ran original, modified, modified,
original. Each process timed seven samples per row, reversing the order
of kernels on alternate samples. Each sample repeats a 65,536-round
invocation eight times, or 40 times for the arithmetic control. Timings
include the JS call, register resets and result checks.

| Loop through the table | Original | Precomputed limit |
| --- | ---: | ---: |
| Word dispatch | 104.85 | 102.82 |
| Packed dispatch | 102.82 | 100.93 |
| Local accumulator | 85.56 | 83.19 |
| Address calculation | 48.59 | 38.72 |
| Arithmetic | 4.64 | 4.64 |

The address loop took 20% less time. The three dispatch loops took
about 2–3% less. The absolute times depend on instruction placement.
The standalone captures above use a different calling convention.

### Loop checkpoints

Every 1,024 loop entries the browser's native dispatcher reads the same
counter as Forth's `TICKS`. If the last scheduler check was less than
four milliseconds ago, it can resume the compiled word immediately.
When the interval has elapsed, the dispatcher returns to `WATCH` in
Forth to account for the time and run the scheduler. Both paths share
the remaining budget across calls.

In a second experiment with the precomputed limit in both builds, we
changed only the checkpoint handling. The same four-process protocol
gave these median times on the phone.

| Loop through the table | Always return to Forth (ns) | Read clock in dispatcher (ns) |
| --- | ---: | ---: |
| Word dispatch | 102.95 | 98.06 |
| Packed dispatch | 100.95 | 95.95 |
| Local accumulator | 83.20 | 78.22 |
| Address calculation | 39.59 | 37.08 |
| Arithmetic | 4.64 | 2.97 |

A longer run of 240 arithmetic invocations covered 15,728,640 rounds
in 46.76 ms. A counter on `'JS-PAUSE` recorded 12 scheduler calls.

### Browser listings in the report

Select **Compare browser** to switch the kernel list, timings and
instruction columns to the table fixture. Open **Browser dispatch** in
the source panel for the entry code and clock check. The arithmetic
loop has four instructions in both captures. Its improvement comes
from the path between batches.

| Kernel | Browser before (ns) | Browser optimized (ns) | Hot instructions |
| --- | ---: | ---: | ---: |
| Arithmetic | 4.64 | 2.97 | 4 / 4 |
| Arithmetic via helper | 4.64 | 2.97 | 4 / 4 |
| Word dispatch | 105.06 | 97.95 | 65 / 58 |
| Packed dispatch | 102.86 | 95.98 | 71 / 65 |
| Local accumulator | 85.80 | 78.24 | 47 / 45 |
| Address calculation | 40.03 | 37.08 | 31 / 28 |
| Segmented scan | 31.81 | 29.96 | 31 / 31 |
| Float dot product | 39.78 | 37.76 | 19 / 19 |

These are separate captures of the browser at `6e13437` and a private
page using the compiler and dispatcher from `c331f40`. They use the same
Wasm bytes. Each row shows medians across 16 samples per build with the
order rotated and reversed. Each sample covers 524,288 rounds, or
2,621,440 for the arithmetic rows. The page uses normal code placement.
The four-process experiments above isolate individual changes more
closely. Neither experiment measures game frames.

To capture the installed browser, load `/web.fth` at the phone prompt
and reserve the USB line. The script creates and closes a private page.
It uses the same temporary file as `tools/phone-js-test.js`.

```sh
node tools/phone.js lock WEB
node tools/wasm-bench/chain.js WEB
node tools/phone.js unlock WEB
```

`build/wasm-bench/chain.json` contains the module digest, word bytes,
entry offsets within a 64-byte line, rounds and elapsed milliseconds.
The capture first checks each live word against a fresh compilation in
the same page. The offline report uses the versioned captures in
`tools/wasm-bench/sample`.

## Rebuild the offline comparison

Run from the repository root. The sample needs the git history for the
captured compiler revisions. It uses saved phone samples and rebuilds the reference
engines locally. The phone has no runtime dependency on the host.

```sh
node tools/wasm-bench/profile.js --sample
open -a Safari build/wasm-bench/index.html
```

The generated HTML embeds its scripts, styles, source and data. Select
kernels and engines, then switch between the loop and the whole word.
Branch links jump to targets. Source tabs show WAT, Wasm byte offsets,
Forth compiler definitions and generated C. The two arithmetic kernels
also show JS call timings and their individual samples.

The host comparison was tested on Apple ARM64 with Node, WABT 1.0.33
(`wat2wasm` and `wasm-objdump` on PATH), Clang, GNU objdump and ARM64
SpiderMonkey and V8 shells capable of emitting code dumps. Set these
variables to override the defaults.

| Variable | Default |
| --- | --- |
| `WABT_ROOT` | `/opt/homebrew/opt/wabt` including wasm2c headers and runtime |
| `OBJDUMP` | `/opt/homebrew/opt/binutils/bin/gobjdump` |
| `SM` | `~/.jsvu/bin/sm` |
| `D8` | `~/.jsvu/bin/v8` |
| `WINE_ASSEMBLY` | `../wine-assembly` with `tools/wasm-native.js` |

Both wasm2c variants use Clang `-O2 -ffp-contract=off`. One uses guard
pages and the other uses explicit bounds and stack-depth checks.
SpiderMonkey runs Baseline and Ion. V8 runs TurboFan. All five
configurations check all eight outputs and guest accumulator values.
Their listings are for code comparison only. Unrolled copies, interrupt
polls, guard pages and trap handling affect static sizes and counts.

## Take a new paired capture

Boot Forth OS and load `/wasm.fth` at the USB REPL once if its words are
absent. Leave the REPL idle. The capture acquires the phone lock,
requires an unused Wasm box and closes its private process on exit.
Use compatible compiler revisions with the same public calling convention.

```sh
mkdir -p build/wasm-bench
git show 468d42a:web/wasm.fth > build/wasm-bench/reference.fth
node tools/wasm-bench/capture.js current web/wasm.fth 32 build/wasm-bench/reference.fth
node tools/wasm-bench/profile.js current
```

A fresh capture describes standalone calls. The JS call figures are only
attached to the saved sample. Run `node test/wasm-kernels-browser.js --prepare`
to write `browser.js`, `browser-large.js` and `browser-chain.js` under
`build/wasm-bench`.
Load each in a fresh browser page via `SCRIPT>`, then evaluate
`window.callTimes(1000, 1, "arithmetic")` and
`window.callTimes(1000, 1, "call_step")` five times each.
For the indirect calls, load `browser-chain.js` and use
`window.kernelTime(id, repetitions)`. IDs 0, 1, 2, 7 and 4 correspond to
the table rows in order. Confirm that `WB-CHAINS` advances in the page,
that `WB-DECODED` stays zero, and that each call prints `KERNEL` followed by
the function, repetition count and elapsed milliseconds.

## Checks

```sh
node test/wasm-kernels.js
node test/wasm-kernels-browser.js
node test/wasm-loop-branch.js
node test/wasm-loop-locals.js --browser
node test/wasm-module-native.js
node test/wasm-float-fields.js
node test/wasm-report.js
```

The first six use ARM emulation. The last checks the paired capture and
the generated report after `profile.js --sample`. Real site performance
also depends on guest execution, callbacks, graphics and presentation.
These microbenchmarks do not measure frame rate.
