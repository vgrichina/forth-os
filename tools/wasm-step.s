// WM-BURST ( program cells frame memory bytes globals count pc -- pc' )
// clang -arch arm64 -c tools/wasm-step.s -o /tmp/wm.o && otool -t /tmp/wm.o
// x20 is Forth's origin. w22 holds the PC in cells. The caller has checked
// the 256-slot frame. Leave unsupported operations and traps at their PC.
.text
ldp w0,w1,[x23],#8
ldp w2,w3,[x23],#8
ldp w4,w5,[x23],#8
ldr w6,[x23],#4
add x1,x20,x1
add x3,x20,x3
add x4,x20,x4
add x6,x20,x6
mov w7,#31
b Lcheck
Lwrite:
str w15,[x4,x10,lsl #2]
Lnext:
add w22,w22,#2
Lcheck:
cbz w7,Lstop
sub w7,w7,#1
cmp w22,w5
b.hs Lstop
sub w8,w5,w22
cmp w8,#2
b.lo Lstop
add x8,x6,x22,lsl #2
ldp w8,w9,[x8]
ubfx w10,w8,#8,#8
ubfx w11,w8,#16,#8
lsr w12,w8,#24
and w8,w8,#255
ldr w13,[x4,x11,lsl #2]
ldr w14,[x4,x12,lsl #2]
cmp w8,#32
mov w15,w13
b.eq Lwrite
cmp w8,#65
mov w15,w9
b.eq Lwrite
cmp w8,#35
b.eq Lget
cmp w8,#36
b.eq Lset
cmp w8,#1
b.eq Lnext
cmp w8,#4
b.eq Lfalse
cmp w8,#13
b.eq Ltrue
cmp w8,#12
b.eq Ljump
cmp w8,#27
b.eq Lselect
cmp w8,#69
b.eq Lzero
cmp w8,#40
b.lo Lstop
cmp w8,#59
b.ls Lmem
cmp w8,#106
add w15,w13,w14
b.eq Lwrite
cmp w8,#107
sub w15,w13,w14
b.eq Lwrite
cmp w8,#113
and w15,w13,w14
b.eq Lwrite
cmp w8,#114
orr w15,w13,w14
b.eq Lwrite
cmp w8,#115
eor w15,w13,w14
b.eq Lwrite
cmp w8,#116
lsl w15,w13,w14
b.eq Lwrite
cmp w8,#117
asr w15,w13,w14
b.eq Lwrite
cmp w8,#118
lsr w15,w13,w14
b.eq Lwrite
cmp w8,#108
mul w15,w13,w14
b.eq Lwrite
cmp w8,#70
b.ne 1f
cmp w13,w14
cset w15,eq
b Lwrite
1:
cmp w8,#71
b.ne 1f
cmp w13,w14
cset w15,ne
b Lwrite
1:
cmp w8,#72
b.ne 1f
cmp w13,w14
cset w15,lt
b Lwrite
1:
cmp w8,#73
b.ne 1f
cmp w13,w14
cset w15,lo
b Lwrite
1:
cmp w8,#74
b.ne 1f
cmp w13,w14
cset w15,gt
b Lwrite
1:
cmp w8,#75
b.ne 1f
cmp w13,w14
cset w15,hi
b Lwrite
1:
cmp w8,#76
b.ne 1f
cmp w13,w14
cset w15,le
b Lwrite
1:
cmp w8,#77
b.ne 1f
cmp w13,w14
cset w15,ls
b Lwrite
1:
cmp w8,#78
b.ne 1f
cmp w13,w14
cset w15,ge
b Lwrite
1:
cmp w8,#79
b.ne 1f
cmp w13,w14
cset w15,hs
b Lwrite
1:
b Lstop
Lzero:
cmp w14,#0
cset w15,eq
b Lwrite
Lget:
cmp w9,w0
b.hs Lstop
ldr w15,[x1,x9,lsl #2]
b Lwrite
Lset:
cmp w9,w0
b.hs Lstop
str w14,[x1,x9,lsl #2]
b Lnext
Lselect:
cbnz w14,Lnext
mov w15,w13
b Lwrite
Lfalse:
cbnz w14,Lnext
b Ljump
Ltrue:
cbz w14,Lnext
Ljump:
mov w22,w9
b Lcheck
Lmem:
// Load from x or store y at x. Form the sum without wrapping at 32 bits.
mov w15,w13
add x15,x15,x9
cmp x15,x2
b.hs Lstop
sub w16,w2,w15
add x15,x3,x15
cmp w8,#45
b.eq Lbyte
cmp w8,#44
b.eq Lsbyte
cmp w8,#58
b.eq Lstorebyte
cmp w16,#2
b.lo Lstop
cmp w8,#47
b.eq Lhalf
cmp w8,#46
b.eq Lshalf
cmp w8,#59
b.eq Lstorehalf
cmp w16,#4
b.lo Lstop
cmp w8,#40
b.eq Lword
cmp w8,#54
b.ne Lstop
str w14,[x15]
b Lnext
Lstorebyte:
strb w14,[x15]
b Lnext
Lstorehalf:
strh w14,[x15]
b Lnext
Lbyte:
ldrb w15,[x15]
b Lwrite
Lsbyte:
ldrsb w15,[x15]
b Lwrite
Lhalf:
ldrh w15,[x15]
b Lwrite
Lshalf:
ldrsh w15,[x15]
b Lwrite
Lword:
ldr w15,[x15]
b Lwrite
Lstop:
