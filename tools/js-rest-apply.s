// ARM64 fast path for fn.apply(receiver, rest).
// Forth inputs [x23] = frame slot, w22 = built-in apply. On failure
// leave the slot unchanged and return false for JREST-APPLY. No call,
// allocation or stack change until the method, target and room all match.
.text
    ldr w0, [x23]
    add x0, x28, x0, lsl #3
    ldp w1, w2, [x0]
    cmn w2, #10                    // %VIRTUAL-REST
    b.ne Lmiss
    ldp w0, w2, [x26, #-24]
    cmn w2, #2                     // %OBJ
    ccmp w0, w22, #0, eq
    b.ne Lmiss
    ldp x0, x2, [x26, #-16]       // target, receiver
    lsr x9, x0, #32
    cmn w9, #2
    b.ne Lmiss
    add x9, x20, w0, uxtw
    ldrb w9, [x9]
    cmp w9, #18                    // %FUNC
    b.ne Lmiss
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
    str w3, [x23]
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
    mov w22, #-1
    ret
Lmiss:
    mov w22, wzr
