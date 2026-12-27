// RAT (object index -> value) in web/jsarm.fth.
// clang -arch arm64 -c tools/js-register-load.s -o /tmp/load.o && otool -t /tmp/load.o
// Generic typed-array lookup precedes ordinary elements. Typed arrays keep
// their element counts and backing offsets together, independently of their
// ordinary property storage.
.text
    lsr x2, x1, #32
    cmn w2, #1
    b.eq index
    cmn w2, #16
    b.hs slow
    fmov d0, x1
    fcvtzs w2, d0
    scvtf d1, w2
    fcmp d0, d1
    b.ne slow
    orr x1, x2, #0xffffffff00000000
index:
    lsr x2, x0, #32
    cmn w2, #2
    b.ne slow
    add x3, x20, w0, uxtw
    ldrb w2, [x3]
    cmp w2, #30
    b.ne ordinary
    ldp w9, w10, [x3, #16]
    ldr w2, [x3, #24]
    cmp w1, w9
    b.hs slow
    add x10, x20, w10, uxtw
    cmp w2, #2
    b.hi wide
    cbz w2, signed_byte
    ldrb w3, [x10, w1, uxtw]
boxed:
    orr x0, x3, #0xffffffff00000000
    ret
signed_byte:
    ldrsb w3, [x10, w1, uxtw]
    b boxed
wide:
    cmp w2, #5
    b.lo half
    cmp w2, #7
    b.hs float
    ldr w3, [x10, w1, uxtw #2]
    cmp w2, #6
    b.ne boxed
    tbz w3, #31, boxed
    ucvtf d0, w3
    fmov x0, d0
    ret
half:
    ldrh w3, [x10, w1, uxtw #1]
    cmp w2, #3
    b.ne boxed
    sxth w3, w3
    b boxed
float:
    b.hi double
    ldr s0, [x10, w1, uxtw #2]
    fcvt d0, s0
    b floating
double:
    ldr d0, [x10, w1, uxtw #3]
floating:
    fcmp d0, d0
    b.vs slow
    fmov x0, d0
    ret
ordinary:
    ldr w9, [x3, #12]
    add x9, x20, x9
    ldr w10, [x9, #4]
    cmp w1, w10
    b.hs slow
    add x9, x9, w1, uxtw #3
    ldr x2, [x9, #8]
    lsr x9, x2, #32
    cmn w9, #9
    b.eq slow
    mov x0, x2
    ret
slow:
    mov w16, #0x1802
    ldr w17, [x29, #184]
    add x17, x20, x17
    br x17
