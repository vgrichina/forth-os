// ARM64 CODE for JS-NAME-RUN (source length wide? -- count).
// Read bounded Latin-1 or UTF-16 chars. The masks contain ASCII identifier
// continuations. Escape processing and all non-ASCII names stay in jslex.fth.
.text
.globl js_name_run
js_name_run:
    ldp     w1, w0, [x23], #8
    add     x0, x20, x0
    mov     w2, w22
    mov     w22, wzr
    cbz     w1, 4f

    movz    x5, #0x0010, lsl #32         // '$'
    movk    x5, #0x03ff, lsl #48         // '0' through '9'
    movz    x6, #0xfffe                  // 'A' through 'Z', '_'
    movk    x6, #0x87ff, lsl #16
    movk    x6, #0xfffe, lsl #32         // 'a' through 'z'
    movk    x6, #0x07ff, lsl #48
1:
    cbz     w2, 2f
    ldrh    w3, [x0, w22, uxtw #1]
    b       3f
2:
    ldrb    w3, [x0, w22, uxtw]
3:
    cmp     w3, #0x7f
    b.hi    4f
    cmp     w3, #0x40
    csel    x4, x5, x6, lo
    lsr     x4, x4, x3
    tbz     x4, #0, 4f
    add     w22, w22, #1
    subs    w1, w1, #1
    b.ne    1b
4:

// JS-STRING-RUN (source length wide? quote -- count).
// Stop before a closing quote, an escape, a CR/LF or the end of the source.
.globl js_string_run
js_string_run:
    ldp     w2, w1, [x23], #8
    ldr     w0, [x23], #4
    add     x0, x20, x0
    mov     w4, w22
    mov     w22, wzr
    cbz     w1, 4f
1:
    cbz     w2, 2f
    ldrh    w3, [x0, w22, uxtw #1]
    b       3f
2:
    ldrb    w3, [x0, w22, uxtw]
3:
    cmp     w3, w4
    b.eq    4f
    cmp     w3, #0x5c
    b.eq    4f
    cmp     w3, #0x0a
    b.eq    4f
    cmp     w3, #0x0d
    b.eq    4f
    add     w22, w22, #1
    subs    w1, w1, #1
    b.ne    1b
4:

// JS-BYTES-HASH (source length -- hash), the byte hash of jslex.fth.
.globl js_bytes_hash
js_bytes_hash:
    ldr     w0, [x23], #4
    add     x0, x20, x0
    movz    w1, #0x9dc5
    movk    w1, #0x811c, lsl #16
    movz    w2, #0x0193
    movk    w2, #0x0100, lsl #16
    cbz     w22, 2f
1:
    ldrb    w3, [x0], #1
    eor     w1, w1, w3
    mul     w1, w1, w2
    subs    w22, w22, #1
    b.ne    1b
2:
    cmp     w1, #0
    cinc    w22, w1, eq

// JS-DECIMAL-RUN (source length wide? -- value digits).
// Accept a digit run only when it fits a signed 32-bit integer and has
// no leading zero. The lexer still decides whether a suffix follows.
.globl js_decimal_run
js_decimal_run:
    ldp     w1, w0, [x23], #8
    add     x0, x20, x0
    mov     w2, w22
    mov     w22, wzr
    mov     w4, wzr
    mov     w5, #10
    movz    w6, #0xcccc
    movk    w6, #0x0ccc, lsl #16
    cbz     w1, 5f
1:
    cbz     w2, 2f
    ldrh    w3, [x0, w22, uxtw #1]
    b       3f
2:
    ldrb    w3, [x0, w22, uxtw]
3:
    sub     w3, w3, #0x30
    cmp     w3, #9
    b.hi    5f
    cbz     w22, 4f
    cbz     w4, 6f
4:
    cmp     w4, w6
    b.hi    6f
    madd    w4, w4, w5, w3
    tbnz    w4, #31, 6f
    add     w22, w22, #1
    subs    w1, w1, #1
    b.ne    1b
5:
    str     w4, [x23, #-4]!
    b       7f
6:
    mov     w22, wzr
    str     wzr, [x23, #-4]!
7:
