// macOS ARM64 entry for the leaf WF-CHAIN-COMPILE word. The host reserves
// x18 and x29. mac-wine-uop.js rewrites their verified base uses to x25/x26.
// x0 = activation, x1 = linear memory, x2 = i32 globals, x3 = entry.
// Return the status in the high half and the exit PC in the low half.
.text
.p2align 2
.globl _forth_run
_forth_run:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    stp x27, x28, [sp, #-16]!
    stp x25, x26, [sp, #-16]!
    stp x22, x23, [sp, #-16]!
    mov x27, x0
    mov x25, x1
    mov x26, x2
    mov w23, #0x80000
    sub w22, w23, #4
    mov w28, #0x10000
    blr x3
    mov w0, w22
    orr x0, x0, x17, lsl #32
    ldp x22, x23, [sp], #16
    ldp x25, x26, [sp], #16
    ldp x27, x28, [sp], #16
    ldp x29, x30, [sp], #16
    ret
