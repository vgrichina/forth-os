// WASM-RUN leaves its Forth frame offset in W22. X20 is the origin.
// The AAPCS64 adapter uses a private stack and returns status in the frame.
.text
.p2align 2
.macro entry name, id
.globl _pw_\name
_pw_\name:
    mov w0, #\id
    b Lenter
.endm

entry word_dispatch, 0
entry packed_dispatch, 1
entry promoted_dispatch, 2
entry guarded_scan, 3
entry arithmetic, 4
entry call_step, 5
entry dot, 6
entry address, 7

Lenter:
    adrp x15, Lcontext@PAGE
    add x15, x15, Lcontext@PAGEOFF
    stp x18, x19, [x15, #0x00]
    stp x20, x21, [x15, #0x10]
    stp x23, x24, [x15, #0x20]
    stp x26, x28, [x15, #0x30]
    stp x29, x30, [x15, #0x40]
    mov x14, sp
    add x3, x20, w22, uxtw
    stp x14, x3, [x15, #0x50]
    mrs x13, fpcr
    mrs x14, fpsr
    stp x13, x14, [x15, #0x60]
    stp q8, q9, [x15, #0x70]
    stp q10, q11, [x15, #0x90]
    stp q12, q13, [x15, #0xb0]
    stp q14, q15, [x15, #0xd0]
    msr fpcr, xzr
    msr fpsr, xzr

    adrp x11, _wasm_rt_call_stack_depth@PAGE
    str wzr, [x11, _wasm_rt_call_stack_depth@PAGEOFF]
    adrp x12, Lstack_top@PAGE
    add x12, x12, Lstack_top@PAGEOFF
    mov sp, x12
    ldr w1, [x3, #0x100]
    ldr w2, [x3, #0x104]
    add x1, x20, w1, uxtw
    bl _pw_execute
    mov w1, #-1
    b Lexit

// This is a non-local return. The wrapper restores registers directly,
// even when the trapping C function has an active stack frame.
.globl _wasm_rt_trap
_wasm_rt_trap:
    mov w1, wzr
    mov w0, wzr
Lexit:
    adrp x15, Lcontext@PAGE
    add x15, x15, Lcontext@PAGEOFF
    ldp x14, x3, [x15, #0x50]
    str w1, [x3, #0x108]
    mov w22, w0
    ldp x12, x13, [x15, #0x60]
    msr fpcr, x12
    msr fpsr, x13
    ldp q8, q9, [x15, #0x70]
    ldp q10, q11, [x15, #0x90]
    ldp q12, q13, [x15, #0xb0]
    ldp q14, q15, [x15, #0xd0]
    ldp x29, x30, [x15, #0x40]
    ldp x26, x28, [x15, #0x30]
    ldp x23, x24, [x15, #0x20]
    ldp x20, x21, [x15, #0x10]
    ldp x18, x19, [x15, #0x00]
    mov sp, x14
    ret

.data
.p2align 4
Lcontext:
    .space 0xf0

.globl _wasm_rt_call_stack_depth
_wasm_rt_call_stack_depth:
    .long 0

.p2align 4
Lstack_bottom:
    .space 0x1000
Lstack_top:
    .long 0
