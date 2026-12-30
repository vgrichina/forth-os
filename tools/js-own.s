// Fast read-only ARM64 paths for OWN and LOOKUP in web/jsval.fth.
// X20 = Forth RAM base, W22 = TOS, X23 = Forth data stack.
.text

// JS-OWN-FAST ( key o -- a attr status )
// status = -1: found (a, attr); 0: definitely absent; 1: retry in Forth.
js_own_fast:
    ldr w0, [x23]                   // w0 = key
    mov w1, w22                     // w1 = o
    tbnz w0, #0, .Lo_retry          // index key
    add x2, x20, w1, uxtw
    ldp w3, w4, [x2]                // w3 = o_hdr, w4 = shape
    add x5, x20, w4, uxtw
    ldr w6, [x5, #28]               // sflags
    tbnz w6, #4, .Lo_retry          // ASKS? (host object)
    ldr w7, [x5, #24]               // ktable
    cbz w7, .Lo_chain
    add x8, x20, w7, uxtw
    ldr w9, [x8, #4]                // table capacity (power of 2)
    sub w9, w9, #1                  // mask
    mov w10, #0x79b1
    movk w10, #0x9e37, lsl #16
    eor w11, w0, w0, lsr #5
    mul w11, w11, w10
    eor w11, w11, w11, lsr #15
    add x8, x8, #16
.Lo_probe:
    and w11, w11, w9
    ldr x12, [x8, w11, uxtw #3]
    cbz w12, .Lo_miss
    cmp w12, w0
    b.eq .Lo_thit
    add w11, w11, #1
    b .Lo_probe
.Lo_thit:
    lsr x7, x12, #32                // place
    b .Lo_found
.Lo_chain:
    tbnz w6, #0, .Lo_miss           // dict without table
    ldr w7, [x5, #20]               // places
    cmp w7, #12
    b.hi .Lo_retry                  // needs BUILD-TABLE
    mov x8, x5
.Lo_walk:
    ldr w9, [x8, #8]                // before
    cbz w9, .Lo_miss
    ldr w10, [x8, #12]              // newkey
    cmp w10, w0
    b.eq .Lo_chit
    add x8, x20, w9, uxtw
    b .Lo_walk
.Lo_chit:
    ldr w7, [x8, #16]               // place
.Lo_found:
    lsr w8, w7, #24                 // attr
    and w7, w7, #0xffffff           // idx
    ubfx w9, w3, #16, #8            // cap
    cmp w7, w9
    b.hs .Lo_more
    add w1, w1, #16
    add w1, w1, w7, lsl #3
    b .Lo_ok
.Lo_more:
    ldr w10, [x2, #8]               // more
    sub w7, w7, w9
    add w1, w10, #8
    add w1, w1, w7, lsl #3
.Lo_ok:
    str w1, [x23]                   // a
    str w8, [x23, #-4]!             // attr
    mov w22, #-1
    ret
.Lo_miss:
    and w9, w3, #0xff
    cmp w9, #0x14                   // %BOXED
    b.eq .Lo_retry
    cmp w9, #0x12                   // %FUNC
    b.ne .Lo_absent
    tbz w3, #25, .Lo_retry          // uncompleted %FUNC
.Lo_absent:
    str wzr, [x23]
    str wzr, [x23, #-4]!
    mov w22, wzr
    ret
.Lo_retry:
    str wzr, [x23]
    str wzr, [x23, #-4]!
    mov w22, #1
    ret

// JS-LOOKUP-FAST ( key o -- o' a attr status )
// status = -1: found on o' at (a, attr); 0: absent; 1: retry Forth at o'.
js_lookup_fast:
    ldr w0, [x23]                   // w0 = key
    mov w1, w22                     // w1 = o
    cbz w1, .Ll_absent
    tbnz w0, #0, .Ll_retry          // index key
    mov w10, #0x79b1
    movk w10, #0x9e37, lsl #16
.Ll_loop:
    add x2, x20, w1, uxtw
    ldp w3, w4, [x2]                // w3 = o_hdr, w4 = shape
    add x5, x20, w4, uxtw
    ldr w6, [x5, #28]               // sflags
    tst w6, #0x30                   // ASKS? | PROXY?
    b.ne .Ll_retry
    ldr w7, [x5, #24]               // ktable
    cbz w7, .Ll_chain
    add x8, x20, w7, uxtw
    ldr w9, [x8, #4]
    sub w9, w9, #1
    eor w11, w0, w0, lsr #5
    mul w11, w11, w10
    eor w11, w11, w11, lsr #15
    add x8, x8, #16
.Ll_probe:
    and w11, w11, w9
    ldr x12, [x8, w11, uxtw #3]
    cbz w12, .Ll_miss
    cmp w12, w0
    b.eq .Ll_thit
    add w11, w11, #1
    b .Ll_probe
.Ll_thit:
    lsr x7, x12, #32
    b .Ll_found
.Ll_chain:
    tbnz w6, #0, .Ll_miss
    ldr w7, [x5, #20]
    cmp w7, #12
    b.hi .Ll_retry
    mov x8, x5
.Ll_walk:
    ldr w9, [x8, #8]
    cbz w9, .Ll_miss
    ldr w11, [x8, #12]
    cmp w11, w0
    b.eq .Ll_chit
    add x8, x20, w9, uxtw
    b .Ll_walk
.Ll_chit:
    ldr w7, [x8, #16]
.Ll_found:
    lsr w8, w7, #24                 // attr
    and w7, w7, #0xffffff           // idx
    ubfx w9, w3, #16, #8            // cap
    cmp w7, w9
    b.hs .Ll_more
    add w12, w1, #16
    add w12, w12, w7, lsl #3
    b .Ll_ok
.Ll_more:
    ldr w11, [x2, #8]
    sub w7, w7, w9
    add w12, w11, #8
    add w12, w12, w7, lsl #3
.Ll_ok:
    str w1, [x23]                   // o'
    stp w8, w12, [x23, #-8]!        // [x23]=attr, [x23+4]=a
    mov w22, #-1
    ret
.Ll_miss:
    and w9, w3, #0xff
    cmp w9, #0x14                   // %BOXED
    b.eq .Ll_retry
    cmp w9, #0x12                   // %FUNC
    b.ne .Ll_proto
    tbz w3, #25, .Ll_retry          // uncompleted %FUNC
.Ll_proto:
    ldr w1, [x5, #4]                // shape PROTO
    cbnz w1, .Ll_loop
.Ll_absent:
    str wzr, [x23]
    stp wzr, wzr, [x23, #-8]!
    mov w22, wzr
    ret
.Ll_retry:
    str w1, [x23]                   // o'
    stp wzr, wzr, [x23, #-8]!
    mov w22, #1
    ret

// JS-SHAPE-WITH ( proto before key attr shapes -- sh -1 | 0 )
js_shape_with:
    ldp w3, w2, [x23], #8           // w3=attr, w2=key
    ldp w1, w0, [x23], #8           // w1=before, w0=proto
    cmp w1, #0
    csel w4, w0, w1, eq
    eor w5, w3, w4, lsr #4
    mov w6, #31
    mul w5, w5, w6
    eor w5, w2, w5
    eor w5, w5, w5, lsr #9
    mov w6, #0x79b1
    movk w6, #0x9e37, lsl #16
    mul w5, w5, w6
    eor w5, w5, w5, lsr #15
    add x7, x20, w22, uxtw
    ldr w8, [x7, #4]
    sub w8, w8, #1
    add x7, x7, #16
.Lsh_loop:
    and w5, w5, w8
    ldr w9, [x7, w5, uxtw #2]
    cbz w9, .Lsh_miss
    cmp w9, #1
    b.ls .Lsh_next
    add x10, x20, w9, uxtw
    ldp w11, w12, [x10, #4]
    ldp w13, w14, [x10, #12]
    cmp w13, w2
    ccmp w12, w1, #0, eq
    ccmp w11, w0, #0, eq
    b.ne .Lsh_next
    cmp w3, w14, lsr #24
    b.eq .Lsh_hit
.Lsh_next:
    add w5, w5, #1
    b .Lsh_loop
.Lsh_hit:
    str w9, [x23, #-4]!
    mov w22, #-1
    ret
.Lsh_miss:
    mov w22, wzr
    ret

// JS-ARG ( i -- lo hi ) fast path for ARG using JCTX+20 (&ARGC#).
js_arg:
    ldr w0, [x29, #20]
    ldr w1, [x20, w0, uxtw]
    cmp w22, w1
    b.hs .Larg_undef
    add w0, w22, #2
    add x0, x28, w0, uxtw #3
    ldp w1, w22, [x0]
    str w1, [x23, #-4]!
    ret
.Larg_undef:
    str wzr, [x23, #-4]!
    mov w22, #-8
    ret
