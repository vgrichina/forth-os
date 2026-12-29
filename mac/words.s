// Host-specific native callbacks. Keep the same one-cell offsets in
// the Forth stacks and snapshots as the freestanding ARM64 VM.
.set MAC_HOST, 1
.include "tools/js-guard.s"
.include "tools/js-native-call.s"

// An indirect call can target a threaded word or a primitive. Inspect
// its current header in RAM and execute only a published native body.
// The BACK literal is filled by stitch64.fth and jsarm.fth at xt+0x3c.
mac_thread:
    ldr w1, [x20, w17, uxtw]
    cmp w17, #64
    ccmp w1, #5, #0, hs
    b.ne 1f
    add x0, x25, w17, uxtw
    add x0, x0, #4
    br x0
1:  sub w30, w30, w25
    str w30, [x24,#-4]!
    sub x30, x25, #0xf00
    ldr w21, 2f
    mov w0, w17
    sub x1, x30, #0x28
    br x1
2:  .long 0
mac_fly:
.include "tools/wasm-calls.s"
mac_ind:
.include "tools/wasm-ind.s"
mac_ind_tail:
.include "tools/wasm-ind-tail.s"
