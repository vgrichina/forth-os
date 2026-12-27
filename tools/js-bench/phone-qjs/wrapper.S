/* Forth CODE words. X20 is the box's actual origin. Forth cells are offsets. */
.section .text.qjs_reloc,"ax",@progbits
/* QJS-RELOC ( count -- ) */
movz w1, #0x630, lsl #16
add x1, x20, x1
cbz w22, 2f
1:
ldp w2, w3, [x1], #8
add x2, x20, x2
add x3, x20, x3
str x3, [x2]
subs w22, w22, #1
b.ne 1b
2:
ldr w22, [x23], #4
ret

.section .text.qjs_eval,"ax",@progbits
/* QJS-EVAL ( length hz -- length-or-error ) */
mov w4, w22
ldr w1, [x23], #4
movz w0, #0x320, lsl #16
add x0, x20, x0
movz w2, #0x330, lsl #16
add x2, x20, x2
mov w3, #0x4000
stp x18, x19, [sp, #-32]!
str x30, [sp, #16]
mov x19, sp
movz w16, #0x3c0, lsl #16
add x16, x20, x16
mov sp, x16
movz w16, #(QJS_ENTRY & 0xffff)
movk w16, #(QJS_ENTRY >> 16), lsl #16
add x16, x20, x16
blr x16
mov sp, x19
ldr x30, [sp, #16]
ldp x18, x19, [sp], #32
mov w22, w0
ret
