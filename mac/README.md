# A native ARM64 development host

```
  mac/run.js or an ARM test
             |
       tools/cross.js   <- core, boot, console, compiler, test source
             |
       raw Forth image
             |
       build/mac/forth  <- mac/vm.S + mac/host.c
             |
     +-------+---------------------+
     |                             |
  X20 + offset                  X25 + offset
  dictionary and data           executable VM and words
  writable RAM  ----- SYNC ---> MAP_JIT, then invalidate I-cache
```

Use `node mac/run.js [files.fth ...]` for a fresh REPL. Files load in order
starting in decimal. Append `-e 'words'` for one command and exit. The
TTY runs in raw mode during the REPL. Piped input works too. To reuse the
same image for repeated runs, start in the repository root and use

```sh
node mac/build.js
printf '123 2 * . CR BYE\n' | build/mac/forth build/mac/forth.img
```

The CLI needs Node.js running as arm64, clang, nm, otool and xxd. It does
not start QEMU or HVF. The ARM variants of the paint, JS262 and DOM
harnesses use the native host, including tests that use their helpers.
`TCG=1` still selects a Cortex-A53 board with QEMU for those harnesses on
a system with the board build installed. Always specify `arm` when the
harness otherwise also tests x86 or JS.

## What runs

The same cross builder, Forth source interpreter, hashed dictionary,
stitcher and JS and Wasm compilers run on Apple Silicon. The host reuses
the phone VM's ARM instructions for dispatch and stack operations. It
maps 512 MiB of RAM on demand, with 128 MiB of matching code space. Forth
cells and saved return sites stay 32 bits wide. The VM, compiler and
callbacks form full host pointers only when using them. A host-specific
prefix contains the VM slots below the image. The Forth origin used by
`PHYS` matches the ARM test board.

`target.js` translates the address, call and return conventions in named
system files at build time. It also omits privileged FP enable instructions
and keeps Darwin's X18 free. Handwritten CODE loaded from the CLI must
already follow this ABI. Use X20 for data and X25 for executable addresses.
Publish new or modified machine code with `SYNC ( start end -- )`. The C
bridge stays outside the JIT mapping while the writer has it open.

`node test/mac.js` checks the console, boot errors, counters, high RAM
offsets, code publication and a compiled throw, then compares 72 threaded
and compiled Forth definitions across the ARM input vectors.
`node test/wasm-kernels-browser.js` checks results and counts direct exports,
native call chains and host callbacks in browser fixtures.

## Browser page VMs

Run these checks from the root of the checkout.

```sh
node test/mac-pages.js
node test/pageinside.js --mac
node test/wine-home.js
node test/wine-home.js --minesweeper
node test/wine-home.js --quake2 --gameplay
```

The Wine commands use existing offline fixtures in `build/` or a file
selected with `WINE_FIXTURE`. The header of `test/wine-home.js` describes
how to capture them. The Quake II test needs the demo data. Its software
WebGL driver checks the application, draw commands, image and input path.
The Nexus tests cover the physical GPU.

The native host gives the parent and each page separate data and executable
views. A port request saves the page registers, returns to the parent for
the ordinary Forth port handler and resumes the page at NEXT with the
reply. The browser can copy a waiting page template using a copy-on-write
snapshot of its RAM. Stacks are rebased in the saved register file and
published code is copied to the new page's JIT slot. A page can request
up to 1 GiB of virtual space, including 32 MiB for its dictionary.

These VMs are cooperative. `MS` gives the parent a turn while it waits.
The `--mac` run covers page compilation, layout, canvas, input and script
execution. The freestanding suite also exercises board-specific page and
network policy, hardware interruption and teardown. Use the board suite
when testing those contracts.

## Sampling a browser page

With the matching app fixture already captured, run

```sh
MAC_PROFILE=app node test/wine-home.js --minesweeper
MAC_PROFILE=play node test/wine-home.js --quake2 --gameplay
```

`app` starts before the app fetches its assets. `play` starts at the
first Minesweeper tap or the first Quake II camera turn in the loaded
level. Both finish before page teardown. Each run prints a path under
`build/wasm-bench/mac-*/` containing the samples, symbol ranges, dispatcher
source and a text report. To analyze it again, use
`node tools/wasm-bench/page-sample.js --read DIRECTORY`.

The host requests a timer interrupt every 997 microseconds and records
up to 131072 samples within the selected page's executable mapping.
The percentages describe where that page runs. The elapsed interval
also includes waits, parent work and the software GPU, which have no
samples in the report. Measure end-to-end presentation separately
on the phone with sampling disabled.

## Scope

This is a developer process for trusted programs. A Forth word can execute
native code. There is no EL1 kernel, hardware isolation, disk, radio, USB
or Adreno device here. The console and timers are local, and task switches
are cooperative. Browser harnesses supply their own offline resources.
Use a board for interrupt, privilege and device tests, and the phone for
interactive frame timings. The Mac build is independent of the phone image.
