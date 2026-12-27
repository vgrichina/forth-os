// ARM64 fast paths for Function.prototype.apply. X11 points at the
// original apply root and the appropriate Forth fallback entry.
.text

// Validate the selected method and extract the callable and receiver.
.macro checked_apply method, callee, miss
    ldr w2, [x11]
    ldr w2, [x20, w2, uxtw]        // original apply object
    ldp w0, w3, [x26, #\method]
    cmn w3, #2                     // %OBJ
    ccmp w0, w2, #0, eq
    b.ne \miss
    ldp x0, x2, [x26, #\callee]       // target, receiver
    lsr x9, x0, #32
    cmn w9, #2
    b.ne \miss
    add x12, x20, w0, uxtw
    ldrb w9, [x12]
    cmp w9, #18                    // %FUNC
    b.ne \miss
.endm

// W22 is the virtual rest frame slot.
arm_rest_apply:
    add x0, x28, w22, uxtw #3
    ldp w1, w2, [x0]
    cmn w2, #10                    // %VIRTUAL-REST
    b.ne Lmiss
    checked_apply -24, -16, Lmiss
    and w3, w1, #7
    cmp w3, #4
    b.hi Lmiss
    sub x9, x26, #8
    add x9, x9, x3, lsl #3
    ldr w10, [x29, #4]
    add x10, x20, x10
    cmp x9, x10
    b.hi Lmiss
    stp x0, x2, [x26, #-24]       // discard apply itself
    sub x26, x26, #8
    mov w22, w3
    cbz w3, Ldone
    and w1, w1, #0xfffffff8        // REST-BITS = log2(slot size)
    add x1, x28, x1
    mov x9, #0xfffffff800000000     // undefined
Lcopy:
    ldr x0, [x1], #8
    lsr x10, x0, #32
    cmn w10, #9                     // %HOLE
    csel x0, x9, x0, eq
    str x0, [x26], #8
    subs w3, w3, #1
    b.ne Lcopy
Ldone:
    ldr w17, [x12, #16]           // the checked function's entry word
    add x17, x20, w17, uxtw
    add x17, x17, #4
    br x17
Lmiss:
    ldr w17, [x11, #4]
    add x17, x20, w17, uxtw
    br x17

// Fast path for fn.apply(receiver, array) when the array is small and dense.
// X11 contains the original apply root and JPAIR-APPLY entry.
arm_pair_apply:
    checked_apply -32, -24, Lpair_miss

    ldp w1, w3, [x26, #-8]
    cmn w3, #7                     // null
    b.eq Lpair_empty
    cmn w3, #8                     // undefined
    b.eq Lpair_empty
    cmn w3, #2
    b.ne Lpair_miss
    add x1, x20, w1, uxtw
    ldrb w3, [x1]
    cmp w3, #17                    // %ARRAY
    b.ne Lpair_miss
    ldr w3, [x1, #4]
    add x3, x20, w3, uxtw
    ldr w3, [x3, #28]              // SFLAGS
    tst w3, #7
    b.ne Lpair_miss
    ldp w1, w4, [x1, #12]          // ELEMS and LENGTH
    cmp w4, #4
    b.hi Lpair_miss
    add x1, x20, w1, uxtw
    ldp w3, w5, [x1]
    tbnz w3, #31, Lpair_miss
    cmp w4, w5
    b.hi Lpair_miss
    cbz w4, Lpair_empty
    sub x5, x26, #16
    add x5, x5, w4, uxtw #3
    ldr w8, [x29, #4]
    add x8, x20, w8, uxtw
    cmp x5, x8
    b.hi Lpair_miss
    add x1, x1, #8
    mov x5, x1
    mov w8, w4
Lpair_check:
    ldr w9, [x5, #4]
    cmn w9, #9                     // holes can inherit indexed properties
    b.eq Lpair_miss
    add x5, x5, #8
    subs w8, w8, #1
    b.ne Lpair_check
    b Lpair_commit
Lpair_empty:
    mov w4, wzr
Lpair_commit:
    stp x0, x2, [x26, #-32]
    sub x26, x26, #16
    str w22, [x23, #-4]!
    mov w22, w4
    cbz w4, Lpair_enter
Lpair_copy:
    ldr x0, [x1], #8
    str x0, [x26], #8
    subs w4, w4, #1
    b.ne Lpair_copy
Lpair_enter:
    ldr w17, [x12, #16]
    add x17, x20, w17, uxtw
    add x17, x17, #4
    br x17
Lpair_miss:
    ldr w17, [x11, #4]
    add x17, x20, w17, uxtw
    br x17
