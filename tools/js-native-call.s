// ARM64 entry for Forth-backed JavaScript functions.
// W22 holds argc. X26 is the JS stack, X28 the frame and X29 the JS context.
.text
native_call:
    ldr w8, [x29, #12] // return-stack floor
    add x8, x20, w8, uxtw
    cmp x24, x8
    b.lo fallback
    ldr w8, [x29, #4]
    add x8, x20, w8, uxtw
    cmp x26, x8
    b.hi fallback
    sub x6, x26, w22, uxtw #3
    ldr w7, [x6, #-16] // function object
    sub x6, x6, #16
    add x7, x20, w7, uxtw
    ldr w7, [x7, #20] // info
    add x7, x20, w7, uxtw
    ldr w7, [x7, #16] // Forth body
    add x7, x20, w7, uxtw
    ldr w8, [x7]
    cmp w8, #5 // a native word
    b.ne fallback
    ldp w9, w10, [x29, #20] // ARGC# and N-UP
    ldr w11, [x20, w9, uxtw]
    ldr w12, [x20, w10, uxtw]
    sub w8, w28, w20
.ifdef MAC_HOST
    sub w30, w30, w25
    sub x7, x7, x20
    add x7, x25, x7
.endif
    stp w30, w8, [x24, #-16]!
    stp w11, w12, [x24, #8]
    str w22, [x20, w9, uxtw]
    str w8, [x20, w10, uxtw]
    mov x28, x6
    ldr w22, [x23], #4
    add x7, x7, #4
    blr x7
    // Forth returns the value's low word below its high word.
    ldp w0, w1, [x23], #8
    stp w0, w22, [x28]
    add x26, x28, #8
    mov w22, w1
    ldp w9, w10, [x29, #20]
    ldp w11, w12, [x24, #8]
    str w11, [x20, w9, uxtw]
    str w12, [x20, w10, uxtw]
    ldp w30, w8, [x24], #16
.ifdef MAC_HOST
    add x30, x25, w30, sxtw
.endif
    add x28, x20, w8, uxtw
    ret
fallback:
    ldr w17, [x29, #28]
.ifdef MAC_HOST
    add x17, x25, w17, uxtw
.else
    add x17, x20, w17, uxtw
.endif
    br x17
