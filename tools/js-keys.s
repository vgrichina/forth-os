// ARM64 property-key helpers for web/js64.fth.
// clang -arch arm64 -c tools/js-keys.s -o build/js-keys.o && otool -tv build/js-keys.o
// Each return instruction is supplied by CODE. Only flat strings are
// passed here. The Forth caller checks both lengths before comparing.
.text
// JS-KFIND ( key table -- bucket ), KSPREAD followed by linear probing.
kfind:
    ldr w0,[x23],#4
    add x1,x20,w22,uxtw
    ldr w2,[x1,#4]
    mov w9,#0x79b1
    movk w9,#0x9e37,lsl #16
    eor w3,w0,w0,lsr #5
    mul w3,w3,w9
    sub w2,w2,#1
    add w1,w22,#16
    eor w3,w3,w3,lsr #15
1:  and w3,w3,w2
    add w22,w1,w3,lsl #3
    ldr w9,[x20,w22,uxtw]
    cbz w9,2f
    add w3,w3,#1
    cmp w9,w0
    b.ne 1b
2:  ret
// JS-SAME ( a b -- flag ). Compare whole words only within the data.
// A wide string and a Latin-1 string can have identical code units.
same:
    ldr w0,[x23],#4
    add x1,x20,w22,uxtw
    add x0,x20,x0
    ldrb w2,[x0]
    ldrb w3,[x1]
    ldr w9,[x0,#4]
    add x0,x0,#12
    add x1,x1,#12
    cbz w9,8f
    cmp w2,w3
    b.ne 4f
    mul w9,w9,w2
1:  cmp w9,#8
    b.lo 2f
    ldr x2,[x0],#8
    ldr x3,[x1],#8
    sub w9,w9,#8
    cmp x2,x3
    b.ne 9f
    b 1b
2:  cbz w9,8f
3:  ldrb w2,[x0],#1
    ldrb w3,[x1],#1
    cmp w2,w3
    b.ne 9f
    subs w9,w9,#1
    b.ne 3b
    b 8f
4:  b.lo 5f
    mov x2,x1
    mov x1,x0
    mov x0,x2
5:  ldrb w2,[x0],#1
    ldrh w3,[x1],#2
    cmp w2,w3
    b.ne 9f
    subs w9,w9,#1
    b.ne 5b
8:  mov w22,#-1
    ret
9:  mov w22,#0
    ret
// JS-HASH ( s -- n ). FNV-1a of UTF-16 code units, including unpaired
// surrogates. The cache reserves zero for an uncomputed hash.
hash:
    add x0,x20,w22,uxtw
    ldr w22,[x0,#8]
    cbnz w22,5f
    ldr w1,[x0,#4]
    ldrb w2,[x0]
    mov w22,#0x9dc5
    movk w22,#0x811c,lsl #16
    mov w3,#0x193
    movk w3,#0x100,lsl #16
    add x9,x0,#12
    cbz w1,4f
    cmp w2,#1
    b.ne 2f
1:  ldrb w2,[x9],#1
    eor w22,w22,w2
    mul w22,w22,w3
    subs w1,w1,#1
    b.ne 1b
    b 3f
2:  ldrh w2,[x9],#2
    eor w22,w22,w2
    mul w22,w22,w3
    subs w1,w1,#1
    b.ne 2b
3:  cmp w22,#0
    cinc w22,w22,eq
4:  str w22,[x0,#8]
5:  ret
