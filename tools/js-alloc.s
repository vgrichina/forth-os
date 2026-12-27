// ARM64 free-list allocation for small JavaScript heap objects.
// Inputs: ( bytes kind table -- address ). X20 is the guest memory base,
// W22 is cached TOS, and X23 points to kind and bytes on the Forth stack.
.text
alloc_free:
    add x0, x20, w22, uxtw
    ldr w1, [x23, #4]
    cmp w1, #1024
    b.hi slow

    ldp w2, w3, [x0]               // CLASSES and SIZES
    add x2, x20, w2, uxtw
    add w1, w1, #15
    lsr w1, w1, #4
    ldrb w1, [x2, w1, uxtw]
    ldr w2, [x0, #8]               // FREES
    add x2, x20, w2, uxtw
    add x2, x2, w1, uxtw #2
    ldr w4, [x2]
    cbz w4, slow

    add x5, x20, w4, uxtw
    ldr w6, [x5, #4]
    str w6, [x2]                   // unlink the free cell
    add x3, x20, w3, uxtw
    ldr w6, [x3, w1, uxtw #2]
    ldr w7, [x23]
    ldp w8, w9, [x0, #12]          // MARKING and ALIVE
    ldr w8, [x20, w8, uxtw]
    cbz w8, clear
    ldr w8, [x20, w9, uxtw]
    add w8, w8, w6
    str w8, [x20, w9, uxtw]
    orr w7, w7, #0x100             // born marked while marking

clear:
    stp x7, xzr, [x5], #16          // write the header and clear the next 12 bytes
    subs w6, w6, #16
    b.eq done
zero_more:
    stp xzr, xzr, [x5], #16
    subs w6, w6, #16
    b.ne zero_more
done:
    mov w22, w4
    add x23, x23, #8
    ret

slow:
    ldr w17, [x0, #20]             // original allocator's checked native entry
    add x17, x20, w17, uxtw
    ldr w22, [x23], #4             // remove table, keep bytes and kind
    br x17
