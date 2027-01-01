// Source for AArch64 paint words in web/paint64.fth:
//   SMOOTH-FAST-V: clang -arch arm64 -x assembler-with-cpp -DPAINT_SMOOTH -c tools/canvas-paint.s -o /tmp/smooth.o
//   NEAREST-FAST:  clang -arch arm64 -x assembler-with-cpp -DPAINT_NEAREST -c tools/canvas-paint.s -o /tmp/nearest.o
//   G-ROW-FAST:    clang -arch arm64 -x assembler-with-cpp -DPAINT_GRADIENT -c tools/canvas-paint.s -o /tmp/grad.o
//   ROW-BACK-FAST: clang -arch arm64 -x assembler-with-cpp -DPAINT_ROWBACK -c tools/canvas-paint.s -o /tmp/rowback.o
// Read the words with otool -t. The final RET is supplied by Forth CODE.
.text
#if defined(PAINT_SMOOTH)
// SMOOTH-FAST-V ( vrow args -- )
// Two-pass NEON bilinear row sampler, bit-exact with BETWEEN2 + OVER!.
// Pass 1 vertically blends the active source span [sx_min..sx_max] (<=1023 px)
// 4 pixels/iter into vrow (4 KiB) while accumulating exact all-opaque (v22)
// and any-alpha (v23) masks.
// Pass 2 horizontally blends 4 destination pixels/iter from L1-hot vrow:
// opaque rows store directly; all-transparent rows exit immediately;
// translucent rows run branchless 4-pixel NEON OVER!.
// args: [0]=to, [4]=row1, [8]=row2, [12]=dy (0..255), [16]=first_x (16.16),
//       [20]=last_x (int), [24]=x (16.16), [28]=dx (16.16), [32]=count
add x0,x20,w22,uxtw
ldp w17,w22,[x23],#8            // w17 = vrow offset, w22 = next TOS
ldp w1,w2,[x0]
ldp w3,w4,[x0,#8]
ldp w5,w6,[x0,#16]
ldp w7,w8,[x0,#24]
ldr w9,[x0,#32]
cbz w9,Ls_done
add x1,x20,w1,uxtw              // dst
add x2,x20,w2,uxtw              // row1
add x3,x20,w3,uxtw              // row2
add x17,x20,w17,uxtw            // vrow scratch (4 KiB = 1024 px)
dup v6.16b,w4                   // dy (8-bit for shll/umlsl/umlal)
dup v26.8h,w4                   // dy (16-bit for fallback/lead)
mov w13,#256
sub w13,w13,w4
dup v7.8h,w13                   // 256 - dy (16-bit for fallback/lead)
mov w16,#0xff000000             // opaque alpha threshold
cmp w8,#1
b.lt Ls_slow                    // non-positive step fallback

// Handle leading pixels clamped to first_x (at most a few pixels at left edge).
Ls_lead:
sub w10,w7,#8,lsl #12
cmp w10,w5
b.ge Ls_check_span
ubfx w11,w5,#8,#8
lsr w10,w5,#16
add w12,w10,#1
cmp w12,w6
csel w12,w12,w6,le
ldr s0,[x2,w10,uxtw #2]
ldr s1,[x3,w10,uxtw #2]
ldr s2,[x2,w12,uxtw #2]
ldr s3,[x3,w12,uxtw #2]
ushll v0.8h,v0.8b,#0
ushll v1.8h,v1.8b,#0
ushll v2.8h,v2.8b,#0
ushll v3.8h,v3.8b,#0
mul v0.4h,v0.4h,v7.4h
mla v0.4h,v1.4h,v26.4h
mul v2.4h,v2.4h,v7.4h
mla v2.4h,v3.4h,v26.4h
ushr v0.4h,v0.4h,#8
ushr v2.4h,v2.4h,#8
dup v4.4h,w11
mov w13,#256
sub w13,w13,w11
dup v5.4h,w13
mul v0.4h,v0.4h,v5.4h
mla v0.4h,v2.4h,v4.4h
shrn v0.8b,v0.8h,#8
umov w13,v0.b[3]
cbz w13,Ls_lead_next
cmp w13,#255
b.eq Ls_lead_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x1]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
fmov w13,s0
add w13,w13,w14
orr w13,w13,w16
str w13,[x1]
b Ls_lead_next
Ls_lead_store:
str s0,[x1]
Ls_lead_next:
add x1,x1,#4
add w7,w7,w8
subs w9,w9,#1
b.ne Ls_lead
b Ls_done

// Verify remaining unclamped span fits in vrow (<= 1023 source pixels) and <= last_x.
Ls_check_span:
sub w11,w9,#1
umaddl x12,w11,w8,x10
lsr x13,x12,#32
cbnz x13,Ls_slow
lsr w11,w10,#16                 // sx_min
lsr w12,w12,#16                 // sx_end
cmp w12,w6
b.gt Ls_slow
add w12,w12,#1
cmp w12,w6
csel w12,w12,w6,le              // sx_max = min(sx_end + 1, last_x)
sub w13,w12,w11
add w13,w13,#1                  // span_len = sx_max - sx_min + 1
cmp w13,#1023
b.hi Ls_slow

// Committed to 2-pass path! w7 = x_cur (= w10), w11 = sx_min, w13 = span_len.
mov w7,w10
add x14,x2,w11,uxtw #2          // src1 = row1 + sx_min * 4
add x15,x3,w11,uxtw #2          // src2 = row2 + sx_min * 4
mov x10,x17                     // out cursor = vrow
movi v22.16b,#0xff              // opacity AND accumulator
movi v23.16b,#0                 // any-alpha OR accumulator

// Pass 1: vertically blend span_len source pixels into vrow (4 px/iter).
cbz w4,Lv_copy
cmp x2,x3
b.eq Lv_copy

subs w13,w13,#4
b.lt Lv_tail_fix
Lv_loop4:
ldr q0,[x14],#16
ldr q1,[x15],#16
shll v2.8h,v0.8b,#8
shll2 v4.8h,v0.16b,#8
umlsl v2.8h,v0.8b,v6.8b
umlsl2 v4.8h,v0.16b,v6.16b
umlal v2.8h,v1.8b,v6.8b
umlal2 v4.8h,v1.16b,v6.16b
shrn v0.8b,v2.8h,#8
shrn2 v0.16b,v4.8h,#8
and v22.16b,v22.16b,v0.16b
orr v23.16b,v23.16b,v0.16b
str q0,[x10],#16
subs w13,w13,#4
b.ge Lv_loop4
Lv_tail_fix:
adds w13,w13,#4
b.eq Lv_done
Lv_tail1:
ldr s0,[x14],#4
ldr s1,[x15],#4
shll v2.8h,v0.8b,#8
umlsl v2.8h,v0.8b,v6.8b
umlal v2.8h,v1.8b,v6.8b
shrn v0.8b,v2.8h,#8
dup v1.4s,v0.s[0]
and v22.16b,v22.16b,v1.16b
orr v23.16b,v23.16b,v1.16b
str s0,[x10],#4
subs w13,w13,#1
b.ne Lv_tail1
b Lv_done

// Fast Pass 1 when dy == 0 or row1 == row2: copy + opacity/transparent check (8 px/iter).
Lv_copy:
subs w13,w13,#8
b.lt Lv_cp4_fix
Lv_cp8:
ldp q0,q1,[x14],#32
and v2.16b,v0.16b,v1.16b
orr v3.16b,v0.16b,v1.16b
and v22.16b,v22.16b,v2.16b
orr v23.16b,v23.16b,v3.16b
stp q0,q1,[x10],#32
subs w13,w13,#8
b.ge Lv_cp8
Lv_cp4_fix:
adds w13,w13,#8
cmp w13,#4
b.lo Lv_cp1
ldr q0,[x14],#16
and v22.16b,v22.16b,v0.16b
orr v23.16b,v23.16b,v0.16b
str q0,[x10],#16
sub w13,w13,#4
Lv_cp1:
cbz w13,Lv_done
Lv_cp1_loop:
ldr s0,[x14],#4
dup v1.4s,v0.s[0]
and v22.16b,v22.16b,v1.16b
orr v23.16b,v23.16b,v1.16b
str s0,[x10],#4
subs w13,w13,#1
b.ne Lv_cp1_loop

Lv_done:
// Duplicate final pixel so [sx, sx+1] never needs right-edge clamping!
ldr w0,[x10,#-4]
str w0,[x10]
// Shift vrow base so vrow_base[sx] == vrow[sx - sx_min].
sub x4,x17,w11,uxtw #2
// Prepare horizontal blend constants.
mov w14,#256
dup v19.8h,w14                  // [256 x 8]
// Check exact opacity across all blended source pixels.
uminv s22,v22.4s
fmov w0,s22
cmp w0,w16
b.lo Lh_alpha_check

// Pass 2 (OPAQUE): 4 pixels/iter branchless NEON horizontal bilinear (shll/umlsl/umlal)!
subs w9,w9,#4
b.lt Lh_tail_fix
mov w14,#0x04040404
fmov d20,xzr
ins v20.s[1],w14                // [0,0,0,0, 4,4,4,4]
movi v22.8b,#8
add v21.8b,v20.8b,v22.8b        // [8,8,8,8, 12,12,12,12]
movi v24.4s,#0
ins v24.s[1],w8
lsl w14,w8,#1
ins v24.s[2],w14
add w14,w14,w8
ins v24.s[3],w14                // v24 = [0, dx, 2*dx, 3*dx]
dup v28.4s,w7
add v28.4s,v28.4s,v24.4s        // v28 = [x0, x1, x2, x3]
lsl w14,w8,#2
dup v29.4s,w14                  // v29 = [4*dx x 4]
add w15,w7,w8                   // second GPR accumulator = x + dx

Lh_loop4:
lsr w10,w7,#16
add w7,w7,w8,lsl #1
lsr w11,w15,#16
add w15,w15,w8,lsl #1
add x10,x4,w10,uxtw #2
add x11,x4,w11,uxtw #2
ldr d0,[x10]                    // [L0, R0]
lsr w12,w7,#16
ldr d1,[x11]                    // [L1, R1]
add w7,w7,w8,lsl #1
lsr w13,w15,#16
add w15,w15,w8,lsl #1
add x12,x4,w12,uxtw #2
add x13,x4,w13,uxtw #2
ldr d2,[x12]                    // [L2, R2]
ushr v30.4s,v28.4s,#8
ldr d3,[x13]                    // [L3, R3]
add v28.4s,v28.4s,v29.4s
trn1 v16.2s,v0.2s,v1.2s         // d16 = [L0, L1] (8 bytes)
trn2 v17.2s,v0.2s,v1.2s         // d17 = [R0, R1] (8 bytes)
trn1 v18.2s,v2.2s,v3.2s         // d18 = [L2, L3] (8 bytes)
trn2 v25.2s,v2.2s,v3.2s         // d25 = [R2, R3] (8 bytes)
tbl v4.8b,{v30.16b},v20.8b      // [fx0 x4, fx1 x4]
tbl v5.8b,{v30.16b},v21.8b      // [fx2 x4, fx3 x4]
shll v26.8h,v16.8b,#8
shll v27.8h,v18.8b,#8
umlsl v26.8h,v16.8b,v4.8b
umlsl v27.8h,v18.8b,v5.8b
umlal v26.8h,v17.8b,v4.8b
umlal v27.8h,v25.8b,v5.8b
shrn v16.8b,v26.8h,#8
shrn2 v16.16b,v27.8h,#8
str q16,[x1],#16
subs w9,w9,#4
b.ge Lh_loop4

Lh_tail_fix:
adds w9,w9,#4
b.eq Ls_done
Lh_tail1:
lsr w10,w7,#16
ubfx w13,w7,#8,#8
add x10,x4,w10,uxtw #2
ldr d0,[x10]                    // [L, R]
ext v1.8b,v0.8b,v0.8b,#4        // low 4b = R
dup v4.8b,w13
shll v2.8h,v0.8b,#8
umlsl v2.8h,v0.8b,v4.8b
umlal v2.8h,v1.8b,v4.8b
shrn v0.8b,v2.8h,#8
str s0,[x1],#4
add w7,w7,w8
subs w9,w9,#1
b.ne Lh_tail1
b Ls_done

// Pass 2 (TRANSLUCENT): skip entirely if all source pixels have alpha == 0,
// else 4 pixels/iter NEON horizontal bilinear + branchless NEON OVER!.
Lh_alpha_check:
umaxv s23,v23.4s
fmov w0,s23
tst w0,#0xff000000
b.eq Ls_done

subs w9,w9,#4
b.lt Lh_alpha_tail_fix
// Horizontal fx tbl indices (v20, v21) and x vector (v28, v29)
mov w14,#0x04040404
fmov d20,xzr
ins v20.s[1],w14                // [0,0,0,0, 4,4,4,4]
movi v22.8b,#8
add v21.8b,v20.8b,v22.8b        // [8,8,8,8, 12,12,12,12]
movi v24.4s,#0
ins v24.s[1],w8
lsl w14,w8,#1
ins v24.s[2],w14
add w14,w14,w8
ins v24.s[3],w14
dup v28.4s,w7
add v28.4s,v28.4s,v24.4s
lsl w14,w8,#2
dup v29.4s,w14
// NEON OVER! constants: v22=256.4s, v23=0xFF000000.4s, v24=inv_tbl0, v31=inv_tbl1
mov w14,#256
dup v22.4s,w14
dup v23.4s,w16
mov w14,#0x0100
orr w14,w14,w14,lsl #16
dup v24.2s,w14
mov w14,#0x0504
orr w14,w14,w14,lsl #16
ins v24.s[2],w14
ins v24.s[3],w14
movi v31.16b,#8
add v31.16b,v24.16b,v31.16b
add w15,w7,w8

Lh_alpha4:
lsr w10,w7,#16
add w7,w7,w8,lsl #1
lsr w11,w15,#16
add w15,w15,w8,lsl #1
add x10,x4,w10,uxtw #2
add x11,x4,w11,uxtw #2
ldr d0,[x10]
lsr w12,w7,#16
ldr d1,[x11]
add w7,w7,w8,lsl #1
lsr w13,w15,#16
add w15,w15,w8,lsl #1
add x12,x4,w12,uxtw #2
add x13,x4,w13,uxtw #2
ldr d2,[x12]
ushr v30.4s,v28.4s,#8
ldr d3,[x13]
add v28.4s,v28.4s,v29.4s
trn1 v16.2s,v0.2s,v1.2s
trn2 v17.2s,v0.2s,v1.2s
trn1 v18.2s,v2.2s,v3.2s
trn2 v25.2s,v2.2s,v3.2s
tbl v4.8b,{v30.16b},v20.8b
tbl v5.8b,{v30.16b},v21.8b
shll v26.8h,v16.8b,#8
shll v27.8h,v18.8b,#8
umlsl v26.8h,v16.8b,v4.8b
umlsl v27.8h,v18.8b,v5.8b
umlal v26.8h,v17.8b,v4.8b
umlal v27.8h,v25.8b,v5.8b
shrn v16.8b,v26.8h,#8
shrn2 v16.16b,v27.8h,#8         // v16 = 4 blended src pixels
// Branchless 4-pixel NEON OVER! (bit-exact for all alpha 0..255)
ldr q1,[x1]
ushr v2.4s,v16.4s,#24
ushr v3.4s,v2.4s,#7
add v3.4s,v2.4s,v3.4s
sub v3.4s,v22.4s,v3.4s          // inv = 256 - (a + (a >> 7))
tbl v4.16b,{v3.16b},v24.16b     // [inv0 x4, inv1 x4]
tbl v5.16b,{v3.16b},v31.16b     // [inv2 x4, inv3 x4]
uxtl v6.8h,v1.8b
uxtl2 v7.8h,v1.16b
mul v6.8h,v6.8h,v4.8h
mul v7.8h,v7.8h,v5.8h
shrn v6.8b,v6.8h,#8
shrn2 v6.16b,v7.8h,#8
cmtst v2.4s,v2.4s,v2.4s         // -1 where a != 0, 0 where a == 0
and v16.16b,v16.16b,v2.16b
and v2.16b,v2.16b,v23.16b       // 0xFF000000 where a != 0
add v6.4s,v6.4s,v16.4s
orr v6.16b,v6.16b,v2.16b
str q6,[x1],#16
subs w9,w9,#4
b.ge Lh_alpha4

Lh_alpha_tail_fix:
adds w9,w9,#4
b.eq Ls_done
Lh_alpha:
lsr w10,w7,#16
ubfx w13,w7,#8,#8
add x10,x4,w10,uxtw #2
ldr d0,[x10]
ushll v0.8h,v0.8b,#0
ext v2.16b,v0.16b,v0.16b,#8
dup v4.4h,w13
sub v5.4h,v19.4h,v4.4h
mul v0.4h,v0.4h,v5.4h
mla v0.4h,v2.4h,v4.4h
shrn v0.8b,v0.8h,#8
umov w13,v0.b[3]
cbz w13,Lh_alpha_next
cmp w13,#255
b.eq Lh_alpha_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x1]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
fmov w13,s0
add w13,w13,w14
orr w13,w13,w16
str w13,[x1]
b Lh_alpha_next
Lh_alpha_store:
str s0,[x1]
Lh_alpha_next:
add x1,x1,#4
add w7,w7,w8
subs w9,w9,#1
b.ne Lh_alpha
b Ls_done

// General fallback for >1023-wide source spans or non-positive X-STEP.
Ls_slow:
sub w10,w7,#8,lsl #12
cmp w10,w5
csel w10,w10,w5,ge
ubfx w11,w10,#8,#8
lsr w10,w10,#16
add w12,w10,#1
cmp w12,w6
csel w12,w12,w6,le
ldr s0,[x2,w10,uxtw #2]
ldr s1,[x3,w10,uxtw #2]
ldr s2,[x2,w12,uxtw #2]
ldr s3,[x3,w12,uxtw #2]
ushll v0.8h,v0.8b,#0
ushll v1.8h,v1.8b,#0
ushll v2.8h,v2.8b,#0
ushll v3.8h,v3.8b,#0
mul v0.4h,v0.4h,v7.4h
mla v0.4h,v1.4h,v26.4h
mul v2.4h,v2.4h,v7.4h
mla v2.4h,v3.4h,v26.4h
ushr v0.4h,v0.4h,#8
ushr v2.4h,v2.4h,#8
dup v4.4h,w11
mov w13,#256
sub w13,w13,w11
dup v5.4h,w13
mul v0.4h,v0.4h,v5.4h
mla v0.4h,v2.4h,v4.4h
shrn v0.8b,v0.8h,#8
umov w13,v0.b[3]
cbz w13,Ls_slow_next
cmp w13,#255
b.eq Ls_slow_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x1]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
fmov w13,s0
add w13,w13,w14
orr w13,w13,w16
str w13,[x1]
b Ls_slow_next
Ls_slow_store:
str s0,[x1]
Ls_slow_next:
add x1,x1,#4
add w7,w7,w8
subs w9,w9,#1
b.ne Ls_slow
Ls_done:

#elif defined(PAINT_NEAREST)
// NEAREST-FAST ( args -- )
// Integer-sampled row with NEON 4-pixel opaque, transparent-skip, and
// branchless NEON OVER! translucent paths, plus a contiguous 1:1 path when dx == 0x10000.
// args: [0]=to, [4]=row, [24]=x (16.16), [28]=dx (16.16), [32]=count
add x0,x20,w22,uxtw
ldr w22,[x23],#4
ldp w1,w2,[x0]
ldp w7,w8,[x0,#24]
ldr w9,[x0,#32]
cbz w9,Ln_done
add x1,x20,w1,uxtw
add x2,x20,w2,uxtw
mov w16,#0xff000000
subs w9,w9,#4
b.lt Ln_tail_fix

// Prepare NEON OVER! constants once: v22=256.4s, v23=0xFF000000.4s, v24=inv_tbl0, v25=inv_tbl1
mov w14,#256
dup v22.4s,w14
dup v23.4s,w16
mov w14,#0x0100
orr w14,w14,w14,lsl #16
dup v24.2s,w14
mov w14,#0x0504
orr w14,w14,w14,lsl #16
ins v24.s[2],w14
ins v24.s[3],w14
movi v25.16b,#8
add v25.16b,v24.16b,v25.16b

// Check contiguous 1:1 path: dx == 0x10000 and (x>>16) + count <= 0x10000.
cmp w8,#0x10,lsl #12
b.ne Ln_scaled
lsr w10,w7,#16
add w11,w10,w9
add w11,w11,#4
cmp w11,#0x10,lsl #12
b.hi Ln_scaled
add x2,x2,w10,uxtw #2

Ln_contig4:
ldr q0,[x2],#16
ldr q1,[x1]
ushr v2.4s,v0.4s,#24
ushr v3.4s,v2.4s,#7
add v3.4s,v2.4s,v3.4s
sub v3.4s,v22.4s,v3.4s
tbl v4.16b,{v3.16b},v24.16b
tbl v5.16b,{v3.16b},v25.16b
uxtl v6.8h,v1.8b
uxtl2 v7.8h,v1.16b
mul v6.8h,v6.8h,v4.8h
mul v7.8h,v7.8h,v5.8h
shrn v6.8b,v6.8h,#8
shrn2 v6.16b,v7.8h,#8
cmtst v2.4s,v2.4s,v2.4s
and v0.16b,v0.16b,v2.16b
and v2.16b,v2.16b,v23.16b
add v6.4s,v6.4s,v0.4s
orr v6.16b,v6.16b,v2.16b
str q6,[x1],#16
subs w9,w9,#4
b.ge Ln_contig4
Ln_contig_tail_fix:
adds w9,w9,#4
b.eq Ln_done
Ln_contig_tail:
ldr w11,[x2],#4
lsr w13,w11,#24
cbz w13,Ln_contig_tail_next
cmp w13,#255
b.eq Ln_contig_tail_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x1]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
add w11,w11,w14
orr w11,w11,w16
Ln_contig_tail_store:
str w11,[x1]
Ln_contig_tail_next:
add x1,x1,#4
subs w9,w9,#1
b.ne Ln_contig_tail
b Ln_done

Ln_scaled:
add w15,w7,w8
Ln_loop4:
lsr w10,w7,#16
add w7,w7,w8,lsl #1
lsr w11,w15,#16
add w15,w15,w8,lsl #1
ldr w10,[x2,w10,uxtw #2]
lsr w12,w7,#16
ldr w11,[x2,w11,uxtw #2]
add w7,w7,w8,lsl #1
lsr w13,w15,#16
add w15,w15,w8,lsl #1
ldr w12,[x2,w12,uxtw #2]
and w14,w10,w11
ldr w13,[x2,w13,uxtw #2]
and w0,w12,w13
and w14,w14,w0
cmp w14,w16
b.lo Ln_blend4
stp w10,w11,[x1]
stp w12,w13,[x1,#8]
add x1,x1,#16
subs w9,w9,#4
b.ge Ln_loop4
b Ln_tail_fix

Ln_blend4:
orr w14,w10,w11
orr w0,w12,w13
orr w14,w14,w0
tst w14,#0xff000000
b.eq Ln_skip4
fmov s0,w10
ins v0.s[1],w11
ins v0.s[2],w12
ins v0.s[3],w13
ldr q1,[x1]
ushr v2.4s,v0.4s,#24
ushr v3.4s,v2.4s,#7
add v3.4s,v2.4s,v3.4s
sub v3.4s,v22.4s,v3.4s
tbl v4.16b,{v3.16b},v24.16b
tbl v5.16b,{v3.16b},v25.16b
uxtl v6.8h,v1.8b
uxtl2 v7.8h,v1.16b
mul v6.8h,v6.8h,v4.8h
mul v7.8h,v7.8h,v5.8h
shrn v6.8b,v6.8h,#8
shrn2 v6.16b,v7.8h,#8
cmtst v2.4s,v2.4s,v2.4s
and v0.16b,v0.16b,v2.16b
and v2.16b,v2.16b,v23.16b
add v6.4s,v6.4s,v0.4s
orr v6.16b,v6.16b,v2.16b
str q6,[x1],#16
subs w9,w9,#4
b.ge Ln_loop4
b Ln_tail_fix

Ln_skip4:
add x1,x1,#16
subs w9,w9,#4
b.ge Ln_loop4

Ln_tail_fix:
adds w9,w9,#4
b.eq Ln_done
Ln_tail:
lsr w10,w7,#16
ldr w11,[x2,w10,uxtw #2]
lsr w13,w11,#24
cbz w13,Ln_tail_next
cmp w13,#255
b.eq Ln_tail_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x1]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
add w11,w11,w14
orr w11,w11,w16
Ln_tail_store:
str w11,[x1]
Ln_tail_next:
add x1,x1,#4
add w7,w7,w8
subs w9,w9,#1
b.ne Ln_tail
Ln_done:

#elif defined(PAINT_GRADIENT)
// G-ROW-FAST ( to t gx colors count -- )
// NEON gradient row painter, bit-exact with G-ROW + OVER!.
// Fast path 1 (gx == 0): single color per row — 8-px/iter opaque store,
// instant transparent skip, or 4-px/iter NEON umull/shrn premultiplied OVER!.
// Fast path 2 (gx != 0): 4-px/iter gather + opaque stp / transparent skip /
// branchless 4-px NEON OVER!.
mov w5,w22                      // count
ldp w3,w2,[x23],#8              // w3 = colors, w2 = gx
ldp w1,w0,[x23],#8              // w1 = t, w0 = to
ldr w22,[x23],#4                // next TOS
cbz w5,Lg_done
add x0,x20,w0,uxtw              // dst
add x3,x20,w3,uxtw              // colors LUT (256 x u32)
movn w7,#0xff00,lsl #16         // w7 = 0x00FFFFFF
mov w16,#0xff000000
cbnz w2,Lg_diag

// Fast path 1: gx == 0 (vertical gradient — constant color across the row).
cmp w1,#0
csel w6,wzr,w1,lt
cmp w6,w7
csel w6,w7,w6,gt
lsr w6,w6,#16
ldr w4,[x3,w6,uxtw #2]          // pixel p
lsr w6,w4,#24
cbz w6,Lg_done                  // alpha == 0: nothing to write
cmp w6,#255
b.eq Lg_vopq

// Vertical translucent: inv = 256 - (a + (a >> 7)) is in 1..255 (fits in 8 bits!).
add w6,w6,w6,lsr #7
mov w8,#256
sub w6,w8,w6
dup v4.16b,w6                   // inv (8-bit x 16)
dup v5.4s,w4                    // p x 4
dup v6.4s,w16                   // 0xFF000000 x 4
subs w5,w5,#4
b.lt Lg_vtrans_tail_fix
Lg_vtrans4:
ldr q0,[x0]
umull v1.8h,v0.8b,v4.8b
umull2 v2.8h,v0.16b,v4.16b
shrn v0.8b,v1.8h,#8
shrn2 v0.16b,v2.8h,#8
add v0.4s,v0.4s,v5.4s
orr v0.16b,v0.16b,v6.16b
str q0,[x0],#16
subs w5,w5,#4
b.ge Lg_vtrans4
Lg_vtrans_tail_fix:
adds w5,w5,#4
b.eq Lg_done
Lg_vtrans1:
ldr s0,[x0]
umull v1.8h,v0.8b,v4.8b
shrn v0.8b,v1.8h,#8
add v0.2s,v0.2s,v5.2s
orr v0.8b,v0.8b,v6.8b
str s0,[x0],#4
subs w5,w5,#1
b.ne Lg_vtrans1
b Lg_done

// Vertical opaque: 8 pixels/iter stp q0,q1.
Lg_vopq:
dup v0.4s,w4
mov v1.16b,v0.16b
subs w5,w5,#8
b.lt Lg_vopq_rem
Lg_vopq8:
stp q0,q1,[x0],#32
subs w5,w5,#8
b.ge Lg_vopq8
Lg_vopq_rem:
adds w5,w5,#8
cmp w5,#4
b.lo Lg_vopq1_check
str q0,[x0],#16
sub w5,w5,#4
Lg_vopq1_check:
cbz w5,Lg_done
Lg_vopq1:
str w4,[x0],#4
subs w5,w5,#1
b.ne Lg_vopq1
b Lg_done

// Fast path 2: gx != 0 (horizontal / diagonal gradient).
Lg_diag:
cmp w5,#4
b.lo Lg_diag_tail
// Guard fast range check: require |gx| < 0x10000000 so t + 3*gx cannot wrap 32 bits.
cmp w2,#0
cneg w6,w2,lt
lsr w6,w6,#28
cbnz w6,Lg_diag_tail
// Prepare NEON OVER! constants: v22=256.4s, v23=0xFF000000.4s, v24=inv_tbl0, v25=inv_tbl1
mov w14,#256
dup v22.4s,w14
dup v23.4s,w16
mov w14,#0x0100
orr w14,w14,w14,lsl #16
dup v24.2s,w14
mov w14,#0x0504
orr w14,w14,w14,lsl #16
ins v24.s[2],w14
ins v24.s[3],w14
movi v25.16b,#8
add v25.16b,v24.16b,v25.16b
subs w5,w5,#4

Lg_diag4:
add w8,w1,w2
add w9,w8,w2
add w14,w9,w2
orr w6,w1,w14
tst w6,#0xff000000
b.ne Lg_diag4_clamp
lsr w10,w1,#16
lsr w11,w8,#16
lsr w12,w9,#16
lsr w13,w14,#16
add w1,w14,w2
ldr w10,[x3,w10,uxtw #2]
ldr w11,[x3,w11,uxtw #2]
ldr w12,[x3,w12,uxtw #2]
ldr w13,[x3,w13,uxtw #2]
b Lg_diag4_have

Lg_diag4_clamp:
cmp w1,#0
csel w10,wzr,w1,lt
cmp w10,w7
csel w10,w7,w10,gt
lsr w10,w10,#16
cmp w8,#0
csel w11,wzr,w8,lt
cmp w11,w7
csel w11,w7,w11,gt
lsr w11,w11,#16
cmp w9,#0
csel w12,wzr,w9,lt
cmp w12,w7
csel w12,w7,w12,gt
lsr w12,w12,#16
cmp w14,#0
csel w13,wzr,w14,lt
cmp w13,w7
csel w13,w7,w13,gt
lsr w13,w13,#16
add w1,w14,w2
ldr w10,[x3,w10,uxtw #2]
ldr w11,[x3,w11,uxtw #2]
ldr w12,[x3,w12,uxtw #2]
ldr w13,[x3,w13,uxtw #2]

Lg_diag4_have:
and w6,w10,w11
and w8,w12,w13
and w6,w6,w8
cmp w6,w16
b.lo Lg_diag4_alpha
stp w10,w11,[x0]
stp w12,w13,[x0,#8]
add x0,x0,#16
subs w5,w5,#4
b.ge Lg_diag4
b Lg_diag_tail_fix

Lg_diag4_alpha:
orr w6,w10,w11
orr w8,w12,w13
orr w6,w6,w8
tst w6,#0xff000000
b.eq Lg_diag4_skip
fmov s0,w10
ins v0.s[1],w11
ins v0.s[2],w12
ins v0.s[3],w13
ldr q1,[x0]
ushr v2.4s,v0.4s,#24
ushr v3.4s,v2.4s,#7
add v3.4s,v2.4s,v3.4s
sub v3.4s,v22.4s,v3.4s
tbl v4.16b,{v3.16b},v24.16b
tbl v5.16b,{v3.16b},v25.16b
uxtl v6.8h,v1.8b
uxtl2 v7.8h,v1.16b
mul v6.8h,v6.8h,v4.8h
mul v7.8h,v7.8h,v5.8h
shrn v6.8b,v6.8h,#8
shrn2 v6.16b,v7.8h,#8
cmtst v2.4s,v2.4s,v2.4s
and v0.16b,v0.16b,v2.16b
and v2.16b,v2.16b,v23.16b
add v6.4s,v6.4s,v0.4s
orr v6.16b,v6.16b,v2.16b
str q6,[x0],#16
subs w5,w5,#4
b.ge Lg_diag4
b Lg_diag_tail_fix

Lg_diag4_skip:
add x0,x0,#16
subs w5,w5,#4
b.ge Lg_diag4

Lg_diag_tail_fix:
adds w5,w5,#4
b.eq Lg_done
Lg_diag_tail:
cmp w1,#0
csel w6,wzr,w1,lt
cmp w6,w7
csel w6,w7,w6,gt
lsr w6,w6,#16
ldr w11,[x3,w6,uxtw #2]
lsr w13,w11,#24
cbz w13,Lg_diag_tail_next
cmp w13,#255
b.eq Lg_diag_tail_store
add w13,w13,w13,lsr #7
mov w14,#256
sub w13,w14,w13
dup v4.4h,w13
ldr s1,[x0]
ushll v1.8h,v1.8b,#0
mul v1.4h,v1.4h,v4.4h
shrn v1.8b,v1.8h,#8
fmov w14,s1
add w11,w11,w14
orr w11,w11,w16
Lg_diag_tail_store:
str w11,[x0]
Lg_diag_tail_next:
add x0,x0,#4
add w1,w1,w2
subs w5,w5,#1
b.ne Lg_diag_tail
Lg_done:

#elif defined(PAINT_ROWBACK)
// ROW-BACK-FAST ( to back cov count -- )
// Mix saved backdrop back into `to` by per-pixel coverage `cov`, bit-exact with ROW-BACK + MIX2.
// Skips 4-pixel blocks with cov==0xFFFFFFFF, fast-copies cov==0x00000000,
// and blends mixed blocks 4 pixels/iter in NEON without touching v8..v15.
mov w3,w22                      // count
ldp w2,w1,[x23],#8              // w2 = cov, w1 = back
ldp w0,w22,[x23],#8             // w0 = to, w22 = next TOS
cbz w3,Lrb_done
add x0,x20,w0,uxtw              // to (front)
add x1,x20,w1,uxtw              // back
add x2,x20,w2,uxtw              // cov
mov w16,#0xff000000
subs w3,w3,#4
b.lt Lrb_tail_fix

// Constants: v16=256.8h, v17=0xFF000000.4s, v19=tbl0, v20=tbl1
mov w4,#256
dup v16.8h,w4
dup v17.4s,w16
mov w4,#0x0100
orr w4,w4,w4,lsl #16
dup v19.2s,w4                   // [0,1,0,1, 0,1,0,1]
mov w4,#0x0302
orr w4,w4,w4,lsl #16
ins v19.s[2],w4
ins v19.s[3],w4                 // [0,1,0,1,0,1,0,1, 2,3,2,3,2,3,2,3]
movi v20.16b,#4
add v20.16b,v19.16b,v20.16b     // [4,5,4,5,4,5,4,5, 6,7,6,7,6,7,6,7]

Lrb_loop4:
ldr w4,[x2],#4
cmp w4,#-1
b.eq Lrb_skip4
cbz w4,Lrb_copy4
ldr q0,[x0]                     // front
ldr q1,[x1],#16                 // back
fmov s2,w4
uxtl v2.8h,v2.8b                // [c0, c1, c2, c3, ...]
ushr v3.4h,v2.4h,#7
add v3.4h,v2.4h,v3.4h           // a = c + (c >> 7) in [0..256]
tbl v4.16b,{v3.16b},v19.16b     // [a0 x4, a1 x4]
tbl v5.16b,{v3.16b},v20.16b     // [a2 x4, a3 x4]
sub v6.8h,v16.8h,v4.8h          // [256-a0 x4, 256-a1 x4]
sub v7.8h,v16.8h,v5.8h          // [256-a2 x4, 256-a3 x4]
uxtl v21.8h,v0.8b
uxtl2 v22.8h,v0.16b
uxtl v23.8h,v1.8b
uxtl2 v24.8h,v1.16b
mul v21.8h,v21.8h,v4.8h
mul v22.8h,v22.8h,v5.8h
mla v21.8h,v23.8h,v6.8h
mla v22.8h,v24.8h,v7.8h
shrn v21.8b,v21.8h,#8
shrn2 v21.16b,v22.8h,#8
// Set alpha=0xFF where c != 0xFF; preserve original front alpha where c == 0xFF.
cmeq v25.4h,v3.4h,v16.4h
sxtl v25.4s,v25.4h
bic v25.16b,v17.16b,v25.16b
orr v21.16b,v21.16b,v25.16b
str q21,[x0],#16
subs w3,w3,#4
b.ge Lrb_loop4
b Lrb_tail_fix

Lrb_copy4:
ldr q1,[x1],#16
orr v1.16b,v1.16b,v17.16b
str q1,[x0],#16
subs w3,w3,#4
b.ge Lrb_loop4
b Lrb_tail_fix

Lrb_skip4:
add x0,x0,#16
add x1,x1,#16
subs w3,w3,#4
b.ge Lrb_loop4

Lrb_tail_fix:
adds w3,w3,#4
b.eq Lrb_done
Lrb_tail:
ldrb w4,[x2],#1
cmp w4,#255
b.eq Lrb_tail_next
cbz w4,Lrb_tail_copy
add w4,w4,w4,lsr #7
mov w5,#256
sub w5,w5,w4
dup v4.4h,w4
dup v5.4h,w5
ldr s0,[x0]
ldr s1,[x1]
uxtl v0.8h,v0.8b
uxtl v1.8h,v1.8b
mul v0.4h,v0.4h,v4.4h
mla v0.4h,v1.4h,v5.4h
shrn v0.8b,v0.8h,#8
fmov w5,s0
orr w5,w5,w16
str w5,[x0]
b Lrb_tail_next
Lrb_tail_copy:
ldr w5,[x1]
orr w5,w5,w16
str w5,[x0]
Lrb_tail_next:
add x0,x0,#4
add x1,x1,#4
subs w3,w3,#1
b.ne Lrb_tail
Lrb_done:
#endif
