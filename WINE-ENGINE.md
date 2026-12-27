# Wine engine improvements for berrry.wine

**Start with the browser host's API logging switch.** On a Nexus 5X in
the first room of Quake II, using the existing `set_api_log(0)` export
reduced the mean interval between completed WebGL readbacks from 2,388 to
1,710 ms. The browser was already running with verbose output disabled.
This is the only Wine change below with a measured phone result. The
experiment changed a running instance and restored its original setting.

At 60 FPS the entire frame has 16.67 ms. Even the faster run needs about
103 times the throughput to reach that target. Work on both guest execution
and presentation is necessary.

| Order | Change in wine-assembly | Evidence | First decision |
| --- | --- | --- | --- |
| 1 | Skip unused API tracing in the main browser instance | 28.4% shorter mean readback interval on the phone | Preserve every active observer and switch tracing back on at runtime |
| 2 | Shorten the immediate-mode OpenGL call path | Three GL methods account for 84.3% of the named GL log entries | Measure work per vertex with API logging already off |
| 3 | Specialize common x87 arithmetic and stack operations | 172,035 dispatches of one memory multiply encoding in five replay frames | Test a single guarded multiply before combining operations |
| 4 | Reuse address checks and eliminate redundant register traffic | Indexed memory and stack operations account for 21.6% of mapped dispatches | Measure which consecutive operations actually share a window |
| 5 | Keep hot indirect calls in compiled programs where legal | Three GL loops account for 32.5% of phone slice endpoints | Record the exact reason each loop leaves or misses the tier |
| 6 | Reduce work between guest execution slices | Promise jobs and ready callbacks remain significant with logging off | Measure useful guest work per wake and tail latency together |

All proposed changes should work for unmodified guest applications.
Addresses and function numbers below identify this capture only. They
must never select a runtime optimization.

## What was measured

The phone ran [the public Quake II demo](https://berrry.wine/?app=quake2_demo)
in the Forth OS browser on Adreno 418. The default µop tier was active.
The Wasm file rebuilt from Wine commit `0773ecf4a` matched the served
2,947,228-byte module byte for byte. Its SHA-256 is
`b6b9dd60b65adaf463dad0efb66b6815df0c613cb605990b3d0841862b4f1e81`.
Function names come from a separate build with the name section enabled.
The source paths in this document refer to that Wine revision.

### Phone experiment with the same camera position

After entering the level and turning once, leave the camera alone. Take
four consecutive windows in the order **on, off, off, on**. Repeat with
the detailed profiler removed. Keep the WebGL and panel counters running.
Exclude the first partial interval from each window. Each row below pools
complete intervals for that setting. The 95th percentile uses nearest rank.

| Detailed profiler | API logging | Intervals | Mean ms | Median ms | p95 ms | Draws per frame | Readbacks/s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| On | On | 29 | 2,436.8 | 2,433 | 2,729 | 45.0 | 0.410 |
| On | Off | 34 | 1,705.4 | 1,686 | 1,935 | 45.1 | 0.586 |
| Off | On | 22 | 2,387.9 | 2,327.5 | 2,712 | 45.0 | 0.419 |
| Off | Off | 32 | 1,710.4 | 1,688.5 | 1,988 | 45.2 | 0.585 |

The four means with only frame counters were 2,384.5, 1,730.6, 1,687.5
and 2,392.0 ms in order. The port rejected zero calls. Mean GL port time
was 17.7 ms with logging and 17.3 ms without. A completed readback can
contain an unchanged image. Measure changed panel frames and input latency
separately before claiming playable FPS.

### Repeat on the phone after the Wasm loop work

The browser built with the Wasm compiler from `1459d7d` and JS changes
through `6e13437` ran the public demo in a fresh RAM boot. In this
stationary view, the default camera faced more geometry than in the
earlier capture. Compare the settings within this run. The difference
between the two captures does not isolate the compiler's effect.

| API logging | Intervals | Mean ms | Median ms | p95 ms | Draws | GL port ms | Readbacks/s | Panel submissions |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| On | 27 | 3,043.3 | 3,013 | 3,294 | 49.3 | 20.4 | 0.329 | 27/27 |
| Off | 33 | 2,195.2 | 2,188 | 2,463 | 49.5 | 19.9 | 0.456 | 17/33 |

The same on/off/off/on experiment reduced the mean interval by 27.9%.
The phone accepted all GL calls. A panel submission here means the
viewer submitted the buffer after a readback and before the next one.
The counter cannot tell if two buffers contain the same pixels. The
additional readbacks with logging off did not consistently reach the
panel. Logging was restored after the test. The port time includes
readback and waiting, and excludes work in Wine and the browser before
each port call.

On the same boot, the public Minesweeper page took 289 ms for the first
group reveal. Seven further viewer taps on separate cells took 90, 96,
96, 90, 97, 99 and 97 ms from press to a changed cell bevel on the panel.
The median was 96 ms. This used `tools/mine-latency.fth` in the visible
viewer and excludes the hardware touch sensor. Paint took 3–4 ms.

### Detailed profiler counters from the earlier capture

With profiling on, the two logging-enabled windows made 498,005 calls to
each of `host.log` and `host.log_api_exit`. Both counts fell to zero in the
two logging-disabled windows. The callbacks themselves accounted for 8,276 ms
of 75,520 ms with logging enabled. The larger end-to-end difference also
includes changes to native suspension, argument handling, guest scheduling
and scene work. Further isolation is needed to divide that difference.

### Other captures

| Source | What the count means | Result |
| --- | --- | --- |
| Phone, 28.243 s of gameplay | Resolved calls from the native Wasm dispatcher, excluding inlined calls | 18,268,120 calls to 844 targets |
| Phone, separate GL capture | API names at the logging import | 90,198 named GL calls, including 31,956 `glTexCoord2f`, 31,828 `glVertex3fv` and 12,291 `glColor4f` |
| Phone, two slice samples | Next x86 instruction pointer on return from Wine's `run()` | 5,325 of 16,384 returns in three renderer loops |
| ARM replay, swaps 14 through 19 | Visits to the outer dispatch table in `$uop_fast`, counted by µop PC | 6,642,822 visits to 18,703 PCs, zero dropped counts |

The replay's independent selector total matched its PC total. Matching
the program generation, placement, entry address and bytes at both ends
attributed 6,638,189 visits to 259 guest entry addresses. The remaining
4,633 visits stay unattributed. A program can cover several guest ranges.
The phone's block count for a head can include chained programs. Neither
counter is a CPU time sample. The percentages below use the mapped replay
total unless otherwise stated.

## 1. Use the existing quiet path in the browser host

Wine already has the mechanism. In `src/09b-dispatch.wat`, `$api_log_on`
defaults to one. `$gl_imm_dispatch` in `src/09a8c-gl-encoder.wat` can
translate a name, scan its length, enter JS and call JS again at exit, even
when nothing is printed. The dedicated guest worker already disables
unused hooks in `lib/guest-worker.js`. The main browser path in `host.js`
instantiates the module and installs its own logger.

The empty default `log_api_exit` in `lib/host-imports.js` still incurs real
work. In `host.js` at line 3255 the host wraps **every** function in a
rest-argument function, tracks writes in flight, classifies the call,
invokes its target and handles a possible Promise. The Forth browser sees
that wrapper. Skipping it based on the name of the import would also skip
the observer's bookkeeping. Let the host that owns the observer decide
when the API events are unnecessary.

Apply the same policy after instantiation and whenever observer state
changes. Keep aggregate accounting through `get_api_calls()`. Explicit
diagnostic requests take precedence. If the host cannot determine whether
a custom hook consumes the event, leave logging enabled.

```text
refresh_logging(instance, observers)
    needed = verbose_output or named_API_trace or stack_audit
          or forwarded_guest_logs or active_observer or unknown_consumer
    if instance exposes set_api_log
        instance.set_api_log(needed)
```

Apply a transition at a guest boundary so an entry and its exit cannot
straddle different policies. Cover the main instance, new threads, restored
instances and worker inheritance. Keep fault diagnostics independent of
routine API tracing. Compare quiet and traced runs for API totals, selected
trace output, frame content, sound, and input. Add a mid-run on/off test
that verifies balanced callbacks. Keep the change in Wine so every browser
benefits and the Forth browser never has to recognize a particular site.

## 2. Reduce work per vertex before expanding GPU commands

The engine already has `$gl_imm_dispatch` and `$gl_imm_fast`. Profile the
work that remains between hitting a Win32 thunk and appending a vertex.
The measured Wasm targets give three places to start.

| Target in the deployed file | Resolved calls | Experiment |
| --- | ---: | --- |
| `$gl_list_context_key` (#7867) | 729,526 | Pass the resolved context down one dispatch to avoid repeat list walks |
| `$thunk_patch_record`, `$thunk_patch_changed`, `$thunk_metadata_addr` | 1,126,676 combined | Count repeated lookups of the same index in a single dispatch and reuse one validated metadata result where the publication rules allow it |
| `$gl_interleaved_intercept`, `$gl_current_color_query` | 177,693 each | Route the exact common setter and vertex opcodes directly to the existing handlers before unrelated query checks |

The counts include all callers. Many calls can return immediately. First
record table probes, chain lengths, slow branches and time per batch.
Only cache across calls if ownership and invalidation can be proven across
context switches, deletion, name reuse, sharing, patched thunks and workers.
Start with a single call's lifetime.

Once that path is correct, test a run of texture coordinates, optional
color and vertices appended to the existing private primitive. Capture
pointer values at call time. Preserve current attributes, error order,
display-list recording, observer behavior, API counters, locking and
cross-context publication. Stop at an observable state transition or an
unsupported operation and resume at the first unconsumed call. Compare
the resulting vertex stream and final GL state before comparing pixels.

Relevant files are `src/09a0e-process-memory.wat`,
`src/09a8ca-gl-lists.wat`, `src/09a8c-gl-encoder.wat` and
`src/09a8e-gl-state.wat`. The 275,357 calls to `$gl_sw_plane_d` also
justify measuring CPU-side clipping in `src/09a8g-gl-raster.wat`. A helper
name alone cannot identify which backend rasterized the frame.

## 3. Specialize a common x87 multiply

The [Wasm loop measurements](tools/wasm-bench/README.md) isolate the cost
of dispatch, address calculation and floating-point arithmetic on the phone.
The synthetic dot product uses Wasm `f32` semantics. The x87 operation below
also has to preserve the guest stack, precision and exception behavior.

Wine lowers x86 to µop records in `src/07e-uop-compiler.wat`. Forth compiles
the **Wasm functions** that read those records. In the measured build one
compiled function, `$uop_fast` (#1659), executes many different programs.
The instruction at guest address `0x00FAB8C4` illustrates why this matters.

```text
guest      fmul dword [ecx]          ST[0] *= f32[ECX]
              |
Wine       XARM32 0x14010            generic memory arithmetic record
              |
Wasm       #1659  0x05DF55          decode address, check window, widen f32
                   0x05E382          read x87 state, select operation
                   0x05E744          f64.mul
              |
Forth      WF-FLOAT                  emits the arithmetic at compile time
              |
ARM64      +0x74AC                   fmul d0, d0, d1
           +0x7614                   write back after precision checks
```

The 46,916-byte ARM word read from the phone matched the instrumented
compiler output at Forth OS revision `0c81dfb`. On one successful path
there are 147 instructions from reading the selector through FMUL. Those
include 14 three-instruction Wasm bounds checks and 29 loads or stores of
locals. Another 98 instructions reach the branch back to the budget check
for an ordinary finite result rounded to 24-bit precision. This is a
static path through the captured code. Exceptions, other precision modes,
window misses and budget checks change the path.

In the dense replay, 172,035 of 359,440 mapped XARM32 dispatches used
code `0x14010`. The three programs entering at `0xFAB7D8`, `0xFAB79D`
and `0xFAB8C4` together accounted for 696,463 dispatches of all kinds.
They share multiply, x87 stack exchange and status operations.

**First implementation.** In `$uc_x87_native_op` or `$uc_x87_insn`, choose a
specialized record for the memory multiply with no swap, comparison,
pop or alternate destination. Use the regular effective address and
window rules. Include the base-only addressing mode when the encoder
can prove there is no index. Preserve the state model of
`src/07d-uop-engine.wat`.

```text
if pending MMX state or unsupported x87 state
    resume original handler at this operation
address = calculate_guest_address(record)
if the four bytes do not fit the current window
    revalidate through the existing miss path and retry
operand = widen(load_f32(address + window.delta))
result  = load_ST0() * operand
if current precision or exception handling needs the slow path
    resume original handler before any register write
write_ST0_with_existing_rounding(result)
update tag and extended image state
advance by the exact record length
```

The existing XFLD32 path can already consume an eligible arithmetic
operation immediately after a load. Count how frequently an exchange
separates the two. Only then consider tracking a small permutation of x87
stack slots across a longer run. Preserve each intermediate rounding
point, flag update, fault location and stack change. On an exit, expose
all completed guest effects exactly once. Check zero signs, NaN payloads,
denormals, precision modes, full and empty stacks and MMX aliasing.

## 4. Remove repeated work in memory and register operations

The replay recorded 1,434,829 indexed loads, stores, pushes and pops.
The largest individual counts were LDX32 (651,818), PUSH32 (317,783),
STX32 (179,547) and POP32 (96,895). MOV, ADDI and ANDI together
contributed 1,373,916 more dispatches. Separately the phone recorded
742,576 calls to `$gl32` and 515,749 to `$gs32` in 28.243 s. Here
`gl32` means guest memory load. It is unrelated to OpenGL.

1. Count adjacent reads from the same unchanged base, each window hit
   and miss, and how often a loaded temporary feeds only one consumer.
   Emit a combined read path when a valid window covers the full span.
   Keep each original access and side exit available for the slow path.
2. PUSH32 and POP32 already fold a memory access and its ESP update.
   Try consecutive stack operations as a group only when intermediate ESP
   values, store barriers, aliases and page faults remain observable in
   guest order. A failing second push must preserve a successful first push.
3. Forward a value or constant through short sequences before assigning
   temporary slots. Respect partial registers, live flags, overlapping
   memory and every continuation that reads the value. Count eliminated
   dispatches, extra guards, spills and code growth.

The Wine check translates a guest address. The Forth compiler separately
enforces Wasm linear memory bounds. A compiler improvement can share one
proof across read-only fields of the same record with no intervening
observable effect. A Wine window hit cannot replace that proof.

## 5. Explain indirect call exits before adding another compiler

The three renderer loops at `0xFA20A1`, `0xFA7955` and `0xFA77CB`
returned `uop_head_live = 0` and `uop_head_marker = 1` in the phone
snapshot. They issue calls through import slots. The compiler already
handles some indirect calls. `$uc_icall_target` distinguishes guest code
from an API thunk. A sample right after a call is a natural stopping
point and cannot establish how much time was spent at that instruction.

Count compilation attempts and reasons for each decline, guard failure,
observer exit and unsupported thunk. If one stable API edge dominates,
test a guarded continuation around the existing dispatch. Recheck the
slot and patch state, retain stack cleanup and return EIP, and end the
trace whenever a call could yield, reenter, fault or change ownership.
Keep arbitrary functions and changed slots on the general route.

Wine already has experimental program translators in
`src/07j-uop-jit.wat` and `src/07k-uop-jit-gen.wat`. The latter is a
stub in a normal build. The phone reported the optional program JIT off
with zero generated hits. The existing experiment in Wine's
`docs/uop-tier-design.md` section 53 describes frequent handoffs when
generated programs encounter unsupported operations. Before extending
it, require measured coverage of x87, memory misses and indirect calls.
Track compile time, hot code bytes, entries, operations per entry,
handoffs by reason and the number of frames to recover compilation cost.

## 6. Spend less time between runs

In the two profiled windows with API logging off, the browser charged
11,289 ms to Promise jobs and 5,128 ms to ready work over 61,510 ms.
The latter includes both timers and MessagePort delivery. In an independent
ARM replay only 204 empty job drains occurred during seven active frames.
Measure the work performed by the continuations before optimizing how the
queue is stored.

In `host.js`, `_runCooperativeSlice` adapts toward roughly one millisecond
per quantum, checks multimedia timers and allows other threads to run.
Instrument actual blocks per quantum, reasons for returning, pending
input, time until the next audio deadline, port wakeups and repeated
status exports. First try returning the common run status together and
skipping redundant checks when the same information is already available.
Batch only until the nearest input, audio, sleeper, GPU or watchdog
deadline. Measure p95 input-to-visible time, underruns and worker fairness
alongside throughput. Holding the browser longer to increase the block
count can make the game feel slower.

## Validation and handoff

Use one change per comparison. Keep the module revision, camera position,
resolution and input sequence fixed. Run on/off/off/on pairs in a quiet
room and repeat with a camera turn. Record cold launch separately from
settled play. Include the following checks.

- **Wine correctness.** Compare the original and proposed paths from
  identical guest state, including registers, flags, x87 tags and images,
  bytes written before a fault, return address, stack pointer, budget and
  exit reason. Start with Wine's `test/test-uop-compiler.js`,
  `test/test-uop-x87-nan-payload.js`, `test/test-mmx-x87-lazy-fuzz.js`
  and `test/test-uop-pushpop-fuzz.js`.
- **GL correctness.** Exercise display lists, context sharing, interleaved
  arrays, user clip planes, error reporting and producer handoff. Include
  `test/test-gl-display-list-server-attrib-contract.js`,
  `test/test-gl-wgl-owned.js`, `test/test-gl-extreme-clip.js` and
  `test/test-gl-texture-worker-order-5788.cjs` in Wine.
- **Browser regression.** With the local replay fixtures available, run
  `node test/wine-home.js --minesweeper` and
  `node test/wine-home.js --quake2 --gameplay` in Forth OS. The second
  checks that the world changes during a turn and settles afterward.
  [The browser notes](BROWSER.md#wine-opengl-probe-on-the-nexus-5x)
  cover fixture setup. Emulation validates behavior and dispatch counts.
- **Real phone.** Load the public page, enter the level, attach
  [the WebGL timing probe](tools/webgl-times.fth) and use `WPINIT` followed
  by `WP. HEX 20 WPLIST` after each window. Run the logging comparison
  through the active instance's `set_api_log` export and restore the
  original flag. Check actual changing pixels, touch-to-camera delay,
  audio and rejected calls. Track mean, median and p95 readback intervals
  and changed panel frames separately.

The local drill-down report is `build/quake2-profile.html`. In **x87
multiply and shuffle**, the first pseudocode line links to the x86
instruction, Wine record, Wasm multiply, Forth compiler and native FMUL.
Raw phone captures, guest disassembly and game content remain local. The
[report renderer](tools/trace-report/schema.md) works offline.
