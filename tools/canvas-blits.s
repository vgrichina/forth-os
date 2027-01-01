// Source for the AArch64 K-FILLED, K-COPY, K-PRE, K-OVER, and K-OVER-BG words in web/canvas64.fth.
//   K-FILLED:  clang -arch arm64 -x assembler-with-cpp -DCANVAS_FILL -c tools/canvas-blits.s -o /tmp/fill.o
//   K-COPY:    clang -arch arm64 -x assembler-with-cpp -DCANVAS_COPY -c tools/canvas-blits.s -o /tmp/copy.o
//   K-PRE:     clang -arch arm64 -x assembler-with-cpp -DCANVAS_PRE -c tools/canvas-blits.s -o /tmp/pre.o
//   K-OVER-BG: clang -arch arm64 -x assembler-with-cpp -DCANVAS_OVER_BG -c tools/canvas-blits.s -o /tmp/overbg.o
//   K-OVER:    clang -arch arm64 -x assembler-with-cpp -c tools/canvas-blits.s -o /tmp/over.o
// Read the words with otool -t. The final RET is supplied by Forth CODE.
.text
#if defined(CANVAS_FILL)
// box -- ; to, pitch in bytes, width, height, packed color
add x3,x20,w22,uxtw
ldr w22,[x23],#4
ldp w0,w1,[x3]
ldp w2,w4,[x3,#8]
ldr w5,[x3,#16]
cbz w2,Ldone
cbz w4,Ldone
add x0,x20,w0,uxtw
cmp w1,w2,lsl #2
b.ne Lsetup
mul w2,w2,w4
mov w4,#1
Lsetup:
dup v0.4s,w5
mov v1.16b,v0.16b
Lrow:
mov x6,x0
subs w7,w2,#32
b.lt Lmedium_fix
Lwide:
stp q0,q1,[x6,#0]
stp q0,q1,[x6,#32]
stp q0,q1,[x6,#64]
stp q0,q1,[x6,#96]
add x6,x6,#128
subs w7,w7,#32
b.ge Lwide
Lmedium_fix:
adds w7,w7,#32
Lmedium:
cmp w7,#8
b.lo Ltail
stp q0,q1,[x6],#32
sub w7,w7,#8
b Lmedium
Ltail:
cbz w7,Lnext
str w5,[x6],#4
sub w7,w7,#1
b Ltail
Lnext:
add x0,x0,w1,uxtw
subs w4,w4,#1
b.ne Lrow
Ldone:
#elif defined(CANVAS_COPY)
// from to count -- ; copy count 32-bit pixels upwards (safe for to <= from).
// Fast early exit on from == to, zero-loop binary path for < 32 px, 128B NEON bulk loops.
ldp w1,w0,[x23],#8
mov w2,w22
ldr w22,[x23],#4
cmp w0,w1
b.eq Lcopy_done
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
cmp w2,#32
b.lo Lcopy_small
cmp w2,#128
b.lo Lcopy32_noprfm
// Large streaming copy (>= 512 bytes): 128 bytes/iter with 2x64B prefetch.
sub w2,w2,#32
Lcopy32_prfm:
prfm pldl1strm,[x0,#256]
prfm pldl1strm,[x0,#320]
ldp q0,q1,[x0]
ldp q2,q3,[x0,#32]
ldp q4,q5,[x0,#64]
ldp q6,q7,[x0,#96]
add x0,x0,#128
stp q0,q1,[x1]
stp q2,q3,[x1,#32]
stp q4,q5,[x1,#64]
stp q6,q7,[x1,#96]
add x1,x1,#128
subs w2,w2,#32
b.ge Lcopy32_prfm
adds w2,w2,#32
b Lcopy_small
// Medium copy (128..508 bytes): 128 bytes/iter without prefetching past end.
Lcopy32_noprfm:
sub w2,w2,#32
Lcopy32:
ldp q0,q1,[x0]
ldp q2,q3,[x0,#32]
ldp q4,q5,[x0,#64]
ldp q6,q7,[x0,#96]
add x0,x0,#128
stp q0,q1,[x1]
stp q2,q3,[x1,#32]
stp q4,q5,[x1,#64]
stp q6,q7,[x1,#96]
add x1,x1,#128
subs w2,w2,#32
b.ge Lcopy32
adds w2,w2,#32
Lcopy_small:
tbz w2,#4,Lcopy_s8
ldp q0,q1,[x0]
ldp q2,q3,[x0,#32]
add x0,x0,#64
stp q0,q1,[x1]
stp q2,q3,[x1,#32]
add x1,x1,#64
Lcopy_s8:
tbz w2,#3,Lcopy_s4
ldp q0,q1,[x0],#32
stp q0,q1,[x1],#32
Lcopy_s4:
tbz w2,#2,Lcopy_s2
ldr q0,[x0],#16
str q0,[x1],#16
Lcopy_s2:
tbz w2,#1,Lcopy_s1
ldr x3,[x0],#8
str x3,[x1],#8
Lcopy_s1:
tbz w2,#0,Lcopy_done
ldr w3,[x0]
str w3,[x1]
Lcopy_done:
#elif defined(CANVAS_PRE)
// from to n -- ; premultiply ImageData pixels (128-byte opaque fast path)
ldp w1,w0,[x23],#8
mov w2,w22
ldr w22,[x23],#4
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
mov x17,x30
mov w4,#0xff000000
orr x4,x4,x4,lsl #32
subs w2,w2,#32
b.lt Lpre8_fix
Lpre32:
prfm pldl1strm,[x0,#256]
prfm pldl1strm,[x0,#320]
ldp q0,q1,[x0]
ldp q2,q3,[x0,#32]
ldp q4,q5,[x0,#64]
ldp q6,q7,[x0,#96]
and v16.16b,v0.16b,v1.16b
and v17.16b,v2.16b,v3.16b
and v18.16b,v4.16b,v5.16b
and v19.16b,v6.16b,v7.16b
and v16.16b,v16.16b,v17.16b
and v18.16b,v18.16b,v19.16b
and v16.16b,v16.16b,v18.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lpre32_mix
stp q0,q1,[x1]
stp q2,q3,[x1,#32]
stp q4,q5,[x1,#64]
stp q6,q7,[x1,#96]
add x0,x0,#128
add x1,x1,#128
subs w2,w2,#32
b.ge Lpre32
b Lpre8_fix
Lpre32_mix:
mov w6,#4
Lpre32_sub:
ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0],#32
bl Lpre_mul
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x1],#32
subs w6,w6,#1
b.ne Lpre32_sub
subs w2,w2,#32
b.ge Lpre32
Lpre8_fix:
adds w2,w2,#32
Lpre8:
cmp w2,#8
b.lo Lpre1
ldp q0,q1,[x0]
and v16.16b,v0.16b,v1.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lpre8_mix
stp q0,q1,[x1],#32
add x0,x0,#32
sub w2,w2,#8
b Lpre8
Lpre8_mix:
ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0],#32
bl Lpre_mul
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x1],#32
sub w2,w2,#8
b Lpre8
Lpre1:
cbz w2,Lpre_ret
ldr w3,[x0]
cmp w3,w4
b.lo Lpre1_mix
str w3,[x1],#4
add x0,x0,#4
sub w2,w2,#1
b Lpre1
Lpre1_mix:
ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0],#4
bl Lpre_mul_force
st4 {v4.b,v5.b,v6.b,v7.b}[0],[x1],#4
sub w2,w2,#1
b Lpre1
Lpre_ret:
mov x30,x17
b Lpre_done
Lpre_mul:
fmov x3,d7
cmn x3,#1
b.eq Lpre_mul_ret
Lpre_mul_force:
umull v4.8h,v4.8b,v7.8b
umull v5.8h,v5.8b,v7.8b
umull v6.8h,v6.8b,v7.8b
urshr v24.8h,v4.8h,#8
raddhn v4.8b,v4.8h,v24.8h
urshr v24.8h,v5.8h,#8
raddhn v5.8b,v5.8h,v24.8h
urshr v24.8h,v6.8h,#8
raddhn v6.8b,v6.8h,v24.8h
Lpre_mul_ret:
ret
Lpre_done:
#elif defined(CANVAS_OVER_BG)
// to from count bg -- ; premultiplied source-over onto constant pixel bg (zero dst loads)
mov w5,w22
ldp w2,w1,[x23],#8
ldp w0,w22,[x23],#8
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
mov x17,x30
mov w4,#0xff000000
orr x4,x4,x4,lsl #32
dup v26.4s,w5
mov v27.16b,v26.16b
dup v28.8b,v26.b[0]
dup v29.8b,v26.b[1]
dup v30.8b,v26.b[2]
dup v31.8b,v26.b[3]
subs w2,w2,#32
b.lt Lbg8_fix
Lbg32:
prfm pldl1strm,[x1,#256]
prfm pldl1strm,[x1,#320]
ldp q0,q1,[x1]
ldp q2,q3,[x1,#32]
ldp q4,q5,[x1,#64]
ldp q6,q7,[x1,#96]
and v16.16b,v0.16b,v1.16b
and v17.16b,v2.16b,v3.16b
and v18.16b,v4.16b,v5.16b
and v19.16b,v6.16b,v7.16b
and v16.16b,v16.16b,v17.16b
and v18.16b,v18.16b,v19.16b
and v16.16b,v16.16b,v18.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lbg32_not_opaque
stp q0,q1,[x0]
stp q2,q3,[x0,#32]
stp q4,q5,[x0,#64]
stp q6,q7,[x0,#96]
Lbg32_adv:
add x1,x1,#128
add x0,x0,#128
subs w2,w2,#32
b.ge Lbg32
b Lbg8_fix
Lbg32_not_opaque:
orr v16.16b,v0.16b,v1.16b
orr v17.16b,v2.16b,v3.16b
orr v18.16b,v4.16b,v5.16b
orr v19.16b,v6.16b,v7.16b
orr v16.16b,v16.16b,v17.16b
orr v18.16b,v18.16b,v19.16b
orr v16.16b,v16.16b,v18.16b
umaxp v16.4s,v16.4s,v16.4s
fmov x3,d16
cbnz x3,Lbg32_mix
stp q26,q27,[x0]
stp q26,q27,[x0,#32]
stp q26,q27,[x0,#64]
stp q26,q27,[x0,#96]
b Lbg32_adv
Lbg32_mix:
mov w6,#4
Lbg32_sub:
ldp q0,q1,[x1]
and v16.16b,v0.16b,v1.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lbg32_sub_mix
stp q0,q1,[x0]
add x1,x1,#32
b Lbg32_sub_next
Lbg32_sub_mix:
ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32
fmov x3,d23
cbnz x3,Lbg32_sub_blend
stp q26,q27,[x0]
b Lbg32_sub_next
Lbg32_sub_blend:
bl Lbg_over
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
Lbg32_sub_next:
add x0,x0,#32
subs w6,w6,#1
b.ne Lbg32_sub
subs w2,w2,#32
b.ge Lbg32
Lbg8_fix:
adds w2,w2,#32
Lbg8:
cmp w2,#8
b.lo Lbg1
ldp q0,q1,[x1]
and v16.16b,v0.16b,v1.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lbg8_mix
stp q0,q1,[x0]
add x1,x1,#32
b Lbg8_next
Lbg8_mix:
ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32
fmov x3,d23
cbnz x3,Lbg8_blend
stp q26,q27,[x0]
b Lbg8_next
Lbg8_blend:
bl Lbg_over
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
Lbg8_next:
add x0,x0,#32
sub w2,w2,#8
b Lbg8
Lbg1:
cbz w2,Lbg_ret
ldr w3,[x1]
cmp w3,w4
b.lo Lbg1_mix
str w3,[x0]
add x1,x1,#4
b Lbg1_next
Lbg1_mix:
lsr w6,w3,#24
cbnz w6,Lbg1_blend
str w5,[x0]
add x1,x1,#4
b Lbg1_next
Lbg1_blend:
ld4 {v20.b,v21.b,v22.b,v23.b}[0],[x1],#4
bl Lbg_over
st4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]
Lbg1_next:
add x0,x0,#4
sub w2,w2,#1
b Lbg1
Lbg_ret:
mov x30,x17
b Lbg_done
Lbg_over:
mvn v25.8b,v23.8b
umull v4.8h,v28.8b,v25.8b
umull v5.8h,v29.8b,v25.8b
umull v6.8h,v30.8b,v25.8b
umull v7.8h,v31.8b,v25.8b
urshr v24.8h,v4.8h,#8
raddhn v4.8b,v4.8h,v24.8h
urshr v24.8h,v5.8h,#8
raddhn v5.8b,v5.8h,v24.8h
urshr v24.8h,v6.8h,#8
raddhn v6.8b,v6.8h,v24.8h
urshr v24.8h,v7.8h,#8
raddhn v7.8b,v7.8h,v24.8h
uqadd v4.8b,v4.8b,v20.8b
uqadd v5.8b,v5.8b,v21.8b
uqadd v6.8b,v6.8b,v22.8b
uqadd v7.8b,v7.8b,v23.8b
ret
Lbg_done:
#else
// to from count -- ; premultiplied source-over (128-byte opaque/transparent fast paths)
ldp w1,w0,[x23],#8
mov w2,w22
ldr w22,[x23],#4
add x0,x20,w0,uxtw
add x1,x20,w1,uxtw
mov x17,x30
mov w4,#0xff000000
orr x4,x4,x4,lsl #32
subs w2,w2,#32
b.lt Lover8_fix
Lover32:
prfm pldl1strm,[x1,#256]
prfm pldl1strm,[x1,#320]
ldp q0,q1,[x1]
ldp q2,q3,[x1,#32]
ldp q4,q5,[x1,#64]
ldp q6,q7,[x1,#96]
and v16.16b,v0.16b,v1.16b
and v17.16b,v2.16b,v3.16b
and v18.16b,v4.16b,v5.16b
and v19.16b,v6.16b,v7.16b
and v16.16b,v16.16b,v17.16b
and v18.16b,v18.16b,v19.16b
and v16.16b,v16.16b,v18.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lover32_not_opaque
stp q0,q1,[x0]
stp q2,q3,[x0,#32]
stp q4,q5,[x0,#64]
stp q6,q7,[x0,#96]
Lover32_adv:
add x1,x1,#128
add x0,x0,#128
subs w2,w2,#32
b.ge Lover32
b Lover8_fix
Lover32_not_opaque:
orr v16.16b,v0.16b,v1.16b
orr v17.16b,v2.16b,v3.16b
orr v18.16b,v4.16b,v5.16b
orr v19.16b,v6.16b,v7.16b
orr v16.16b,v16.16b,v17.16b
orr v18.16b,v18.16b,v19.16b
orr v16.16b,v16.16b,v18.16b
umaxp v16.4s,v16.4s,v16.4s
fmov x3,d16
cbz x3,Lover32_adv
mov w6,#4
Lover32_sub:
ldp q0,q1,[x1]
and v16.16b,v0.16b,v1.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lover32_sub_mix
stp q0,q1,[x0]
add x1,x1,#32
b Lover32_sub_next
Lover32_sub_mix:
ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32
fmov x3,d23
cbz x3,Lover32_sub_next
ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
bl Lover
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
Lover32_sub_next:
add x0,x0,#32
subs w6,w6,#1
b.ne Lover32_sub
subs w2,w2,#32
b.ge Lover32
Lover8_fix:
adds w2,w2,#32
Lover8:
cmp w2,#8
b.lo Lover1
ldp q0,q1,[x1]
and v16.16b,v0.16b,v1.16b
ext v17.16b,v16.16b,v16.16b,#8
and v16.8b,v16.8b,v17.8b
fmov x3,d16
bic x3,x4,x3
cbnz x3,Lover8_mix
stp q0,q1,[x0]
add x1,x1,#32
b Lover8_next
Lover8_mix:
ld4 {v20.8b,v21.8b,v22.8b,v23.8b},[x1],#32
fmov x3,d23
cbz x3,Lover8_next
ld4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
bl Lover
st4 {v4.8b,v5.8b,v6.8b,v7.8b},[x0]
Lover8_next:
add x0,x0,#32
sub w2,w2,#8
b Lover8
Lover1:
cbz w2,Lreturn
ldr w3,[x1]
cmp w3,w4
b.lo Ltailmixed
str w3,[x0]
add x1,x1,#4
b Ltailnext
Ltailmixed:
lsr w5,w3,#24
cbz w5,Ltailskip
ld4 {v20.b,v21.b,v22.b,v23.b}[0],[x1],#4
ld4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]
bl Lover
st4 {v4.b,v5.b,v6.b,v7.b}[0],[x0]
b Ltailnext
Ltailskip:
add x1,x1,#4
Ltailnext:
add x0,x0,#4
sub w2,w2,#1
b Lover1
Lreturn:
mov x30,x17
b Ldone
Lover:
mvn v25.8b,v23.8b
umull v4.8h,v4.8b,v25.8b
umull v5.8h,v5.8b,v25.8b
umull v6.8h,v6.8b,v25.8b
umull v7.8h,v7.8b,v25.8b
urshr v24.8h,v4.8h,#8
raddhn v4.8b,v4.8h,v24.8h
urshr v24.8h,v5.8h,#8
raddhn v5.8b,v5.8h,v24.8h
urshr v24.8h,v6.8h,#8
raddhn v6.8b,v6.8h,v24.8h
urshr v24.8h,v7.8h,#8
raddhn v7.8b,v7.8h,v24.8h
uqadd v4.8b,v4.8b,v20.8b
uqadd v5.8b,v5.8b,v21.8b
uqadd v6.8b,v6.8b,v22.8b
uqadd v7.8b,v7.8b,v23.8b
ret
Ldone:
#endif
