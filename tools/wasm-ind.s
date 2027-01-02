// WB-IND: zero-unwind fast path for non-tail call_indirect (args <= 12).
// Entry: x0 = descriptor (type_idx|0x80000000, args, spill_off),
//        w17 = table index (also stored at [x27, #0x110] for fallback),
//        x16 = arg 0 when args == 1.
// Preserves callee-saved pinned locals x11..x14 across the entire path!
// Return: w17 = -1 (normal return, scalar result in x15),
//         w17 = -2 (fallback to Lslow / WB-FLY; x26/x27/w28/x11..x14 untouched),
//         other w17 (suspension/trap inside callee; x26/x27 at suspended frame,
//         callee fn_id already stored in [old_x26 + 32]).
// CODE supplies the final ret for .Lind_slow.
.text
    cmp w28, #1
    b.ls .Lind_fuel
.Lind_fuel_ok:
    mov x9, x0
    ldp w5, w6, [x19, #0x64]
    ldp w8, w1, [x9]
    ldr w7, [x19, #0xac]
    ldr x15, [x19, #0xb0]
    add x2, x19, #8, lsl #12
    and w0, w8, #0x3fffffff
    cmp w17, w6
    b.hs .Lind_slow
    cmp x26, x15
    b.hs .Lind_slow
    // Probe 8KB L1-hot indirect cache in parallel with WB-TABLE[table_idx].
    // Hot cache entries are cleared to bit62=1 on every WB-GENERATION, so
    // EOR with fn_id proves fn_id[31:24] == 0 without tst+b.ne on hit.
    add x5, x20, w5, uxtw
    and w3, w17, #511
    ldr w4, [x5, w17, uxtw #2]
    add x8, x2, x3, lsl #4
    ldp x10, x3, [x8, #0xc0]
    ldr w15, [x19, #0x58]
    orr x7, x7, x0, lsl #32
    eor x5, x7, x4
    cmp x10, x5
    b.ne .Lind_hot_miss
.Lind_chain_go:
    sub w28, w28, #1
    add w15, w15, #1
    str w15, [x19, #0x58]
    cmp w1, #1
    b.ne .Lind_not1
    str x16, [x27, #0x538]
.Lind_args_done:
    str x30, [x24, #-8]!
    add x26, x26, #32
    str w4, [x26]
    add x27, x27, #0x3e0
.ifdef MAC_HOST
    ldur x2, [x20, #-16]
    add x16, x2, w3, uxtw
.else
    add x16, x20, w3, uxtw
.endif
    blr x16
    ldr x30, [x24], #8
    cmn w17, #1
    b.ne .Lind_unwind
    sub x27, x27, #0x3e0
    sub x26, x26, #32
.Lind_unwind:
    ret
.Lind_not1:
    cbz w1, .Lind_args_done
    ldr w6, [x9, #8]
    add x2, x27, w6, uxtw
    add x7, x27, #0x538
    cmp w1, #2
    b.hi .Lind_many
    ldp x5, x6, [x2]
    stp x5, x6, [x7]
    b .Lind_args_done
.Lind_many:
    tbz w1, #0, .Lind_args
    ldr x5, [x2], #8
    str x5, [x7], #8
    sub w1, w1, #1
.Lind_args:
    ldp x5, x6, [x2], #16
    stp x5, x6, [x7], #16
    subs w1, w1, #2
    b.ne .Lind_args
    b .Lind_args_done
.Lind_hot_miss:
    orr x5, x5, #0x8000000000000000
    cmp x10, x5
    b.eq .Lind_leaf_fast
    tst w4, #0xff000000
    b.ne .Lind_slow
    orr x7, x7, x4
    ldp w2, w5, [x19, #0x70]
    cmp w0, w5
    b.hs .Lind_slow
    eor w5, w4, w4, lsr #10
    and w5, w5, #1023
    add x6, x19, x5, lsl #4
    ldp x10, x3, [x6, #0xc0]
    add x2, x20, w2, uxtw
    add x2, x2, w0, uxtw #4
    ldr w15, [x2, #8]
    cmp w10, w7
    b.ne .Lind_sec
.Lind_hit:
    tbnz x10, #63, .Lind_leaf
    sbfx x5, x3, #32, #16
    ubfx x2, x3, #48, #8
    cmp w5, w15
    ccmp w2, w1, #0, eq
    b.ne .Lind_slow
    stp x7, x3, [x8, #0xc0]
    ldr w15, [x19, #0x58]
    b .Lind_chain_go
.Lind_sec:
    add x5, x6, #0x4000
    ldp x10, x3, [x5, #0xc0]
    cmp w10, w7
    b.eq .Lind_hit
    b .Lind_slow
.Lind_leaf:
    ldr w5, [x19, #0x6c]
    add x5, x20, w5, uxtw
    ldr w5, [x5, w4, uxtw #2]
    lsr x2, x3, #48
    cmp w5, w15
    ccmp w2, w1, #0, eq
    b.ne .Lind_slow
    orr x5, x7, #0x8000000000000000
    stp x5, x3, [x8, #0xc0]
.Lind_leaf_fast:
    ldr w9, [x9, #8]
    mov w0, w4
    sub w28, w28, #1
    ubfx x6, x3, #32, #16
    mov w16, w3
    ldp w4, w22, [x19, #0x38]
    add x10, x20, w22, uxtw
    add x2, x27, w9, uxtw
    mov x3, x10
    sub w6, w6, w1
    cbz w1, .Lind_leaf_zero
.Lind_leaf_args:
    ldr w5, [x2], #8
    str w5, [x3], #4
    subs w1, w1, #1
    b.ne .Lind_leaf_args
.Lind_leaf_zero:
    cbz w6, .Lind_leaf_exec
.Lind_leaf_more:
    str wzr, [x3], #4
    subs w6, w6, #1
    b.ne .Lind_leaf_more
.Lind_leaf_exec:
    ldr x3, [x19, #0x30]
    str x3, [x10, #0x100]
    str w4, [x10, #0x150]
    mov w3, #-1
    str w3, [x10, #0x108]
    ldr w4, [x19, #0x5c]
    add w4, w4, #1
    str w4, [x19, #0x5c]
    stp x0, x30, [x24, #-16]!
    stp x13, x14, [x24, #-16]!
    stp x11, x12, [x24, #-16]!
    mov x0, x10
.ifdef MAC_HOST
    ldur x9, [x20, #-16]
    add x16, x9, w16, uxtw
.else
    add x16, x20, w16, uxtw
.endif
    blr x16
    ldp x11, x12, [x24], #16
    ldp x13, x14, [x24], #16
    ldp x0, x30, [x24], #16
    ldr w3, [x19, #0x3c]
    add x3, x20, w3, uxtw
    ldr w17, [x3, #0x108]
    mov w15, w22
    sub x22, x23, #4
    cmn w17, #1
    b.eq .Lind_leaf_ok
    add x26, x26, #32
    str w0, [x26]
.Lind_leaf_ok:
    ret
.Lind_fuel:
    ldp w2, w3, [x19, #0xa0]
    ldr w2, [x20, w2, uxtw]
    mrs x4, cntvct_el0
    sub w4, w4, w2
    cmp w4, w3
    b.hs .Lind_slow
    mov w28, #8192
    b .Lind_fuel_ok
.Lind_slow:
    mov w17, #-2
