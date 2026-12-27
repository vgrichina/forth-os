.text
.p2align 2
#ifdef WU_CHAIN
// WU-INVOKE ( context entry activation -- result ) supplies the checked
// chain registers. The replay has no calls and stays within the loop budget.
.globl _wu_invoke
_wu_invoke:
    stp x18, x19, [x24, #-16]!
    stp x21, x25, [x24, #-16]!
    stp x26, x27, [x24, #-16]!
    stp x28, x29, [x24, #-16]!
    str x30, [x24, #-8]!
    ldp w16, w19, [x23], #8
    str x23, [x24, #-8]!
    add x19, x20, x19
    ldp w18, w23, [x19]
    add x18, x20, x18
    ldr w29, [x19, #8]
    add x29, x20, x29
    add x27, x20, x22
    sub x22, x23, #4
    mov w28, #0x10000
    add x16, x20, x16
    add x16, x16, #4
    blr x16
    str w17, [x19, #12]
    ldr x23, [x24], #8
    ldr x30, [x24], #8
    ldp x28, x29, [x24], #16
    ldp x26, x27, [x24], #16
    ldp x21, x25, [x24], #16
    ldp x18, x19, [x24], #16
#else
// The freestanding build uses the hardware square root and no libm.
.globl _sqrtf
_sqrtf:
    fsqrt s0, s0
    ret
#endif
