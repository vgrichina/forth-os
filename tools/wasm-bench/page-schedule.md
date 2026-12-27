# Where does the time between browser frames go?

Measure a visible page on the Nexus 5X. The [timer sampler](page-sample.md)
answers which code was executing when the page was interrupted. This
probe accounts for elapsed time between successive returns to the browser.

With the browser already open, use the phone lock held by the viewer.

```sh
node tools/wasm-bench/page-schedule.js --start WEB
# Exercise the visible page, or leave it alone for a clean timing sample.
node tools/wasm-bench/page-schedule.js --stop WEB
```

The first command installs a temporary outer Forth pause hook. The second
removes it, collects up to 4,096 distinct exits, and prints the capture
path with the result. A busy page usually fills the buffer in 10–20
seconds. A quiet page takes longer. If interrupted after installation,
use `node tools/phone.js run WEB 'HEX PS-OFF'`. Use a separate window for
the CPU sampler, screen capture and other USB work. A screen transfer
can introduce a large apparent gap.

Replay a saved capture with `node tools/wasm-bench/page-schedule.js --read
PATH`. The first and last observations delimit the measurement. Each
subsequent interval ends with one observed run. The probe samples after
the run has finished and ignores repeated pauses on the same exit.

* `pageMs` includes execution of the page and time the kernel charges to
  its requests. It can include GPU waits, other host calls, and loops
  polling for guest work. An active page can still be waiting inside Wine.
* `gapMs` is the remaining wall time, including host painting, polling,
  other tasks and any unobserved page work. The breakdown groups gaps
  by the preceding exit. A gap after a timer is not necessarily a sleep.
* `competing` counts observations where another Forth task was in the
  runnable ring. `over100ms` counts long intervals. Check for unrelated
  USB activity or another task before attributing a gap to scheduling.
* The `I-BUSY` counter accumulates work until the page requests a new
  message. On that exit the counter resets, so the estimator uses the
  4 ms budget minus `I-LEFT`. A voluntary `IDLE` zeroes the remaining
  budget early, so using that formula for every exit overstates the work.
  `inconsistent` flags samples whose estimated work is negative or
  exceeds the interval by more than 50 microseconds. `longRuns` counts
  runs exceeding the 4 ms budget by over a millisecond.
* The offsets, budget and reason codes follow `forth/inside.fth`. This
  estimate assumes the viewer uses `AWAIT-INSIDE` or `AWAIT-UNTIL`. A
  short message that finishes before any pause can be missed. Counter
  differences are unsigned and assume less than one tick-counter wrap
  between consecutive observations.

The [Wine experiment](../../WINE-ENGINE.md#6-spend-less-time-between-runs)
measures batching inside the page separately. Run
`node test/wasm-page-schedule.js` to check the counter arithmetic.
