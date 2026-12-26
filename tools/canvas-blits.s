// Source for the AArch64 K-FILLED and K-OVER words in web/canvas64.fth.
// clang -arch arm64 -x assembler-with-cpp -DCANVAS_FILL -c tools/canvas-blits.s -o /tmp/fill.o
// Omit -DCANVAS_FILL for K-OVER. Read the words with otool -t.
// The final RET is supplied by Forth CODE.
.text
#ifdef CANVAS_FILL
// box -- ; to, pitch in bytes, width, height, packed color
add x3,x20,w22,uxtw
ldr w22,[x23],#4
ldp w0,w1,[x3]
ldp w2,w4,[x3,#8]
ldr w5,[x3,#16]
cbz w2,Ldone
cbz w4,Ldone
add x0,x20,w0,uxtw
cmp w1,w2,lsl #2
b.ne Lsetup
mul w2,w2,w4
mov w4,#1
Lsetup:
dup v0.4s,w5
mov v1.16b,v0.16b
Lrow:
mov x6,x0
mov w7,w2
Lwide:
cmp w7,#32
b.lo Lmedium
stp q0,q1,[x6,#0]
stp q0,q1,[x6,#32]
stp q0,q1,[x6,#64]
stp q0,q1,[x6,#96]
add x6,x6,#128
sub w7,w7,#32
b Lwide
Lmedium:
cmp w7,#8
b.lo Ltail
stp q0,q1,[x6],#32
sub w7,w7,#8
b Lmedium
Ltail:
cbz w7,Lnext
str w5,[x6],#4
sub w7,w7,#1
b Ltail
Lnext:
add x0,x0,w1,uxtw
subs w4,w4,#1
b.ne Lrow
Ldone:
#else
// to from count -- ; premultiplied source-over
ldp w1,w0,[x23],#8
mov w2,w22
ldr w22,[x23],#4
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
mov x17,x30
mov w4,#0xff000000
Lblock:
cmp w2,#8
b.lo Ltail
ldp q0,q1,[x1]
and v2.16b,v0.16b,v1.16b
uminv s2,v2.4s
fmov w3,s2
cmp w3,w4
b.lo Lmixed
stp q0,q1,[x0]
add x1,x1,#32
b Lnext
Lmixed:
ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32
fmov x3,d23
cbz x3,Lnext
ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
bl Lover
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
Lnext:
add x0,x0,#32
sub w2,w2,#8
b Lblock
Ltail:
cbz w2,Lreturn
ldr w3,[x1]
cmp w3,w4
b.lo Ltailmixed
str w3,[x0]
add x1,x1,#4
b Ltailnext
Ltailmixed:
ld4 {v20.b,v21.b,v22.b,v23.b}[0],[x1],#4
ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]
bl Lover
st4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]
Ltailnext:
add x0,x0,#4
sub w2,w2,#1
b Ltail
Lreturn:
mov x30,x17
b Ldone
Lover:
mvn v25.8b,v23.8b
umull v4.8h,v4.8b,v25.8b
umull v5.8h,v5.8b,v25.8b
umull v6.8h,v6.8b,v25.8b
umull v7.8h,v7.8b,v25.8b
urshr v24.8h,v4.8h,#8
raddhn v4.8b,v4.8h,v24.8h
urshr v24.8h,v5.8h,#8
raddhn v5.8b,v5.8h,v24.8h
urshr v24.8h,v6.8h,#8
raddhn v6.8b,v6.8h,v24.8h
urshr v24.8h,v7.8h,#8
raddhn v7.8b,v7.8h,v24.8h
uqadd v4.8b,v4.8b,v20.8b
uqadd v5.8b,v5.8b,v21.8b
uqadd v6.8b,v6.8b,v22.8b
uqadd v7.8b,v7.8b,v23.8b
ret
Ldone:
#endif
