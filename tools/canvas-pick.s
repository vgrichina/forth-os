// AArch64 source for K-PICK and K-STRETCH-NN in web/canvas64.fth.
//   K-PICK:       clang -arch arm64 -x assembler-with-cpp -c tools/canvas-pick.s -o /tmp/pick.o
//   K-STRETCH-NN: clang -arch arm64 -x assembler-with-cpp -DCANVAS_STRETCH -c tools/canvas-pick.s -o /tmp/stretch.o
// Read the words with otool -t. Forth CODE appends the final RET.
.text
#if defined(CANVAS_STRETCH)
// ( box -- handled? ) opaque axis-aligned nearest-neighbor whole-rect stretch.
// box: [0]=dst, [4]=dst_stride, [8]=w, [12]=h, [16]=y0, [20]=~d, [24]=~f,
//      [28]=x_16_16, [32]=dx_16_16, [36]=src, [40]=src_stride,
//      [44]=x0, [48]=y0_src, [52]=x1, [56]=y1
add x0,x20,w22,uxtw
ldp w1,w2,[x0]                  // dst_off, dst_stride
ldp w3,w4,[x0,#8]               // w, h
ldr w5,[x0,#16]                 // y0 (int)
ldp s0,s1,[x0,#20]              // ~d, ~f
ldp w6,w7,[x0,#28]              // x_16_16, dx_16_16
ldp w8,w9,[x0,#36]              // src_off, src_stride
ldp w10,w11,[x0,#44]            // x0, y0_src
ldp w12,w13,[x0,#52]            // x1, y1
cbz w3,Ls_ok
cbz w4,Ls_ok
// Verify first and last horizontal samples are strictly in-bounds [0, x1-x0+1).
sub w12,w12,w10                 // max_x = x1 - x0
tbnz w12,#31,Ls_fail
sub w13,w13,w11                 // max_y = y1 - y0_src
tbnz w13,#31,Ls_fail
sbfiz x14,x10,#16,#32           // x0 << 16
sxtw x15,w6
sub x15,x15,x14                 // x_rel = x_16_16 - (x0 << 16)
add w14,w12,#1
lsl x14,x14,#16                 // (max_x + 1) << 16
cmp x15,x14
b.hs Ls_fail
sub w16,w3,#1
smaddl x16,w16,w7,x15           // x_last = x_rel + (w - 1) * dx
cmp x16,x14
b.hs Ls_fail
// All horizontal pixels in-bounds! Save callee-saved regs in FP regs.
fmov d20,x19
fmov d21,x26
fmov d22,x28
add x1,x20,w1,uxtw              // cur_dst
add x8,x20,w8,uxtw              // src base
fmov s2,#0.5
mov w14,#0x47800000
fmov s3,w14                     // 65536.0f
mov w19,#-1                     // last_sy = -1 (impossible since clamped sy >= 0)
mov x26,x1                      // last_dst
Ls_row:
scvtf s4,w5
fadd s4,s4,s2                   // y + 0.5
fmul s4,s4,s0                   // d * (y + 0.5)
fadd s4,s4,s1                   // + f
fmul s4,s4,s3                   // * 65536.0
fcvtms w14,s4
asr w14,w14,#16
sub w14,w14,w11                 // sy - y0_src
cmp w14,#0
csel w14,w14,wzr,ge
cmp w14,w13
csel w14,w14,w13,le             // clamped sy in [0, max_y]
cmp w14,w19
b.ne Ls_scale
// Repeat previous destination row (L1-hot!) via 128-byte NEON copy + zero-loop tail.
mov x10,x26
mov x12,x1
subs w16,w3,#32
b.lt Ls_cp_tail
Ls_cp32:
ldp q16,q17,[x10]
ldp q18,q19,[x10,#32]
stp q16,q17,[x12]
stp q18,q19,[x12,#32]
ldp q24,q25,[x10,#64]
ldp q26,q27,[x10,#96]
add x10,x10,#128
stp q24,q25,[x12,#64]
stp q26,q27,[x12,#96]
add x12,x12,#128
subs w16,w16,#32
b.ge Ls_cp32
Ls_cp_tail:
adds w16,w16,#32
tbz w16,#4,Ls_cp_s8
ldp q16,q17,[x10]
ldp q18,q19,[x10,#32]
add x10,x10,#64
stp q16,q17,[x12]
stp q18,q19,[x12,#32]
add x12,x12,#64
Ls_cp_s8:
tbz w16,#3,Ls_cp_s4
ldp q16,q17,[x10],#32
stp q16,q17,[x12],#32
Ls_cp_s4:
tbz w16,#2,Ls_cp_s2
ldr q16,[x10],#16
str q16,[x12],#16
Ls_cp_s2:
tbz w16,#1,Ls_cp_s1
ldr x17,[x10],#8
str x17,[x12],#8
Ls_cp_s1:
tbz w16,#0,Ls_next
ldr w17,[x10]
str w17,[x12]
b Ls_next
Ls_scale:
mov w19,w14
mov x26,x1
umaddl x10,w14,w9,x8            // src_row = src + sy * src_stride
mov x12,x1                      // dst cursor
mov w14,w15                     // x_cur = x_rel
mov w16,w3                      // count = w
cmp w7,#1
b.lt Ls_sc_gen
cmp w7,#0x4000
b.hi Ls_sc_gen
// >= 4x upscale fast path (e.g. 256->1080 = 4.22x):
// Post-increment source pointer + fractional accumulator (frac < dx guarantees >= 4 dst pixels per src pixel!).
lsr w0,w14,#16
add x10,x10,x0,lsl #2
and w14,w14,#0xffff
cmp w14,w7
b.lo Ls_4x_chk
ldr w6,[x10],#4
Ls_4x_lead:
str w6,[x12],#4
add w14,w14,w7
subs w16,w16,#1
b.eq Ls_next
tbz w14,#16,Ls_4x_lead
sub w14,w14,#16,lsl #12
Ls_4x_chk:
lsl w17,w7,#2                   // 4 * dx
cmp w16,#5
b.lo Ls_4x_tail_start
Ls_4x_main:
ldr w6,[x10],#4
orr x6,x6,x6,lsl #32
stp x6,x6,[x12],#16
add w14,w14,w17
sub w16,w16,#4
tbnz w14,#16,Ls_4x_next
Ls_4x_extra:
str w6,[x12],#4
add w14,w14,w7
subs w16,w16,#1
b.eq Ls_next
tbz w14,#16,Ls_4x_extra
Ls_4x_next:
sub w14,w14,#16,lsl #12
cmp w16,#5
b.hs Ls_4x_main
Ls_4x_tail_start:
cbz w16,Ls_next
ldr w6,[x10],#4
Ls_4x_tail:
str w6,[x12],#4
add w14,w14,w7
subs w16,w16,#1
b.eq Ls_next
tbz w14,#16,Ls_4x_tail
sub w14,w14,#16,lsl #12
ldr w6,[x10],#4
b Ls_4x_tail
Ls_sc_gen:
subs w16,w16,#4
b.lt Ls_sc4_fix
add w17,w14,w7                  // x_cur + dx
Ls_sc4:
lsr w0,w14,#16
add w14,w14,w7,lsl #1
lsr w6,w17,#16
add w17,w17,w7,lsl #1
ldr w0,[x10,x0,lsl #2]
lsr w28,w14,#16
ldr w6,[x10,x6,lsl #2]
add w14,w14,w7,lsl #1
stp w0,w6,[x12]
lsr w6,w17,#16
add w17,w17,w7,lsl #1
ldr w28,[x10,x28,lsl #2]
subs w16,w16,#4
ldr w6,[x10,x6,lsl #2]
stp w28,w6,[x12,#8]
add x12,x12,#16
b.ge Ls_sc4
Ls_sc4_fix:
adds w16,w16,#4
cbz w16,Ls_next
Ls_sc1:
lsr w0,w14,#16
add w14,w14,w7
ldr w0,[x10,x0,lsl #2]
str w0,[x12],#4
subs w16,w16,#1
b.ne Ls_sc1
Ls_next:
add w5,w5,#1
add x1,x1,w2,uxtw
subs w4,w4,#1
b.ne Ls_row
fmov x19,d20
fmov x26,d21
fmov x28,d22
Ls_ok:
mov w22,#-1
b Ls_done
Ls_fail:
mov w22,#0
Ls_done:
#else
// ( to n block -- ) from a picture, see canvaspl.fth.
// 5: clamp or wrap w2 (x); 6: clamp or wrap w3 (y).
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
// x3 holds the constant source row pointer. w7 == 0 here (restored on exit).
// For >= 4x upscaling (0 < dx <= 0x4000, e.g. 256->1080), expand each source
// pixel once and store 4 identical pixels per stp.
cmp w6,#1
b.lt 45f
cmp w6,#0x4000
b.hi 45f
add w7,w6,w6,lsl #1
41:
lsr w15,w2,#16
ldr w16,[x3,x15,lsl #2]
orr x26,x16,x16,lsl #32
add w28,w15,#1
lsl w28,w28,#16
42:
add w15,w2,w7
cmp w19,#4
ccmp w15,w28,#2,hs
b.hs 43f
stp x26,x26,[x0],#16
add w2,w15,w6
subs w19,w19,#4
b.eq 44f
cmp w2,w28
b.lo 42b
b 41b
43:
str w16,[x0],#4
add w2,w2,w6
subs w19,w19,#1
b.eq 44f
cmp w2,w28
b.lo 43b
b 41b
44:
mov w7,#0
b 35f
// General horizontal nearest-neighbor: 2-accumulator 4x-unrolled loop.
45:
subs w19,w19,#4
b.lt 29f
add w7,w2,w6
28:
lsr w15,w2,#16
add w2,w2,w6,lsl #1
lsr w16,w7,#16
add w7,w7,w6,lsl #1
ldr w15,[x3,x15,lsl #2]
lsr w26,w2,#16
ldr w16,[x3,x16,lsl #2]
add w2,w2,w6,lsl #1
lsr w28,w7,#16
add w7,w7,w6,lsl #1
ldr w26,[x3,x26,lsl #2]
subs w19,w19,#4
ldr w28,[x3,x28,lsl #2]
stp w15,w16,[x0]
stp w26,w28,[x0,#8]
add x0,x0,#16
b.ge 28b
mov w7,#0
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
#endif
