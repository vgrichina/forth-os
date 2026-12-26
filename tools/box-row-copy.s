// AArch64 ROW-COPIES in forth/inside.fth.
// Assemble with clang -target aarch64-none-elf -c tools/box-row-copy.s.
// ( from to bytes -- )
.text
    ldp w1, w0, [x23], #8
    add x0, x20, w0, uxtw
    add x1, x20, w1, uxtw
    cmp w22, #128
    b.lo 2f
1:
    ldp q0, q1, [x0]
    ldp q2, q3, [x0, #32]
    ldp q4, q5, [x0, #64]
    ldp q6, q7, [x0, #96]
    stp q0, q1, [x1]
    stp q2, q3, [x1, #32]
    stp q4, q5, [x1, #64]
    stp q6, q7, [x1, #96]
    add x0, x0, #128
    add x1, x1, #128
    sub w22, w22, #128
    cmp w22, #128
    b.hs 1b
2:
    cmp w22, #32
    b.lo 4f
3:
    ldp q0, q1, [x0], #32
    stp q0, q1, [x1], #32
    sub w22, w22, #32
    cmp w22, #32
    b.hs 3b
4:
    cbz w22, 6f
5:
    ldrb w2, [x0], #1
    strb w2, [x1], #1
    subs w22, w22, #1
    b.ne 5b
6:
    ldr w22, [x23], #4
    ret
