# Sample the foreground browser on a Nexus 5X

Open an isolated WebGL page in the Forth OS browser and leave it on the phone display. Use the source checkout that produced the page, including its `tools/wasm-calls.s`. The profiler reads only the foreground page's timer exits. It needs the normal developer USB REPL, a running browser house and an available name for the phone lock.

```sh
node tools/phone.js lock WEB
node tools/wasm-bench/page-sample.js --start WEB
```

Run the workload. A busy page fills 8,192 samples in roughly 40 to 70 seconds. Let it reach the state of interest before starting. Keep the page open through symbol collection.

```sh
node tools/wasm-bench/page-sample.js --stop WEB
node tools/phone.js unlock WEB
```

The command prints the capture directory under `build/wasm-bench`. Read it again with `node tools/wasm-bench/page-sample.js --read DIRECTORY`. The directory contains a snapshot of the dispatcher assembly, USB output, guest code offsets, the symbol list and a short report. Raw USB output can include the page's console and function names. Keep captures local when working with private pages.

## How to interpret a capture

The large `br_table` breakdown is a subset of compiled Wasm. It looks for
the ARM64 dispatch sequence from `WF-TABLE` in the page's generated code
after sampling has stopped. Dispatch covers the compare through the
indirect branch. Slots include the branch for each case and the default.
Tables of four or fewer explicit cases use paired comparisons and do not
appear here. Samples near a branch include pipeline effects. They do not
give an execution count or a hardware misprediction count.

The Forth runtime breakdown uses the nearest dictionary entry below a sampled PC.
It omits primitive numbers, the last entry and gaps larger than 4 KiB because the
dictionary can have hidden words, buffers and unrelated data between entries.
Treat the names as leads. The percentages use all timer samples as the denominator,
including entries the breakdown cannot name.

The sampler uses the saved ARM64 PC at each distinct timer preemption observed through the outer pause hook. The registers are stored relative to the guest memory base. A stopped page, an explicit port call and a repeat of the same preemption contribute zero samples. The elapsed time ends at the last recorded sample. The percentages estimate the mix of CPU work while the page was executing. Measure GPU work, network delays and changed frames separately.

`WB-FLY` includes call, return and checkpoint handling. The line mapping assumes each assembly instruction in `tools/wasm-calls.s` encodes one 32-bit word and the CODE token takes one word. The Forth runtime group includes native helpers for JS and Wasm. The VM group covers code below the guest base. For a JavaScript function the compiler can emit multiple nested words before its entry. The profiler walks the private dictionary in link order and assigns these words to their enclosing function. Old captures without `H64` records use the nearest preceding public entry, which can attribute a nested body to the previous function. The active Wasm module must still be bound and alive. Multiple modules sharing the same page and missing or discarded functions can make individual names approximate. The JavaScript percentages count only generated JS bodies.

Symbol collection happens after the pause hook is removed. It loads inspection words into the active page through its regular Forth input and waits for message boundaries. This can delay that page, so collect frame timings in a separate window. The only change during sampling is the temporary pause hook. If a capture is interrupted, run `node tools/phone.js run WEB 'HEX WSP-OFF'` before leaving the browser.

Run `node test/wasm-page-sample.js` for a host-side test of the report parser.
