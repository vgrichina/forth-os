// Helpers used to cross the Wasm/JS boundary.
// X20 is the Forth memory base, W22 is the cached top of stack,
// X23 is the Forth data stack and X26 is the rooted JavaScript stack.
.text

// WB-I32-ARGS ( address stride count -- )
// The caller checks JS stack capacity and uses an already checked Wasm spill.
wb_i32_args:
    ldp w1, w0, [x23], #8
    add x0, x20, w0, uxtw
    cbz w22, 2f
1:
    ldr w2, [x0]
    add x0, x0, w1, uxtw
    orr x2, x2, #0xffffffff00000000
    str x2, [x26], #8
    subs w22, w22, #1
    b.ne 1b
2:
    ldr w22, [x23], #4
    ret

// WB-DENSE ( value -- first count )
// This is QUICK? plus ELEMS/LENGTH. It accepts only a tagged array whose
// storage is dense and long enough. A rejected view returns 0 0.
wb_dense:
    cmn w22, #2                 // %OBJ
    b.ne 2f
    ldr w0, [x23]
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    cmp w1, #0x11               // %ARRAY
    b.ne 2f
    ldr w1, [x0, #4]            // SHAPE
    add x1, x20, w1, uxtw
    ldr w1, [x1, #28]           // SFLAGS
    tst w1, #7
    b.ne 2f
    ldp w1, w2, [x0, #12]       // ELEMS and LENGTH
    add x0, x20, w1, uxtw
    ldp w3, w4, [x0]            // backing storage flags and capacity
    tbnz w3, #31, 2f
    cmp w2, w4
    b.hi 2f
    add w1, w1, #8
    str w1, [x23]
    mov w22, w2
    ret
2:
    str wzr, [x23]
    mov w22, wzr
    ret

// WB-U8-VIEW ( value -- address bytes flag )
// The Uint8Array case of BYTES-OF. Other kinds cannot be linear-memory views.
wb_u8_view:
    cmn w22, #2                 // %OBJ
    b.ne 2f
    ldr w0, [x23]
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    cmp w1, #0x1e               // %TYPED
    b.ne 2f
    ldr w1, [x0, #24]           // typed view kind (zero-based)
    cmp w1, #1                  // Uint8
    b.ne 2f
    ldp w1, w0, [x0, #16]       // length and raw address
    stp w1, w0, [x23, #-4]!
    mov w22, #-1
    ret
2:
    stp wzr, wzr, [x23, #-4]!
    mov w22, wzr
    ret

// WB-SAVE-FRAME ( fields frame -- )
// Copy the eight runner cells to the already checked continuation frame.
// Field addresses come from WB-SAVE-FIELDS in order, never from Wasm.
wb_save_frame:
    ldr w0, [x23], #4
    add x0, x20, w0, uxtw
    add x1, x20, w22, uxtw
    mov w2, #4
1:
    ldp w3, w4, [x0], #8
    ldr w3, [x20, w3, uxtw]
    ldr w4, [x20, w4, uxtw]
    stp w3, w4, [x1], #8
    subs w2, w2, #1
    b.ne 1b
    ldr w22, [x23], #4
    ret

// WB-SAME-VIEWS ( ctx argc -- flag )
// Verify arg[3][0] is still the bound Uint8Array (matching [ctx+0x30])
// and refresh [ctx+0x78] with the dense view of arg[14].
wb_same_views:
    ldr w7, [x23], #4
    cmp w22, #15
    b.lo 3f
    add x7, x20, w7, uxtw
    ldp w0, w1, [x28, #0x28]    // arg[3]
    cmn w1, #2                  // %OBJ
    b.ne 3f
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    cmp w1, #0x11               // %ARRAY
    b.ne 3f
    ldr w1, [x0, #4]            // SHAPE
    add x1, x20, w1, uxtw
    ldr w1, [x1, #28]           // SFLAGS
    tst w1, #7
    b.ne 3f
    ldp w1, w2, [x0, #12]       // ELEMS, LENGTH
    cbz w2, 3f
    add x0, x20, w1, uxtw
    ldp w3, w4, [x0]            // backing flags, capacity
    tbnz w3, #31, 3f
    cmp w2, w4
    b.hi 3f
    ldp w0, w1, [x0, #8]        // elem[0]
    cmn w1, #2                  // %OBJ
    b.ne 3f
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    cmp w1, #0x1e               // %TYPED
    b.ne 3f
    ldr w1, [x0, #24]           // typed view kind
    cmp w1, #1                  // Uint8
    b.ne 3f
    ldp w1, w0, [x0, #16]       // size, base
    ldp w2, w3, [x7, #0x30]     // WM-BASE, WM-SIZE
    cmp w0, w2
    ccmp w1, w3, #0, eq
    b.ne 3f
    ldp w0, w1, [x28, #0x80]    // arg[14]
    cmn w1, #2                  // %OBJ
    b.ne 2f
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    cmp w1, #0x11               // %ARRAY
    b.ne 2f
    ldr w1, [x0, #4]
    add x1, x20, w1, uxtw
    ldr w1, [x1, #28]
    tst w1, #7
    b.ne 2f
    ldp w1, w2, [x0, #12]       // ELEMS, LENGTH
    add x0, x20, w1, uxtw
    ldp w3, w4, [x0]
    tbnz w3, #31, 2f
    cmp w2, w4
    b.hi 2f
    add w1, w1, #8
    stp w1, w2, [x7, #0x78]
    mov w22, #-1
    ret
2:
    stp wzr, wzr, [x7, #0x78]
    mov w22, #-1
    ret
3:
    mov w22, wzr
    ret

// WB-PUSH-IMPORT ( ctx -- argc )
// Publish depth and host marker on WB-STACK, push live JS import,
// undefined, and boxed i32 arguments onto the rooted JS stack.
wb_push_import:
    add x0, x20, w22, uxtw
    ldr w1, [x0]                // WB-STACK
    add x1, x20, w1, uxtw
    ldr w2, [x0, #0x40]         // WB-DEPTH
    mov w3, #-1
    str w2, [x1]
    str w3, [x1, #0x10]
    ldr x1, [x0, #0x98]         // live JS import value
    movn x2, #8, lsl #32
    add x2, x2, #1              // JUNDEF
    stp x1, x2, [x26], #16
    ldr w22, [x0, #0x88]        // argc
    cbz w22, 2f
    ldr w1, [x0, #0x90]         // spill addr offset
    add x1, x20, w1, uxtw
    mov w3, w22
1:
    ldr w2, [x1], #8
    orr x2, x2, #0xffffffff00000000
    str x2, [x26], #8
    subs w3, w3, #1
    b.ne 1b
2:
    ret
