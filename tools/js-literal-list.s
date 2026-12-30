// Probe the existing string-array literal includes fast path.
// The two JavaScript values are a private array of string literals and a
// search value. Finish when identity, length, or flat Latin-1 bytes settle
// the answer. A retry leaves both JavaScript values for full comparison.
.text
js_literal_list:
    ldp x0, x1, [x26, #-16]
    lsr x2, x1, #32
    cmn w2, #3                       // %STR
    b.ne no
    add x2, x20, w0, uxtw
    ldp w9, w10, [x2, #12]           // ELEMS and LENGTH
    cmp w10, #32
    b.hi retry
    cbz w10, no
    add x3, x20, w1, uxtw
    ldrb w12, [x3]                   // kind: %LATIN = 1
    ldr w11, [x3, #4]                // UTF-16 length, including ropes
    add x9, x20, w9, uxtw
    add x9, x9, #8
again:
    sub w10, w10, #1
    ldr x2, [x9, w10, uxtw #3]
    cmp x2, x1
    b.eq yes
    add x4, x20, w2, uxtw
    ldr w5, [x4, #4]
    cmp w5, w11
    b.ne next
    cmp w12, #1
    b.ne retry
    ldrb w5, [x4]
    cmp w5, #1
    b.ne retry
    cbz w11, yes
    add x5, x3, #12
    add x6, x4, #12
    mov w7, w11
cmp_loop:
    sub w7, w7, #1
    ldrb w13, [x5, w7, uxtw]
    ldrb w14, [x6, w7, uxtw]
    cmp w13, w14
    b.ne next
    cbnz w7, cmp_loop
    b yes
next:
    cbnz w10, again
no:
    mov w0, wzr
    b finish
yes:
    mov w0, #1
finish:
    mov x2, #-6                      // %BOOL
    orr x0, x0, x2, lsl #32
    str x0, [x26, #-16]
    sub x26, x26, #8
    str w22, [x23, #-4]!
    mov w22, wzr
    ret
retry:
    str w22, [x23, #-4]!
    mov w22, #1
    ret

// Register variant for jsarm.fth: x0 = blueprint array, x1 = search value,
// w2 = compile-time length bitmask (bit min(len,31)), w3 = first-byte mask (bit c0&31, or -1).
// Returns tagged %BOOL in x0. Clobbers only x2, x3, x9-x11, x16, x17.
r_literal_list:
    lsr x16, x1, #32
    cmn w16, #3                      // %STR
    b.ne .Lr_no
    add x9, x20, w1, uxtw
    ldr w10, [x9, #4]                // UTF-16 length (works for Latin, Wide, Rope)
    cmp w10, #31
    mov w16, #31
    csel w16, w10, w16, lo
    lsr w16, w2, w16
    tbz w16, #0, .Lr_no
    ldrb w16, [x9]                   // kind: %LATIN = 1
    cmp w16, #1
    b.ne .Lr_array
    cbz w10, .Lr_array
    ldrb w17, [x9, #12]
    lsr w17, w3, w17
    tbz w17, #0, .Lr_no
.Lr_array:
    add x2, x20, w0, uxtw
    ldp w16, w3, [x2, #12]           // ELEMS and LENGTH
    cmp w3, #32
    b.hi .Lr_retry
    cbz w3, .Lr_no
    add x9, x9, #12                  // search bytes; kind at -12, len at -8
    add x2, x20, w16, uxtw
    add x2, x2, #8
.Lr_again:
    sub w3, w3, #1
    ldr x16, [x2, w3, uxtw #3]
    cmp x16, x1
    b.eq .Lr_yes
    add x11, x20, w16, uxtw
    ldr w17, [x11, #4]
    cmp w17, w10
    b.ne .Lr_next
    ldurb w16, [x9, #-12]
    ldrb w17, [x11]
    cmp w16, #1
    ccmp w17, #1, #0, eq
    b.ne .Lr_retry
    cbz w10, .Lr_yes
    add x11, x11, #12
.Lr_cmp:
    sub w10, w10, #1
    ldrb w16, [x9, w10, uxtw]
    ldrb w17, [x11, w10, uxtw]
    cmp w16, w17
    b.ne .Lr_mismatch
    cbnz w10, .Lr_cmp
    b .Lr_yes
.Lr_mismatch:
    ldur w10, [x9, #-8]
.Lr_next:
    cbnz w3, .Lr_again
.Lr_no:
    mov x0, #-6
    lsl x0, x0, #32
    ret
.Lr_yes:
    mov x0, #-6
    lsl x0, x0, #32
    orr x0, x0, #1
    ret
.Lr_retry:
    mov w16, #0x2a02                 // SLOW(0x2a, 2 args, result in x0)
    ldr w9, [x29, #184]
    add x9, x20, x9
    br x9

// Register variant for jsarm.fth: x0 = receiver, x1 = literal prefix.
// Returns tagged %BOOL in x0, or 0 to request the Forth fallback.
// Clobbers only x2, x3, x9-x11, x16, x17.
r_starts_literal:
    lsr x16, x0, #32
    cmn w16, #3                      // %STR
    b.ne .Ls_retry
    add x2, x20, w0, uxtw
    add x3, x20, w1, uxtw
    ldrb w16, [x2]
    ldrb w17, [x3]
    cmp w16, #1                      // %LATIN
    ccmp w17, #1, #0, eq
    b.ne .Ls_retry
    ldr w9, [x2, #4]
    ldr w10, [x3, #4]
    cmp w9, w10
    b.lo .Ls_no
    cbz w10, .Ls_yes
    add x2, x2, #12
    add x3, x3, #12
    mov w11, #0
    cmp w10, #4
    b.lo .Ls_cmp
    ldr w16, [x2]
    ldr w17, [x3]
    cmp w16, w17
    b.ne .Ls_no
    mov w11, #4
    cmp w11, w10
    b.eq .Ls_yes
.Ls_cmp:
    ldrb w16, [x2, w11, uxtw]
    ldrb w17, [x3, w11, uxtw]
    cmp w16, w17
    b.ne .Ls_no
    add w11, w11, #1
    cmp w11, w10
    b.lo .Ls_cmp
.Ls_yes:
    mov x0, #-6
    lsl x0, x0, #32
    orr x0, x0, #1
    ret
.Ls_no:
    mov x0, #-6
    lsl x0, x0, #32
    ret
.Ls_retry:
    mov x0, #0
    ret
