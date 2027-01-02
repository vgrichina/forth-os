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
stur x24,[x19,#-16]
ldur x18,[x19,#-8]
ldp w0,w23,[x19,#0x30]
cbnz x18,Lhw_base_entry
add x18,x20,x0
Lhw_base_entry:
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
ldr w0,[x19,#0x4c]                  // WB-ID for Lenter_ready
ldr x15,[x19,#0xb8]                // scalar after a cold call or host exit
// Share a single watchdog interval across the chain. Previously every
// call reset the loop counter and we went to Forth after just 64 calls.
mov w28,#8192
ldr w4,[x19,#0x38]
add x29,x20,x4
add x16,x20,x16
// x16 points at the validated CODE header. Skip its NATIVE cell.
Lenter:
add x16,x16,#4
Lenter_ready:
stp x0,x26,[x19,#0x90]
Lenter_same:
// A chain word gets its activation from x27 directly. Keep a signed
// last valid i32 byte address, including -4 for an empty memory.
sub x22,x23,#4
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
ldp x10,x9,[x19,#0x90]
ldr w0,[x26]
cmp x26,x9
b.ne Lunwind_direct
cmp w0,w10
b.ne Ltail_reload_x21
Lunwind_ready:
cmp w17,#1
b.ne Lcheckpoint
.ifdef MAC_HOST
// The callee obtained X16 with ADR in the executable view.
ldur x9,[x20,#-16]
sub x12,x16,x9
add x12,x20,x12
.else
mov x12,x16
.endif
ldp w8,w1,[x12]
// A call yields a one-based site. Imports, cold targets, invalid table
// entries and an exhausted work budget return to WB-DISPATCH.
ldr w7,[x19,#0xac]
subs w28,w28,#1
b.eq Lfuel_check
Lfuel_ok:
and w0,w8,#0x3fffffff
// Only a separately compiled ABI word issues status 1 here. Its
// call-site epilogue supplies the PC-relative address of the descriptor in X16.
// Keep w22 as the ordinary site index in case Forth has to take this call.
tst w8,#0xff000000
b.ne Ltagged
b Ltarget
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
str wzr,[x26,#24]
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
// WB-FLY returns. Cache validated import signature and empty-body identity
// in the 2KB import cache at [x19 + 0x90c0] keyed by WB-GENERATION.
Lempty_import:
ldp w4,w5,[x19,#0x78]
ldr w7,[x19,#0xac]
cmp w0,w5
b.hs Lstop
add x6,x20,w4,uxtw
and w2,w0,#127
add x9,x19,#10,lsl #12
add x6,x6,w0,uxtw #3
add x9,x9,x2,lsl #4
ldp w4,w5,[x6]
ldp x10,x14,[x9,#0xc0]
orr w3,w7,w0
cmp w10,w3
b.ne Limp_cache_miss
cbnz w1,Limp_cached_sig
orr x6,x4,x5,lsl #32
cmp x6,x14
b.ne Limp_cache_miss
tbz x10,#40,Limp_cached_sig
tbnz w8,#30,Lempty_tail
add x16,x12,#16
b Lenter_same
Lempty_tail:
ldr w4,[x21,#16]
cbnz w4,Lstop
mov w15,wzr
mov w17,#-1
b Ldone
Limp_cached_sig:
tbnz w8,#30,Lstop
ubfx x6,x10,#32,#8
ldr w3,[x19,#0x84]                  // WB-IMP-CFG
b Lfast_import_have_sig
Limp_cache_miss:
tst w0,#0xff000000
b.ne Lstop
ldr w6,[x19,#0x6c]                  // WF-TYPEIDS
ldr w7,[x19,#0x74]                  // WA-NT
add x6,x20,w6,uxtw
ldr w6,[x6,w0,uxtw #2]
ldp w10,w3,[x19,#0x80]              // WF-SIGS, WB-IMP-CFG
cmp w6,w7
b.hs Lstop
add x10,x20,w10,uxtw
ldrb w6,[x10,w6,uxtw]
// Check empty-body 0-arg void JS import when sig == 0 and w1 == 0.
cbnz w1,Limp_pub_nonempty
cbnz w6,Limp_pub_nonempty
cmn w5,#2                           // %OBJ
b.ne Limp_pub_nonempty
add x10,x20,w4,uxtw
ldrb w7,[x10]
cmp w7,#0x12                        // %FUNC
b.ne Limp_pub_nonempty
ldr w7,[x10,#0x14]                  // INFO
add x7,x20,w7,uxtw
ldr w7,[x7,#0xc]
tbz w7,#12,Limp_pub_nonempty        // %EMPTY-BODY
ldr w7,[x10,#4]
add x7,x20,w7,uxtw
ldr w7,[x7,#0x1c]                   // SFLAGS
tbnz w7,#5,Limp_pub_nonempty        // PROXY?
// Publish empty-body identity and skip host call!
ldr w7,[x19,#0xac]
orr w10,w7,w0
orr x10,x10,#0x10000000000          // bit 40 = empty-body void import
orr x14,x4,x5,lsl #32
stp x10,x14,[x9,#0xc0]
tbnz w8,#30,Lempty_tail
add x16,x12,#16
b Lenter_same
Limp_pub_nonempty:
ldr w7,[x19,#0xac]
orr w10,w7,w0
orr x10,x10,x6,lsl #32
orr x14,x4,x5,lsl #32
stp x10,x14,[x9,#0xc0]
tbnz w8,#30,Lstop
Lfast_import_have_sig:
ldr w11,[x19,#4]                    // WB-SLOTS
ldr w10,[x25,#8]                    // WB-BASE at root
sub x16,x26,x25                     // byte delta of frames on x24
and w7,w6,#0x7f
cmp w7,#0x41
b.hs Lstop
cmp w7,w1
b.ne Lstop
lsr w7,w6,#7
cbz x16,Lfast_import_root
lsr x9,x16,#5
mov w6,#62
madd w10,w9,w6,w10
Lfast_import_root:
cmp w1,w7
csel w9,w1,w7,hs
add x11,x24,x16,lsr #1              // x11 = x24_root (saved host regs)
add w10,w10,w9
add w10,w10,#62
cmp w10,w11
b.hi Lstop
// Fast-import round-trip directly inside WB-FLY (no Forth exit on fast path).
cbz w3,Lfast_import_exit
ldp x14,x13,[x11,#24]               // host x29 (JCTX), host x26 (JSP@)
add x3,x20,w3,uxtw                  // x3 = WB-IMP-CFG
add w9,w1,#3
mov x10,x16                         // byte delta of frames on x24
add x9,x13,w9,uxtw #3
ldr w15,[x14,#4]                    // JCTX+4 (JS stack limit)
add x15,x20,w15,uxtw
cmp x9,x15
b.hi Lfast_import_exit
// Materialize pending frames on WB-STACK once (keeping x24 pairs intact).
ldr w9,[x26,#24]
cbnz w9,Lfi_mat_done
ldr w2,[x25,#8]
ldr w6,[x25,#20]
lsr w9,w10,#5
mov w14,#62
madd w2,w9,w14,w2
add w6,w6,w9
mov w15,#1
mov x9,x26
mov x8,x24
ldr w16,[x21,#16]
mov w0,w14
Lfi_mat_loop:
stp w2,w14,[x9,#8]
stp w0,w6,[x9,#16]
stp w15,w16,[x9,#24]
cmp x9,x25
b.eq Lfi_mat_done
add w0,w14,w16
ldr x16,[x8],#16
ldr w16,[x16,#16]
sub x9,x9,#32
sub w2,w2,#62
sub w6,w6,#1
b Lfi_mat_loop
Lfi_mat_done:
mov w9,#62
str w22,[x26,#4]                    // 1-based site for resume
str w9,[x26,#16]                    // WX-SP = 62
ldr w2,[x19,#0]                     // WB-STACK
ldr w6,[x19,#0x40]                  // depth at x25
add w6,w6,w10,lsr #5
add x2,x20,w2,uxtw
mov w9,#-1
str w6,[x2]                         // WB-STACK[0] = depth
str w9,[x2,#0x10]                   // WB-STACK[4] = -1 (host marker)
// Flush pending chain/leaf counters if non-zero so throws and reentry keep exact counts.
ldr x2,[x19,#0x58]
cbnz x2,Lfi_tally
Lfi_tally_done:
// Bump WB-HOSTS and WB-CALLBACKS, capture WM-TURN and #GCS.
// Pack bit 1 of w7 = ((new_callbacks & 0x3f) == 0) so Lfi_commit avoids reloading WB-CALLBACKS.
ldp w2,w6,[x3,#4]                   // &WB-HOSTS, &WB-CALLBACKS
ldp w8,w9,[x3,#16]                  // &WM-TURN, &#GCS
ldr w14,[x20,w2,uxtw]
ldr w15,[x20,w6,uxtw]
ldr w8,[x20,w8,uxtw]                // saved_turn
ldr w9,[x20,w9,uxtw]                // saved_gc
add w14,w14,#1
add w15,w15,#1
str w14,[x20,w2,uxtw]
str w15,[x20,w6,uxtw]
tst w15,#0x3f
cset w14,eq
orr w7,w7,w14,lsl #1
// Save Wasm state on x24 (80 bytes).
stp x21,x12,[x24,#-16]!
stp x25,x26,[x24,#-16]!
stp x27,x11,[x24,#-16]!
stp x19,x3,[x24,#-16]!
stp w28,w7,[x24,#-16]!
stp w8,w9,[x24,#8]
// Push live JS import, JUNDEF, and boxed i32 args to JS stack (x26).
mov x26,x13
movn x14,#8,lsl #32
add x14,x14,#1
stp w4,w5,[x26]
str x14,[x26,#8]
add x26,x26,#16
cbz w1,Lfi_args_done
ldr w2,[x12,#8]
add x2,x27,w2,uxtw
cmp w1,#2
b.hi Lfi_args_many
b.eq Lfi_args_two
ldr w4,[x2]
orr x4,x4,#0xffffffff00000000
str x4,[x26],#8
b Lfi_args_done
Lfi_args_two:
ldr w4,[x2]
ldr w5,[x2,#8]
orr x4,x4,#0xffffffff00000000
orr x5,x5,#0xffffffff00000000
stp x4,x5,[x26],#16
b Lfi_args_done
Lfi_args_many:
mov w6,w1
Lfi_args_loop:
ldr w4,[x2],#8
orr x4,x4,#0xffffffff00000000
str x4,[x26],#8
subs w6,w6,#1
b.ne Lfi_args_loop
Lfi_args_done:
ldr w17,[x3,#32]                    // JCALL + 4
ldr x23,[x11,#0]                    // host Forth DSP
ldp x28,x29,[x11,#16]               // host FP@, JCTX
ldr x25,[x11,#56]                   // host x25 (NEXT / Mac exec base)
str wzr,[x23,#-4]!
mov w22,w1
.ifdef MAC_HOST
add x17,x25,w17,uxtw
.else
add x17,x20,w17,uxtw
.endif
blr x17
// JCALL returned. Unbox result and validate host state inline.
ldp w16,w11,[x24]                   // fuel, ret|(watch<<1)
ldp w14,w13,[x24,#8]                // saved_turn, saved_gc
ldp x19,x0,[x24,#16]                // WB-CTX, WB-IMP-CFG
tbz w11,#0,Lfi_void
ldp w15,w12,[x26,#-8]
cmn w12,#1                          // %INT?
b.ne Lfi_coerce
sub x26,x26,#8
b Lfi_check
Lfi_void:
sub x26,x26,#8
mov w15,wzr
Lfi_check:
ldp w1,w2,[x0,#16]                  // &WM-TURN, &#GCS
ldp w3,w10,[x0,#24]                 // &ARGC#, WB-U8-CACHE
ldp w4,w5,[x28,#0x28]               // arg[3]
ldp w6,w7,[x28,#0x80]               // arg[14]
ldr w1,[x20,w1,uxtw]
ldr w2,[x20,w2,uxtw]
ldr w3,[x20,w3,uxtw]
cmp w1,w14
ccmp w2,w13,#0,eq
b.ne Lfi_rejoin
cmp w3,#15
b.lo Lfi_rejoin
cmn w5,#2                           // arg[3] == %OBJ?
b.ne Lfi_rejoin
cmn w7,#2                           // arg[14] == %OBJ?
b.ne Lfi_check_arg3_only
// Interleave arg[3] and arg[14] pointer chases to hide L1 latency on Cortex-A53.
add x1,x20,w4,uxtw
add x3,x20,w6,uxtw
ldrb w2,[x1]                        // arg[3] type
ldrb w4,[x3]                        // arg[14] type
ldr w5,[x1,#4]                      // arg[3] SHAPE
ldr w7,[x3,#4]                      // arg[14] SHAPE
ldp w8,w9,[x1,#12]                  // arg[3] ELEMS, LENGTH
ldp w6,w14,[x3,#12]                 // arg[14] ELEMS, LENGTH
cmp w2,#0x11
ccmp w4,#0x11,#0,eq
b.ne Lfi_check_arg3_only
cbz w9,Lfi_rejoin
add x5,x20,w5,uxtw
add x7,x20,w7,uxtw
add x8,x20,w8,uxtw
add x12,x20,w6,uxtw
ldr w5,[x5,#28]                     // arg[3] SFLAGS
ldr w7,[x7,#28]                     // arg[14] SFLAGS
ldp w1,w13,[x8]                     // arg[3] backing flags, cap
ldp w2,w4,[x12]                     // arg[14] backing flags, cap
ldr x12,[x8,#8]                     // arg[3][0]
add x10,x20,w10,uxtw
ldr x3,[x10]                        // cached u8
and w5,w5,#7
orr w5,w5,w1,lsr #31
cmp w9,w13
ccmp w5,#0,#0,ls
b.ne Lfi_rejoin
cmp x12,x3
b.ne Lfi_u8_slow
Lfi_arg14:
and w7,w7,#7
orr w7,w7,w2,lsr #31
cmp w14,w4
ccmp w7,#0,#0,ls
b.ne Lfi_arg14_none
add w6,w6,#8
stp w6,w14,[x19,#0x78]
b Lfi_commit
Lfi_check_arg3_only:
ldr w4,[x28,#0x28]
add x1,x20,w4,uxtw
ldrb w2,[x1]
ldr w5,[x1,#4]
ldp w8,w9,[x1,#12]
cmp w2,#0x11
b.ne Lfi_rejoin
cbz w9,Lfi_rejoin
add x5,x20,w5,uxtw
add x8,x20,w8,uxtw
ldr w5,[x5,#28]
ldp w1,w13,[x8]
ldr x12,[x8,#8]
add x10,x20,w10,uxtw
ldr x3,[x10]
tst w5,#7
b.ne Lfi_rejoin
tbnz w1,#31,Lfi_rejoin
cmp w9,w13
b.hi Lfi_rejoin
cmp x12,x3
b.eq Lfi_arg14_none
lsr x1,x12,#32
cmn w1,#2
b.ne Lfi_rejoin
add x1,x20,w12,uxtw
ldrb w2,[x1]
ldr w5,[x1,#24]
ldp w8,w9,[x1,#16]
ldp w1,w13,[x19,#0x30]
cmp w2,#0x1e
ccmp w5,#1,#0,eq
ccmp w9,w1,#0,eq
ccmp w8,w13,#0,eq
b.ne Lfi_rejoin
str x12,[x10]
Lfi_arg14_none:
stp wzr,wzr,[x19,#0x78]
Lfi_commit:
ldr w1,[x0,#12]                     // &WB-KEPT
ldr w3,[x19,#0]                     // WB-STACK
tst w11,#2                          // (WB-CALLBACKS & 0x3f) == 0 ?
add x3,x20,w3,uxtw
ldr w5,[x20,w1,uxtw]
str wzr,[x3,#0x10]                  // clear host marker
ccmp w16,#1,#4,eq
add w5,w5,#1
str w5,[x20,w1,uxtw]
b.ls Lfi_watch
Lfi_resume:
.ifdef MAC_HOST
ldr w23,[x19,#0x34]
.else
ldur x18,[x19,#-8]
ldp w0,w23,[x19,#0x30]
.endif
ldr w4,[x19,#0x38]
ldp x21,x12,[x24,#64]
ldp x25,x26,[x24,#48]
ldr x27,[x24,#32]
add x24,x24,#80
mov w28,w16
.ifndef MAC_HOST
cbnz x18,Lfi_hw_base
add x18,x20,x0
Lfi_hw_base:
.endif
add x16,x12,#16
add x29,x20,x4
b Lenter_same
Lfi_u8_slow:
lsr x1,x12,#32
cmn w1,#2
b.ne Lfi_rejoin
add x1,x20,w12,uxtw
ldrb w3,[x1]
ldr w5,[x1,#24]
ldp w8,w9,[x1,#16]
ldp w1,w13,[x19,#0x30]
cmp w3,#0x1e
ccmp w5,#1,#0,eq
ccmp w9,w1,#0,eq
ccmp w8,w13,#0,eq
b.ne Lfi_rejoin
str x12,[x10]
b Lfi_arg14
Lfi_watch:
ldp w1,w2,[x19,#0xa0]
ldr w1,[x20,w1,uxtw]
mrs x0,cntvct_el0
sub w0,w0,w1
cmp w0,w2
b.hs Lfi_watch_exit
mov w16,#8192
b Lfi_resume
Lfi_watch_exit:
tbz w11,#0,Lfi_watch_void
stp w15,wzr,[x19,#0xb8]
Lfi_watch_void:
add x24,x24,#32
ldp x27,x11,[x24],#16
ldp x25,x26,[x24],#16
ldp x21,x12,[x24],#16
sub x10,x12,x20
str w10,[x19,#0x94]
mov w17,#4
sub x0,x26,x25
b Lstop_depth
Lfi_coerce:
add x24,x24,#32
ldp x27,x10,[x24],#16
str x26,[x10,#32]                   // pass live JSP@ (with return value) to Forth
ldp x25,x26,[x24],#16
ldp x21,x12,[x24],#16
stp w14,w13,[x19,#0x88]             // saved_turn, saved_gc (ret is always 1)
sub x10,x12,x20
str w10,[x19,#0x94]
mov w17,#5
sub x0,x26,x25
b Lstop_depth
Lfi_rejoin:
add x24,x24,#32
ldp x27,x10,[x24],#16
ldp x25,x26,[x24],#16
ldp x21,x12,[x24],#16
and w11,w11,#1
stp w15,w11,[x19,#0x88]             // val, ret
mov w17,#6
sub x0,x26,x25
b Lstop_depth
Lfi_tally:
str xzr,[x19,#0x58]
lsr x6,x2,#32
cbz w2,Lfi_tally_leaves
ldp w8,w9,[x3,#36]
ldr w14,[x20,w8,uxtw]
ldr w15,[x20,w9,uxtw]
add w14,w14,w2
add w15,w15,w2
str w14,[x20,w8,uxtw]
str w15,[x20,w9,uxtw]
Lfi_tally_leaves:
cbz w6,Lfi_tally_done
ldp w8,w9,[x3,#44]
ldr w14,[x20,w8,uxtw]
ldr w15,[x20,w9,uxtw]
add w14,w14,w6
add w15,w15,w6
str w14,[x20,w8,uxtw]
str w15,[x20,w9,uxtw]
b Lfi_tally_done
Lfast_import_exit:
ldr w9,[x12,#8]
str w1,[x19,#0x88]                  // args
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
tbz w2,#30,Lreturn_same
// The native loop cannot call out, mutate its private tables or move
// code. The pair saved on entry remains valid until we leave WB-FLY.
Ldone:
cmp x26,x25
b.eq Lparent
sub x27,x27,#0x3e0
sub x26,x26,#32
ldr w0,[x26]
ldp x21,x12,[x24],#16
// The browser continuation restores live operands below X15.
Lreturn:
add x16,x12,#16
b Lenter_ready
Lreturn_same:
add x16,x12,#16
b Lenter_same
// A cold call or JS import can end one native run while leaving compiled
// callers on the ordinary Wasm stack. Recover their validated continuations
// as the completed frames unwind, without going through the Forth driver.
Lparent:
// Defer publishing x15 to [x27] / w22 until Lparent_stop; parent resume uses x15 directly.
cmp w28,#1
b.ls Lparent_fuel
Lparent_fuel_ok:
ldr w10,[x19,#0x40]
sub x11,x26,#32
cmp w10,#1
b.ls Lparent_stop
ldp w0,w1,[x11]                      // caller index and one-based call site
// Start 32KB target-cache probe immediately to hide latency behind frame validation.
eor w13,w0,w0,lsr #10
and w13,w13,#1023
add x13,x19,x13,lsl #4
ldr x14,[x13,#0xc0]
ldp w2,w3,[x11,#8]                  // caller base and local count
ldp w4,w5,[x11,#16]                 // caller SP and control base
ldr w6,[x11,#24]
ldr w8,[x26,#8]
ldr w9,[x26,#20]
ldr w12,[x21,#16]
ldr w7,[x19,#0xac]
add w2,w2,#62
add w5,w5,#1
add w12,w12,#62
cmp w3,#62
ccmp w6,#1,#0,eq
ccmp w2,w8,#0,eq
ccmp w5,w9,#0,eq
ccmp w4,w12,#0,eq
b.ne Lparent_stop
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
tbnz x14,#63,Lparent_stop
add x3,x20,x14,lsr #32
Lparent_hdr:
ldp w12,w2,[x3]
ldr x4,[x19,#0xb0]
sub w1,w1,#1
sub w6,w28,#1
sub w7,w10,#1
cmp w1,w2
b.hs Lparent_stop
add x1,x3,x1,lsl #2
ldr w1,[x1,#24]
add x2,x20,x12
sub x4,x4,x25
add x8,x11,#0x800
add x2,x2,x1
ldr w1,[x2]
add x16,x2,#16
tbnz w1,#30,Lparent_stop
// Commit only after all checks. Lstop uses the new root depth after
// this point, even if the restored parent immediately traps or calls out.
mov w28,w6
str w7,[x19,#0x40]
sub x27,x27,#0x3e0
mov x26,x11
mov x25,x11
mov x21,x3
mov x12,x2
cmp x4,#0x800
b.ne Lparent_cap
str x8,[x19,#0xb0]
b Lenter_ready
Lparent_cap:
bl Lcapacity
ldr w0,[x26]
b Lreturn
Lparent_slow:
ldp w2,w3,[x19,#0x10]
cmp w0,w2
b.hs Lparent_stop
cmp w0,w3
b.lo Lparent_stop
ldr w2,[x19,#8]
add x2,x20,x2
add w3,w0,w0,lsl #1
add x2,x2,x3,lsl #2
ldr w3,[x2,#4]
tbz w3,#31,Lparent_stop
and w3,w3,#0x7fffffff
ldp w4,w5,[x19,#0x18]
cmp w3,w5
b.hs Lparent_stop
add x4,x20,x4
ldr w3,[x4,x3,lsl #2]
add x3,x20,x3
ldr w4,[x3,#20]
ldr w5,[x19,#0x2c]
cmp w4,w5
b.ne Lparent_stop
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
b Lparent_hdr
Lparent_fuel:
ldp w1,w2,[x19,#0xa0]
ldr w1,[x20,w1,uxtw]
mrs x0,cntvct_el0
sub w0,w0,w1
cmp w0,w2
b.hs Lparent_stop
mov w28,#8192
b Lparent_fuel_ok
Lparent_stop:
str x15,[x27]
mov w22,w15
b Lstop
Lfuel_check:
ldp w2,w3,[x19,#0xa0]
ldr w2,[x20,w2,uxtw]
mrs x0,cntvct_el0
sub w0,w0,w2
cmp w0,w3
b.hs Lstop
mov w28,#8192
b Lfuel_ok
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
add x16,x16,#4
mov w28,#8192
b Lenter_same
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
// Direct BL / WB-IND callees unwound into WB-FLY on a suspension or trap.
// Push validated (caller_hdr, caller_desc) pairs onto x24 for frames x9..x26-32,
// keeping x25 unchanged so returns hit Ldone instead of Lparent/Lparent_hdr.
// Preserves x16 (yield descriptor), w17 (status), w22 (site/checkpoint).
Lunwind_direct:
mov x11,x9
ldr w7,[x19,#0xac]
ldr w0,[x11]
cmp w0,w10
b.eq Lunwind_bl_push
// Frame x9 did a tail call before calling its child: reload x21 for [x9].
eor w2,w0,w0,lsr #10
and w2,w2,#1023
add x2,x19,x2,lsl #4
ldr x10,[x2,#0xc0]
tst w0,#0xff000000
b.ne Lunwind_bl_fail_root
orr w3,w7,w0
cmp w10,w3
b.eq Lunwind_root_hit
add x6,x2,#0x4000
ldr x10,[x6,#0xc0]
cmp w10,w3
b.ne Lunwind_root_slow
Lunwind_root_hit:
tbnz x10,#63,Lunwind_bl_fail_root
add x21,x20,x10,lsr #32
b Lunwind_bl_push
Lunwind_root_slow:
ldr w14,[x19,#0x10]
cmp w0,w14
b.hs Lunwind_bl_fail_root
ldr w14,[x19,#8]
add x14,x20,x14
add w3,w0,w0,lsl #1
add x14,x14,x3,lsl #2
ldr w3,[x14,#4]
tbz w3,#31,Lunwind_bl_fail_root
and w3,w3,#0x7fffffff
ldp w14,w6,[x19,#0x18]
cmp w3,w6
b.hs Lunwind_bl_fail_root
add x14,x20,x14
ldr w3,[x14,x3,lsl #2]
add x21,x20,x3
Lunwind_bl_push:
// x11 is a caller frame (< x26) with validated header in x21.
// Derive its call descriptor from [x11, #4] (1-based site) and push (x21, desc) onto x24.
ldr w2,[x11,#4]
ldp w3,w4,[x21]
sub w2,w2,#1
cmp w2,w4
b.hs Lunwind_bl_fail_cur
add x5,x21,w2,uxtw #2
ldr w5,[x5,#24]
add x3,x20,w3,uxtw
add x3,x3,w5,uxtw
ldr w6,[x3]
tbnz w6,#30,Lunwind_bl_fail_cur
stp x21,x3,[x24,#-16]!
// Advance to child frame x11 + 32, mark unmaterialized, and resolve its header into x21.
add x11,x11,#32
str wzr,[x11,#24]
ldr w0,[x11]
eor w2,w0,w0,lsr #10
and w2,w2,#1023
add x2,x19,x2,lsl #4
ldr x10,[x2,#0xc0]
tst w0,#0xff000000
b.ne Lunwind_bl_leaf
orr w3,w7,w0
cmp w10,w3
b.eq Lunwind_bl_hit
add x6,x2,#0x4000
ldr x10,[x6,#0xc0]
cmp w10,w3
b.ne Lunwind_bl_slow
Lunwind_bl_hit:
tbnz x10,#63,Lunwind_bl_leaf
add x21,x20,x10,lsr #32
cmp x11,x26
b.ne Lunwind_bl_push
ldr w0,[x26]
stp x0,x26,[x19,#0x90]
b Lunwind_ready
Lunwind_bl_slow:
ldr w14,[x19,#0x10]
cmp w0,w14
b.hs Lunwind_bl_leaf
ldr w14,[x19,#8]
add x14,x20,x14
add w3,w0,w0,lsl #1
add x14,x14,x3,lsl #2
ldr w3,[x14,#4]
tbz w3,#31,Lunwind_bl_leaf
and w3,w3,#0x7fffffff
ldp w14,w6,[x19,#0x18]
cmp w3,w6
b.hs Lunwind_bl_leaf
add x14,x20,x14
ldr w3,[x14,x3,lsl #2]
add x3,x20,x3
ldr w14,[x3,#20]
ldr w6,[x19,#0x2c]
cmp w14,w6
b.ne Lunwind_bl_leaf
mov x21,x3
// Publish validated compiled word into primary cache (evicting old to secondary).
ldp x10,x15,[x2,#0xc0]
add x6,x2,#0x4000
stp x10,x15,[x6,#0xc0]
orr w3,w7,w0
sub x10,x21,x20
orr x10,x3,x10,lsl #32
ldr w14,[x19,#0x6c]
add x14,x20,x14
ldr w14,[x14,x0,lsl #2]
cmp w14,#0x8000
csinv w14,w14,wzr,lo
ldr w15,[x21]
add w15,w15,#4
ldp w3,w6,[x21,#12]
bfi x15,x14,#32,#16
orr x15,x15,x3,lsl #48
orr x15,x15,x6,lsl #56
stp x10,x15,[x2,#0xc0]
cmp x11,x26
b.ne Lunwind_bl_push
ldr w0,[x26]
stp x0,x26,[x19,#0x90]
b Lunwind_ready
Lunwind_bl_leaf:
ldp x21,x3,[x24],#16
sub x26,x11,#32
b Lstop
Lunwind_bl_fail_cur:
mov x26,x11
b Lstop
Lunwind_bl_fail_root:
mov x26,x9
b Lstop
Ltail_reload_x21:
ldr w7,[x19,#0xac]
eor w2,w0,w0,lsr #10
and w2,w2,#1023
add x2,x19,x2,lsl #4
ldp x10,x15,[x2,#0xc0]
tst w0,#0xff000000
b.ne Ltail_reload_slow
orr w3,w7,w0
cmp w10,w3
b.eq Ltail_reload_hit
add x6,x2,#0x4000
ldr x10,[x6,#0xc0]
cmp w10,w3
b.ne Ltail_reload_slow
Ltail_reload_hit:
tbnz x10,#63,Lstop
add x21,x20,x10,lsr #32
str x0,[x19,#0x90]
ldr w0,[x26]
stp x0,x26,[x19,#0x90]
b Lunwind_ready
Ltail_reload_slow:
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
str x0,[x19,#0x90]
ldr w0,[x26]
stp x0,x26,[x19,#0x90]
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
