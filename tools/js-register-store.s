// AArch64 RAT! in web/jsarm.fth. Assemble with:
// clang -target aarch64-none-elf -c tools/js-register-store.s -o /tmp/rat-store.o
// X0 = receiver, X1 = key, X2 = value. The assignment keeps X2's original
// JavaScript value in the caller. Keep the original operands on every miss.
.text
    lsr x9,x0,#32
    cmn w9,#2
    b.ne slow
    add x10,x20,w0,uxtw
    ldrb w9,[x10]
    cmp w9,#30
    b.ne slow
    lsr x11,x1,#32
    cmn w11,#1
    mov w17,w1
    b.eq index
    cmn w11,#16
    b.hs slow
    fmov d0,x1
    fcvtzs w17,d0
    scvtf d1,w17
    fcmp d0,d1
    b.ne slow
index:
    ldp w11,w9,[x10,#16]
    cmp w17,w11
    b.hs slow
    add x9,x20,x9
    ldr w10,[x10,#24]
    lsr x11,x2,#32
    cmn w11,#1
    b.ne double_value
    cmp w10,#7
    b.hs float_from_int
    mov w3,w2
    b integer_kind
double_value:
    cmn w11,#16
    b.hs slow
    fmov d0,x2
    cmp w10,#7
    b.hs float_kind
    cmp w10,#2
    b.eq round_clamped
    // Truncate to a signed 64-bit integer then keep the low bits.
    // The two saturation sentinels are handled by ordinary ToNumber.
    fcvtzs x3,d0
    cmp x3,#1
    ccmn x3,#1,#1,vc
    b.vs slow
integer_kind:
    cmp w10,#5
    b.hs word
    cmp w10,#2
    b.lo byte
    b.eq clamp
    strh w3,[x9,w17,uxtw #1]
    ret
round_clamped:
    fcvtns w3,d0
clamp:
    cmp w3,#0
    csel w3,w3,wzr,ge
    mov w11,#255
    cmp w3,w11
    csel w3,w3,w11,le
byte:
    strb w3,[x9,w17,uxtw]
    ret
word:
    str w3,[x9,w17,uxtw #2]
    ret
float_from_int:
    scvtf d0,w2
float_kind:
    cmp w10,#7
    b.ne float64
    fcvt s0,d0
    str s0,[x9,w17,uxtw #2]
    ret
float64:
    cmp w10,#8
    b.ne slow
    str d0,[x9,w17,uxtw #3]
    ret
slow:
    mov w16,#0x1d03
    ldr w17,[x29,#0xb8]
    add x17,x20,x17
    br x17
