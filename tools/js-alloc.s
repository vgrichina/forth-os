// ARM64 GC, allocation, truthiness, and call primitives for web/js64.fth and web/jsarm.fth.
// Assemble with: clang -arch arm64 -c tools/js-alloc.s -o /tmp/js-alloc.o
// X20 is guest RAM base, W22 is cached TOS, X23/X24 are data/return stacks,
// X29 is JCTX (+16 GREYING, +32 'V!-SLOW, +36 GC-STATE).
.text

// ARM-ALLOC ( bytes kind -- address )
// GC-STATE layout: +00 MARKING, +04 ALIVE, +08 ALLOC-SLOW, +0C HEAP0,
// +10 SIZES[16], +50 FREES[16], +90 CLASSES[68], +D4 PT0, +D8 MS0,
// +DC MS>, +E0 MS-END, +E4 LOST, +E8 HEAP-BYTES, +EC STRESS, +F0 GC-STEPS.
arm_alloc:
    ldr w0, [x29, #36]              // GC-STATE offset
    ldr w1, [x23]                   // bytes
    cmp w1, #1024
    add x0, x20, w0, uxtw
    b.hi .La_slow

    add w1, w1, #15
    lsr w1, w1, #4
    add w2, w1, #0x90               // CLASSES
    ldrb w1, [x0, w2, uxtw]         // size class
    add x2, x0, w1, uxtw #2
    ldr w4, [x2, #0x50]             // FREES[class]
    ldr w8, [x0]                    // MARKING (hoisted)
    ldr w9, [x2, #0x10]             // SIZES[class] (hoisted)
    cbz w4, .La_slow

    add x5, x20, w4, uxtw
    ldr w6, [x5, #4]
    mov w7, w22                     // kind (zero-extended into x7)
    mov w22, w4
    add x23, x23, #4
    str w6, [x2, #0x50]             // unlink free cell
    add x10, x20, w6, uxtw
    prfm pstl1keep, [x10]           // prefetch next free cell
    cbz w8, .La_clear
    ldr w10, [x0, #4]               // ALIVE
    orr w7, w7, #0x100              // born marked while marking
    add w10, w10, w9
    str w10, [x0, #4]

.La_clear:
    stp x7, xzr, [x5], #16          // header + clear next 12 bytes
    subs w9, w9, #16
    b.eq .La_done
.La_zero:
    stp xzr, xzr, [x5], #16
    subs w9, w9, #16
    b.eq .La_done
    stp xzr, xzr, [x5], #16
    subs w9, w9, #16
    b.ne .La_zero
.La_done:
    ret

.La_slow:
    ldr w17, [x0, #8]               // ALLOC-SLOW (' ALLOC 4 +)
    add x17, x20, w17, uxtw
    br x17

// ARM-V! ( lo hi a -- ) fast path for V!, filtering non-pointers and marked objects when GREYING.
arm_vstore:
    ldr w0, [x29, #16]              // GREYING
    add x1, x20, w22, uxtw
    cbnz w0, .Lv_grey
.Lv_do:
    ldp w2, w3, [x23], #8           // w2 = hi, w3 = lo
    stp w3, w2, [x1]
    ldr w22, [x23], #4
    ret
.Lv_grey:
    ldr w4, [x29, #36]              // GC-STATE
    add x4, x20, w4, uxtw
    ldr w5, [x4, #0x0c]             // HEAP0
    ldr w6, [x4, #0xe8]             // HEAP-BYTES
    sub w7, w22, w5
    cmp w7, w6
    b.hs .Lv_do
    ldp w7, w8, [x1]                // old lo, old hi
    add w8, w8, #5
    cmp w8, #4
    b.hs .Lv_do
    sub w8, w7, w5
    tst w7, #15
    ccmp w8, w6, #2, eq
    b.hs .Lv_do
    add x9, x20, w7, uxtw
    ldr w10, [x9]
    tbnz w10, #8, .Lv_do
    ldr w17, [x29, #32]             // 'V!-SLOW (' V! 4 +)
    add x17, x20, w17, uxtw
    br x17

// ARM-MARK ( a -- ) native GC mark matching MARK in web/jsheap.fth.
arm_mark:
    tst w22, #15
    b.ne .Lm_done
    ldr w1, [x29, #36]              // GC-STATE
    add x1, x20, w1, uxtw
    ldr w2, [x1, #0x0c]             // HEAP0
    ldr w3, [x1, #0xe8]             // HEAP-BYTES
    sub w4, w22, w2
    cmp w4, w3
    b.hs .Lm_done
    add x5, x20, w22, uxtw
    ldr w6, [x5]
    tbnz w6, #8, .Lm_done
    ldr w7, [x1, #0xd4]             // PT0
    orr w6, w6, #0x100
    str w6, [x5]
    lsr w4, w4, #12
    add x7, x20, w7, uxtw
    ldr w4, [x7, w4, uxtw #2]
    tbz w4, #28, .Lm_small
    lsl w4, w4, #12
    b .Lm_size
.Lm_small:
    and w4, w4, #0xff
    sub w4, w4, #1
    add x7, x1, #0x10               // SIZES
    ldr w4, [x7, w4, uxtw #2]
.Lm_size:
    ldr w7, [x1, #4]                // ALIVE
    and w6, w6, #0xff
    add w7, w7, w4
    str w7, [x1, #4]
    cmp w6, #3
    b.lo .Lm_done
    ldp w8, w9, [x1, #0xd8]         // MS0, MS>
    ldp w10, w11, [x1, #0xec]       // STRESS, GC-STEPS
    ldr w12, [x1, #0xe0]            // MS-END
    tst w10, w11
    b.eq .Lm_chk
    add w12, w8, #0x100
.Lm_chk:
    cmp w9, w12
    b.hs .Lm_lost
    str w22, [x20, w9, uxtw]
    add w9, w9, #4
    str w9, [x1, #0xdc]             // MS>
.Lm_done:
    ldr w22, [x23], #4
    ret
.Lm_lost:
    ldr w6, [x5]
    orr w6, w6, #0x200
    str w6, [x5]
    mov w10, #1
    str w10, [x1, #0xe4]            // LOST
    ldr w22, [x23], #4
    ret

// DRAIN-FAST ( gcb -- a|0 )
// GCB layout: +00 HEAP0, +04 PT0, +08 MS0, +0C MS>, +10 MS-TOP,
// +14 ALIVE, +18 LOST, +1C SIZES, +20 budget, +24 heap_bytes.
drain_fast:
    stp x4, x5, [x24, #-64]!
    stp x6, x7, [x24, #16]
    stp x8, x12, [x24, #32]
    stp x13, x30, [x24, #48]
    add x1, x20, w22, uxtw
    ldp w2, w3, [x1]                // w2=HEAP0, w3=PT0
    add x3, x20, w3, uxtw
    ldp w4, w5, [x1, #8]            // w4=MS0, w5=MS>
    ldp w6, w7, [x1, #16]           // w6=MS-TOP, w7=ALIVE
    ldr w9, [x1, #28]               // SIZES
    add x9, x20, w9, uxtw
    sub x9, x9, #4                  // SIZES - 4 for 1-based class index
    ldp w8, w14, [x1, #32]          // w8=budget, w14=heap_bytes

.Ld_loop:
    cmp w5, w4
    b.ls .Ld_empty
    cbz w8, .Ld_empty
    sub w5, w5, #4
    ldr w17, [x20, w5, uxtw]
    sub w8, w8, #1                  // hide ldr w17 latency
    add x13, x20, w17, uxtw
    ldr w15, [x13]
    and w11, w15, #0xff
    cmp w11, #0x10
    b.lo .Ld_nonobj
    cmp w11, #0x1c                  // %HOST -> Forth SCAN
    b.eq .Ld_exit

    // Object: SHAPE (+4), OVER (+8), ELEMS (+12), values (+16, count in hdr[23:16])
    ldr w0, [x13, #4]               // SHAPE
    ldr w17, [x13, #12]             // ELEMS (hoisted)
    sub w16, w0, w2
    tst w0, #15
    ccmp w16, w14, #2, eq
    b.hs 1f
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, 1f                // 99% of shapes already marked
    bl .Ld_mark_unmarked
1:  ldr w0, [x13, #8]               // OVER
    cbz w0, 2f
    bl .Ld_mark
2:  mov w0, w17                     // ELEMS
    cbz w0, 3f
    bl .Ld_mark
3:  ubfx w12, w15, #16, #8
    add x13, x13, #16
    b .Ld_vals

.Ld_nonobj:
    cmp w11, #6                     // %SHAPE
    b.eq .Ld_shape
    cmp w11, #7                     // %TABLE
    b.eq .Ld_table
    cmp w11, #8                     // %VALUES
    b.eq .Ld_list
    cmp w11, #11                    // %ACC
    b.eq .Ld_list
    cmp w11, #9                     // %ENV
    b.eq .Ld_env
    cmp w11, #3                     // %ROPE
    b.eq .Ld_rope
    cmp w11, #5                     // %SYMBOL
    b.eq .Ld_sym
    cmp w11, #4
    b.eq .Ld_loop
    cmp w11, #10                    // %RAW
    b.eq .Ld_loop
    b .Ld_exit

.Ld_shape:
    ldp w0, w15, [x13, #4]          // PROTO, BEFORE
    cbz w0, 1f
    bl .Ld_mark
1:  mov w0, w15
    cbz w0, 2f
    bl .Ld_mark
2:  ldr w0, [x13, #12]              // NEWKEY
    tst w0, #15
    b.ne 3f
    cbz w0, 3f
    bl .Ld_mark
3:  ldr w0, [x13, #24]              // KTABLE
    cbz w0, .Ld_loop
    bl .Ld_mark
    b .Ld_loop

.Ld_table:
    ldr w12, [x13, #4]
    add x13, x13, #16
    cbz w12, .Ld_loop
.Ld_tloop:
    ldr w0, [x13], #8
    cbz w0, .Ld_tnext
    tst w0, #15
    b.ne .Ld_tnext
    bl .Ld_mark
.Ld_tnext:
    subs w12, w12, #1
    b.ne .Ld_tloop
    b .Ld_loop

.Ld_list:
    ldr w12, [x13, #4]
    add x13, x13, #8
    b .Ld_vals

.Ld_env:
    ldr w0, [x13, #4]
    cbz w0, 1f
    bl .Ld_mark
1:  lsr w12, w15, #16
    add x13, x13, #8
    b .Ld_vals

.Ld_rope:
    ldp w0, w15, [x13, #8]          // left, right
    cbz w0, 1f
    bl .Ld_mark
1:  mov w0, w15
    cbz w0, .Ld_loop
    bl .Ld_mark
    b .Ld_loop

.Ld_sym:
    ldr w0, [x13, #4]
    cbz w0, .Ld_loop
    bl .Ld_mark
    b .Ld_loop

// Scan values 2 at a time with ldp x0, x17 and overlapped pointer prefetch.
.Ld_vals:
    cmp w12, #2
    b.lo .Ld_vtail
.Ld_vloop2:
    ldp x0, x17, [x13], #16
    lsr x16, x0, #32
    lsr x11, x17, #32
    add w16, w16, #5
    add w11, w11, #5
    cmp w16, #4
    b.hs .Ld_v2_second
    sub w16, w0, w2
    tst w0, #15
    ccmp w16, w14, #2, eq
    b.hs .Ld_v2_second
    add x10, x20, w0, uxtw
    ldr w15, [x10]                  // start loading val0 header
    cmp w11, #4
    b.hs .Ld_v2_chk0_only
    sub w11, w17, w2
    tst w17, #15
    ccmp w11, w14, #2, eq
    b.hs .Ld_v2_chk0_only
    add x11, x20, w17, uxtw
    prfm pldl1keep, [x11]           // overlap val1 header miss with val0
    tbnz w15, #8, .Ld_v2_second_ok
    mov w11, w15
    bl .Ld_mark_unmarked
.Ld_v2_second_ok:
    mov w0, w17
    sub w16, w0, w2
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_v2_next
    bl .Ld_mark_unmarked
    b .Ld_v2_next
.Ld_v2_chk0_only:
    tbnz w15, #8, .Ld_v2_next
    mov w11, w15
    bl .Ld_mark_unmarked
    b .Ld_v2_next
.Ld_v2_second:
    cmp w11, #4
    b.hs .Ld_v2_next
    mov w0, w17
    sub w16, w0, w2
    tst w0, #15
    ccmp w16, w14, #2, eq
    b.hs .Ld_v2_next
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_v2_next
    bl .Ld_mark_unmarked
.Ld_v2_next:
    sub w12, w12, #2
    cmp w12, #2
    b.hs .Ld_vloop2
.Ld_vtail:
    cbz w12, .Ld_loop
    ldp w0, w16, [x13], #8
    add w16, w16, #5
    cmp w16, #4
    b.hs .Ld_loop
    sub w16, w0, w2
    tst w0, #15
    ccmp w16, w14, #2, eq
    b.hs .Ld_loop
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_loop
    bl .Ld_mark_unmarked
    b .Ld_loop

.Ld_empty:
    mov w17, #0
.Ld_exit:
    mov w22, w17
    str w5, [x1, #12]
    str w7, [x1, #20]
    str w8, [x1, #32]
    ldp x6, x7, [x24, #16]
    ldp x8, x12, [x24, #32]
    ldp x13, x30, [x24, #48]
    ldp x4, x5, [x24], #64
    ret

.Ld_mark:
    sub w16, w0, w2
    tst w0, #15
    ccmp w16, w14, #2, eq
    b.hs .Ld_ret
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_ret
.Ld_mark_unmarked:
    orr w11, w11, #0x100
    str w11, [x10]
    lsr w16, w16, #12
    ldr w16, [x3, w16, uxtw #2]
    and w11, w11, #0xff
    tbz w16, #28, .Ld_small
    lsl w16, w16, #12
    b .Ld_add
.Ld_small:
    and w16, w16, #0xff
    ldr w16, [x9, w16, uxtw #2]
.Ld_add:
    cmp w11, #3
    add w7, w7, w16
    b.lo .Ld_ret
    cmp w5, w6
    b.hs .Ld_lost
    str w0, [x20, w5, uxtw]
    add w5, w5, #4
.Ld_ret:
    ret
.Ld_lost:
    ldr w11, [x10]
    orr w11, w11, #0x200
    str w11, [x10]
    mov w16, #1
    str w16, [x1, #24]
    ret

// SWEEP-FAST ( page size count head -- head' live )
sweep_fast:
    ldp w2, w1, [x23], #8           // w2=count, w1=size
    ldr w0, [x23]                   // w0=page
    mov w3, #0                      // w3=live
    cbz w2, .Ls_done
    add x4, x20, w0, uxtw
    ldr w5, [x4]
    subs w2, w2, #1
    b.eq .Ls_last
.Ls_loop:
    ldr w6, [x4, w1, uxtw]          // pipeline next header
    prfm pstl1keep, [x4, #128]
    tbz w5, #8, .Ls_dead
    bic w5, w5, #0x100
    str w5, [x4]
    add w3, w3, #1
    add w0, w0, w1
    add x4, x4, w1, uxtw
    mov w5, w6
    subs w2, w2, #1
    b.ne .Ls_loop
    b .Ls_last
.Ls_dead:
    stp wzr, w22, [x4]
    mov w22, w0
    add w0, w0, w1
    add x4, x4, w1, uxtw
    mov w5, w6
    subs w2, w2, #1
    b.ne .Ls_loop
.Ls_last:
    tbz w5, #8, .Ls_last_dead
    bic w5, w5, #0x100
    str w5, [x4]
    add w3, w3, #1
    b .Ls_done
.Ls_last_dead:
    stp wzr, w22, [x4]
    mov w22, w0
.Ls_done:
    str w22, [x23]
    mov w22, w3
    ret

// RTRUE ( x0 -> w0: -1 truthy, 0 falsy )
// Handles UNDEF/NULL/BOOL/INT/OBJ/STR/SYM/DOUBLE inline; only BigInt/%HOLE/%MINE/flattened-rope go to RSLOW.
rtrue:
    lsr x9, x0, #32
    add w9, w9, #8                  // -8.. -1 -> 0..7; -9 -> -1; double -> >= 8
    cmp w9, #2
    b.ls .Lrt_w                     // UNDEF(0), NULL(0), BOOL(0/1)
    cmp w9, #7
    b.eq .Lrt_w                     // INT
    b.hi .Lrt_dbl_or_hole
    cmp w9, #6
    b.eq .Lrt_obj                   // %OBJ
    cmp w9, #5
    b.eq .Lrt_str                   // %STR
    cmp w9, #4
    b.eq .Lrt_true                  // %SYM
    b .Lrt_slow                     // %MINE
.Lrt_dbl_or_hole:
    cmn w9, #1                      // %HOLE (-9 + 8 = -1)
    b.eq .Lrt_slow
    fmov d0, x0
    fabs d0, d0
    fcmp d0, #0.0
    csetm w0, gt
    ret
.Lrt_obj:
    add x10, x20, w0, uxtw
    ldrb w9, [x10]
    cmp w9, #0x1f                   // %BIGINT
    b.eq .Lrt_slow
.Lrt_true:
    mov w0, #-1
    ret
.Lrt_str:
    add x10, x20, w0, uxtw
    ldp w9, w10, [x10]              // w9=hdr, w10=len
    cbnz w10, .Lrt_true
    and w9, w9, #0xff
    cmp w9, #3                      // %ROPE (flattened has len=0)
    b.eq .Lrt_slow
    mov w0, #0
    ret
.Lrt_w:
    cmp w0, #0
    csetm w0, ne
    ret
.Lrt_slow:
    mov w16, #0x1311
    ldr w17, [x29, #184]
    add x17, x20, x17
    br x17

// RGREY ( w17: heap address being overwritten while GREYING != 0 )
// Skips RSLOW unless the overwritten value is an unmarked heap pointer.
rgrey:
    add x9, x20, w17, uxtw
    ldp w10, w11, [x9]              // old lo, old hi
    add w11, w11, #5
    cmp w11, #4
    b.hs .Lrg_ret
    ldr w9, [x29, #36]              // GC-STATE
    add x9, x20, w9, uxtw
    ldr w11, [x9, #0x0c]            // HEAP0
    ldr w16, [x9, #0xe8]            // HEAP-BYTES
    sub w11, w10, w11
    tst w10, #15
    ccmp w11, w16, #2, eq
    b.hs .Lrg_ret
    add x9, x20, w10, uxtw
    ldr w11, [x9]
    tbnz w11, #8, .Lrg_ret
    mov w16, #0x2628
    ldr w9, [x29, #184]
    add x9, x20, x9
    br x9
.Lrg_ret:
    ret

// JCALL and RCALL with early address calculation for Cortex-A53 scheduling.
jcall:
    sub x0, x26, x22, lsl #3
    ldur x0, [x0, #-16]
rcall:
    lsr x1, x0, #32
    add x0, x20, w0, uxtw
    cmn w1, #2
    b.ne .Lcall_slow
    ldrb w1, [x0]
    cmp w1, #18
    b.ne .Lcall_slow
    ldr w17, [x0, #16]
    add x17, x20, x17
    add x17, x17, #4
    br x17
.Lcall_slow:
    ldr w17, [x29, #168]
    add x17, x20, x17
    br x17
