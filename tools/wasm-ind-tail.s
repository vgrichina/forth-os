// WB-IND-TAIL: zero-unwind fast path for return_call_indirect (args <= 12).
// Entry: x12 = descriptor (type_idx|0xC0000000, args, spill_off),
//        [x27, #0x110] = table index, x30 = caller's return link.
// On fallback (miss/import/trap/budget), branches back to Lslow at x12 - 20.
.text
    cmp w28, #1
    b.ls .Lt_slow
    ldp w8, w1, [x12]
    ldr w4, [x27, #0x110]
    ldp w5, w6, [x19, #0x64]
    ldp w2, w3, [x19, #0x70]
    cmp w4, w6
    b.hs .Lt_slow
    and w0, w8, #0x3fffffff
    add x5, x20, w5, uxtw
    ldr w4, [x5, w4, uxtw #2]
    cmp w0, w3
    b.hs .Lt_slow
    add x2, x20, w2, uxtw
    add x2, x2, w0, uxtw #4
    ldr w3, [x2, #8]
    ldr w7, [x19, #0xac]
    tst w4, #0xff000000
    b.ne .Lt_slow
    eor w5, w4, w4, lsr #10
    and w5, w5, #1023
    add x6, x19, x5, lsl #4
    ldp x10, x14, [x6, #0xc0]
    orr w7, w7, w4
    cmp w10, w7
    b.eq .Lt_hit
    add x5, x6, #0x4000
    ldp x11, x13, [x5, #0xc0]
    cmp w11, w7
    b.ne .Lt_slow
    mov x10, x11
    mov x14, x13
.Lt_hit:
    tbnz x10, #63, .Lt_leaf
    sbfx x5, x14, #32, #16
    ubfx x2, x14, #48, #8
    cmp w5, w3
    ccmp w2, w1, #0, eq
    b.ne .Lt_slow
    ldr w10, [x12, #8]
    ldr w6, [x19, #0x58]
    mov w16, w14
    sub w28, w28, #1
    str w4, [x26]
    add w6, w6, #1
    str w6, [x19, #0x58]
.ifdef MAC_HOST
    ldur x9, [x20, #-16]
    add x16, x9, w16, uxtw
.else
    add x16, x20, w16, uxtw
.endif
    cbz w1, .Lt_go
    add x2, x27, w10, uxtw
    add x3, x27, #0x158
    cmp w1, #2
    b.hi .Lt_many
    b.eq .Lt_two
    ldr x4, [x2]
    str x4, [x3]
    br x16
.Lt_two:
    ldp x4, x5, [x2]
    stp x4, x5, [x3]
    br x16
.Lt_many:
    tbz w1, #0, .Lt_args
    ldr x4, [x2], #8
    str x4, [x3], #8
    sub w1, w1, #1
.Lt_args:
    ldp x4, x5, [x2], #16
    stp x4, x5, [x3], #16
    subs w1, w1, #2
    b.ne .Lt_args
.Lt_go:
    br x16
.Lt_leaf:
    ldr w5, [x19, #0x6c]
    add x5, x20, w5, uxtw
    ldr w5, [x5, w4, uxtw #2]
    lsr x2, x14, #48
    cmp w5, w3
    ccmp w2, w1, #0, eq
    b.ne .Lt_slow
    mov w0, w4
    sub w28, w28, #1
    ubfx x6, x14, #32, #16
    mov w16, w14
    ldr w22, [x19, #0x3c]
    add x9, x20, w22, uxtw
    ldr w10, [x12, #8]
    add x2, x27, w10, uxtw
    mov x3, x9
    sub w6, w6, w1
    cbz w1, .Lt_leaf_zero
.Lt_leaf_args:
    ldr w4, [x2], #8
    str w4, [x3], #4
    subs w1, w1, #1
    b.ne .Lt_leaf_args
.Lt_leaf_zero:
    cbz w6, .Lt_leaf_exec
.Lt_leaf_more:
    str wzr, [x3], #4
    subs w6, w6, #1
    b.ne .Lt_leaf_more
.Lt_leaf_exec:
    ldr x3, [x19, #0x30]
    ldr w4, [x19, #0x38]
    str x3, [x9, #0x100]
    str w4, [x9, #0x150]
    mov w3, #-1
    str w3, [x9, #0x108]
    ldr w4, [x19, #0x5c]
    add w4, w4, #1
    str w4, [x19, #0x5c]
    stp x0, x30, [x24, #-16]!
    mov x0, x9
.ifdef MAC_HOST
    ldur x9, [x20, #-16]
    add x16, x9, w16, uxtw
.else
    add x16, x20, w16, uxtw
.endif
    blr x16
    ldp x0, x30, [x24], #16
    ldr w3, [x19, #0x3c]
    add x3, x20, w3, uxtw
    ldr w17, [x3, #0x108]
    mov w15, w22
    sub x22, x23, #4
    cmn w17, #1
    b.eq .Lt_leaf_ok
    str w0, [x26]
.Lt_leaf_ok:
    ret
.Lt_slow:
    sub x16, x12, #20
    br x16
