// Source for the AArch64 SMOOTH-FAST-V and NEAREST-FAST words in web/paint64.fth.
//   SMOOTH-FAST-V: clang -arch arm64 -x assembler-with-cpp -DPAINT_SMOOTH -c tools/canvas-paint.s -o /tmp/smooth.o
//   NEAREST-FAST:  clang -arch arm64 -x assembler-with-cpp -DPAINT_NEAREST -c tools/canvas-paint.s -o /tmp/nearest.o
// Read the words with otool -t. The final RET is supplied by Forth CODE.
.text
#if defined(PAINT_SMOOTH)
// SMOOTH-FAST-V ( vrow args -- )
// Two-pass NEON bilinear row sampler, bit-exact with BETWEEN2 + OVER!.
// Pass 1 vertically blends the active source span [sx_min..sx_max] (<=1023 px)
// 4 pixels/iter into vrow (4 KiB) while accumulating an exact opacity bitmask.
// Pass 2 horizontally blends 4 destination pixels/iter from L1-hot vrow with zero
// vertical work, zero right-edge clamps, and zero alpha checks when opaque.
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
// w10 = w7 - 0x8000 >= first_x; verify last pixel doesn't overflow 32-bit or exceed last_x.
sub w11,w9,#1
umaddl x12,w11,w8,x10           // x_end (64-bit, unsigned since w10 >= 0)
lsr x13,x12,#32
cbnz x13,Ls_slow
lsr w11,w10,#16                 // sx_min
lsr w12,w12,#16                 // sx_end
cmp w12,w6
b.gt Ls_slow                    // out-of-range source index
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
str s0,[x10],#4
subs w13,w13,#1
b.ne Lv_tail1
b Lv_done

// Fast Pass 1 when dy == 0 or row1 == row2: copy + opacity check (8 px/iter).
Lv_copy:
subs w13,w13,#8
b.lt Lv_cp4_fix
Lv_cp8:
ldp q0,q1,[x14],#32
and v2.16b,v0.16b,v1.16b
and v22.16b,v22.16b,v2.16b
stp q0,q1,[x10],#32
subs w13,w13,#8
b.ge Lv_cp8
Lv_cp4_fix:
adds w13,w13,#8
cmp w13,#4
b.lo Lv_cp1
ldr q0,[x14],#16
and v22.16b,v22.16b,v0.16b
str q0,[x10],#16
sub w13,w13,#4
Lv_cp1:
cbz w13,Lv_done
Lv_cp1_loop:
ldr s0,[x14],#4
dup v1.4s,v0.s[0]
and v22.16b,v22.16b,v1.16b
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
b.lo Lh_alpha

// Pass 2 (OPAQUE): 4 pixels/iter branchless NEON horizontal bilinear (shll/umlsl/umlal)!
subs w9,w9,#4
b.lt Lh_tail_fix
// tbl idx0: bytes [0,0,0,0, 4,4,4,4]; idx1: bytes [8,8,8,8, 12,12,12,12]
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
tbl v4.8b,{v30.16b},v20.8b      // [fx0 x4, fx1 x4] (8 bytes!)
tbl v5.8b,{v30.16b},v21.8b      // [fx2 x4, fx3 x4] (8 bytes!)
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

// Pass 2 (TRANSLUCENT): read vertically blended [L, R] from vrow + exact OVER!.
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
// Integer-sampled row with OVER!, 4-pixel opaque fast path.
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
b.lo Ln_slow4
stp w10,w11,[x1]
stp w12,w13,[x1,#8]
add x1,x1,#16
subs w9,w9,#4
b.ge Ln_loop4
b Ln_tail_fix

Ln_slow4:
// Rewind x by 4*dx and handle these 4 pixels with scalar OVER!.
sub w7,w7,w8,lsl #2
mov w15,#4
Ln_slow4_loop:
lsr w10,w7,#16
ldr w11,[x2,w10,uxtw #2]
lsr w13,w11,#24
cbz w13,Ln_slow4_next
cmp w13,#255
b.eq Ln_slow4_store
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
Ln_slow4_store:
str w11,[x1]
Ln_slow4_next:
add x1,x1,#4
add w7,w7,w8
subs w15,w15,#1
b.ne Ln_slow4_loop
add w15,w7,w8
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
#endif
