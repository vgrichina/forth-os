// WX-BURST-MEM ( code records values capacity locals controls max &fp &sp context pc -- pc' )
// context: memory base/bytes, wide globals base/count, narrow globals base/count.
// A zero context leaves memory and globals to the ordinary dispatcher.
// clang -arch arm64 -c tools/wasm-wide-step.s -o /tmp/wx.o && otool -t /tmp/wx.o
// Each record is 32 bytes, each value and control frame is 16 bytes.
// The caller validates initial stack depths. Leave the first unsupported
// instruction or trap untouched for WX-STEP. Bound work between watchdogs.
.text
stp x18,x19,[x24,#-16]!
ldr w19,[x23],#4
cbz w19, Lno_context
add x19,x20,x19
Lno_context:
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
cmp w13,#40
b.lo Lbasic
cmp w13,#62
b.ls Lmemory
cmp w13,#63
b.eq Lmemsize
cmp w13,#65
b.lo Lstop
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
b.eq Leqz32
cmp w13,#80
b.eq Leqz64
cmp w13,#103
b.lo Lrelations
cmp w13,#105
b.ls Lcount32
cmp w13,#120
b.ls Lbinary32_dispatch
cmp w13,#123
b.ls Lcount64
cmp w13,#138
b.ls Lbinary64_dispatch
cmp w13,#192
b.eq Lextend8
cmp w13,#193
b.eq Lextend16
cmp w13,#194
b.eq Lwide8
cmp w13,#195
b.eq Lwide16
cmp w13,#196
b.eq Lsigned
b Lstop
Lrelations:
sub w18,w9,w4
cmp w18,#2
b.lo Lstop
cmp w13,#79
b.hi Lrelation64
sub w14,w13,#70
adr x12,Lrelation_ops
add x12,x12,w14,uxtw #3
ldur w16,[x15,#-32]
ldur w17,[x15,#-16]
cmp w16,w17
br x12
Lrelation64:
cmp w13,#81
b.lo Lstop
cmp w13,#90
b.hi Lstop
sub w14,w13,#81
adr x12,Lrelation_ops
add x12,x12,w14,uxtw #3
ldur x16,[x15,#-32]
ldur x17,[x15,#-16]
cmp x16,x17
br x12
Lrelation_ops:
cset w14,eq
b Lbinary32
cset w14,ne
b Lbinary32
cset w14,lt
b Lbinary32
cset w14,lo
b Lbinary32
cset w14,gt
b Lbinary32
cset w14,hi
b Lbinary32
cset w14,le
b Lbinary32
cset w14,ls
b Lbinary32
cset w14,ge
b Lbinary32
cset w14,hs
b Lbinary32

Lcount32:
ldur w16,[x15,#-16]
cmp w13,#103
b.eq Lclz32
cmp w13,#104
b.eq Lctz32
b Lpopcount
Lcount64:
ldur x16,[x15,#-16]
cmp w13,#121
b.eq Lclz64
cmp w13,#122
b.eq Lctz64
Lpopcount:
fmov d0,x16
cnt v0.8b,v0.8b
addv b0,v0.8b
umov w16,v0.b[0]
cmp w13,#105
b.eq Lunary32
b Lwide
Lctz32:
rbit w16,w16
Lclz32:
clz w16,w16
b Lunary32
Lctz64:
rbit x16,x16
Lclz64:
clz x16,x16
b Lwide
Lbinary32_dispatch:
sub w18,w9,w4
cmp w18,#2
b.lo Lstop
ldur w16,[x15,#-32]
ldur w17,[x15,#-16]
sub w14,w13,#106
adr x12,Lbinary32_ops
add x12,x12,w14,uxtw #2
br x12
Lbinary32_ops:
b Ladd32
b Lsub32
b Lmul32
b Ldivs32
b Ldivu32
b Lrems32
b Lremu32
b Land32
b Lorr32
b Leor32
b Llslv32
b Lasrv32
b Llsrv32
b Lrotl32
b Lrorv32

Lbinary64_dispatch:
sub w18,w9,w4
cmp w18,#2
b.lo Lstop
ldur x16,[x15,#-32]
ldur x17,[x15,#-16]
sub w14,w13,#124
adr x12,Lbinary64_ops
add x12,x12,w14,uxtw #2
br x12
Lbinary64_ops:
b Ladd64
b Lsub64
b Lmul64
b Ldivs64
b Ldivu64
b Lrems64
b Lremu64
b Land64
b Lorr64
b Leor64
b Llslv64
b Lasrv64
b Llsrv64
b Lrotl64
b Lrorv64
.macro integer_ops bits, reg, minimum
Ladd\bits\():
add \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lsub\bits\():
sub \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lmul\bits\():
mul \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Land\bits\():
and \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lorr\bits\():
orr \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Leor\bits\():
eor \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Llslv\bits\():
lslv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lasrv\bits\():
asrv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Llsrv\bits\():
lsrv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lrotl\bits\():
neg \reg\()17,\reg\()17
Lrorv\bits\():
rorv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Ldivs\bits\():
cbz \reg\()17,Lstop
cmn \reg\()17,#1
b.ne Lsdiv\bits
mov \reg\()18,#\minimum
cmp \reg\()16,\reg\()18
b.eq Lstop
Lsdiv\bits\():
sdiv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Ldivu\bits\():
cbz \reg\()17,Lstop
udiv \reg\()14,\reg\()16,\reg\()17
b Lbinary\bits
Lrems\bits\():
cbz \reg\()17,Lstop
sdiv \reg\()14,\reg\()16,\reg\()17
b Lrem\bits
Lremu\bits\():
cbz \reg\()17,Lstop
udiv \reg\()14,\reg\()16,\reg\()17
Lrem\bits\():
msub \reg\()14,\reg\()14,\reg\()17,\reg\()16
b Lbinary\bits
.endm
integer_ops 32, w, 0x80000000
integer_ops 64, x, 0x8000000000000000

Lbinary32:
stur w14,[x15,#-32]
b Lpop
Lbinary64:
stur x14,[x15,#-32]
b Lpop
Leqz32:
ldur w16,[x15,#-16]
b Leqz64_value
Leqz64:
ldur x16,[x15,#-16]
Leqz64_value:
cmp x16,#0
cset w16,eq
b Lunary32
Lextend8:
ldursb w16,[x15,#-16]
b Lunary32
Lextend16:
ldursh w16,[x15,#-16]
Lunary32:
stur w16,[x15,#-16]
b Lnext
Lwide8:
ldursb x16,[x15,#-16]
b Lwide
Lwide16:
ldursh x16,[x15,#-16]
b Lwide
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
cmp w13,#2
b.eq Lblock
cmp w13,#3
b.eq Lblock
cmp w13,#4
b.eq Lif_enter
cmp w13,#5
b.eq Lend
cmp w13,#11
b.eq Lend
cmp w13,#35
b.eq Lglobal
cmp w13,#36
b.eq Lglobal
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
Lif_enter:
cbnz w14,Lstop
cmp w9,w4
b.ls Lstop
cmp w10,w2
b.hs Lstop
ldr w16,[x12,#8]
ldur w17,[x15,#-16]
cbnz w17,Lif_taken
ldr w18,[x12,#12]
cmp w18,w7
b.hs Lstop
sub w22,w18,#1
Lif_taken:
sub w9,w9,#1
b Lframe
Lblock:
cbnz w14,Lstop
cmp w10,w2
b.hs Lstop
ldr w16,[x12,#8]
Lframe:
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
cmp w17,#0
csel w18,w17,w15,ne
cmp w18,w7
b.hs Lstop
mov w9,w14
cmp w17,#0
cinc w10,w16,ne
mov w22,w18
b Lcheck
Lend:
// An implicit function frame, typed blocks and nonlocal exits stay in Forth.
cmp w10,#1
b.ls Lstop
sub w16,w10,#1
add x12,x3,x16,lsl #4
ldr w17,[x12,#8]
cbnz w17,Lstop
ldp w14,w17,[x12]
cmp w14,w4
b.lo Lstop
cmp w14,w9
b.hi Lstop
cmp w17,w7
b.hs Lstop
mov w10,w16
mov w9,w14
mov w22,w17
b Lcheck

Lglobal:
cbz x19,Lstop
ldr w16,[x12,#8]
cbnz w16,Lglobal32
ldp w16,w17,[x19,#8]
cmp w14,w17
b.hs Lstop
add x12,x20,x16
add x12,x12,x14,lsl #4
cmp w13,#35
b.eq Lpush
cmp w9,w4
b.ls Lstop
ldp x16,x17,[x15,#-16]
stp x16,x17,[x12]
b Lpop
Lglobal32:
ldp w16,w17,[x19,#16]
cmp w14,w17
b.hs Lstop
add x12,x20,x16
add x12,x12,x14,lsl #2
cmp w13,#35
b.ne Lglobal32_set
cmp w9,w5
b.hs Lstop
ldr w16,[x12]
str w16,[x15]
add w9,w9,#1
b Lnext
Lglobal32_set:
cmp w9,w4
b.ls Lstop
ldur w16,[x15,#-16]
str w16,[x12]
b Lpop
Lmemsize:
cbz x19,Lstop
cmp w9,w5
b.hs Lstop
ldr w16,[x19,#4]
lsr w16,w16,#16
str w16,[x15]
add w9,w9,#1
b Lnext
Lmemory:
cbz x19,Lstop
sub w18,w9,w4
cmp w13,#54
b.hs Lstore_address
cbz w18,Lstop
ldur w16,[x15,#-16]
b Lchecked_address
Lstore_address:
cmp w18,#2
b.lo Lstop
ldur w16,[x15,#-32]
Lchecked_address:
// Do the complete bounds check in 64 bits, without wrapping at 2^32.
sub w18,w13,#40
adr x12,Lmemory_widths
ldrb w17,[x12,w18,uxtw]
add x16,x16,x14
add x17,x16,x17
ldr w14,[x19,#4]
cmp x17,x14
b.hi Lstop
ldr w14,[x19]
add x16,x16,x14
add x16,x20,x16
adr x12,Lmemory_ops
add x12,x12,w18,uxtw #2
br x12
.p2align 2
Lmemory_widths:
.byte 4,8,4,8,1,1,2,2,1,1,2,2,4,4,4,8,4,8,1,2,1,2,4
.p2align 2
Lmemory_ops:
b Lload32
b Lload64
b Lload32
b Lload64
b Lload8s
b Lload8
b Lload16s
b Lload16
b Lload8s
b Lload8
b Lload16s
b Lload16
b Lload32s
b Lload32
b Lstore32
b Lstore64
b Lstore32
b Lstore64
b Lstore8
b Lstore16
b Lstore8
b Lstore16
b Lstore32

Lload8s:
ldrsb x17,[x16]
b Lmem_signed
Lload16s:
ldrsh x17,[x16]
b Lmem_signed
Lload32s:
ldrsw x17,[x16]
Lmem_signed:
asr x18,x17,#63
stp x17,x18,[x15,#-16]
b Lnext
Lload8:
ldrb w17,[x16]
b Lmem_loaded
Lload16:
ldrh w17,[x16]
b Lmem_loaded
Lload32:
ldr w17,[x16]
b Lmem_loaded
Lload64:
ldr x17,[x16]
Lmem_loaded:
stp x17,xzr,[x15,#-16]
b Lnext
Lstore8:
ldur w17,[x15,#-16]
strb w17,[x16]
b Lstore_done
Lstore16:
ldur w17,[x15,#-16]
strh w17,[x16]
b Lstore_done
Lstore32:
ldur w17,[x15,#-16]
str w17,[x16]
b Lstore_done
Lstore64:
ldur x17,[x15,#-16]
str x17,[x16]
Lstore_done:
sub w9,w9,#2
b Lnext
Lstop:
str w9,[x0]
str w10,[x1]
ldp x18,x19,[x24],#16
