# Browser callbacks on the Nexus 5X and Apple Silicon

This test runs inside the Forth OS browser. The host builds a small module with
`wat2wasm`, uploads the test and reads the results over USB. The phone compiles
the module, runs JavaScript and Wasm, and times each loop with `performance.now()`.
On Apple Silicon, `--mac` runs the same scripts in fresh Forth OS browser
pages on the native [Mac runner](../../mac/README.md). This needs neither
the phone nor an emulator. Compare changes within one machine because
the processors, clocks and page scheduling differ.

```sh
node tools/wasm-bench/callbacks.js --check
node tools/wasm-bench/callbacks.js --mac
```

For USB, use a boot with the browser loaded and its test page free.

```sh
node tools/phone.js lock WEB
node tools/wasm-bench/callbacks.js --phone WEB
node tools/phone.js unlock WEB
```

`--check` validates the workload in Node. Browser timings come from four fresh
pages in the order bare, wrapped, wrapped, bare. The module has 256 extra empty
functions to select the same packed runner as a large application. Each page
warms up all three loops for 100 iterations, then runs 11 trials of 12,500
iterations. The two import loops each make two callbacks per iteration.
The test checks the accumulated results, wrapper side effects and all 550,400
callbacks per page including warmup. It prints the median time per operation
over 22 trials per configuration. The phone run also saves the raw replies
and prints the capture directory.

| Column | Work included |
| --- | --- |
| Void import | Wasm calls a two-argument JS accumulator and a zero-argument increment |
| i32 import | Wasm sums a JS constant and a two-argument JS calculation |
| Export | JS calls a Wasm subtraction and adds the result to a running sum |

The wrapped variant changes only the void imports. It forwards the rest
parameters with `apply`, checks a list of names and updates state in a
`finally` block for the second call. The other two loops serve as controls.
The timings include the loop and the function body. They estimate the cost
of these patterns in the browser. A full application can do more work per call.

## Nexus 5X results

The phone ran the browser compiler and bridge from `8c8e707` in a temporary
page image on Forth OS. The driver checked all four callback counts and
the results of every trial.

| Median ns per operation | Void import | i32 import | Export |
| --- | ---: | ---: | ---: |
| Bare | 2,828 | 2,770 | 3,168 |
| Wrapped | 7,619.5 | 2,718 | 3,199.5 |

In an earlier paired run of the same loops, the prior bridge with Wasm
expression fusion disabled measured 3,304.5 ns per bare void import.
The revised bridge with fusion enabled measured 2,754 ns. That pair
changed two settings, so the 16.7% reduction applies to the combination.

### Reusing the current import view

Each row below is a separate four-page run on the Nexus 5X with the
same JS compiler (`21629e9`). Every page completed 550,400 callbacks.
The first three columns are the bare timing medians in ns per operation.
The last column includes the observer wrapper.

| Bridge | Void import | i32 import | Export | Wrapped void |
| --- | ---: | ---: | ---: | ---: |
| Control | 2,549 | 2,529 | 3,124 | 6,416 |
| Reuse checked import view | 2,443 | 2,437 | 3,107 | 6,309.5 |
| Also specialize packed result slots and reuse counters | 2,364 | 2,391 | 3,114.5 | 6,215.5 |

The bridge takes the live function from the dense import view established
by binding. It checks the index every time and refreshes the view after
each callback. Reentry, collection or changed memory require a full bind.
Packed i32 calls know where the suspended frame ends. They reserve the
ordinary result slot there after checking capacity for both inputs and
results, including zero-argument functions that return a value.
