// AArch64 source for K-PICK in web/canvas64.fth.
// clang -arch arm64 -c tools/canvas-pick.s -o /tmp/pick.o
// Read the words with otool -t. Forth CODE appends the final RET.
// ( to n block -- ) from a picture, see canvaspl.fth.
// 5: clamp or wrap w2 (x); 6: clamp or wrap w3 (y).
.text
add x3,x20,w22,uxtw
ldp w1,w0,[x23],#8
ldr w22,[x23],#4
add x0,x20,w0,uxtw
cbz w1,9f
mov x17,x30
fmov d20,x19
fmov d21,x26
fmov d22,x28
ldp w4,w5,[x3]
ldp w6,w7,[x3,#8]
ldp w8,w9,[x3,#16]
ldp w10,w11,[x3,#24]
ldp w12,w13,[x3,#32]
ldr w14,[x3,#40]
add x8,x20,w8,uxtw
sub w12,w12,w10
sub w13,w13,w11
tbnz w14,#0,1f
mov w2,#32768
sub w4,w4,w2
sub w5,w5,w2
1:
tst w14,#6
b.ne 11f
and w28,w14,#1
mov w19,w1
sbfiz x3,x10,#16,#32
sxtw x2,w4
sub x2,x2,x3
add w3,w12,w28
lsl x3,x3,#16
cmp x2,x3
b.hs 11f
cbz w6,12f
tbnz w6,#31,13f
sub w3,w3,w2
sub w3,w3,#1
udiv w16,w3,w6
b 14f
13:
neg w16,w6
udiv w16,w2,w16
14:
add w16,w16,#1
cmp w16,w19
csel w19,w16,w19,lo
12:
sbfiz x3,x11,#16,#32
sxtw x15,w5
sub x15,x15,x3
add w3,w13,w28
lsl x3,x3,#16
cmp x15,x3
b.hs 11f
cbz w7,15f
tbnz w7,#31,16f
sub w3,w3,w15
sub w3,w3,#1
udiv w16,w3,w7
b 17f
16:
neg w16,w7
udiv w16,w15,w16
17:
add w16,w16,#1
cmp w16,w19
csel w19,w16,w19,lo
15:
sub w1,w1,w19
madd w4,w19,w6,w4
madd w5,w19,w7,w5
lsr w3,w15,#16
umaddl x3,w3,w9,x8
tbz w14,#0,31f
cbnz w7,30f
// Fast horizontal nearest-neighbor (dy == 0, in-bounds):
// x3 holds the constant source row pointer. Unroll 4 pixels with paired stores.
subs w19,w19,#4
b.lt 29f
28:
lsr w15,w2,#16
add w2,w2,w6
lsr w16,w2,#16
add w2,w2,w6
ldr w15,[x3,x15,lsl #2]
lsr w26,w2,#16
ldr w16,[x3,x16,lsl #2]
add w2,w2,w6
lsr w28,w2,#16
add w2,w2,w6
ldr w26,[x3,x26,lsl #2]
subs w19,w19,#4
ldr w28,[x3,x28,lsl #2]
stp w15,w16,[x0]
stp w26,w28,[x0,#8]
add x0,x0,#16
b.ge 28b
29:
adds w19,w19,#4
b.eq 35f
27:
lsr w26,w2,#16
add w2,w2,w6
ldr w28,[x3,x26,lsl #2]
str w28,[x0],#4
subs w19,w19,#1
b.ne 27b
b 35f
30:
lsr w26,w15,#16
umaddl x3,w26,w9,x8
lsr w26,w2,#16
ldr w28,[x3,x26,lsl #2]
str w28,[x0],#4
add w2,w2,w6
add w15,w15,w7
subs w19,w19,#1
b.ne 30b
b 35f
31:
ubfx w28,w15,#8,#8
dup v4.8b,w28
cbnz w7,33f
32:
lsr w26,w2,#16
add x16,x3,x26,lsl #2
ldr d0,[x16]
ldr d1,[x16,x9]
ubfx w26,w2,#8,#8
add w2,w2,w6
dup v6.8h,w26
shll v2.8h,v0.8b,#8
umlsl v2.8h,v0.8b,v4.8b
umlal v2.8h,v1.8b,v4.8b
ushll v3.4s,v2.4h,#8
umlsl v3.4s,v2.4h,v6.4h
umlal2 v3.4s,v2.8h,v6.8h
rshrn v3.4h,v3.4s,#16
xtn v3.8b,v3.8h
str s3,[x0],#4
subs w19,w19,#1
b.ne 32b
b 35f
33:
lsr w26,w15,#16
umaddl x3,w26,w9,x8
lsr w26,w2,#16
add x3,x3,x26,lsl #2
ldr d0,[x3]
ldr d1,[x3,x9]
ubfx w26,w2,#8,#8
ubfx w28,w15,#8,#8
dup v4.8b,w28
dup v6.8h,w26
add w2,w2,w6
add w15,w15,w7
shll v2.8h,v0.8b,#8
umlsl v2.8h,v0.8b,v4.8b
umlal v2.8h,v1.8b,v4.8b
ushll v3.4s,v2.4h,#8
umlsl v3.4s,v2.4h,v6.4h
umlal2 v3.4s,v2.8h,v6.8h
rshrn v3.4h,v3.4s,#16
xtn v3.8b,v3.8h
str s3,[x0],#4
subs w19,w19,#1
b.ne 33b
35:
cbnz w1,1b
b 36f
11:
asr w2,w4,#16
sub w2,w2,w10
asr w3,w5,#16
sub w3,w3,w11
tbz w14,#3,20f
tbnz w14,#0,21f
add w15,w4,#8,lsl #12
asr w15,w15,#16
sub w15,w15,w10
add w16,w5,#8,lsl #12
asr w16,w16,#16
sub w16,w16,w11
b 22f
21:
mov w15,w2
mov w16,w3
22:
tbnz w14,#1,23f
cmp w15,w12
b.hi 24f
23:
tbnz w14,#2,20f
cmp w16,w13
b.ls 20f
24:
str wzr,[x0],#4
b 8f
20:
tbz w14,#0,3f
bl 5f
bl 6f
madd w3,w3,w9,wzr
add x3,x8,x3
ldr w2,[x3,x2,lsl #2]
str w2,[x0],#4
b 8f
3:
add w15,w2,#1
add w16,w3,#1
bl 5f
bl 6f
fmov s6,w2
fmov s7,w3
mov w2,w15
mov w3,w16
bl 5f
bl 6f
fmov w15,s6
fmov w16,s7
madd w16,w16,w9,wzr
add x16,x8,x16
madd w3,w3,w9,wzr
add x3,x8,x3
ldr s0,[x16,x15,lsl #2]
ldr s1,[x16,x2,lsl #2]
ldr s2,[x3,x15,lsl #2]
ldr s3,[x3,x2,lsl #2]
ubfx w2,w4,#8,#8
dup v4.8b,w2
mov w15,#256
sub w2,w15,w2
dup v5.8h,w2
uxtl v0.8h,v0.8b
mul v0.4h,v0.4h,v5.4h
umlal v0.8h,v1.8b,v4.8b
uxtl v2.8h,v2.8b
mul v2.4h,v2.4h,v5.4h
umlal v2.8h,v3.8b,v4.8b
ubfx w2,w5,#8,#8
dup v4.4h,w2
sub w2,w15,w2
dup v5.4h,w2
umull v0.4s,v0.4h,v5.4h
umlal v0.4s,v2.4h,v4.4h
rshrn v0.4h,v0.4s,#16
xtn v0.8b,v0.8h
str s0,[x0],#4
8:
add w4,w4,w6
add w5,w5,w7
subs w1,w1,#1
b.ne 1b
36:
mov x30,x17
fmov x19,d20
fmov x26,d21
fmov x28,d22
b 9f
5:
tbnz w14,#1,51f
cmp w2,#0
csel w2,w2,wzr,ge
cmp w2,w12
csel w2,w2,w12,le
ret
51:
fmov s18,w15
add w15,w12,#1
fmov s19,w16
sdiv w16,w2,w15
msub w2,w16,w15,w2
add w15,w2,w15
cmp w2,#0
csel w2,w2,w15,ge
fmov w15,s18
fmov w16,s19
ret
6:
tbnz w14,#2,61f
cmp w3,#0
csel w3,w3,wzr,ge
cmp w3,w13
csel w3,w3,w13,le
ret
61:
fmov s18,w15
add w15,w13,#1
fmov s19,w16
sdiv w16,w3,w15
msub w3,w16,w15,w3
add w15,w3,w15
cmp w3,#0
csel w3,w3,w15,ge
fmov w15,s18
fmov w16,s19
ret
9:
