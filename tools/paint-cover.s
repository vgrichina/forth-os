// COVER-FAST ( outer inner corners ring alpha x y n cov -- )
// x,y are relative to the shape. As in COVER, measure twice the
// distance from the pixel center to the center of a rounded corner.
// clang -arch arm64 -c tools/paint-cover.s -o /tmp/cover.o
// otool -t /tmp/cover.o
.text
add x0,x20,x22
ldp w1,w3,[x23],#8
ldp w2,w4,[x23],#8
ldp w5,w6,[x23],#8
ldp w8,w7,[x23],#8
ldr w22,[x23],#4
add x7,x20,x7
add x8,x20,x8
cbz w1,Lend
mov w17,#255
Lpixel:
mov w16,#0
mov w9,w2
mov w10,w3
mov x15,x7
Lshape:
ldp w11,w12,[x15]
cmp w9,w11
b.hs Loutside
cmp w10,w12
b.hs Loutside
ldr w13,[x15,#8]
// A zero radius or a pixel between the corners is fully covered.
subs w11,w11,w9
sub w12,w12,w10
cmp w9,w13
cset w14,ge
csel w9,w9,w11,lt
sub w9,w13,w9
lsl w9,w9,#1
add w9,w9,w14,lsl #1
subs w9,w9,#1
b.le Lfull
cmp w10,w13
cset w11,ge
csel w10,w10,w12,lt
sub w10,w13,w10
lsl w10,w10,#1
add w10,w10,w11,lsl #1
subs w10,w10,#1
b.le Lfull
// Mask bits TL=1 TR=2 BL=8 BR=4.
add w14,w14,w11,lsl #1
eor w14,w14,w11
lsr w14,w6,w14
tbz w14,#0,Lfull
add w14,w13,w13
add w14,w14,#1
mul w14,w14,w14
msub w14,w9,w9,w14
msub w14,w10,w10,w14
cmp w14,#0
b.le Loutside
lsl w13,w13,#3
cmp w14,w13
b.ge Lfull
mul w14,w14,w17
udiv w14,w14,w13
b Ldone
Loutside:
mov w14,#0
b Ldone
Lfull:
mov w14,w17
Ldone:
cmp x15,x8
b.eq Linner
mov w16,w14
cbz w5,Lstore
cbz w16,Lstore
sub w9,w2,w5
sub w10,w3,w5
mov x15,x8
b Lshape
Linner:
subs w16,w16,w14
csel w16,w16,wzr,gt
Lstore:
mul w16,w16,w4
udiv w16,w16,w17
strb w16,[x0],#1
add w2,w2,#1
subs w1,w1,#1
b.ne Lpixel
Lend:
