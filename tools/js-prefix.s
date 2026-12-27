// JS-STARTS1 ( -- match work ) for String.prototype.startsWith with one
// argument. match = 1 requests ordinary conversion and lookup semantics.
// Only non-rope primitive strings with a bounded prefix reach the loops.
// The result's work count is the number of equal code units examined.
// clang -arch arm64 -c tools/js-prefix.s -o build/js-prefix.o
// otool -t build/js-prefix.o. CODE appends the final return instruction.
.text
    ldp x0,x1,[x28,#8]
    lsr x2,x0,#32
    cmn w2,#3
    b.ne Lslow
    lsr x2,x1,#32
    cmn w2,#3
    b.ne Lslow
    add x0,x20,w0,uxtw
    add x1,x20,w1,uxtw
    ldrb w2,[x0]
    ldrb w3,[x1]
    sub w4,w2,#1
    cmp w4,#1
    b.hi Lslow
    sub w4,w3,#1
    cmp w4,#1
    b.hi Lslow
    ldr w10,[x1,#4]
    cmp w10,#32
    b.hi Lslow
    mov w9,#0
    ldr w4,[x0,#4]
    cmp w10,w4
    b.hi Lfailure
    cbz w10,Lsuccess
    add x0,x0,#12
    add x1,x1,#12
    cmp w2,w3
    b.ne Lmixed
    cmp w2,#1
    b.ne Lwide
Llatin:
    ldrb w2,[x0],#1
    ldrb w3,[x1],#1
    cmp w2,w3
    b.ne Lfailure
    add w9,w9,#1
    subs w10,w10,#1
    b.ne Llatin
    b Lsuccess
Lwide:
    ldrh w2,[x0],#2
    ldrh w3,[x1],#2
    cmp w2,w3
    b.ne Lfailure
    add w9,w9,#1
    subs w10,w10,#1
    b.ne Lwide
    b Lsuccess
Lmixed:
    b.lo Lmixed_units
    mov x4,x0
    mov x0,x1
    mov x1,x4
Lmixed_units:
    ldrb w2,[x0],#1
    ldrh w3,[x1],#2
    cmp w2,w3
    b.ne Lfailure
    add w9,w9,#1
    subs w10,w10,#1
    b.ne Lmixed_units
Lsuccess:
    mov w8,#-1
    b Lreturn
Lfailure:
    mov w8,#0
    b Lreturn
Lslow:
    mov w8,#1
    mov w9,#0
Lreturn:
    str w22,[x23,#-4]!
    str w8,[x23,#-4]!
    mov w22,w9
