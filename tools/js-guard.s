// A native fast path for JavaScript GUARD. The first six words of its
// return stack frame are the ordinary Forth THROW layout. The remaining
// words carry the native return link and the JS state for recovery.
// W22 is cached TOS, X23 / X24 are the data / return stacks,
// X26 / X28 are the JS stack / frame and X29 is the engine context.
.text
js_guard_core:
    add x2, x20, w22, uxtw
    ldr w0, [x23]
    ldr w13, [x29, #12]                // return stack floor (hoisted)
    cmp w0, #64
    b.lo cold
    add x0, x20, w0, uxtw
    ldr w1, [x0], #4
    sub x17, x24, #56
    add x13, x20, w13, uxtw
    cmp w1, #5                         // native xt
    b.ne cold
    cmp x17, x13
    b.lo cold

    ldp w3, w4, [x2]                  // HANDLER, SRC
    ldp w5, w6, [x2, #8]              // SRC#, >IN
    ldr w7, [x2, #16]                 // Forth recovery thread
    ldr w13, [x29, #20]               // &ARGC#
    ldr w14, [x2, #24]                // native JS recovery body
    ldr w8, [x20, w3, uxtw]
    ldr w9, [x20, w4, uxtw]
    ldr w10, [x20, w5, uxtw]
    ldr w11, [x20, w6, uxtw]
    ldr w13, [x20, w13, uxtw]         // ARGC#
    sub w12, w23, w20
    add w12, w12, #8                  // drop the metadata and boundary
    mov x24, x17
    stp w8, w12, [x24]
    stp w11, w10, [x24, #8]
    stp w9, w7, [x24, #16]
.ifdef MAC_HOST
    // Native links in the shared 32-bit throw frame are signed offsets.
    sub w30, w30, w25
    sub x0, x0, x20
    add x0, x25, x0
.endif
    stp w30, w3, [x24, #24]
    sub w9, w26, w20
    sub w10, w28, w20
    ldp w12, w22, [x23, #4]            // boundary and the next data value
    stp w9, w10, [x24, #32]            // JSP and FP
    sub w9, w24, w20
    stp w13, w12, [x24, #40]           // ARGC# and boundary
    str w14, [x24, #48]                // native JS recovery body
    str w9, [x20, w3, uxtw]
    add x23, x23, #12
    blr x0

    ldp w30, w3, [x24, #24]
    ldr w8, [x24]
    add x24, x24, #56
.ifdef MAC_HOST
    add x30, x25, w30, sxtw
.endif
    str w8, [x20, w3, uxtw]
    ret
cold:
    ldr w17, [x2, #20]
.ifdef MAC_HOST
    add x17, x25, w17, uxtw
.else
    add x17, x20, w17, uxtw
.endif
    ldr w22, [x23], #4
    br x17

// THROW and NEXT leave the return stack at the recovery IP in the frame.
// Recover inputs are ( throw-code boundary jsp fp argc -- n ).
js_guard_resume:
    ldr w30, [x24, #4]
.ifdef MAC_HOST
    add x30, x25, w30, sxtw
.endif
    ldp w0, w1, [x24, #12]            // JSP and FP
    ldp w2, w3, [x24, #20]            // ARGC# and boundary
    ldr w17, [x24, #28]
    str w22, [x23, #-4]!
    stp w0, w3, [x23, #-8]!
    str w1, [x23, #-4]!
    mov w22, w2
    add x24, x24, #36
.ifdef MAC_HOST
    add x17, x25, w17, uxtw
.else
    add x17, x20, w17, uxtw
.endif
    br x17
