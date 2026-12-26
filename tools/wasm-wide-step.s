// WX-BURST ( code records values capacity locals controls max &fp &sp pc -- pc' )
// clang -arch arm64 -c tools/wasm-wide-step.s -o /tmp/wx.o && otool -t /tmp/wx.o
// Each record is 32 bytes, each value and control frame is 16 bytes.
// The caller validates initial stack depths. Leave the first unsupported
// instruction or trap untouched for WX-STEP. Bound work between watchdogs.
.text
ldp w0,w1,[x23],#8
ldp w2,w3,[x23],#8
ldp w4,w5,[x23],#8
ldp w6,w7,[x23],#8
ldr w8,[x23],#4
add x0,x20,x0
add x1,x20,x1
add x3,x20,x3
add x6,x20,x6
add x8,x20,x8
ldr w9,[x0]
ldr w10,[x1]
mov w11,#63
b Lcheck
Lnext:
add w22,w22,#1
Lcheck:
cbz w11,Lstop
sub w11,w11,#1
cmp w22,w7
b.hs Lstop
add x12,x8,x22,lsl #5
ldp w13,w14,[x12]
add x15,x6,x9,lsl #4
cmp w13,#32
b.eq Lget
cmp w13,#2
b.eq Lblock
cmp w13,#65
b.lo Lbasic
cmp w13,#68
b.ls Lconst
cmp w9,w4
b.ls Lstop
cmp w13,#167
b.eq Lnext
cmp w13,#173
b.eq Lextend
cmp w13,#172
b.eq Lsigned
cmp w13,#69
b.eq Leqz
sub w16,w9,w4
cmp w16,#2
b.lo Lstop
ldur w16,[x15,#-32]
ldur w17,[x15,#-16]
cmp w13,#106
add w14,w16,w17
b.eq Lbinary
cmp w13,#107
sub w14,w16,w17
b.eq Lbinary
cmp w13,#108
mul w14,w16,w17
b.eq Lbinary
cmp w13,#113
and w14,w16,w17
b.eq Lbinary
cmp w13,#114
orr w14,w16,w17
b.eq Lbinary
cmp w13,#115
eor w14,w16,w17
b.ne Lstop
Lbinary:
stur w14,[x15,#-32]
sub w9,w9,#1
b Lnext
Leqz:
ldur w16,[x15,#-16]
cmp w16,#0
cset w16,eq
stur w16,[x15,#-16]
b Lnext
Lextend:
ldur w16,[x15,#-16]
b Lwide
Lsigned:
ldursw x16,[x15,#-16]
Lwide:
stur x16,[x15,#-16]
b Lnext
Lget:
cmp w14,w4
b.hs Lstop
add x12,x6,x14,lsl #4
b Lpush
Lconst:
add x12,x12,#16
Lpush:
cmp w9,w5
b.hs Lstop
ldp x16,x17,[x12]
stp x16,x17,[x15]
add w9,w9,#1
b Lnext
Lbasic:
cmp w13,#1
b.eq Lnext
cmp w13,#3
b.eq Lblock
cmp w13,#12
b.eq Lbranch
cmp w13,#13
b.eq Lif
cmp w9,w4
b.ls Lstop
cmp w13,#26
b.eq Lpop
cmp w13,#33
b.eq Lset
cmp w13,#34
b.ne Lstop
Lset:
cmp w14,w4
b.hs Lstop
ldp x16,x17,[x15,#-16]
add x12,x6,x14,lsl #4
stp x16,x17,[x12]
cmp w13,#34
b.eq Lnext
Lpop:
sub w9,w9,#1
b Lnext
// Empty block and loop types use the current stack depth as their base.
Lblock:
cbnz w14,Lstop
cmp w10,w2
b.hs Lstop
ldr w16,[x12,#8]
add x15,x3,x10,lsl #4
stp w9,w16,[x15]
cmp w13,#3
add w17,w22,#1
csel w17,w17,wzr,eq
stp wzr,w17,[x15,#8]
add w10,w10,#1
b Lnext
Lif:
cmp w9,w4
b.ls Lstop
ldur w16,[x15,#-16]
cbz w16,Lpop
Lbranch:
// Only handle void targets below the implicit function frame.
sub w16,w10,w14
cmp w14,w10
b.hs Lstop
cmp w16,#1
b.ls Lstop
sub w16,w16,#1
add x12,x3,x16,lsl #4
ldr w17,[x12,#8]
cbnz w17,Lstop
ldp w14,w15,[x12]
cmp w14,w4
b.lo Lstop
cmp w13,#13
cset w17,eq
sub w17,w9,w17
cmp w14,w17
b.hi Lstop
ldr w17,[x12,#12]
mov w9,w14
cmp w17,#0
cinc w10,w16,ne
csel w22,w17,w15,ne
b Lcheck
Lstop:
str w9,[x0]
str w10,[x1]
