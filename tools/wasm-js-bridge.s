// Helpers used to cross the Wasm/JS boundary.
// X20 is the Forth memory base, W22 is the cached top of stack,
// X23 is the Forth data stack, X26 is the rooted JavaScript stack,
// X28 is FP@ (current JS frame), X29 is JCTX.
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
    ldr w5, [x0, #4]            // SHAPE
    ldp w6, w2, [x0, #12]       // ELEMS, LENGTH
    cmp w1, #0x11               // %ARRAY
    b.ne 3f
    cbz w2, 3f
    add x5, x20, w5, uxtw
    add x6, x20, w6, uxtw
    ldr w1, [x5, #28]           // SFLAGS
    ldp w3, w4, [x6]            // backing flags, capacity
    ldp w0, w5, [x6, #8]        // elem[0]
    tst w1, #7
    b.ne 3f
    tbnz w3, #31, 3f
    cmp w2, w4
    b.hi 3f
    cmn w5, #2                  // %OBJ
    b.ne 3f
    add x0, x20, w0, uxtw
    ldrb w4, [x0]               // %TYPED
    ldr w5, [x0, #24]           // typed view kind
    ldp w1, w0, [x0, #16]       // size, base
    ldp w2, w3, [x7, #0x30]     // WM-BASE, WM-SIZE
    cmp w4, #0x1e               // %TYPED
    ccmp w5, #1, #0, eq         // Uint8
    ccmp w0, w2, #0, eq         // base == WM-BASE
    ccmp w1, w3, #0, eq         // size == WM-SIZE
    b.ne 3f
    ldp w0, w1, [x28, #0x80]    // arg[14]
    cmn w1, #2                  // %OBJ
    b.ne 2f
    add x0, x20, w0, uxtw
    ldrb w1, [x0]
    ldr w5, [x0, #4]
    ldp w6, w2, [x0, #12]       // ELEMS, LENGTH
    cmp w1, #0x11               // %ARRAY
    b.ne 2f
    add x5, x20, w5, uxtw
    add x0, x20, w6, uxtw
    ldr w1, [x5, #28]
    ldp w3, w4, [x0]
    tst w1, #7
    b.ne 2f
    tbnz w3, #31, 2f
    cmp w2, w4
    b.hi 2f
    add w6, w6, #8
    stp w6, w2, [x7, #0x78]
    mov w22, #-1
    ret
2:
    stp wzr, wzr, [x7, #0x78]
    mov w22, #-1
    ret
3:
    mov w22, wzr
    ret

// WB-TALLY ( stats -- reason watch? )
// Flush WB-FLY chain/leaf counts into Forth counters, reset them in WB-CTX,
// and return the exit reason with a watchdog flag (chains + leaves >= 64).
// stats: [0]=WB-CTX, [4]=WB-CHAINS, [8]=WB-RUNS, [12]=WB-LEAVES, [16]=WB-NATIVES
wb_tally:
    add x0, x20, w22, uxtw
    ldr w1, [x0]                // WB-CTX
    add x1, x20, w1, uxtw
    ldp w2, w3, [x1, #0x58]     // chains, leaves
    ldr w4, [x1, #0x54]         // reason
    stp wzr, wzr, [x1, #0x58]
    cbz w2, 1f
    ldp w5, w6, [x0, #4]        // &WB-CHAINS, &WB-RUNS
    ldr w7, [x20, w5, uxtw]
    ldr w8, [x20, w6, uxtw]
    add w7, w7, w2
    add w8, w8, w2
    str w7, [x20, w5, uxtw]
    str w8, [x20, w6, uxtw]
1:
    cbz w3, 2f
    ldp w5, w6, [x0, #12]       // &WB-LEAVES, &WB-NATIVES
    ldr w7, [x20, w5, uxtw]
    ldr w8, [x20, w6, uxtw]
    add w7, w7, w3
    add w8, w8, w3
    str w7, [x20, w5, uxtw]
    str w8, [x20, w6, uxtw]
2:
    str w4, [x23, #-4]!         // push reason
    add w2, w2, w3
    cmp w2, #64
    csetm w22, hs               // watch? (-1 if >= 64, else 0)
    ret

// WB-IMPORT-PRE ( cfg -- turn gc ret argc | -1 )
// Bump host/callback counters, check JS stack room, publish WB-DEPTH and host
// marker on WB-STACK, push live JS import + undefined + boxed i32 args to x26,
// and push (turn, gc, ret) to Forth stack with argc in TOS. Returns -1 on room overflow.
// cfg: [0]=WB-CTX, [4]=WB-HOSTS, [8]=WB-CALLBACKS, [12]=WB-KEPT,
//      [16]=WM-TURN, [20]=#GCS, [24]=ARGC#, [28]=WB-U8-CACHE
wb_import_pre:
    add x0, x20, w22, uxtw
    ldp w1, w2, [x0]            // WB-CTX, &WB-HOSTS
    ldr w3, [x0, #8]            // &WB-CALLBACKS
    add x1, x20, w1, uxtw       // x1 = WB-CTX
    ldr w4, [x20, w2, uxtw]
    ldr w5, [x20, w3, uxtw]
    ldp w6, w7, [x1, #0x88]     // argc, ret
    add w4, w4, #1
    add w5, w5, #1
    str w4, [x20, w2, uxtw]
    str w5, [x20, w3, uxtw]
    add w8, w6, #3
    add x8, x26, w8, uxtw #3
    ldr w9, [x29, #4]           // JCTX + 4 = JS stack limit
    add x9, x20, w9, uxtw
    cmp x8, x9
    b.hi 3f
    ldr w2, [x1]                // WB-STACK
    ldr w3, [x1, #0x40]         // WB-DEPTH
    add x2, x20, w2, uxtw
    mov w4, #-1
    str w3, [x2]
    str w4, [x2, #0x10]
    ldr x2, [x1, #0x98]         // live JS import value
    movn x3, #8, lsl #32
    add x3, x3, #1              // JUNDEF
    stp x2, x3, [x26], #16
    cbz w6, 2f
    ldr w2, [x1, #0x90]         // spill addr offset
    add x2, x20, w2, uxtw
    mov w3, w6
1:
    ldr w4, [x2], #8
    orr x4, x4, #0xffffffff00000000
    str x4, [x26], #8
    subs w3, w3, #1
    b.ne 1b
2:
    ldp w2, w3, [x0, #16]       // &WM-TURN, &#GCS
    ldr w4, [x20, w2, uxtw]     // turn
    ldr w5, [x20, w3, uxtw]     // gc
    str w4, [x23, #-4]!         // push turn
    stp w7, w5, [x23, #-8]!     // [x23]=ret, [x23,#4]=gc, [x23,#8]=turn
    mov w22, w6                 // TOS = argc
    ret
3:
    mov w22, #-1
    ret

// WB-IMPORT-POST ( turn gc ret cfg -- entry 0 | entry 1 | turn gc ret 2 | val ret 3 )
// Fast path after JCALL for WB-FAST-IMPORT: unboxes i32/void return, verifies
// turn/#GCS/views (using WB-U8-CACHE to skip Uint8Array chase), refreshes import
// view, updates WB-KEPT and host marker, stores result, and returns resume entry.
wb_import_post:
    add x0, x20, w22, uxtw
    ldr w11, [x23]              // ret
    cbz w11, 1f
    ldp w12, w13, [x26, #-8]    // JS return value (bits, tag)
    cmn w13, #1                 // %INT?
    b.ne 8f                     // non-int return -> status 2 (coerce in Forth)
    sub x26, x26, #8
    b 2f
1:
    sub x26, x26, #8            // JDROP
    mov w12, wzr
2:
    ldp w13, w14, [x23, #4]     // gc, turn
    ldp w1, w2, [x0, #16]       // &WM-TURN, &#GCS
    ldr w3, [x0, #24]           // &ARGC#
    ldr w1, [x20, w1, uxtw]
    ldr w2, [x20, w2, uxtw]
    ldr w3, [x20, w3, uxtw]
    cmp w1, w14
    ccmp w2, w13, #0, eq
    b.ne 9f
    cmp w3, #15
    b.lo 9f
    ldr w7, [x0]                // WB-CTX
    ldr w8, [x0, #28]           // WB-U8-CACHE
    add x7, x20, w7, uxtw
    add x8, x20, w8, uxtw
    ldp w1, w2, [x28, #0x28]    // arg[3]
    ldp w3, w4, [x28, #0x80]    // arg[14]
    cmn w2, #2                  // arg[3] == %OBJ?
    b.ne 9f
    add x1, x20, w1, uxtw
    ldrb w2, [x1]
    ldr w5, [x1, #4]            // arg[3] SHAPE
    ldp w6, w9, [x1, #12]       // arg[3] ELEMS, LENGTH
    cmp w2, #0x11               // %ARRAY?
    b.ne 9f
    cbz w9, 9f
    add x5, x20, w5, uxtw
    add x6, x20, w6, uxtw
    ldr w5, [x5, #28]           // arg[3] SFLAGS
    ldp w10, w13, [x6]          // arg[3] backing flags, cap
    ldr x14, [x6, #8]           // arg[3] elem[0] (64-bit JS value)
    ldr x15, [x8]               // cached u8 64-bit JS value
    tst w5, #7
    b.ne 9f
    tbnz w10, #31, 9f
    cmp w9, w13
    b.hi 9f
    cmp x14, x15
    b.ne 6f
3:
    cmn w4, #2                  // arg[14] == %OBJ?
    b.ne 4f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #4]            // arg[14] SHAPE
    ldp w6, w9, [x3, #12]       // arg[14] ELEMS, LENGTH
    cmp w4, #0x11               // %ARRAY?
    b.ne 4f
    add x5, x20, w5, uxtw
    add x10, x20, w6, uxtw
    ldr w5, [x5, #28]           // arg[14] SFLAGS
    ldp w13, w14, [x10]         // arg[14] backing flags, cap
    tst w5, #7
    b.ne 4f
    tbnz w13, #31, 4f
    cmp w9, w14
    b.hi 4f
    add w6, w6, #8
    stp w6, w9, [x7, #0x78]
    b 5f
4:
    stp wzr, wzr, [x7, #0x78]
5:
    ldp w2, w1, [x0, #8]        // &WB-CALLBACKS, &WB-KEPT
    ldr w3, [x7]                // WB-STACK
    ldr w4, [x7, #0x94]         // desc offset
    ldr w5, [x20, w1, uxtw]     // WB-KEPT @
    ldr w6, [x20, w2, uxtw]     // WB-CALLBACKS @
    add w5, w5, #1
    str w5, [x20, w1, uxtw]
    add x3, x20, w3, uxtw
    str wzr, [x3, #0x10]        // clear host marker
    cbz w11, 7f
    stp w12, wzr, [x7, #0xb8]   // store i32 result
7:
    add w4, w4, #12             // entry = desc_off + 12
    add x23, x23, #8
    str w4, [x23]               // NOS = entry
    tst w6, #0x3f               // WB-CALLBACKS @ 3F AND 0= ?
    cset w22, eq                // TOS = 1 if WATCH needed, else 0
    ret
6:
    lsr x1, x14, #32            // slow u8 verify when cache misses
    cmn w1, #2                  // %OBJ?
    b.ne 9f
    add x1, x20, w14, uxtw
    ldrb w2, [x1]
    ldr w5, [x1, #24]           // kind
    ldp w6, w9, [x1, #16]       // size, base
    ldp w10, w13, [x7, #0x30]   // WM-BASE, WM-SIZE
    cmp w2, #0x1e               // %TYPED?
    ccmp w5, #1, #0, eq         // Uint8?
    ccmp w9, w10, #0, eq        // base == WM-BASE?
    ccmp w6, w13, #0, eq        // size == WM-SIZE?
    b.ne 9f
    str x14, [x8]               // update WB-U8-CACHE
    b 3b
8:
    mov w22, #2
    ret
9:
    add x23, x23, #4            // leave (val ret 3) on stack
    stp w11, w12, [x23]         // [x23]=ret, [x23,#4]=val
    mov w22, #3
    ret

// WB-BIND-CHECK ( cfg -- flag )
// Fast replacement for WB-BIND-FAST?: checks GC/OTHER, compares args 1..14
// against WB-BOUND-ARGS, validates arg[2][0] == WB-BOUND-MAPV, validates
// arg[3][0] against WM-BASE/WM-SIZE (using WB-U8-CACHE), checks WB-MAP[0]
// bounds, and refreshes [WB-CTX + 0x78] from arg[14].
// cfg: [0]=WB-BOUND-GC, [4]=#GCS, [8]=WB-BOUND-OTHER, [12]=WM-OTHER,
//      [16]=WB-BOUND-ARGS, [20]=WB-BOUND-MAPV, [24]=WB-MAP, [28]=WF-FUNC#,
//      [32]=WB-ROOM, [36]=WB-CTX, [40]=WB-U8-CACHE, [44]=ARGC#
wb_bind_check:
    add x0, x20, w22, uxtw
    ldr w1, [x0, #44]           // &ARGC#
    ldr w1, [x20, w1, uxtw]
    cmp w1, #15
    b.lo 9f
    ldp w1, w2, [x0]            // &WB-BOUND-GC, &#GCS
    ldp w3, w4, [x0, #8]        // &WB-BOUND-OTHER, &WM-OTHER
    ldr w1, [x20, w1, uxtw]
    ldr w2, [x20, w2, uxtw]
    ldr w3, [x20, w3, uxtw]
    ldr w4, [x20, w4, uxtw]
    cmp w1, w2
    ccmp w3, w4, #0, eq
    b.ne 9f
    ldr w1, [x0, #16]           // WB-BOUND-ARGS
    add x1, x20, w1, uxtw
    add x1, x1, #8              // slots 1..14
    add x2, x28, #0x18          // arg[1]..arg[14]
    mov w3, #7
1:
    ldp x4, x5, [x1], #16
    ldp x6, x7, [x2], #16
    eor x4, x4, x6
    eor x5, x5, x7
    orr x4, x4, x5
    cbnz x4, 9f
    subs w3, w3, #1
    b.ne 1b
    // Validate arg[2] dense and elem[0] == WB-BOUND-MAPV
    ldp w1, w2, [x28, #0x20]    // arg[2]
    cmn w2, #2
    b.ne 9f
    add x1, x20, w1, uxtw
    ldrb w2, [x1]
    ldr w3, [x1, #4]            // SHAPE
    ldp w4, w5, [x1, #12]       // ELEMS, LENGTH
    cmp w2, #0x11
    b.ne 9f
    cbz w5, 9f
    add x3, x20, w3, uxtw
    add x4, x20, w4, uxtw
    ldr w3, [x3, #28]           // SFLAGS
    ldp w6, w7, [x4]            // flags, cap
    ldr x8, [x4, #8]            // arg[2][0]
    ldr w9, [x0, #20]           // WB-BOUND-MAPV
    ldr x9, [x20, w9, uxtw]
    tst w3, #7
    b.ne 9f
    tbnz w6, #31, 9f
    cmp w5, w7
    b.hi 9f
    cmp x8, x9
    b.ne 9f
    // Validate arg[3] dense and elem[0] matches WM-BASE/WM-SIZE
    ldr w10, [x0, #36]          // WB-CTX
    ldr w11, [x0, #40]          // WB-U8-CACHE
    add x10, x20, w10, uxtw
    add x11, x20, w11, uxtw
    ldp w1, w2, [x28, #0x28]    // arg[3]
    cmn w2, #2
    b.ne 9f
    add x1, x20, w1, uxtw
    ldrb w2, [x1]
    ldr w3, [x1, #4]
    ldp w4, w5, [x1, #12]
    cmp w2, #0x11
    b.ne 9f
    cbz w5, 9f
    add x3, x20, w3, uxtw
    add x4, x20, w4, uxtw
    ldr w3, [x3, #28]
    ldp w6, w7, [x4]
    ldr x8, [x4, #8]            // arg[3][0]
    ldr x9, [x11]               // WB-U8-CACHE
    tst w3, #7
    b.ne 9f
    tbnz w6, #31, 9f
    cmp w5, w7
    b.hi 9f
    cmp x8, x9
    b.ne 6f
2:
    // Validate WB-MAP[0] in [WF-FUNC#*12 + 4, WB-ROOM]
    ldp w1, w2, [x0, #24]       // &WB-MAP, &WF-FUNC#
    ldr w3, [x0, #32]           // &WB-ROOM
    ldr w1, [x20, w1, uxtw]     // WB-MAP @
    ldr w2, [x20, w2, uxtw]     // WF-FUNC# @
    ldr w3, [x20, w3, uxtw]     // WB-ROOM @
    ldr w1, [x20, w1, uxtw]     // WB-MAP @ @
    add w2, w2, w2, lsl #1      // 3 * WF-FUNC#
    add w2, wzr, w2, lsl #2     // 12 * WF-FUNC#
    add w2, w2, #4
    cmp w1, w2
    b.lo 9f
    cmp w1, w3
    b.hi 9f
    // Refresh [WB-CTX + 0x78] from arg[14]
    ldp w1, w2, [x28, #0x80]    // arg[14]
    cmn w2, #2
    b.ne 4f
    add x1, x20, w1, uxtw
    ldrb w2, [x1]
    ldr w3, [x1, #4]
    ldp w4, w5, [x1, #12]
    cmp w2, #0x11
    b.ne 4f
    add x3, x20, w3, uxtw
    add x6, x20, w4, uxtw
    ldr w3, [x3, #28]
    ldp w7, w8, [x6]
    tst w3, #7
    b.ne 4f
    tbnz w7, #31, 4f
    cmp w5, w8
    b.hi 4f
    add w4, w4, #8
    stp w4, w5, [x10, #0x78]
    mov w22, #-1
    ret
4:
    stp wzr, wzr, [x10, #0x78]
    mov w22, #-1
    ret
6:
    lsr x1, x8, #32
    cmn w1, #2
    b.ne 9f
    add x1, x20, w8, uxtw
    ldrb w2, [x1]
    ldr w3, [x1, #24]
    ldp w4, w5, [x1, #16]       // size, base
    ldp w6, w7, [x10, #0x30]    // WM-BASE, WM-SIZE
    cmp w2, #0x1e
    ccmp w3, #1, #0, eq
    ccmp w5, w6, #0, eq
    ccmp w4, w7, #0, eq
    b.ne 9f
    str x8, [x11]
    b 2b
9:
    mov w22, wzr
    ret

// WB-EXPORT-PREP ( cfg -- xt | -3 | -2 | 0 | -1 )
// Fast entry for WB-EXPORT: increments WM-TURN, checks 16-entry 64B export
// cache keyed by (func_obj | (#GCS << 32)) to skip 6 nested JS object/shape
// chases on both bounded direct leaves and non-leaf primary-stack exports.
// Returns: >0 (bounded direct leaf xt; WB-DIRECTS bumped, WB-EXP-RET set),
//          -3 (unbounded direct loop; WF-ENTRY set, WB-DIRECTS bumped, WB-EXP-RET set),
//          -2 (primary stack armed for WB-ENTER-EXPORT),
//          0 (not direct/armed; run WB-REGS? or slow wrapper),
//          -1 (fallback to CATCH WB-EXPORT-WORD).
// cfg: [0]=WM-TURN, [4]=WF-BUSY, [8]=WF-COUNT, [12]=WF-HANDLES,
//      [16]=WF-ENTRY, [20]=WF-LOCALS, [24]=ARGC#, [28]=WF-BOUNDED,
//      [32]=WB-DIRECTS, [36]=WB-EXP-RET, [40]=#GCS, [44]=WB-EXP-CACHE
// Cache slot (64 bytes, 16 slots):
//   [+0]:  x = func_obj | (#GCS << 32)
//   [+8]:  w = meta (kind:2 | ret:1 | params:8 | locals:8), w = xt (kind 1) / ahead_slot (kind 2)
//   [+16]: w = view_elem0_off / codeview_elem0_off, w = ig_raw_off / primary_raw_off
//   [+24]: x = cached u8_val (kind 1) / cached code_val (kind 2)
//   [+32]: w = u8_base / m_code_slot_off, w = u8_size / entry1_off
//   [+40]: x = (kind 1: ahead_slot_off | expected_h<<32) / (kind 2: cached primary_val)
wb_export_prep:
    add x0, x20, w22, uxtw
    ldp w15, w14, [x0]          // &WM-TURN, &WF-BUSY
    ldp w16, w17, [x0, #40]     // &#GCS, WB-EXP-CACHE
    ldr w1, [x28]               // FP@ @ (func obj)
    ldr w2, [x20, w15, uxtw]
    ldr w14, [x20, w14, uxtw]   // WF-BUSY @
    ldr w16, [x20, w16, uxtw]   // #GCS @
    add w2, w2, #1
    str w2, [x20, w15, uxtw]    // WB-TURN
    // Probe 16-entry export cache in L1.
    eor w3, w1, w1, lsr #4
    ubfx w3, w3, #4, #4
    add x17, x20, w17, uxtw
    add x17, x17, x3, lsl #6    // x17 = cache slot
    orr x16, x1, x16, lsl #32   // x16 = key (func_obj | #GCS<<32)
    ldp x4, x5, [x17]           // slot[0]=key, slot[8]=meta|w10
    cbnz w14, 70f               // WF-BUSY != 0 -> skip cache
    cmp x4, x16
    b.ne 70f
    // Export cache HIT!
    and w6, w5, #3
    cmp w6, #1
    b.ne 75f
    // --- Cached kind 1: bounded direct leaf export ---
    ldp w7, w8, [x17, #16]      // view_elem0_off, ig_raw_off
    ldr x9, [x17, #24]          // cached u8_val
    ldp w10, w11, [x17, #32]    // u8_base, u8_size
    ldp w12, w13, [x17, #40]    // ahead_slot_off, expected_h
    ldr x3, [x20, w7, uxtw]     // live view[0]
    ldr w4, [x20, w12, uxtw]    // live m.ahead[i]
    ldr w6, [x0, #24]           // &ARGC#
    ldr w14, [x0, #20]          // WF-LOCALS
    cmp x3, x9
    ccmp w4, w13, #0, eq
    b.ne 70f                    // memory grew or handle changed -> revalidate
    ldr w3, [x20, w6, uxtw]     // ARGC# @
    ubfx w6, w5, #2, #8         // params
    ubfx w12, w5, #10, #8       // locals
    cmp w3, w6
    b.lo 9f
    add x14, x20, w14, uxtw
    str w10, [x14, #0x100]      // WF-MEMORY: base
    str w11, [x14, #0x104]      // WF-MEMORY: size
    mov w4, #-1
    str w4, [x14, #0x108]       // WF-OK? = -1
    str w8, [x14, #0x150]       // ig base
    mov x4, x14
    add x7, x28, #0x10          // &arg[0]
    sub w12, w12, w6            // locals - params
    cbz w6, 72f
    cmp w6, #2
    b.hi 71f
    b.eq 712f
    ldp w8, w9, [x7]
    cmn w9, #1
    b.ne 9f
    str w8, [x4], #4
    b 72f
712:
    ldp w8, w9, [x7]
    ldp w10, w11, [x7, #8]
    cmn w9, #1
    ccmn w11, #1, #0, eq
    b.ne 9f
    stp w8, w10, [x4], #8
    b 72f
71:
    ldp w8, w9, [x7], #8
    cmn w9, #1
    b.ne 9f
    str w8, [x4], #4
    subs w6, w6, #1
    b.ne 71b
72:
    cmp w12, #0
    b.le 74f
73:
    str wzr, [x4], #4
    subs w12, w12, #1
    b.ne 73b
74:
    ldp w3, w4, [x0, #32]       // &WB-DIRECTS, &WB-EXP-RET
    ubfx w15, w5, #1, #1        // ret
    ldr w6, [x20, w3, uxtw]
    lsr x10, x5, #32            // xt
    add w6, w6, #1
    str w6, [x20, w3, uxtw]
    str w15, [x20, w4, uxtw]
    mov w22, w10
    ret
75:
    // --- Cached kind 2: non-leaf primary-stack export (WB-REGS?) ---
    cmp w6, #2
    b.ne 70f
    ldp w7, w8, [x17, #16]      // codeview_elem0_off, primary_raw_off
    ldr x9, [x17, #24]          // cached code_val
    ldp w10, w11, [x17, #32]    // m_code_slot_off, entry1_off
    ldr x12, [x17, #40]         // cached primary_val
    lsr x13, x5, #32            // ahead_slot_off
    ldr x3, [x20, w7, uxtw]     // live codeView[0]
    ldr x4, [x20, w11, uxtw]    // live entry[1]
    ldr w6, [x20, w13, uxtw]    // live m.ahead[i]
    ldr w7, [x20, w10, uxtw]    // live m.code[3*i+2]
    add x8, x20, w8, uxtw       // primary stack base
    ldr w10, [x8, #0x14]        // lock word
    cmp x3, x9
    ccmp x4, x12, #0, eq
    ccmp w6, #0, #0, eq
    b.ne 70f
    tbnz w7, #31, 70f           // became exported loop -> revalidate
    cbnz w10, 8f                // locked -> slow wrapper
    ubfx w6, w5, #2, #8         // arity
    ldr w3, [x0, #24]           // &ARGC#
    ldr w3, [x20, w3, uxtw]
    cmp w3, w6
    b.lo 8f
    cbz w6, 62f
    add x9, x8, #0x18, lsl #12
    add x9, x9, #0x20           // primary + WB-VALUE-OFFSET
    add x5, x28, #0x10          // &arg[0]
    mov w7, w6
    b 61f
70:
    // Cache miss: full validation and populate slot x17 with key x16.
    add x1, x20, w1, uxtw
    // MY-ENV = [[x28] + 0x18] -> verify dense length >= 8, elements at +8
    ldr w1, [x1, #0x18]         // MY-ENV
    add x1, x20, w1, uxtw
    ldrb w2, [x1]
    ldr w3, [x1, #4]            // SHAPE
    ldp w4, w5, [x1, #12]       // ELEMS, LENGTH
    cmp w2, #0x11
    b.ne 9f
    cmp w5, #8
    b.lo 9f
    add x3, x20, w3, uxtw
    add x1, x20, w4, uxtw
    ldr w3, [x3, #28]           // SFLAGS
    ldp w6, w7, [x1]            // flags, cap
    tst w3, #7
    b.ne 9f
    tbnz w6, #31, 9f
    cmp w5, w7
    b.hi 9f
    add x1, x1, #8              // x1 = &env[0]
    ldp w15, w3, [x1, #32]      // env[4] = (i<<1)|ret
    cmn w3, #1                  // %INT?
    b.ne 9f
    lsr w2, w15, #1             // w2 = func index i
    cbnz w14, 5f                // WF-BUSY != 0 -> try WB-REGS?
    // env[1] = m.ahead (Uint32Array, kind 6)
    ldp w3, w4, [x1, #8]
    cmn w4, #2
    b.ne 9f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #24]
    ldp w6, w7, [x3, #16]       // word length, raw addr
    cmp w4, #0x1e
    ccmp w5, #6, #0, eq
    b.ne 9f
    cmp w2, w6
    b.hs 9f
    add w13, w7, w2, lsl #2     // w13 = ahead_slot_off (for cache)
    add x7, x20, w7, uxtw
    ldr w8, [x7, w2, uxtw #2]   // m.ahead[i]
    cbnz w8, 1f
    // Check WB-EXPORTED-LOOP via env[6] = entry
    ldp w3, w4, [x1, #48]       // env[6]
    cmn w4, #2
    b.ne 8f                     // nullish env[6]: neither exported loop nor WB-REGS?
    tst w2, #0xff000000
    b.ne 9f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #4]
    ldp w6, w7, [x3, #12]       // entry ELEMS, LENGTH
    cmp w4, #0x11
    b.ne 9f
    cmp w7, #3
    b.lo 9f
    add x5, x20, w5, uxtw
    add x3, x20, w6, uxtw
    ldr w5, [x5, #28]
    ldp w9, w10, [x3]
    tst w5, #7
    b.ne 9f
    tbnz w9, #31, 9f
    cmp w7, w10
    b.hi 9f
    add x3, x3, #8              // x3 = &entry[0]
    ldp w4, w5, [x3, #16]       // entry[2] = codeView
    cmn w5, #2
    b.ne 9f
    add x4, x20, w4, uxtw
    ldrb w5, [x4]
    ldr w6, [x4, #4]            // SHAPE
    ldp w7, w9, [x4, #12]       // ELEMS, LENGTH
    cmp w5, #0x11
    b.ne 9f
    cbz w9, 9f
    add x6, x20, w6, uxtw
    add w12, w7, #8             // w12 = codeview_elem0_off
    add x7, x20, w7, uxtw
    ldr w6, [x6, #28]           // SFLAGS
    ldp w10, w11, [x7]
    tst w6, #7
    b.ne 9f
    tbnz w10, #31, 9f
    cmp w9, w11
    b.hi 9f
    ldp w4, w5, [x7, #8]        // codeView[0]
    cmn w5, #2
    b.ne 9f
    orr x14, x4, x5, lsl #32    // x14 = code_val
    add x4, x20, w4, uxtw
    ldrb w5, [x4]
    ldr w6, [x4, #24]
    ldp w7, w9, [x4, #16]       // word length, raw addr
    cmp w5, #0x1e
    ccmp w6, #6, #0, eq
    b.ne 9f
    add w10, w2, w2, lsl #1     // 3 * i
    add w10, w10, #2            // 3*i + 2
    cmp w10, w7
    b.hs 9f
    add w11, w9, w10, lsl #2    // w11 = m_code_slot_off
    add x9, x20, w9, uxtw
    ldr w8, [x9, w10, uxtw #2]  // m.code[3*i + 2]
    tbz w8, #31, 60f            // not negative -> try WB-REGS? + cache kind 2!
    mov w13, wzr                // exported loop came from m.code, not m.ahead -> don't cache as kind 1
1:
    // Direct leaf / exported loop handle in w8; w15 = env[4]; w13 = ahead_slot_off (or 0)
    mov w2, w8                  // save raw m.ahead[i] handle word
    and w8, w8, #0x7fffffff
    ldp w3, w4, [x0, #8]        // &WF-COUNT, WF-HANDLES
    ldr w3, [x20, w3, uxtw]     // WF-COUNT @
    cmp w8, w3
    b.hs 9f
    add w4, w4, w8, lsl #4      // WF-ENTRY value
    ldr w5, [x0, #16]           // &WF-ENTRY
    str w4, [x20, w5, uxtw]
    add x9, x20, w4, uxtw
    ldp w10, w11, [x9]          // xt, params
    ldp w12, w6, [x9, #8]       // locals, g#
    // env[2] = ig (Int32Array, kind 5, length == g#)
    ldp w3, w4, [x1, #16]
    cmn w4, #2
    b.ne 9f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #24]
    ldp w7, w9, [x3, #16]       // word length, raw addr (w9 = ig_raw_off)
    ldr w14, [x0, #20]          // WF-LOCALS
    cmp w4, #0x1e
    ccmp w5, #5, #0, eq
    ccmp w7, w6, #0, eq
    b.ne 9f
    add x14, x20, w14, uxtw
    str w9, [x14, #0x150]
    // env[3] = view (dense array length 1, view[0] Uint8Array kind 1)
    ldp w3, w4, [x1, #24]
    cmn w4, #2
    b.ne 9f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #4]
    ldp w6, w7, [x3, #12]       // ELEMS, LENGTH
    cmp w4, #0x11
    ccmp w7, #1, #0, eq
    b.ne 9f
    add x5, x20, w5, uxtw
    add w1, w6, #8              // w1 = view_elem0_off
    add x6, x20, w6, uxtw
    ldr w5, [x5, #28]
    ldp w7, w3, [x6]
    tst w5, #7
    b.ne 9f
    tbnz w7, #31, 9f
    cbz w3, 9f
    ldp w3, w4, [x6, #8]        // view[0]
    cmn w4, #2
    b.ne 9f
    orr x5, x3, x4, lsl #32     // x5 = u8_val
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w6, [x3, #24]
    ldp w7, w3, [x3, #16]       // w7 = u8_size, w3 = u8_base
    cmp w4, #0x1e
    ccmp w6, #1, #0, eq
    b.ne 9f
    // Publish kind 1 cache slot if bounded leaf from m.ahead (w13 != 0) & params/locals fit 8 bits.
    cbz w13, 19f
    ldr w6, [x0, #28]           // WF-BOUNDED
    add x6, x20, w6, uxtw
    ldrb w6, [x6, w8, uxtw]
    cbz w6, 19f
    and w4, w15, #1
    orr w6, wzr, #1             // kind = 1
    orr w6, w6, w4, lsl #1
    orr w6, w6, w11, lsl #2
    orr w6, w6, w12, lsl #10
    stp x16, xzr, [x17]         // key
    stp w6, w10, [x17, #8]      // meta, xt
    stp w1, w9, [x17, #16]      // view_elem0_off, ig_raw_off
    str x5, [x17, #24]          // u8_val
    stp w3, w7, [x17, #32]      // u8_base, u8_size
    stp w13, w2, [x17, #40]     // ahead_slot_off, expected_h
19:
    ldr w9, [x0, #24]           // &ARGC#
    ldr w4, [x20, w9, uxtw]     // ARGC# @
    str w3, [x14, #0x100]       // WF-MEMORY: base
    str w7, [x14, #0x104]       // WF-MEMORY: size
    mov w6, #-1
    str w6, [x14, #0x108]       // WF-OK? = -1
    // Check ARGC# >= params and copy integer args
    cmp w4, w11
    b.lo 9f
    mov x4, x14                 // dst = WF-LOCALS
    add x5, x28, #0x10          // src = &arg[0]
    mov w6, w11                 // params count
    cbz w6, 3f
2:
    ldp w7, w9, [x5], #8
    cmn w9, #1                  // %INT?
    b.ne 9f
    str w7, [x4], #4
    subs w6, w6, #1
    b.ne 2b
3:
    subs w12, w12, w11          // locals - params
    b.ls 4f
30:
    str wzr, [x4], #4
    subs w12, w12, #1
    b.ne 30b
4:
    // Bump WB-DIRECTS, store (env[4] & 1) in WB-EXP-RET, check WF-BOUNDED[w8].
    ldp w3, w4, [x0, #28]       // WF-BOUNDED, &WB-DIRECTS
    ldr w5, [x0, #36]           // &WB-EXP-RET
    ldr w6, [x20, w4, uxtw]     // WB-DIRECTS @
    add x3, x20, w3, uxtw
    ldrb w3, [x3, w8, uxtw]     // WF-BOUNDED[handle]
    and w15, w15, #1
    add w6, w6, #1
    str w6, [x20, w4, uxtw]
    str w15, [x20, w5, uxtw]
    cbz w3, 41f
    mov w22, w10                // bounded direct leaf -> return xt > 0
    ret
41:
    mov w22, #-3                // unbounded direct loop -> return -3
    ret
5:
    // WF-BUSY != 0: load env[6] = entry for WB-REGS? (do not cache)
    ldp w3, w4, [x1, #48]
    cmn w4, #2
    b.ne 8f
    add x3, x20, w3, uxtw
    ldrb w4, [x3]
    ldr w5, [x3, #4]
    ldp w6, w7, [x3, #12]       // entry ELEMS, LENGTH
    cmp w4, #0x11
    b.ne 8f
    cmp w7, #2
    b.lo 8f
    add x5, x20, w5, uxtw
    add x3, x20, w6, uxtw
    ldr w5, [x5, #28]
    ldp w9, w10, [x3]
    tst w5, #7
    b.ne 8f
    tbnz w9, #31, 8f
    cmp w7, w10
    b.hi 8f
    add x3, x3, #8              // x3 = &entry[0]
    mov w13, wzr                // don't cache when WF-BUSY != 0
60:
    // WB-REGS? fast path with x3 = &entry[0], x1 = &env[0].
    // When w13 != 0: w12=codeview_elem0_off, x14=code_val, w11=m_code_slot_off, w13=ahead_slot_off.
    ldp w4, w5, [x3, #8]        // entry[1] = primary stack
    cmn w5, #2
    b.ne 8f                     // null primary -> slow wrapper creates it
    orr x2, x4, x5, lsl #32     // x2 = primary_val
    add x4, x20, w4, uxtw
    ldrb w5, [x4]
    ldr w6, [x4, #24]
    ldp w7, w8, [x4, #16]       // word length, raw addr (w8 = primary_raw_off)
    cmp w5, #0x1e
    ccmp w6, #6, #0, eq         // Uint32
    b.ne 8f
    mov w9, #0x6108             // (WB-VALUE-OFFSET + 0x400) / 4
    cmp w7, w9
    b.lo 8f
    add x9, x20, w8, uxtw       // x9 = primary stack base
    ldr w5, [x9, #0x14]         // lock word
    cbnz w5, 8f                 // already locked -> slow wrapper
    ldp w6, w7, [x1, #56]       // env[7] = arity
    cmn w7, #1                  // %INT?
    b.ne 8f
    cmp w6, #0x41
    b.hs 8f
    // Publish kind 2 cache slot when w13 != 0 (WF-BUSY == 0).
    cbz w13, 601f
    sub x4, x3, x20
    add w4, w4, #8              // entry1_off = (&entry[1]) - x20
    mov w5, #2                  // kind = 2
    orr w5, w5, w6, lsl #2      // arity
    stp x16, xzr, [x17]         // key
    stp w5, w13, [x17, #8]      // meta, ahead_slot_off
    stp w12, w8, [x17, #16]     // codeview_elem0_off, primary_raw_off
    str x14, [x17, #24]         // code_val
    stp w11, w4, [x17, #32]     // m_code_slot_off, entry1_off
    str x2, [x17, #40]          // primary_val
601:
    mov x8, x9                  // x8 = primary stack base
    ldr w5, [x0, #24]           // &ARGC#
    ldr w5, [x20, w5, uxtw]
    cmp w5, w6
    b.lo 8f
    cbz w6, 62f
    add x9, x8, #0x18, lsl #12
    add x9, x9, #0x20           // primary + WB-VALUE-OFFSET (0x18020)
    add x5, x28, #0x10          // &arg[0]
    mov w7, w6
61:
    ldp w10, w11, [x5], #8
    cmn w11, #1                 // %INT?
    b.ne 8f
    str w10, [x9], #16
    subs w7, w7, #1
    b.ne 61b
62:
    mov w5, #1
    str w5, [x8, #0x14]         // lock primary stack
    mov w22, #-2
    ret
8:
    mov w22, wzr
    ret
9:
    mov w22, #-1
    ret
