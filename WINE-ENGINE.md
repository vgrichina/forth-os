# Wine engine improvements for berrry.wine

**Start with the browser host's API logging switch.** In the
[latest Nexus 5X test](#public-pages-after-the-dispatcher-clock-change),
Quake II averaged 2,957 ms between WebGL readbacks in the first room.
Calling the existing `set_api_log(0)` export reduced that to 2,147 ms.
Verbose output was already off. The experiment changed a running
instance and restored its original setting.

At 60 FPS the entire frame has 16.67 ms. Even with tracing disabled,
the latest run needs about 129 times the readback throughput. The
screen showed fewer changes in those stationary windows. Measure
touch response and panel updates alongside guest execution time.

| Order | Change in wine-assembly | Evidence | First decision |
| --- | --- | --- | --- |
| 1 | Skip unused API tracing in the main browser instance | 27–28% shorter mean readback interval across three phone tests | Preserve every active observer and switch tracing back on at runtime |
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

### Public pages after the dispatcher clock change

The Nexus 5X ran the browser sources through `c331f40` in a temporary
page image in RAM. The installed phone system stayed in place. In the
single-player run the first Quake II menu readback took 121.758 s from
`WPON` and reached the panel 72 ms later. The timer starts after page
creation. From sending Enter on the difficulty menu to the first Outer
Base panel submission took 465.7 s. This excludes time spent in the
menus. Readback 358 was the first one with 51 draws after a series of
four-draw loading frames. One gap between loading readbacks lasted
165.637 s. The 2,603 GL port operations in that gap took 90 ms in total.

I kept the camera still and ran the on/off/off/on comparison twice.
The first pass caught an explosion in the room. The longest interval
was 5,959 ms. The 24 intervals with logging on averaged 3,424.5 ms.
The 30 with it off averaged 2,385.5 ms. The effects changed during that
pass, so those averages mix different amounts of scene work.

In the second pass, the panel probe compared 1,024 green-channel samples
inside the view on the first submission following a fresh readback.
It ignores the controls and the status bar. A changed sample confirms
that the panel buffer changed. Identical samples can miss motion between
points, and a still camera can produce the same picture repeatedly.
This measures changes at submission, before display scanout.

| API logging | Intervals | Mean ms | Median ms | p95 ms | Draws | GL port ms | Readbacks/s | Submitted | Sample changed | Changes/s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| On | 28 | 2,957.0 | 2,985.5 | 3,175 | 50.5 | 20.9 | 0.338 | 26 | 26 | 0.314 |
| Off | 34 | 2,147.3 | 2,134.5 | 2,510 | 50.5 | 20.4 | 0.466 | 15 | 12 | 0.164 |

With logging off, intervals were 27.4% shorter. More readbacks did
not consistently translate to more updates on the panel. Both settings
averaged 2 ms inside the readback operation, included in GL port time.
There were no rejected GL calls. The two stock windows cover 82.795 s
and the two logging-off windows cover 73.009 s. The extra screen checks
took 13 ms and 6 ms in total, respectively. Logging was restored.

For movement, the viewer injected 120 ms presses on the visible left
and right buttons. Each trial tracked the position of the vertical edge
of the left wall. The timer starts when the viewer samples the press
and ends when a submitted panel buffer first shows a sustained shift
in the expected direction. Weapon animation can change the picture
without moving that edge. The four blocks used left with logging on,
right off, left off and right on. Two overlapping presses were repeated
because the next trial started before the previous movement appeared.

| API logging | Taps | Median release ms | Median viewer queue drain ms | Median movement ms | Movement range ms | Moved on readback 1 / 2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| On | 10 | 126.5 | 309.5 | 4,877 | 3,693–5,999 | 0 / 10 |
| Off | 10 | 128 | 323 | 3,372.5 | 2,213–4,240 | 3 / 7 |

All 20 isolated presses generated both key messages and shifted the
edge in the expected direction. Most of the delay followed the viewer
queue draining. The median of that remaining time was 4,569 ms with
logging on and 3,015.5 ms with it off. The measurement covers the
game and browser together. It does not assign that time to a single
component. In particular, the faster movement response with logging
off coexisted with fewer sampled changes in the stationary test.

On [Minesweeper](https://berrry.wine/?app=winmine_wep&no-threads) the
first group reveal took 220 ms. The next seven taps took 90, 100, 98,
93, 100, 97 and 99 ms on the same cells as before. The 98 ms median is
close to the prior 96 ms. Warm paints took 3–4 ms and panel submission
took 1 ms. A separate 150 ms hold took 56 ms more from release to the
changed bevel. The tap timings start with viewer input and exclude
the touch sensor. Each run has only one first reveal.

### Native callback and CPU measurements on the Nexus 5X

The phone ran the public demo with the compiler and browser callback
code from `8c8e707` in a temporary page image. The viewer and the
installed system were unchanged. These runs used the site's normal log
settings. The menu appeared 119.802 s after starting the readback timer,
plus 76 ms for panel submission. Selecting Easy to first level readback
took 427.215 s. Readback 350 had 51 draws and 1,266 GL trips. Panel
submission followed 53 ms later.

I left the camera still for two timing windows, dropping the first
partial interval in each. A separate CPU sample and symbol collection
ran between them. The two windows cover 173.579 s of complete intervals.

| Window | Intervals | Mean ms | Median ms | p95 ms | Readbacks/s | Changed / submitted | Changes/s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| After entering the level | 27 | 3,243.6 | 2,852 | 4,836 | 0.308 | 27 / 27 | 0.308 |
| Later in the room | 34 | 2,529.5 | 2,518 | 2,812 | 0.395 | 9 / 10 | 0.105 |
| Both windows | 61 | 2,845.6 | 2,619 | 4,044 | 0.351 | 36 / 37 | 0.207 |

Mean GL port time was 21.34 ms including 1.98 ms in readback. The port
rejected zero calls. The 48 ms median from readback to panel submission
uses only frames with a submission. One took 1,473 ms. The later window
had fewer changed pixels. Readback frequency alone would overstate how
often the view changed.

Ten alternating 120 ms left and right presses took a median 123 ms
to release, 327 ms to drain from the viewer queue and 4,682.5 ms to
move the wall edge. The range was 3,369–5,165 ms. In all ten trials
the edge moved on the second readback. A preceding build with expression
fusion disabled and the earlier callback code measured 3,850 ms.
The callback changes alone cannot explain that difference. The timing
within a frame and the amount of work in the room also vary.

The [phone timer sampler](tools/wasm-bench/page-sample.md) captured
8,192 interruptions each during loading and play. The two samples span
54.193 s and 45.105 s. Percentages describe execution inside the page.
They exclude time waiting outside the page. Forth helpers implement parts
of both languages, including calls, object access and garbage collection.

| Code at timer interrupt | Loading | In level |
| --- | ---: | ---: |
| Compiled Wasm | 37.81% | 32.89% |
| Forth runtime | 35.28% | 36.32% |
| Wasm dispatcher | 17.16% | 17.96% |
| Forth VM | 6.34% | 8.12% |
| Compiled JS bodies | 3.42% | 4.72% |

Within those totals, `$uop_fast` accounted for 14.11% of all samples
during loading and 7.37% in the level. The dispatcher's target lookup
region (`Ltarget`) took 4.54% in the level. Its entry and status checks
(`Lenter_ready`) took 3.64% and checked frame setup (`Lchecked`) took
2.29%. This supports testing call dispatch separately from the x86
execution loop. The [callback benchmark](tools/wasm-bench/callbacks.md)
also separates JS imports, wrappers and exports.

In a separate 16-interval capture after the movement test, each readback
interval averaged 244.94 GL trips and 163.38 queued state operations.
The table includes time for the state changes replayed with each trip.
It measures elapsed time inside the host port, including any waits.

| Operation | Trips per interval | Mean total ms per interval |
| --- | ---: | ---: |
| Buffer data | 48.63 | 8.680 |
| Draw arrays | 49.63 | 3.816 |
| Pixel readback | 1.00 | 2.754 |
| Flush | 68.56 | 2.412 |
| Uniform | 20.50 | 1.220 |
| Context loss check | 51.00 | 1.194 |
| Texture subimage | 2.63 | 1.125 |
| Clear and size query | 3.00 | 0.182 |
| Total | 244.94 | 21.384 |

To repeat this, load `tools/webgl-times.fth` in the phone REPL, start
`WPON` with the desired page visible, then load `tools/webgl-ports.fth`.
Run `HEX 10 WPG-ON` and wait until `WPG-LEFT @` is zero. Save the output
of `WPG.` and run `WPOFF`. Use `node tools/webgl-ports.js LOG` from the
checkout that built the browser to decode the operation numbers.

### Public Quake II after the counted pixel loop

The Nexus 5X ran `1be975d` in a temporary browser page template using
the site's defaults. The first readback took 118.818 seconds. Selecting
Easy to the first Outer Base readback took about 395.9 seconds. Over a
94.689 second window in the first room, the browser counted 34 readbacks
and 29 changed presentations. The 33 complete intervals had a median of
2,493 ms and p95 of 4,192 ms. They averaged 50.8 draws, 241 WebGL port
calls and 15.36 ms of port work. There were no rejected calls.
The readback rate remained about 0.36 per second.

During this window 8,192 timer samples over 45.149 seconds put 37.71%
in compiled Wasm, 34.85% in the Forth runtime, 15.99% in the Wasm
dispatcher, 5.94% in compiled JS and 5.51% in the VM. The x86 micro-op
loop at Wasm function 1659 alone accounted for 9.44% of page samples.
The compiler improvement in `rgbaRect` mostly benefits GDI windows.
The measurements provide no evidence of an increase in Quake throughput.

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

### Native branch tables in the x86 loop

The phone compiler pairs comparisons for up to four explicit
`br_table` cases. For five or more, `WF-TABLE` emits a bounds check
and indexes a vector of direct branch instructions. Each slot occupies
four bytes including the default. For example, the first switch in
function 1659 in the deployed Wasm uses the following ARM64 instructions
at byte offset 0x68 from its Forth word header.

```asm
cmp   w1, #163
b.hs  default_slot
adr   x16, first_slot
add   x16, x16, w1, uxtw #2
br    x16
first_slot:
b     case_0
```

The [page sampler](tools/wasm-bench/page-sample.md) found 22 large
tables in a 45,035 ms gameplay trace. Their dispatches and slots
accounted for 97 of 8,192 samples (1.18%). The 163-way table in
function 1659 took 49 dispatch and 42 slot samples. Its other 139-way
table and the 5,093-way table in function 11390 each had zero hits in
that window. The Wasm function-call dispatcher accounted for 1,496
samples (18.26%). These are different mechanisms. Prioritize call
entry, activation and return overhead. The sampled PCs cannot isolate
pipeline stalls or the cost of a mispredicted branch.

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

### How much time is really spent waiting?

On the Nexus 5X, a [page scheduling trace](tools/wasm-bench/page-schedule.md)
in the first room of the public Quake II demo covered 10,072 ms and 4,096
observed exits. The page and its port work accounted for 9,344 ms. Of
728 ms between runs, 425 followed message completion, 166 followed timer
exits, 132 followed voluntary yields and 4 followed other exits. The same
method gave 93.2% and 93.6% active time in two level-loading windows.
Using the entire 4 ms budget for a voluntary yield gives impossible
totals because IDLE itself clears the remaining budget.

A separate 47,772 ms instrumented gameplay window measured 3,624
cooperative slices, 36,484 calls to the Wasm run export and 5,111,821
x86 blocks. Time within that export, including callbacks, was 29,392 ms.
The surrounding cooperative loop took another 4,221 ms. The remaining
14,159 ms includes the rest of the page, scheduler gaps and probes. Of
the slices, 3,558 hit the deadline and 66 reached the block budget.
There were no clock park yields. This run included 200 guest clock reads.

In an independent check of 45 complete consecutive readbacks, every one
of 42 changed full-frame checksums had a panel submission. The three
without a submission had the same checksum as the previous readback.
Scanning 640 by 480 RGBA pixels added about 12 ms per frame and was off
for throughput measurements. The sampled grid of panel pixels can miss
small changes that the full-frame checksum catches.

### Increasing the batch size

The [live diagnostic](tools/wasm-bench/wine-quantum.js) applies a floor
to Wine's adaptive quantum while preserving the guest clock, overall
step budget, timer checks and original run function. The control also
uses the getter. Both arms pay the measurement cost. After the last
interval the probe restores the original descriptors with the latest
adaptive value. Read the results or stop early with
`JSON.stringify(window.wineQuantumResults())`. The reported main time
is in microseconds. The remaining times are milliseconds. Histogram
percentiles round up to the next millisecond, with a final 511+ bin.

The first test used eight 22 second windows in the order A B B A B A A B.
In the original view with about 50 draws per frame, a floor of 512 blocks
increased throughput from 105,000 to 127,800 x86 blocks per second.
Median readback interval fell from 2,300 to 1,856 ms. All four pairs
favored the larger batch. The fraction of slices over 16.7 ms rose
from 2.7% to 7.8%. Exclude readback intervals that span transitions,
plus a 300 ms margin on each end. The script and GPU counters start
on consecutive REPL commands.

After alternating left and right inputs, the camera faced a lighter
view with about 40 draws per frame. The next two comparisons held that
view fixed. Each row pools two 16.5 second windows. The p95 columns
show both windows individually, rounded up to the next millisecond.
The two orders were 0, 1024, 512, 2048 and 2048, 10000, 512, 4096,
each followed by its reverse. A zero floor uses the adaptive estimate.

| Run | Minimum blocks | x86 blocks/s | Complete intervals | Median readback ms | Slice p95 ms | Slices over 16.7 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 0 | 98,300 | 16 | 1,748 | 11 / 10 | 2.4% |
| 1 | 512 | 125,500 | 21 | 1,399 | 21 / 20 | 7.2% |
| 1 | 1,024 | 133,300 | 21 | 1,342 | 29 / 32 | 35.1% |
| 1 | 2,048 | 142,600 | 24 | 1,276 | 55 / 55 | 47.2% |
| 2 | 512 | 129,100 | 21 | 1,396 | 21 / 21 | 7.5% |
| 2 | 2,048 | 143,500 | 23 | 1,270 | 54 / 55 | 46.7% |
| 2 | 4,096 | 150,100 | 24 | 1,168 | 97 / 97 | 42.7% |
| 2 | 10,000 | 163,600 | 26 | 1,112 | 201 / 221 | 52.8% |

Wine checks the 8 ms deadline between quanta. At 10,000 blocks a
single quantum can use the whole step budget before the next check.
The longest slice observed was 244 ms. These results quantify the
throughput advantage of fewer crossings and the cost in long slices.
The readback intervals include duplicates. Compare only rows within
one run and measure the actual input-to-glass time independently.

### Touch cost of longer slices

For each floor, eight alternating left and right taps requested a
120 ms hold in the visible Nexus viewer. The first broad image change
was the first panel update where at least 300 of 1,024 sampled sites
changed. All 40 taps crossed that threshold, with at least 532 sites
changing. The original wall edge moved outside the detector's range
during the test. For the 21 taps with both edges inside the range,
both detectors picked the same update.

| Minimum blocks | Median queue drained ms | Median first broad change ms | Taps with another broad change |
| ---: | ---: | ---: | ---: |
| 512 | 326 | 2,328 | 0/8 |
| 1,024 | 329 | 1,763 | 0/8 |
| 2,048 | 332 | 1,648 | 0/8 |
| 4,096 | 378 | 1,743 | 0/8 |
| 10,000 | 379 | 1,324 | 3/8 |

The measurements start when the viewer samples the finger down. The
camera drifted and ended up facing a simpler wall. The small sample
and changing workload limit the precision of the ranking. The repeated
large changes merit checking whether an extra game frame ran before
the guest saw the key release. The screen trace alone cannot prove that.
Try 2,048 as the next gameplay experiment on this device, with shorter
quanta as input or audio deadlines approach. Test 10,000 separately
for loading. No new default was applied to Wine or the browser.

### Minesweeper after New Game

On the same Nexus 5X, the first tap during a reset was much slower
than a tap on a settled board. These tests reset the visible game with
the face button and press the top left cell. The short wait targets
333 ms and the long wait targets 1500 ms. Both wait for the closed cell
to appear, a released finger, an empty touch queue and an idle page.
Timing starts when the viewer samples the press and ends at the first
panel submission where the cell bevel changes from white to gray.

| Run | Minimum blocks | Taps per wait | Short reset to press, median ms | Short tap, median / p95 ms | Settled tap, median / p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| A | Stock | 10 | 670 | 291 / 415 | 81 / 86 |
| A | 512 | 10 | 338.5 | 83 / 137 | 84.5 / 151 |
| A | 2048 | 10 | 336 | 83 / 86 | 81.5 / 89 |
| B | 0 | 8 | 687.5 | 252.5 / 323 | 83 / 89 |
| B | 64 | 8 | 373.5 | 187.5 / 193 | 82.5 / 117 |
| B | 128 | 8 | 361.5 | 156.5 / 175 | 81 / 166 |
| B | 256 | 8 | 351 | 107.5 / 136 | 80.5 / 85 |
| B | 512 | 8 | 339 | 88.5 / 124 | 81 / 88 |

Each group uses short, long, long, short order. The small sample makes
p95 the largest observation. The zero floor includes the probe getter.
At 512 blocks the median short tap was within 8 ms of the settled tap
in both runs. The longer minimum helped little on the settled board.
During one settled press, the viewer saw release at 13 ms. Wine started
two slices at 21.5 and 52.2 ms. Pixel conversion of a 148 by 90 region
took about 2.5 ms starting at 66 ms. The panel changed at 85 ms.

To repeat, load [mine-latency.fth](tools/mine-latency.fth) before
opening the portrait viewer with `?app=winmine_wep`. Reserve the phone
under the same name used below. These commands play and reset the board.

```sh
node tools/mine-reaction.js WEB --paired 20
MINE_QUANTUM=0 node tools/mine-reaction.js WEB --paired 16
MINE_QUANTUM=512 node tools/mine-reaction.js WEB --paired 16
```

The [optional probe](tools/wasm-bench/mine-quantum.js) temporarily
places a lower bound on the adaptive block estimate read by Wine.
It keeps the latest estimate written by the app and restores the
original property at the end. Reload the page if the USB connection
is interrupted during a test. A busy guest can still spend a long time
inside an individual call. Check timer and audio deadlines separately
before adopting a floor in the host.

### After compiling Uint32Array maps as counted loops

On the same Nexus 5X the public page ran with default Wine settings and
the two browser compilers below. The last row explicitly enables the
temporary quantum probe. Times are milliseconds from the viewer test
injection to the first observed pixel change on the panel. Each group
contains the indicated number of short and settled presses.

| Browser | Taps per wait | Short reset to press, median | Short tap, median / p95 | Settled tap, median / p95 |
| --- | ---: | ---: | ---: | ---: |
| `f213d53` | 12 | 575.5 | 233.5 / 327 | 88.5 / 142 |
| Counted loop | 12 | 549 | 207.5 / 259 | 78 / 105 |
| Counted loop and 512-block floor | 8 | 336 | 76.5 / 89 | 77.5 / 104 |

The isolated [pixel benchmark](tools/js-bench/README.md) became about
five times faster. A short tap can still arrive while the guest draws
the new board. In a trace the page executed about 64 to 67 x86 blocks
in each of four successive 8 to 9 ms slices. Each slice was followed by
roughly 12 ms of painting. Increasing the minimum in a separate run
let the guest finish drawing the new board before the short press. The
browser leaves the page's quantum and button policy unchanged.

### Reusing damage from nearest-neighbor scaling

During 24 New Game and cell taps on the phone, the 1080 by 1776 canvas
reported 433 updates covering 184 million pixels. Checking those updates
against a second RGBA copy took 1.08 seconds. The scaler already tracks
changes in the smaller source. It now carries the widest untouched run of
rows through to the viewer, including outstanding damage from prior draws.
This freed a 7.32 MiB destination snapshot on the public Minesweeper page.

Two groups of 16 early and 16 settled taps used the same JS compiler and
stock Wine settings. Times measure the first changed panel pixel in ms.

| Damage tracking | Early median / p95 | Settled median / p95 |
| --- | ---: | ---: |
| Compare scaled pixels again | 223 / 355 | 80.5 / 102 |
| Reuse the changed source rows | 197.5 / 334 | 77 / 107 |

With 16 trials the p95 is the largest observation. An early tap can
still wait for the guest to finish painting a new board.

### Button hold and message delivery

Wine's renderer keeps a release queued until the guest has polled an
empty queue after the press and the minimum button hold has elapsed.
This protects games that sample button state once per frame. On the
Nexus a settled Minesweeper press ran 99 blocks, then spent nine
consecutive host turns parked in GetMessage (yield reason 7). The
following run started about 32 ms after the first and changed the
board. The browser had already delivered both touch edges.

The following four runs used the same live page with browser revision
`072f9a4`, eight presses per wait per row. The renderer's normal floor
is 30 ms. A floor of zero retains the empty poll. The physical finger
hold stayed at the shortest viewer gesture throughout.

| Minimum blocks | Button floor ms | Short reset to press, median ms | Short tap, median / p95 ms | Settled tap, median / p95 ms |
| --- | ---: | ---: | ---: | ---: |
| 512 | 30 | 339 | 90.5 / 149 | 79 / 82 |
| 512 | 0 | 347.5 | 65 / 73 | 57 / 58 |
| Stock | 0 | 522 | 214.5 / 320 | 63 / 72 |
| Stock | 30 | 544 | 239.5 / 307 | 81 / 174 |

```sh
MINE_QUANTUM=512 MINE_BUTTON_MS=30 node tools/mine-reaction.js WEB --paired 16
MINE_QUANTUM=512 MINE_BUTTON_MS=0 node tools/mine-reaction.js WEB --paired 16
MINE_BUTTON_MS=0 node tools/mine-reaction.js WEB --paired 16
MINE_BUTTON_MS=30 node tools/mine-reaction.js WEB --paired 16
```

The [button probe](tools/wasm-bench/mine-button.js) uses Wine's
`__waMinButtonHoldMs` switch only for the test and refuses to replace
an existing override. Both settings are restored in a finally block.
With eight samples the p95 is the maximum. Recheck with larger samples
before drawing conclusions about the slowest taps.

For the Wine host, test shorter holds for message-driven windows and
preserve the longer floor where a game polls button state. Include
dragging, double clicks, long presses and state-polling games in the
comparison. Neither diagnostic changes the browser's defaults.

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
- **Visible changes.** For the portrait Nexus 5X viewport, load
  [the panel probe](tools/webgl-changes.fth) after the timing probe.
  Use `WPON`, then `WPV-ON` in the room. At each boundary read
  `HEX WP. WPV. 60 WPLIST`, then start the next window with
  `WPV-INIT`. Drop row one from the interval calculations. The probe
  already skips it. Check that the sample count matches the remaining
  rows with a panel submission. Divide changes by the sum of the complete
  intervals in seconds. Finish with `WPV-OFF WPOFF`.
- **Touch to movement.** Load [the viewer touch probe](tools/mine-latency.fth)
  and [the strafe probe](tools/quake-input.fth) with the two probes above.
  At the starting view in Outer Base, check that `DECIMAL Q-EDGE . HEX`
  gives a steady positive position over several frames. With `WPV-ON`
  active, use `DECIMAL 78 120 Q-STRAFE HEX` for left or
  `DECIMAL 360 120 Q-STRAFE HEX` for right. Each command plays the game
  and restarts the counters. After a few frames read `Q-INPUT.`. Check
  the key-down and key-up messages. Compare the first persistent shift
  of the edge with the starting x coordinate. Left should increase x.
  Reject a lost edge (−1). Finish with `Q-STOP WPV-OFF WPOFF`.

The local drill-down report is `build/quake2-profile.html`. In **x87
multiply and shuffle**, the first pseudocode line links to the x86
instruction, Wine record, Wasm multiply, Forth compiler and native FMUL.
Raw phone captures, guest disassembly and game content remain local. The
[report renderer](tools/trace-report/schema.md) works offline.
