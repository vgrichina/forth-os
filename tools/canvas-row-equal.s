// AArch64 source for K-ROW= in web/canvas64.fth.
// clang -arch arm64 -c tools/canvas-row-equal.s -o /tmp/rows.o
// otool -t /tmp/rows.o
// a b cells -- equal
.text
ldp w1,w0,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
// Compare two cache lines per branch. Independent load pairs keep the
// reduction out of the load/use path on the Cortex-A53.
cmp w22,#32
b.lo Lblock
Lwide:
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
umaxv b0,v0.16b
umov w2,v0.b[0]
cbnz w2,Ldifferent
sub w22,w22,#32
cmp w22,#32
b.hs Lwide
Lblock:
cmp w22,#4
b.lo Ltail
ldr q0,[x0],#16
ldr q1,[x1],#16
eor v0.16b,v0.16b,v1.16b
umaxv b0,v0.16b
umov w2,v0.b[0]
cbnz w2,Ldifferent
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
// Forth CODE appends RET.
