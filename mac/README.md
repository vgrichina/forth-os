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

## Scope

This is a developer process for trusted programs. A Forth word can execute
native code. There is no EL1 kernel, hardware isolation, disk, radio, USB
or Adreno device here. The console and timers are local, and task switches
are cooperative. Browser harnesses supply their own offline resources.
Use a board for interrupt, privilege and device tests, and the phone for
interactive frame timings. The Mac build is independent of the phone image.
