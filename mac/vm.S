// User-space ARM64 port. Reuse dispatch and the primitive slots of the
// phone VM. X20 addresses the image, X25 the corresponding native code.
// The first instruction at X25 is NEXT. X30 points at EXIT as usual.
.text
.p2align 4
.globl _mac_start
_mac_start:
    mov x20,x0
    mov x25,x1
    sub x30,x25,#0xf00
    ldr w21,[x20,#4]
    mov w22,wzr
    add x23,x20,#0xf0,lsl #12
    add x24,x20,#0x100,lsl #12
    mov w27,wzr
    br x25

// This bridge and all C calls run outside the MAP_JIT region. In
// particular SYNC can publish the next definition before resuming.
.globl _mac_service
_mac_service:
    bl _mac_call
    mov w22,w0
    sub x30,x25,#0xf00
    br x25

.p2align 4
.globl _mac_template
_mac_template:
    .space 0xd0
Lnext:
    .incbin ARM_IMAGE,0xd0,0x80
    add x0,x25,x21                     // 05 NATIVE
    br x0
    .space 8
    .incbin ARM_IMAGE,0x160,0xe0
    // 14..17 @ ! C@ C! keep the full host pointer. Negative offsets
    // address the VM slots below the image when STITCH copies one.
    add x0,x20,w22,sxtw
    ldr w22,[x0]
    br x25
    nop
    add x0,x20,w22,sxtw
    ldp w1,w22,[x23],#8
    str w1,[x0]
    br x25
    add x0,x20,w22,sxtw
    ldrb w22,[x0]
    br x25
    nop
    add x0,x20,w22,sxtw
    ldp w1,w22,[x23],#8
    strb w1,[x0]
    br x25
    // 18 SYNC  19 SERIAL  1A DEVICE  1B BYE  1C boot error  1D CURSOR
    mov w0,#0x18
    mov w2,w22
    ldp w1,w22,[x23],#8
    b Lhost
    mov w0,#0x19
    mov w1,w22
    ldr w22,[x23],#4
    b Lhost
    mov w0,#0x1a
    str w22,[x23,#-4]!
    b Lhost
    nop
    mov w0,#0x1b
    b Lhost
    nop
    nop
    mov w0,#0x1c
    ldr w1,[x23]
    mov w2,w22
    b Lhost
    mov w0,#0x1d
    b Lhost
    nop
    nop
Lhost:
    mov w3,w22
    ldur x16,[x20,#-8]
    br x16
    .space 0x1000-0x2ec
    b Lnext
.globl _mac_template_end
_mac_template_end:

