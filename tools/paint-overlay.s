// AArch64 paint overlays. clang -target aarch64-none-elf -x assembler-with-cpp -c.
// Define SHADOW_SCALE for SHADE-SCALE-FAST. Otherwise assemble TINT-FAST.
// Forth's CODE supplies the return instruction.
.text
#ifdef SHADOW_SCALE
// from to factor count -- ; scale byte coverage by a 16-bit factor.
ldp w2,w1,[x23],#8
ldp w0,w3,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
dup v2.8h,w2
Lblock:
cmp w22,#8
b.lo Ltail
ldr d0,[x0],#8
uxtl v0.8h,v0.8b
umull v1.4s,v0.4h,v2.4h
umull2 v3.4s,v0.8h,v2.8h
shrn v1.4h,v1.4s,#16
shrn2 v1.8h,v3.4s,#16
xtn v1.8b,v1.8h
str d1,[x1],#8
sub w22,w22,#8
b Lblock
Ltail:
cbz w22,Lreturn
ldrb w4,[x0],#1
mul w4,w4,w2
lsr w4,w4,#16
strb w4,[x1],#1
sub w22,w22,#1
b Ltail
Lreturn:
mov w22,w3
#else
// box -- ; shape and color as for BLEND-FAST, alpha in place of mask pointer.
add x3,x20,w22,uxtw
ldp w0,w1,[x3]
ldp w2,w4,[x3,#8]
ldp w5,w8,[x3,#16]
ldr w22,[x23],#4
cbz w2,Lreturn
cbz w4,Lreturn
cbz w8,Lreturn
add x0,x20,w0,uxtw
dup v16.2s,w5
dup v17.16b,w8
mvn v18.16b,v17.16b
umull v19.8h,v16.8b,v17.8b
Lrow:
mov w10,w2
mov x6,x0
Lblock:
cmp w10,#4
b.lo Ltail
ldr q0,[x6]
mov v20.16b,v19.16b
mov v21.16b,v19.16b
umlal v20.8h,v0.8b,v18.8b
umlal2 v21.8h,v0.16b,v18.16b
urshr v24.8h,v20.8h,#8
urshr v25.8h,v21.8h,#8
raddhn v0.8b,v20.8h,v24.8h
raddhn2 v0.16b,v21.8h,v25.8h
str q0,[x6],#16
sub w10,w10,#4
b Lblock
Ltail:
cbz w10,Lnext
ldr s0,[x6]
mov v20.16b,v19.16b
umlal v20.8h,v0.8b,v18.8b
urshr v24.8h,v20.8h,#8
raddhn v0.8b,v20.8h,v24.8h
str s0,[x6],#4
sub w10,w10,#1
b Ltail
Lnext:
add x0,x0,w1,uxtw
subs w4,w4,#1
b.ne Lrow
Lreturn:
#endif
