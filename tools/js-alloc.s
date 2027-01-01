// ARM64 GC and allocation primitives for web/js64.fth and web/jsheap.fth.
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
    cbz w4, .La_slow

    add x5, x20, w4, uxtw
    ldr w6, [x5, #4]
    ldr w8, [x0]                    // MARKING
    ldr w9, [x2, #0x10]             // SIZES[class]
    mov w7, w22                     // kind (zero-extended into x7)
    mov w22, w4
    add x23, x23, #4
    str w6, [x2, #0x50]             // unlink free cell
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

// ARM-V! ( lo hi a -- ) fast path for V! when GREYING is zero.
arm_vstore:
    ldr w0, [x29, #16]              // GREYING
    cbnz w0, .Lv_slow
    add x0, x20, w22, uxtw
    ldp w2, w3, [x23], #8           // w2 = hi, w3 = lo
    stp w3, w2, [x0]
    ldr w22, [x23], #4
    ret
.Lv_slow:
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
    sub w8, w8, #1
    sub w5, w5, #4
    ldr w17, [x20, w5, uxtw]
    add x13, x20, w17, uxtw
    ldr w15, [x13]
    and w11, w15, #0xff
    cmp w11, #0x10
    b.lo .Ld_nonobj
    cmp w11, #0x1c                  // %HOST -> Forth SCAN
    b.eq .Ld_exit

    // Object: SHAPE (+4), OVER (+8), ELEMS (+12), values (+16, count in hdr[23:16])
    ldr w0, [x13, #4]
    bl .Ld_mark
    ldr w0, [x13, #8]
    cbz w0, 1f
    bl .Ld_mark
1:  ldr w0, [x13, #12]
    cbz w0, 2f
    bl .Ld_mark
2:  ubfx w12, w15, #16, #8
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

.Ld_vals:
    cbz w12, .Ld_loop
.Ld_vloop:
    ldp w0, w16, [x13], #8
    add w16, w16, #5
    cmp w16, #4
    b.hs .Ld_vnext
    sub w16, w0, w2
    cmp w16, w14
    b.hs .Ld_vnext
    tst w0, #15
    b.ne .Ld_vnext
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_vnext
    bl .Ld_mark_unmarked
.Ld_vnext:
    subs w12, w12, #1
    b.ne .Ld_vloop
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
    cmp w16, w14
    b.hs .Ld_ret
    tst w0, #15
    b.ne .Ld_ret
    add x10, x20, w0, uxtw
    ldr w11, [x10]
    tbnz w11, #8, .Ld_ret
.Ld_mark_unmarked:
    orr w11, w11, #0x100
    str w11, [x10]
    lsr w16, w16, #12
    ldr w16, [x3, w16, uxtw #2]
    tbz w16, #28, .Ld_small
    lsl w16, w16, #12
    b .Ld_add
.Ld_small:
    and w16, w16, #0xff
    ldr w16, [x9, w16, uxtw #2]
.Ld_add:
    add w7, w7, w16
    and w11, w11, #0xff
    cmp w11, #3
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
