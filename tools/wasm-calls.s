// WB-FLY ( context entry activation -- result-or-site )
// clang -arch arm64 -c tools/wasm-calls.s -o /tmp/wb.o && otool -t /tmp/wb.o
// CODE supplies the final ret. All addresses in the Forth context are offsets
// from x20. Only compiler-owned descriptors supply machine code addresses.
// x19 context, x21 current word header, x25 root frame, x26 current frame,
// x27 activation, w28 remaining calls and loop entries, x29 i32 global base.
// x18 and w23 hold the validated linear memory base and length, and
// x22 holds length - 4 until a chain word returns its result or site.
// x12 carries a private call descriptor. w8 and w1 already contain
// its tagged function index and argument count. For untagged direct calls
// x13 holds the first candidate from the binding cache. x15 carries a scalar
// result into a browser continuation. Each nested
// native call saves a validated (header, descriptor) pair on the private
// return stack, with depth given by x26 relative to x25.
// On an internal call, write the function ID and suspended site to the
// ordinary frames. Lsave completes their WB-SAVE state before returning
// to Forth. Native return pointers stay on the private stack.
.text
.ifdef MAC_HOST
// Darwin reserves X18. The hosted words borrow X21 during execution.
stp xzr,x19,[x24,#-16]!
.else
stp x18,x19,[x24,#-16]!
.endif
stp x21,x25,[x24,#-16]!
stp x26,x27,[x24,#-16]!
stp x28,x29,[x24,#-16]!
str x30,[x24,#-8]!
ldp w16,w19,[x23],#8
str x23,[x24,#-8]!
add x19,x20,x19
.ifdef MAC_HOST
ldr w23,[x19,#0x34]
.else
ldp w18,w23,[x19,#0x30]
add x18,x20,x18
.endif
add x27,x20,x22
ldr w21,[x19,#0x50]
add x21,x20,x21
ldr w25,[x19,#0]
add x25,x20,x25
ldp w0,w1,[x19,#0x40]
add x25,x25,x0,lsl #5
mov x26,x25
ldp w2,w3,[x19,#0x48]
mov w4,#62
mov w5,#1
ldr w6,[x21,#16]
stp w3,wzr,[x26]
stp w1,w4,[x26,#8]
stp w4,w2,[x26,#16]
stp w5,w6,[x26,#24]
mov w5,w2
mov w2,w1
bl Lcapacity_have
ldr x15,[x19,#0xb8]                // scalar after a cold call or host exit
// Share a single watchdog interval across the chain. Previously every
// call reset the loop counter and we went to Forth after just 64 calls.
mov w28,#1024
ldr w4,[x19,#0x38]
add x29,x20,x4
add x16,x20,x16
// x16 points at the validated CODE header. Skip its NATIVE cell.
Lenter:
add x16,x16,#4
Lenter_ready:
// A chain word gets its activation from x27 directly. Keep a signed
// last valid i32 byte address, including -4 for an empty memory.
sub x22,x23,#4
str x26,[x19,#0x98]
ldr w0,[x26]
str w0,[x19,#0x4c]
.ifdef MAC_HOST
// All frame and descriptor pointers stay in the data view. Translate
// the entry at the last possible point, including resumed continuations.
ldur x9,[x20,#-16]
sub x16,x16,x20
add x16,x9,x16
str x21,[x24,#-8]!
ldr w21,[x19,#0x30]
add x21,x20,x21
.endif
blr x16
.ifdef MAC_HOST
ldr x21,[x24],#8
.endif
// Generated chain words keep the remaining fuel in w28 and return
// their status in w17, including traps and watchdog exits.
cmn w17,#1
b.eq Ldone
ldr x9,[x19,#0x98]
ldr w0,[x26]
ldr w10,[x19,#0x4c]
cmp x26,x9
b.ne Lunwind_direct
cmp w0,w10
b.ne Ltail_reload_x21
Lunwind_ready:
cmp w17,#1
b.ne Lcheckpoint
.ifdef MAC_HOST
// The callee obtained X12 with ADR in the executable view.
ldur x9,[x20,#-16]
sub x12,x12,x9
add x12,x20,x12
.endif
// A call yields a one-based site. Imports, cold targets, invalid table
// entries and an exhausted work budget return to WB-DISPATCH.
ldr w7,[x19,#0xac]
subs w28,w28,#1
b.eq Lstop                         // never enter a word with a zero budget
and w0,w8,#0x3fffffff
// Only a separately compiled ABI word issues status 1 here. Its
// call-site epilogue supplies the PC-relative address of the descriptor.
// Keep w22 as the ordinary site index in case Forth has to take this call.
// A direct site preloads primary cache words into x13 (key|hdr) and
// x14 (entry+4|locals|params) before RET.
eor w6,w13,w8
tst w8,#0xff000000
b.ne Ltagged
cmp w6,w7
b.ne Ltarget
tbnz x13,#63,Lleaf_cached
add x3,x20,x13,lsr #32
Lchecked:
ubfx x4,x14,#48,#8                  // parameter count
mov w16,w14                         // entry offset + 4
ldr w10,[x12,#8]                    // caller argument spill offset
ldr x7,[x19,#0xb0]                  // frame ceiling
cmp w4,w1
b.ne Lstop
tbnz w8,#30,Ltail
// Lcapacity combines the value, control, private and ordinary stack limits
// for this root. Each internal frame uses exactly one unit of each.
cmp x26,x7
b.hs Lstop
// Record the caller's resume site and the child's ID in the ordinary frame.
// The private pair retains the metadata needed to finish a suspended frame.
stp x21,x12,[x24,#-16]!
mov x21,x3
str w22,[x26,#4]
stp w0,wzr,[x26,#32]!
add x2,x27,x10
add x27,x27,#0x3e0
Lactivate:
ldr w6,[x19,#0x58]
add x16,x20,x16
add x3,x27,#0x158
add w6,w6,#1
str w6,[x19,#0x58]
// Tiny calls can copy exactly the requested slots without a loop.
cbz w1,Lenter_ready
cmp w1,#2
b.hi Lmany
b.eq Ltwo
ldr x4,[x2]
str x4,[x3]
b Lenter_ready
Ltwo:
ldp x4,x5,[x2]
stp x4,x5,[x3]
b Lenter_ready
Lmany:
tbz w1,#0,Largs
ldr x4,[x2],#8
str x4,[x3],#8
sub w1,w1,#1
Largs:
ldp x4,x5,[x2],#16
stp x4,x5,[x3],#16
subs w1,w1,#2
b.ne Largs
b Lenter_ready
Ltail:
// Reuse both frames. All saved arguments lie at or above 0x358,
// past the final possible parameter slot in the same activation.
lsr x7,x14,#56
ldr w6,[x21,#16]
cmp w6,w7
b.ne Lstop
mov x21,x3
add x2,x27,x10
// A tail call needs no new base, control record or result count.
stp w0,wzr,[x26]
b Lactivate
Ltagged:
tbz w8,#31,Ltarget
// The descriptor carries a type index. Read the current table entry
// and compare canonical signatures exactly as WB-ELEMENT does.
ldr w2,[x19,#0x10]
ldr w4,[x27,#0x110]
ldp w5,w6,[x19,#0x64]
cmp w4,w6
b.hs Lstop
add x5,x20,x5
ldr w4,[x5,x4,lsl #2]
cmp w4,w2
b.hs Lstop
ldr w5,[x19,#0x74]
cmp w0,w5
b.hs Lstop
ldp w5,w6,[x19,#0x6c]
add x5,x20,x5
ldr w5,[x5,x4,lsl #2]
add x6,x20,x6
add x6,x6,x0,lsl #4
ldr w6,[x6,#8]
cmp w5,w6
b.ne Lstop
mov w0,w4
Ltarget:
// Imports are never cached in the target cache. Skip both 16KB bucket probes.
ldr w3,[x19,#0x14]
cmp w0,w3
b.lo Lempty_import
// A cache hit has already validated the target under the current
// binding. Reject IDs that overlap the generation field before
// composing the key. Indirect calls still check the live table and
// canonical signature before using this cache.
eor w5,w0,w0,lsr #10
ldr w7,[x19,#0xac]
and w5,w5,#1023
add x6,x19,x5,lsl #4
ldp x10,x14,[x6,#0xc0]
tst w0,#0xff000000
b.ne Lstop
orr w7,w7,w0
cmp w10,w7
b.eq Lcached
add x5,x6,#0x4000
ldp x11,x13,[x5,#0xc0]
cmp w11,w7
b.ne Lcache_miss
mov x10,x11
mov x14,x13
Lcached:
tbnz x10,#63,Lleaf_tailcheck
add x3,x20,x10,lsr #32
b Lchecked
// Keep the previous target in the secondary bucket when publishing a new
// one. Alternating calls to two colliding targets then stay cached.
Lcache_miss:
ldr w2,[x19,#0x10]
cmp w0,w2
b.hs Lstop
ldr w2,[x19,#0xc]
add x2,x20,x2
ldr w3,[x2,x0,lsl #2]
cbnz w3,Lleaf
// Check the compiled target's handle and globals before publishing it.
ldr w2,[x19,#8]
add x2,x20,x2
add w3,w0,w0,lsl #1
add x2,x2,x3,lsl #2
ldr w3,[x2,#4]
tbz w3,#31,Lstop
and w3,w3,#0x7fffffff
ldp w4,w5,[x19,#0x18]
cmp w3,w5
b.hs Lstop
add x4,x20,x4
ldr w3,[x4,x3,lsl #2]
add x3,x20,x3
ldr w4,[x3,#20]
ldr w5,[x19,#0x2c]
cmp w4,w5
b.ne Lstop
add x5,x6,#0x4000
stp x10,x14,[x5,#0xc0]
sub x4,x3,x20
orr x4,x7,x4,lsl #32
ldr w2,[x19,#0x6c]
add x2,x20,x2
ldr w2,[x2,x0,lsl #2]
cmp w2,#0x8000
csinv w2,w2,wzr,lo
ldr w14,[x3]
add w14,w14,#4
ldp w9,w11,[x3,#12]
bfi x14,x2,#32,#16
orr x14,x14,x9,lsl #48
orr x14,x14,x11,lsl #56
stp x4,x14,[x6,#0xc0]
b Lchecked
// The context contains the actual dense JS import array as checked at
// entry. There is no JS execution, heap move or metadata change until
// WB-FLY returns. Verify both the live JS function and the Wasm signature.
Lempty_import:
cbnz w1,Lfast_import
ldp w4,w5,[x19,#0x78]
cmp w0,w5
b.hs Lstop
add x6,x20,x4
add x6,x6,x0,lsl #3
ldp w4,w5,[x6]
cmn w5,#2                           // %OBJ
b.ne Lfast_import_loaded
add x6,x20,x4
ldrb w7,[x6]
cmp w7,#0x12                        // %FUNC
b.ne Lfast_import_loaded
ldr w7,[x6,#0x14]                   // INFO
add x7,x20,x7
ldr w7,[x7,#0xc]
tbz w7,#12,Lfast_import_loaded      // %EMPTY-BODY
ldr w7,[x6,#4]
add x7,x20,x7
ldr w7,[x7,#0x1c]                   // SFLAGS
tbnz w7,#5,Lfast_import_loaded      // PROXY?
ldp w6,w7,[x19,#0x6c]
add x6,x20,x6
ldr w6,[x6,x0,lsl #2]
ldr w9,[x19,#0x74]
cmp w6,w9
b.hs Lstop
add x7,x20,x7
// The canonical type entry has 32-bit argument and result counts.
add x7,x7,x6,lsl #4
ldr x7,[x7]
cbnz x7,Lfast_import_loaded
tbnz w8,#30,Lempty_tail
add x16,x12,#16
b Lenter_ready
Lempty_tail:
ldr w4,[x21,#16]
cbnz w4,Lstop
mov w15,wzr
mov w17,#-1
b Ldone
Lfast_import:
ldp w4,w5,[x19,#0x78]
cmp w0,w5
b.hs Lstop
add x6,x20,x4
add x6,x6,x0,lsl #3
ldp w4,w5,[x6]
Lfast_import_loaded:
tbnz w8,#30,Lstop
ldr w6,[x19,#0x6c]                  // WF-TYPEIDS
ldr w7,[x19,#0x74]                  // WA-NT
ldr w9,[x19,#0x80]                  // WF-SIGS
add x6,x20,x6
ldr w6,[x6,x0,lsl #2]
ldr w10,[x25,#8]                    // WB-BASE at root
ldr w11,[x19,#4]                    // WB-SLOTS
cmp w6,w7
b.hs Lstop
add x9,x20,x9
ldrb w6,[x9,x6]
sub x9,x26,x25
and w7,w6,#0x7f
cmp w7,#0x41
b.hs Lstop
cmp w7,w1
b.ne Lstop
lsr w7,w6,#7
cbz x9,Lfast_import_root
lsr w9,w9,#5
mov w6,#62
madd w10,w9,w6,w10
Lfast_import_root:
cmp w1,w7
csel w9,w1,w7,hs
add w10,w10,w9
add w10,w10,#62
cmp w10,w11
b.hi Lstop
ldr w9,[x12,#8]
stp w0,w1,[x19,#0x84]               // import_idx, args
add x9,x27,x9
sub x9,x9,x20                       // spill addr offset
sub x10,x12,x20                     // desc offset
stp w7,w9,[x19,#0x8c]               // ret, spill_addr
str w10,[x19,#0x94]
stp w4,w5,[x19,#0x98]               // live JS import value
str w22,[x26,#4]                    // 1-based site for resume
mov w17,#3
b Lstop
// Only a bounded AOT leaf can use the scratch activation. Words with
// loop/bulk safe points and all host calls stay with the Forth driver.
Lleaf:
and w3,w3,#0x7fffffff
ldp w4,w5,[x19,#0x20]
cmp w3,w5
b.hs Lstop
ldr w5,[x19,#0x28]
add x5,x20,x5
ldrb w5,[x5,x3]
cbz w5,Lstop
add x4,x20,x4
add x4,x4,x3,lsl #4
ldr w9,[x4,#12]
ldr w11,[x19,#0x2c]
cmp w9,w11
b.ne Lstop
// Publish validated bounded leaf handle and metadata with bit 63 set.
add x5,x6,#0x4000
stp x10,x14,[x5,#0xc0]
sub x11,x4,x20
orr x11,x11,#0x80000000
orr x11,x7,x11,lsl #32
ldp w14,w9,[x4]
add w14,w14,#4
ldr w2,[x4,#8]
orr x14,x14,x2,lsl #32
orr x14,x14,x9,lsl #48
stp x11,x14,[x6,#0xc0]
Lleaf_tailcheck:
tbz w8,#30,Lleaf_cached
// Check a tail target's result count before any side effects.
ldp w5,w6,[x19,#0x6c]
add x5,x20,x5
ldr w5,[x5,x0,lsl #2]
ldr w7,[x19,#0x74]
cmp w5,w7
b.hs Lstop
add x6,x20,x6
add x6,x6,x5,lsl #4
ldr w5,[x6,#4]
ldr w6,[x21,#16]
cmp w5,w6
b.ne Lstop
Lleaf_cached:
lsr x5,x14,#48
cmp w1,w5
b.ne Lstop
ubfx x6,x14,#32,#16
mov w16,w14
ldr w22,[x19,#0x3c]
add x0,x20,x22
ldr w2,[x12,#8]
add x2,x27,x2
mov x3,x0
sub w6,w6,w1
cbz w1,Lleafzero
Lleafargs:
ldr w4,[x2],#8
str w4,[x3],#4
subs w1,w1,#1
b.ne Lleafargs
Lleafzero:
cbz w6,Lleafexec
Lleafmore:
str wzr,[x3],#4
subs w6,w6,#1
b.ne Lleafmore
Lleafexec:
ldr x3,[x19,#0x30]
ldr w4,[x19,#0x38]
str x3,[x0,#0x100]
str w4,[x0,#0x150]
mov w3,#-1
str w3,[x0,#0x108]
ldr w4,[x19,#0x5c]
add w4,w4,#1
str w4,[x19,#0x5c]
.ifdef MAC_HOST
ldur x9,[x20,#-16]
add x16,x9,x16
.else
add x16,x20,x16
.endif
// A standalone leaf can clobber x12. It leaves x29 untouched.
mov x29,x12
blr x16
ldr w3,[x19,#0x3c]
add x3,x20,x3
ldr w17,[x3,#0x108]
cmn w17,#1
b.ne Lstop
mov w15,w22
mov x12,x29
ldr w4,[x19,#0x38]
add x29,x20,x4
ldr w2,[x12]
tbz w2,#30,Lreturn
// The native loop cannot call out, mutate its private tables or move
// code. The pair saved on entry remains valid until we leave WB-FLY.
Ldone:
cmp x26,x25
b.eq Lparent
sub x27,x27,#0x3e0
sub x26,x26,#32
ldp x21,x12,[x24],#16
// The browser continuation restores live operands below X15.
Lreturn:
add x16,x12,#16
b Lenter_ready
// A cold call or JS import can end one native run while leaving compiled
// callers on the ordinary Wasm stack. Recover their validated continuations
// as the completed frames unwind, without going through the Forth driver.
Lparent:
// Publish the scalar for WB-POP before any return to Forth. Keep X15
// for a validated continuation found on the ordinary Wasm stack.
str x15,[x27]
mov w22,w15
cmp w28,#1
b.ls Lstop
ldr w10,[x19,#0x40]
cmp w10,#1
b.ls Lstop
sub x11,x26,#32
ldp w0,w1,[x11]                      // caller index and one-based call site
ldp w2,w3,[x11,#8]                  // caller base and local count
ldp w4,w5,[x11,#16]                 // caller SP and control base
ldr w6,[x11,#24]
ldr w8,[x26,#8]
ldr w9,[x26,#20]
ldr w12,[x21,#16]
ldr w7,[x19,#0xac]
eor w13,w0,w0,lsr #10
and w13,w13,#1023
add x13,x19,x13,lsl #4
ldr x14,[x13,#0xc0]
add w2,w2,#62
add w5,w5,#1
add w12,w12,#62
cmp w3,#62
ccmp w6,#1,#0,eq
ccmp w2,w8,#0,eq
ccmp w5,w9,#0,eq
ccmp w4,w12,#0,eq
b.ne Lstop
tst w0,#0xff000000
b.ne Lparent_slow
orr w7,w7,w0
cmp w14,w7
b.eq Lparent_hit
add x9,x13,#0x4000
ldr x14,[x9,#0xc0]
cmp w14,w7
b.ne Lparent_slow
Lparent_hit:
tbnz x14,#63,Lstop
add x3,x20,x14,lsr #32
b Lparent_hdr
Lparent_slow:
ldp w2,w3,[x19,#0x10]
cmp w0,w2
b.hs Lstop
cmp w0,w3
b.lo Lstop
ldr w2,[x19,#8]
add x2,x20,x2
add w3,w0,w0,lsl #1
add x2,x2,x3,lsl #2
ldr w3,[x2,#4]
tbz w3,#31,Lstop
and w3,w3,#0x7fffffff
ldp w4,w5,[x19,#0x18]
cmp w3,w5
b.hs Lstop
add x4,x20,x4
ldr w3,[x4,x3,lsl #2]
add x3,x20,x3
ldr w4,[x3,#20]
ldr w5,[x19,#0x2c]
cmp w4,w5
b.ne Lstop
// Publish validated compiled word into primary cache for future Lparent/Lunwind.
ldp x4,x5,[x13,#0xc0]
add x9,x13,#0x4000
stp x4,x5,[x9,#0xc0]
sub x4,x3,x20
orr x4,x7,x4,lsl #32
ldr w2,[x19,#0x6c]
add x2,x20,x2
ldr w2,[x2,x0,lsl #2]
cmp w2,#0x8000
csinv w2,w2,wzr,lo
ldr w5,[x3]
add w5,w5,#4
ldp w9,w12,[x3,#12]
bfi x5,x2,#32,#16
orr x5,x5,x9,lsl #48
orr x5,x5,x12,lsl #56
stp x4,x5,[x13,#0xc0]
Lparent_hdr:
ldp w12,w2,[x3]
sub w1,w1,#1
cmp w1,w2
b.hs Lstop
add x1,x3,x1,lsl #2
ldr w1,[x1,#24]
ldr x4,[x19,#0xb0]
add x2,x20,x12
add x2,x2,x1
ldr w1,[x2]
sub x4,x4,x25
tbnz w1,#30,Lstop
// Commit only after all checks. Lstop uses the new root depth after
// this point, even if the restored parent immediately traps or calls out.
sub w28,w28,#1
sub w10,w10,#1
str w10,[x19,#0x40]
sub x27,x27,#0x3e0
mov x26,x11
mov x25,x11
mov x21,x3
mov x12,x2
cmp x4,#0x800
b.ne Lparent_cap
add x4,x11,#0x800
str x4,[x19,#0xb0]
b Lreturn
Lparent_cap:
bl Lcapacity
b Lreturn
Lcheckpoint:
// At a loop checkpoint perform WATCH's clock test here. Register w22
// holds the continuation offset in this word, not an absolute address.
// Preserve the full Forth exit for a due pause, timeout or trap.
cmp w17,#2
b.ne Lstop
ldp w1,w2,[x19,#0xa0]               // T-LAST, 4 * ticks per ms
ldr w1,[x20,w1,uxtw]
mrs x0,cntvct_el0                   // same 32-bit elapsed time as TICKS
sub w0,w0,w1
cmp w0,w2
b.hs Lstop
ldr w16,[x21]
add x16,x20,x16
add x16,x16,x22
mov w28,#1024
b Lenter
// Work out how many internal calls can nest under the current live root.
// One frame holds 62 value slots and one control record. WB-BOUNDS and
// WB-LOAD have already checked the root itself. Preserves x1, x8, x12..x17, x22.
Lcapacity:
ldr w0,[x19,#0x40]
ldr w2,[x25,#8]
ldr w5,[x25,#20]
Lcapacity_have:
ldr w3,[x19,#4]
sub w3,w3,w2
cmp w3,#4030                       // 65 * 62: room for current + 64 children
b.lo Lcap_slow
cmp w5,#4031                       // 4095 - 64
b.hi Lcap_slow
cmp w0,#960                        // 1024 - 64
b.hi Lcap_slow
add x3,x25,#0x800                  // 64 * 32
str x3,[x19,#0xb0]
ret
Lcap_slow:
subs w3,w3,#62
csel w3,wzr,w3,lo
cmp w3,#3968                       // 64 * 62: slots do not limit below 64
b.hs Lcap_64
mov w4,#62
udiv w3,w3,w4
b Lcap_ctrl
Lcap_64:
mov w3,#64
Lcap_ctrl:
mov w4,#4095
subs w4,w4,w5
csel w4,wzr,w4,lo
cmp w3,w4
csel w3,w3,w4,lo
mov w4,#1024                       // WB-MAX-DEPTH
sub w4,w4,w0
cmp w3,w4
csel w3,w3,w4,lo
add x3,x25,x3,lsl #5
str x3,[x19,#0xb0]
ret
// Direct BL callees unwound into WB-FLY on a suspension or trap.
// Materialize any pending WB-FLY frames up to x9, then materialize the
// direct-BL frames from x9+32 through x26, and resume normal dispatch.
// Uses only scratch registers x0, x2..x7, x9..x11, x15, x16, preserving
// x1, x8, x12, x13, x14, x17, x22 without pushing onto x24.
Lunwind_direct:
sub x10,x9,x25
cbz x10,Lunwind_direct_bl
ldr w4,[x25,#8]
ldr w5,[x25,#20]
lsr w6,w10,#5
mov w7,#62
madd w4,w6,w7,w4
add w5,w5,w6
mov w3,#1
mov x11,x9
ldr w6,[x21,#16]
mov w16,w7
Lunwind_fly_loop:
stp w4,w7,[x11,#8]
stp w16,w5,[x11,#16]
stp w3,w6,[x11,#24]
cmp x11,x25
b.eq Lunwind_fly_done
add w16,w7,w6
ldr x15,[x24],#16
ldr w6,[x15,#16]
sub x11,x11,#32
sub w4,w4,#62
sub w5,w5,#1
b Lunwind_fly_loop
Lunwind_fly_done:
ldr w0,[x19,#0x40]
add w0,w0,w10,lsr #5
str w0,[x19,#0x40]
mov x25,x9
Lunwind_direct_bl:
ldr w4,[x25,#8]
ldr w5,[x25,#20]
mov x11,x25
mov w7,#62
ldr w9,[x19,#0xac]
Lunwind_bl_loop:
add x11,x11,#32
add w4,w4,#62
add w5,w5,#1
ldr w0,[x11]
eor w2,w0,w0,lsr #10
and w2,w2,#1023
add x2,x19,x2,lsl #4
ldp x10,x15,[x2,#0xc0]
tst w0,#0xff000000
b.ne Lunwind_bl_leaf
orr w3,w9,w0
cmp w10,w3
b.eq Lunwind_bl_hit
add x6,x2,#0x4000
ldr x16,[x6,#0xc0]
cmp w16,w3
b.ne Lunwind_bl_slow
mov x10,x16
ldr x15,[x6,#0xc8]
Lunwind_bl_hit:
tbnz x10,#63,Lunwind_bl_leaf
add x21,x20,x10,lsr #32
lsr x6,x15,#56
b Lunwind_bl_hdr
Lunwind_bl_slow:
ldr w16,[x19,#0x10]
cmp w0,w16
b.hs Lunwind_bl_leaf
ldr w16,[x19,#8]
add x16,x20,x16
add w3,w0,w0,lsl #1
add x16,x16,x3,lsl #2
ldr w3,[x16,#4]
tbz w3,#31,Lunwind_bl_leaf
and w3,w3,#0x7fffffff
ldp w16,w6,[x19,#0x18]
cmp w3,w6
b.hs Lunwind_bl_leaf
add x16,x20,x16
ldr w3,[x16,x3,lsl #2]
add x3,x20,x3
ldr w16,[x3,#20]
ldr w6,[x19,#0x2c]
cmp w16,w6
b.ne Lunwind_bl_leaf
mov x21,x3
// Publish validated compiled word into primary cache (evicting old to secondary).
add x6,x2,#0x4000
stp x10,x15,[x6,#0xc0]
orr w3,w9,w0
sub x10,x21,x20
orr x10,x3,x10,lsl #32
ldr w16,[x19,#0x6c]
add x16,x20,x16
ldr w16,[x16,x0,lsl #2]
cmp w16,#0x8000
csinv w16,w16,wzr,lo
ldr w15,[x21]
add w15,w15,#4
ldp w3,w6,[x21,#12]
bfi x15,x16,#32,#16
orr x15,x15,x3,lsl #48
orr x15,x15,x6,lsl #56
stp x10,x15,[x2,#0xc0]
Lunwind_bl_hdr:
mov w3,#1
add w16,w7,w6
str w16,[x11,#-16]
stp w4,w7,[x11,#8]
stp w7,w5,[x11,#16]
stp w3,w6,[x11,#24]
cmp x11,x26
b.ne Lunwind_bl_loop
sub x0,x26,x25
ldr w2,[x19,#0x40]
add w0,w2,w0,lsr #5
str w0,[x19,#0x40]
mov x25,x26
mov w2,w4
bl Lcapacity_have
b Lunwind_ready
Lunwind_bl_leaf:
sub x26,x11,#32
sub x0,x26,x25
ldr w2,[x19,#0x40]
add w2,w2,w0,lsr #5
str w2,[x19,#0x40]
mov x25,x26
b Lstop
Ltail_reload_x21:
ldr w2,[x19,#8]
add x2,x20,w2,uxtw
add w3,w0,w0,lsl #1
add x2,x2,w3,uxtw #2
ldr w3,[x2,#4]
tbz w3,#31,Lstop
and w3,w3,#0x7fffffff
ldr w4,[x19,#0x18]
add x4,x20,w4,uxtw
ldr w3,[x4,w3,uxtw #2]
add x21,x20,w3,uxtw
b Lunwind_ready
Lstop:
sub x0,x26,x25
// Materialize exactly the compiled frames still live on this exit. Walk
// backward from the current frame because a caller's stack pointer includes
// the child's result count. Tail calls preserve that count.
cbz x0,Lstop_depth
ldr w4,[x25,#8]
ldr w5,[x25,#20]
lsr w6,w0,#5
mov w7,#62
madd w4,w6,w7,w4
add w5,w5,w6
mov w8,#1
mov x9,x26
mov x10,x24
ldr w6,[x21,#16]
mov w11,w7
Lsave:
stp w4,w7,[x9,#8]
stp w11,w5,[x9,#16]
stp w8,w6,[x9,#24]
cmp x9,x25
b.eq Lstop_depth
add w11,w7,w6
ldr x12,[x10],#16
ldr w6,[x12,#16]
sub x9,x9,#32
sub w4,w4,#62
sub w5,w5,#1
b Lsave
Lstop_depth:
ldr w1,[x19,#0x40]
add w1,w1,w0,lsr #5
str w1,[x19,#0x40]
ldr w2,[x26,#8]
ldr w3,[x26,#20]
stp w2,w3,[x19,#0x44]                // WB-BASE, WB-CBASE
ldr w2,[x26]                         // a tail call can change ID at equal depth
sub x3,x21,x20
stp w2,w3,[x19,#0x4c]                // WB-ID, WB-WORD
str w17,[x19,#0x54]
sub x3,x27,x20
str w3,[x19,#0xa8]                   // WX-VAL
add x24,x24,x0,lsr #1
ldr x23,[x24],#8
ldr x30,[x24],#8
ldp x28,x29,[x24],#16
ldp x26,x27,[x24],#16
ldp x21,x25,[x24],#16
.ifdef MAC_HOST
ldp xzr,x19,[x24],#16
.else
ldp x18,x19,[x24],#16
.endif
