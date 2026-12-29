// ARM64 property cache helpers for web/jsarm.fth and web/js64.fth.
// Assemble with clang -target aarch64-none-elf -c tools/js-property-cache.s.
.text

// Receiver shape in w2. Advancing the entry base by 28 lets the second
// way share the primary offsets for shape, location, address and epoch.
.macro property_entry cache, shape, where, hit, miss
    ldp \shape, \where, [\cache, #4]
    cmp w2, \shape
    b.eq \hit
    add \cache, \cache, #28
    ldp \shape, \where, [\cache, #4]
    cbz \shape, \miss
    cmp w2, \shape
    b.ne \miss
.endm

// Register input x0, site offset w17. Return the loaded value in x0.
rget:
    lsr x2, x0, #32
    add x3, x20, w0, uxtw
    add x1, x20, x17
    cmn w2, #2
    b.eq .Lrget_object
    cmn w2, #3
    b.eq .Lrget_str
    cmn w2, #1
    b.eq .Lrget_num
    cmn w2, #16
    b.lo .Lrget_num
    cmn w2, #6
    b.ne .Lrget_slow
    mov w2, #2
    b .Lrget_entry
.Lrget_str:
    mov w2, #3
    b .Lrget_entry
.Lrget_num:
    mov w2, #1
    b .Lrget_entry
.Lrget_object:
    ldr w2, [x3, #4]
.Lrget_entry:
    property_entry x1, w9, w10, .Lrget_hit, .Lrget_slow
.Lrget_hit:
    tbnz w10, #31, .Lrget_proto
    tbnz w10, #16, .Lrget_overflow
    ldr x0, [x3, x10]
    ret
.Lrget_overflow:
    ldr w3, [x3, #8]
    add x3, x20, x3
    and w10, w10, #0xffff
    ldr x0, [x3, x10]
    ret
.Lrget_proto:
    ldr w2, [x1, #16]
    ldr w9, [x29, #8]
    cmp w2, w9
    b.ne .Lrget_slow
    ldr w10, [x1, #12]
    ldr x0, [x20, x10]
    ret
.Lrget_slow:
    mov w16, #0x1409
    ldr w9, [x29, #184]
    add x9, x20, x9
    br x9

// Register inputs x0 and x1, site offset w17. Check the barrier first.
// A secondary entry always describes an already existing writable slot.
rset:
    ldr w9, [x29, #16]
    cbnz w9, .Lrset_slow
    lsr x2, x0, #32
    add x3, x20, w0, uxtw
    add x11, x20, x17
    cmn w2, #2
    b.ne .Lrset_slow
    ldr w2, [x3, #4]
    property_entry x11, w9, w10, .Lrset_hit, .Lrset_slow
.Lrset_hit:
    tbnz w10, #30, .Lrset_transition
    tbnz w10, #16, .Lrset_overflow
    str x1, [x3, x10]
    ret
.Lrset_overflow:
    ldr w3, [x3, #8]
    add x3, x20, x3
    and w10, w10, #0xffff
    str x1, [x3, x10]
    ret
.Lrset_transition:
    ldr w2, [x11, #16]
    ldr w9, [x29, #8]
    cmp w2, w9
    b.ne .Lrset_slow
    and w10, w10, #0xffff
    str x1, [x3, x10]
    ldr w2, [x11, #12]
    str w2, [x3, #4]
    ret
.Lrset_slow:
    mov w16, #0x160a
    ldr w9, [x29, #184]
    add x9, x20, x9
    br x9

// Threaded getters take the receiver from the JS stack and the cache
// offset from Forth's top of stack. The method form preserves the receiver.
.macro threaded_get name, method, slow
\name:
    ldr x0, [x26, #-8]
    lsr x2, x0, #32
    add x0, x20, w0, uxtw
    add x1, x20, x22
    cmn w2, #2
    b.eq .L\name\()_object
    cmn w2, #3
    b.eq .L\name\()_str
    cmn w2, #1
    b.eq .L\name\()_num
    cmn w2, #16
    b.lo .L\name\()_num
    cmn w2, #6
    b.ne .L\name\()_slow
    mov w2, #2
    b .L\name\()_entry
.L\name\()_str:
    mov w2, #3
    b .L\name\()_entry
.L\name\()_num:
    mov w2, #1
    b .L\name\()_entry
.L\name\()_object:
    ldr w2, [x0, #4]
.L\name\()_entry:
    property_entry x1, w3, w4, .L\name\()_hit, .L\name\()_slow
.L\name\()_hit:
    tbnz w4, #31, .L\name\()_proto
    tbnz w4, #16, .L\name\()_overflow
    ldr x0, [x0, x4]
.L\name\()_done:
.if \method
    ldr x1, [x26, #-8]
    stp x0, x1, [x26, #-8]
    add x26, x26, #8
.else
    str x0, [x26, #-8]
.endif
    ldr w22, [x23], #4
    ret
.L\name\()_overflow:
    ldr w0, [x0, #8]
    add x0, x20, x0
    and w4, w4, #0xffff
    ldr x0, [x0, x4]
    b .L\name\()_done
.L\name\()_proto:
    ldr w2, [x1, #16]
    ldr w3, [x29, #8]
    cmp w2, w3
    b.ne .L\name\()_slow
    ldr w4, [x1, #12]
    ldr x0, [x20, x4]
    b .L\name\()_done
.L\name\()_slow:
    ldr w17, [x29, #\slow]
    add x17, x20, x17
    br x17
.endm

    threaded_get jget, 0, 144
    threaded_get jgetm, 1, 148

jset:
    ldr w9, [x29, #16]
    cbnz w9, .Ljset_slow
    ldr x0, [x26, #-16]
    lsr x2, x0, #32
    add x0, x20, w0, uxtw
    add x1, x20, x22
    cmn w2, #2
    b.ne .Ljset_slow
    ldr w2, [x0, #4]
    property_entry x1, w3, w4, .Ljset_hit, .Ljset_slow
.Ljset_hit:
    ldr x5, [x26, #-8]
    tbnz w4, #30, .Ljset_transition
    tbnz w4, #16, .Ljset_overflow
    str x5, [x0, x4]
.Ljset_done:
    str x5, [x26, #-16]
    sub x26, x26, #8
    ldr w22, [x23], #4
    ret
.Ljset_overflow:
    ldr w0, [x0, #8]
    add x0, x20, x0
    and w4, w4, #0xffff
    str x5, [x0, x4]
    b .Ljset_done
.Ljset_transition:
    ldr w2, [x1, #16]
    ldr w3, [x29, #8]
    cmp w2, w3
    b.ne .Ljset_slow
    and w4, w4, #0xffff
    str x5, [x0, x4]
    ldr w2, [x1, #12]
    str w2, [x0, #4]
    b .Ljset_done
.Ljset_slow:
    ldr w17, [x29, #152]
    add x17, x20, x17
    br x17
