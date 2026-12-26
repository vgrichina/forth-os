// ARM64 source for COPY-OPAQUE-ROW and MIX-OPAQUE-ROWS in web/paint64.fth.
// clang -arch arm64 -x assembler-with-cpp -DPAINT_COPY -c tools/paint-rows.s -o /tmp/p.o
// otool -t /tmp/p.o
// Omit -DPAINT_COPY to emit MIX-OPAQUE-ROWS. Forth CODE appends the final RET.
// X20 is the Forth address base, W22 the top of the stack and X23 the rest.
.text
#ifdef PAINT_COPY
// to from count -- f
ldp w1,w0,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
// Copy complete eight-pixel blocks first.
subs w22,w22,#8
b.lo Ltail
Lcopy:
ldp q0,q1,[x1],#32
and v2.16b,v0.16b,v1.16b
ushr v2.4s,v2.4s,#24
uminv s2,v2.4s
fmov w2,s2
cmp w2,#255
b.ne Lmixed
stp q0,q1,[x0],#32
subs w22,w22,#8
b.hs Lcopy
Ltail:
// A short tail uses the same alpha gate without reading beyond count.
adds w22,w22,#8
b.eq Ldone
Lscalar:
ldr w2,[x1],#4
lsr w3,w2,#24
cmp w3,#255
b.ne Lmixed
str w2,[x0],#4
subs w22,w22,#1
b.ne Lscalar
Ldone:
mov w22,#-1
ret
Lmixed:
mov w22,#0
#else
// to from1 from2 fraction count -- f
ldp w3,w2,[x23],#8
ldp w1,w0,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
add x2,x20,w2,uxtw
// The weights sum to 256. A 16-bit sum cannot exceed 255 * 256.
dup v4.8h,w3
mov w4,#256
sub w4,w4,w3
dup v5.8h,w4
subs w22,w22,#4
b.lo Ltail
Lmix:
ldr q0,[x1],#16
ldr q1,[x2],#16
and v2.16b,v0.16b,v1.16b
ushr v2.4s,v2.4s,#24
uminv s2,v2.4s
fmov w3,s2
cmp w3,#255
b.ne Lmixed
ushll v2.8h,v0.8b,#0
ushll v3.8h,v1.8b,#0
ushll2 v6.8h,v0.16b,#0
ushll2 v7.8h,v1.16b,#0
mul v2.8h,v2.8h,v5.8h
mul v6.8h,v6.8h,v5.8h
mla v2.8h,v3.8h,v4.8h
mla v6.8h,v7.8h,v4.8h
shrn v0.8b,v2.8h,#8
shrn2 v0.16b,v6.8h,#8
str q0,[x0],#16
subs w22,w22,#4
b.hs Lmix
Ltail:
// Apply the same rounded-down interpolation to one pixel at a time.
adds w22,w22,#4
b.eq Ldone
Lscalar:
ldr w3,[x1],#4
ldr w4,[x2],#4
and w5,w3,w4
lsr w5,w5,#24
cmp w5,#255
b.ne Lmixed
fmov s0,w3
fmov s1,w4
ushll v2.8h,v0.8b,#0
ushll v3.8h,v1.8b,#0
mul v2.8h,v2.8h,v5.8h
mla v2.8h,v3.8h,v4.8h
shrn v0.8b,v2.8h,#8
str s0,[x0],#4
subs w22,w22,#1
b.ne Lscalar
Ldone:
mov w22,#-1
ret
Lmixed:
mov w22,#0
#endif
