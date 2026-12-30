// AArch64 sources for K-ROW=, K-DIFF-SPAN, and K-OPAQUE-ROW? in web/canvas64.fth.
//   K-ROW=:        clang -arch arm64 -x assembler-with-cpp -c tools/canvas-row-equal.s -o /tmp/rows.o
//   K-DIFF-SPAN:   clang -arch arm64 -x assembler-with-cpp -DCANVAS_DIFF_SPAN -c tools/canvas-row-equal.s -o /tmp/diff.o
//   K-OPAQUE-ROW?: clang -arch arm64 -x assembler-with-cpp -DCANVAS_OPAQUE_ROW -c tools/canvas-row-equal.s -o /tmp/opaque.o
// Read the words with otool -t. Forth CODE appends the final RET.
.text
#if defined(CANVAS_OPAQUE_ROW)
// pixels n -- f
// A row is opaque iff every pixel has alpha byte == 0xFF (>= 0xFF000000).
// Accumulate bitwise AND across 16-pixel NEON chunks, then check once at the end.
ldr w0,[x23],#4
add x0,x20,w0,uxtw
mov w1,w22
movi v2.16b,#0xff
mov w4,#-1
subs w1,w1,#16
b.lt Lopaque4_fix
Lopaque16:
ldp q0,q1,[x0],#32
ldp q3,q4,[x0],#32
and v0.16b,v0.16b,v1.16b
and v3.16b,v3.16b,v4.16b
subs w1,w1,#16
and v2.16b,v2.16b,v0.16b
and v2.16b,v2.16b,v3.16b
b.ge Lopaque16
Lopaque4_fix:
adds w1,w1,#16
Lopaque4:
cmp w1,#4
b.lo Lopaque1
ldr q0,[x0],#16
and v2.16b,v2.16b,v0.16b
sub w1,w1,#4
b Lopaque4
Lopaque1:
cbz w1,Lopaque_done
ldr w3,[x0],#4
and w4,w4,w3
sub w1,w1,#1
b Lopaque1
Lopaque_done:
uminv s2,v2.4s
fmov w3,s2
and w3,w3,w4
mov w2,#0xff000000
cmp w3,w2
csetm w22,hs
#elif defined(CANVAS_DIFF_SPAN)
// a b cells -- x0 x1
// Find the tight half-open differing pixel span [x0, x1), or 0 0 if equal.
ldp w1,w0,[x23],#4
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
mov x8,x0
mov x9,x1
mov w10,w22
mov w11,w22
subs w11,w11,#32
b.lt Lf4_fix
Lfwide:
prfm pldl1strm,[x0,#256]
prfm pldl1strm,[x0,#320]
prfm pldl1strm,[x1,#256]
prfm pldl1strm,[x1,#320]
ldp q0,q1,[x0],#32
ldp q2,q3,[x1],#32
ldp q4,q5,[x0],#32
ldp q6,q7,[x1],#32
eor v0.16b,v0.16b,v2.16b
eor v1.16b,v1.16b,v3.16b
ldp q2,q3,[x0],#32
eor v4.16b,v4.16b,v6.16b
eor v5.16b,v5.16b,v7.16b
ldp q6,q7,[x1],#32
orr v0.16b,v0.16b,v1.16b
orr v4.16b,v4.16b,v5.16b
ldp q1,q5,[x0],#32
eor v2.16b,v2.16b,v6.16b
eor v3.16b,v3.16b,v7.16b
ldp q6,q7,[x1],#32
orr v0.16b,v0.16b,v4.16b
orr v2.16b,v2.16b,v3.16b
eor v1.16b,v1.16b,v6.16b
eor v5.16b,v5.16b,v7.16b
orr v0.16b,v0.16b,v2.16b
orr v1.16b,v1.16b,v5.16b
orr v0.16b,v0.16b,v1.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Lfback32
subs w11,w11,#32
b.ge Lfwide
b Lf4_fix
Lfback32:
sub x0,x0,#128
sub x1,x1,#128
Lf4_fix:
adds w11,w11,#32
Lf4:
cmp w11,#4
b.lo Lf1
ldr q0,[x0],#16
ldr q1,[x1],#16
eor v0.16b,v0.16b,v1.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Lfback4
sub w11,w11,#4
b Lf4
Lfback4:
sub x0,x0,#16
sub x1,x1,#16
Lf1:
cbz w11,Lequal
ldr w2,[x0],#4
ldr w3,[x1],#4
cmp w2,w3
b.ne Lfound_left
sub w11,w11,#1
b Lf1
Lfound_left:
sub x0,x0,#4
sub x12,x0,x8
lsr w12,w12,#2
add x0,x8,w10,uxtw #2
add x1,x9,w10,uxtw #2
sub w11,w10,w12
// Fast check for rightmost pixel (common on full-row changes).
ldr w2,[x0,#-4]
ldr w3,[x1,#-4]
cmp w2,w3
b.ne Lfound_right
sub x0,x0,#4
sub x1,x1,#4
sub w11,w11,#1
Lb16:
cmp w11,#16
b.lo Lb4
ldp q0,q1,[x0,#-32]
ldp q2,q3,[x1,#-32]
ldp q4,q5,[x0,#-64]
ldp q6,q7,[x1,#-64]
eor v0.16b,v0.16b,v2.16b
eor v1.16b,v1.16b,v3.16b
eor v4.16b,v4.16b,v6.16b
eor v5.16b,v5.16b,v7.16b
orr v0.16b,v0.16b,v1.16b
orr v4.16b,v4.16b,v5.16b
orr v0.16b,v0.16b,v4.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Lb4
sub x0,x0,#64
sub x1,x1,#64
sub w11,w11,#16
b Lb16
Lb4:
cmp w11,#4
b.lo Lb1
ldr q0,[x0,#-16]
ldr q1,[x1,#-16]
eor v0.16b,v0.16b,v1.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Lb1
sub x0,x0,#16
sub x1,x1,#16
sub w11,w11,#4
b Lb4
Lb1:
cbz w11,Lfound_right
ldr w2,[x0,#-4]
ldr w3,[x1,#-4]
cmp w2,w3
b.ne Lfound_right
sub x0,x0,#4
sub x1,x1,#4
sub w11,w11,#1
b Lb1
Lfound_right:
str w12,[x23]
add w22,w12,w11
ret
Lequal:
str wzr,[x23]
mov w22,#0
#else
// a b cells -- equal
ldp w1,w0,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
// Compare two cache lines per branch. Independent load pairs keep the
// reduction out of the load/use path on the Cortex-A53.
cmp w22,#32
b.lo Lblock
Lwide:
prfm pldl1strm,[x0,#256]
prfm pldl1strm,[x0,#320]
prfm pldl1strm,[x1,#256]
prfm pldl1strm,[x1,#320]
ldp q0,q1,[x0],#32
ldp q2,q3,[x1],#32
ldp q4,q5,[x0],#32
ldp q6,q7,[x1],#32
eor v0.16b,v0.16b,v2.16b
eor v1.16b,v1.16b,v3.16b
ldp q2,q3,[x0],#32
eor v4.16b,v4.16b,v6.16b
eor v5.16b,v5.16b,v7.16b
ldp q6,q7,[x1],#32
orr v0.16b,v0.16b,v1.16b
orr v4.16b,v4.16b,v5.16b
ldp q1,q5,[x0],#32
eor v2.16b,v2.16b,v6.16b
eor v3.16b,v3.16b,v7.16b
ldp q6,q7,[x1],#32
orr v0.16b,v0.16b,v4.16b
orr v2.16b,v2.16b,v3.16b
eor v1.16b,v1.16b,v6.16b
eor v5.16b,v5.16b,v7.16b
orr v0.16b,v0.16b,v2.16b
orr v1.16b,v1.16b,v5.16b
orr v0.16b,v0.16b,v1.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Ldifferent
sub w22,w22,#32
cmp w22,#32
b.hs Lwide
Lblock:
cmp w22,#4
b.lo Ltail
ldr q0,[x0],#16
ldr q1,[x1],#16
eor v0.16b,v0.16b,v1.16b
umaxp v0.4s,v0.4s,v0.4s
fmov x2,d0
cbnz x2,Ldifferent
sub w22,w22,#4
b Lblock
Ltail:
cbz w22,Lequal
ldr w2,[x0],#4
ldr w3,[x1],#4
cmp w2,w3
b.ne Ldifferent
sub w22,w22,#1
b Ltail
Ldifferent:
mov w22,#0
ret
Lequal:
mov w22,#-1
#endif
