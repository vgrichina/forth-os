// Probe the existing string-array literal includes fast path.
// The two JavaScript values are a private array of string literals and a
// search value. Finish when identity or length settles the answer.
// A retry leaves both JavaScript values for the full string comparison.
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
    add x2, x20, w1, uxtw
    ldr w11, [x2, #4]                // UTF-16 length, including ropes
    add x9, x20, w9, uxtw
    add x9, x9, #8
again:
    sub w10, w10, #1
    ldr x2, [x9, w10, uxtw #3]
    cmp w2, w1
    b.eq yes
    add x2, x20, w2, uxtw
    ldr w2, [x2, #4]
    cmp w2, w11
    b.eq retry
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
