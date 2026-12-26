// JAT! (object index value -> value) in web/js64.fth.
// clang -arch arm64 -c tools/js-index-store.s -o /tmp/store.o && otool -t /tmp/store.o
// Only unboxed numeric storage is free of the collector's write barrier.
.text
    ldp x0, x1, [x26, #-24]
    lsr x2, x1, #32
    cmn w2, #1
    b.eq index
    cmn w2, #16
    b.hs slow
    // A loop induction variable or row offset may be an integral double.
    fmov d0, x1
    fcvtzs w2, d0
    scvtf d1, w2
    fcmp d0, d1
    b.ne slow
    mov w1, w2
index:
    lsr x2, x0, #32
    cmn w2, #2
    b.ne slow
    add x0, x20, w0, uxtw
    ldr w3, [x0, #12]
    add x3, x20, x3
    ldp w5, w4, [x3]
    cmp w1, w4
    b.hs typed
    ldr w9, [x29, #16]
    cbnz w9, slow
    add x3, x3, w1, uxtw #3
    tbnz w5, #31, slow
    ldr x0, [x3, #8]
    ldr x5, [x26, #-8]
    lsr x2, x0, #32
    cmn w2, #9
    b.eq slow
    str x5, [x3, #8]
done:
    str x5, [x26, #-24]
    sub x26, x26, #16
    ret
typed:
    ldrb w2, [x0]
    cmp w2, #30
    b.ne slow
    ldp w3, w4, [x0, #16]
    cmp w1, w3
    b.hs slow
    add x4, x20, x4
    ldr w2, [x0, #24]
    ldr x5, [x26, #-8]
    cmp w2, #7
    b.lo integer
    lsr x9, x5, #32
    cmn w9, #1
    b.eq from_int
    cmn w9, #16
    b.hs slow
    fmov d0, x5
    b float
from_int:
    scvtf d0, w5
float:
    cmp w2, #7
    b.hi double
    fcvt s0, d0
    str s0, [x4, w1, uxtw #2]
    b done
double:
    str d0, [x4, w1, uxtw #3]
    b done
integer:
    lsr x9, x5, #32
    cmn w9, #1
    b.ne slow
    cmp w2, #5
    b.lo narrow
    str w5, [x4, w1, uxtw #2]
    b done
narrow:
    cmp w2, #2
    b.lo byte
    b.eq clamped
    strh w5, [x4, w1, uxtw #1]
    b done
clamped:
    cmp w5, #255
    b.hi slow
byte:
    strb w5, [x4, w1, uxtw]
    b done
slow:
    ldr w17, [x29, #164]
    add x17, x20, x17
    br x17
