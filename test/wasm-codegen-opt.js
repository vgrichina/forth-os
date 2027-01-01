// Adversarial tests for ARM64 Wasm codegen optimizations:
// - Direct forward conditional branches (br_if, if { br } end, if { return } end)
// - Compare/eqz/fcmp/i64.cmp + select fusion (CSEL) + pinned destination
// - i32.and + TST fusion (eqz, if, br_if, select, ==0, !=0)
// - Negative small-immediate folding (ADD/SUB/CMN) with signed/unsigned boundaries
// - Shifted-register ALU folding (shl/shr_s/shr_u + add/sub/and/or/xor)
// - Pinned-local destination & operand fusions (loads, globals, stores, pairs, branches, unary)
// - X17 bounds-check reuse across indirect loads and freeze safety across if/br_if
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const { run } = require('./paint');

const large = ' nop'.repeat(2048);
const source = `(module
  (memory (export "memory") 1 1)
  (global $g0 (mut i32) (i32.const 0))
  (global $g1 (mut i32) (i32.const 0))

  ;; 0. Forward br_if, if { br } end (depth 0/1/2, loop backedge), if { return } end,
  ;;    value-bearing br_if, if/else, and non-0/1 eqz inputs.
  (func (export "fwd_branches") (param $p i32) (param $a i32) (param $b i32) (result i32)
    (local $acc i32) (local $i i32)
    block $out
      block $mid
        block $inner
          ;; if (void) { br 0 } end -> must consume cond as a no-op
          local.get $a i32.eqz
          if
            br 0
          end
          ;; if (void) { br $inner } end -> forward conditional branch
          local.get $a i32.const 1 i32.eq
          if
            br $inner
          end
          ;; br_if $mid with pinned local directly
          local.get $b br_if $mid
          ;; if (void) { br $out } end
          local.get $a i32.const 2 i32.eq
          if
            br $out
          end
          i32.const 10 local.set $acc
          br $out
        end
        i32.const 20 local.set $acc
        br $out
      end
      ;; Value-bearing block with br_if (must keep value intact!)
      block $val (result i32)
        i32.const 30
        local.get $a i32.const 3 i32.eq br_if $val
        drop
        i32.const 35
      end
      local.set $acc
      ;; if/else must NOT be misrecognized as if { br } end
      local.get $a i32.const 4 i32.eq
      if (result i32)
        i32.const 100
      else
        i32.const 200
      end
      local.get $acc i32.add local.set $acc
    end
    ;; Loop with if (void) { br $loop } end backedge
    i32.const 0 local.set $i
    loop $lp
      local.get $acc i32.const 1 i32.add local.set $acc
      local.get $i i32.const 1 i32.add local.tee $i
      i32.const 3 i32.lt_u
      if
        br $lp
      end
    end
    local.get $acc local.get $p i32.add
    ${large})

  ;; 1. Void function with if { return } end (both inside block and top-level)
  (func $void_ret (param $a i32) (param $b i32)
    i32.const 11 global.set $g0
    block $blk
      local.get $a i32.eqz
      if
        return
      end
      i32.const 22 global.set $g0
      local.get $b i32.const 7 i32.eq
      if
        return
      end
    end
    i32.const 33 global.set $g0
    ${large})
  (func (export "test_void_ret") (param $a i32) (param $b i32) (param $c i32) (result i32)
    local.get $a local.get $b call $void_ret
    global.get $g0)

  ;; 2. Compare / eqz / i64.cmp / f32.cmp / f64.cmp / CCMP + select (plus pinned dst)
  (func (export "select_cmp") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $acc i32) (local $w i64)
    ;; All 10 i32 comparisons + select (including into pinned local $b/$acc)
    i32.const 11 i32.const 22 local.get $a local.get $b i32.eq select local.set $acc
    local.get $acc i32.const 33 i32.const 44 local.get $a local.get $b i32.ne select i32.add local.set $acc
    local.get $acc i32.const 55 i32.const 66 local.get $a local.get $b i32.lt_s select i32.add local.set $acc
    local.get $acc i32.const 77 i32.const 88 local.get $a local.get $b i32.lt_u select i32.add local.set $acc
    local.get $acc i32.const 99 i32.const 111 local.get $a local.get $b i32.gt_s select i32.add local.set $acc
    local.get $acc i32.const 122 i32.const 133 local.get $a local.get $b i32.gt_u select i32.add local.set $acc
    local.get $acc i32.const 144 i32.const 155 local.get $a local.get $b i32.le_s select i32.add local.set $acc
    local.get $acc i32.const 166 i32.const 177 local.get $a local.get $b i32.le_u select i32.add local.set $acc
    local.get $acc i32.const 188 i32.const 199 local.get $a local.get $b i32.ge_s select i32.add local.set $acc
    local.get $acc i32.const 210 i32.const 221 local.get $a local.get $b i32.ge_u select i32.add local.set $acc
    ;; i32.eqz + select (non-0/1 values!) and plain non-cmp select
    local.get $acc i32.const 300 i32.const 400 local.get $c i32.eqz select i32.add local.set $acc
    local.get $acc i32.const 500 i32.const 600 local.get $c select i32.add local.set $acc
    ;; CCMP (WF-BOOL-FUSE) + select
    local.get $acc i32.const 700 i32.const 800
    local.get $a i32.const 0 i32.ge_s local.get $b i32.const 5 i32.lt_s i32.and
    select i32.add local.set $acc
    ;; i64 comparison + select into wide local $w (must preserve upper 32 bits!)
    i64.const 0x1122334455667788 i64.const 0x0fedcba987654321
    local.get $a i64.extend_i32_s local.get $b i64.extend_i32_s i64.lt_s
    select local.set $w
    local.get $acc
    local.get $w i32.wrap_i64 i32.add
    local.get $w i64.const 32 i64.shr_u i32.wrap_i64 i32.add
    ${large})

  ;; 3. Float comparisons (including NaN and signed zero!) + select
  (func (export "select_float") (param $a_bits i32) (param $b_bits i32) (param $c i32) (result i32)
    (local $fa f32) (local $fb f32) (local $da f64) (local $db f64) (local $r i32)
    local.get $a_bits f32.reinterpret_i32 local.set $fa
    local.get $b_bits f32.reinterpret_i32 local.set $fb
    local.get $fa f64.promote_f32 local.set $da
    local.get $fb f64.promote_f32 local.set $db
    i32.const 1 i32.const 0 local.get $fa local.get $fb f32.eq select
    i32.const 2 i32.const 0 local.get $fa local.get $fb f32.ne select i32.or
    i32.const 4 i32.const 0 local.get $fa local.get $fb f32.lt select i32.or
    i32.const 8 i32.const 0 local.get $fa local.get $fb f32.gt select i32.or
    i32.const 16 i32.const 0 local.get $fa local.get $fb f32.le select i32.or
    i32.const 32 i32.const 0 local.get $fa local.get $fb f32.ge select i32.or
    i32.const 64 i32.const 0 local.get $da local.get $db f64.eq select i32.or
    i32.const 128 i32.const 0 local.get $da local.get $db f64.ne select i32.or
    i32.const 256 i32.const 0 local.get $da local.get $db f64.lt select i32.or
    i32.const 512 i32.const 0 local.get $da local.get $db f64.gt select i32.or
    i32.const 1024 i32.const 0 local.get $da local.get $db f64.le select i32.or
    i32.const 2048 i32.const 0 local.get $da local.get $db f64.ge select i32.or
    ${large})

  ;; 4. i32.and + TST fusions (immediate mask, pinned, reg-reg, ==0, !=0, eqz, if, br_if, select)
  (func (export "and_tst") (param $x i32) (param $y i32) (param $z i32) (result i32)
    (local $acc i32)
    ;; Keep $y hot for HPIN
    local.get $x i32.const 1 i32.and i32.eqz local.set $acc
    local.get $acc local.get $y i32.const 0x80000000 i32.and i32.eqz i32.const 1 i32.shl i32.or local.set $acc
    local.get $acc local.get $x i32.const 0x40000000 i32.and i32.const 0 i32.ne i32.const 2 i32.shl i32.or local.set $acc
    local.get $acc local.get $y i32.const 0x7fff i32.and i32.const 0 i32.eq i32.const 3 i32.shl i32.or local.set $acc
    ;; Non-encodable mask fallback (0x55555555)
    local.get $acc local.get $x i32.const 0x55555555 i32.and i32.eqz i32.const 4 i32.shl i32.or local.set $acc
    ;; Reg-reg and + eqz / if / br_if / select
    local.get $acc local.get $x local.get $y i32.and i32.eqz i32.const 5 i32.shl i32.or local.set $acc
    local.get $acc local.get $x local.get $y i32.and i32.const 0 i32.ne i32.const 6 i32.shl i32.or local.set $acc
    local.get $x i32.const 4 i32.and
    if
      local.get $acc i32.const 128 i32.or local.set $acc
    end
    block $skip
      local.get $y i32.const 8 i32.and br_if $skip
      local.get $acc i32.const 256 i32.or local.set $acc
    end
    block $skip2
      local.get $x local.get $y i32.and br_if $skip2
      local.get $acc i32.const 512 i32.or local.set $acc
    end
    ;; Stack operand (non-pinned expression) + and + select / if / ==0
    local.get $acc
    i32.const 1024 i32.const 0
    local.get $x local.get $z i32.xor i32.const 0x100 i32.and
    select i32.or local.set $acc
    local.get $acc
    i32.const 2048 i32.const 0
    local.get $x local.get $z i32.xor i32.const 0x200 i32.and i32.const 0 i32.eq
    select i32.or local.set $acc
    local.get $x local.get $z i32.xor local.get $y i32.and
    if
      local.get $acc i32.const 4096 i32.or local.set $acc
    end
    local.get $acc
    ${large})

  ;; 5. Negative small-immediate folding (ADD/SUB/CMN) + edge constants (-1, -4095, -4096, INT_MIN)
  (func (export "neg_imm") (param $x i32) (param $y i32) (param $z i32) (result i32)
    (local $acc i32)
    ;; Pinned add/sub with -1, -4095, -4096 (must fall back!), INT_MIN (must fall back!)
    local.get $x i32.const -1 i32.add
    local.get $y i32.const -7 i32.sub i32.add
    local.get $x i32.const -4095 i32.add i32.add
    local.get $y i32.const -4096 i32.add i32.add
    local.get $x i32.const -2147483648 i32.add i32.add
    ;; Stack add/sub with negative immediates
    local.get $x local.get $y i32.xor i32.const -13 i32.add i32.add
    local.get $x local.get $y i32.xor i32.const -4095 i32.sub i32.add
    local.set $acc
    ;; All 10 comparisons against -1, -4095, -4096, INT_MIN (both pinned and stack!)
    local.get $acc
    local.get $x i32.const -1 i32.eq i32.add
    local.get $x i32.const -1 i32.ne i32.const 1 i32.shl i32.add
    local.get $x i32.const -1 i32.lt_s i32.const 2 i32.shl i32.add
    local.get $x i32.const -1 i32.lt_u i32.const 3 i32.shl i32.add
    local.get $x i32.const -1 i32.gt_s i32.const 4 i32.shl i32.add
    local.get $x i32.const -1 i32.gt_u i32.const 5 i32.shl i32.add
    local.get $x i32.const -1 i32.le_s i32.const 6 i32.shl i32.add
    local.get $x i32.const -1 i32.le_u i32.const 7 i32.shl i32.add
    local.get $x i32.const -1 i32.ge_s i32.const 8 i32.shl i32.add
    local.get $x i32.const -1 i32.ge_u i32.const 9 i32.shl i32.add
    local.get $y i32.const -4095 i32.lt_s i32.const 10 i32.shl i32.add
    local.get $y i32.const -4095 i32.lt_u i32.const 11 i32.shl i32.add
    local.get $y i32.const -4096 i32.lt_s i32.const 12 i32.shl i32.add
    local.get $y i32.const -4096 i32.lt_u i32.const 13 i32.shl i32.add
    local.get $y i32.const -2147483648 i32.eq i32.const 14 i32.shl i32.add
    ;; Stack value compared with -5
    local.get $x local.get $z i32.add i32.const -5 i32.ge_s i32.const 15 i32.shl i32.add
    local.get $x local.get $z i32.add i32.const -5 i32.ge_u i32.const 16 i32.shl i32.add
    ${large})

  ;; 6. Shifted-register ALU (stack & pinned, all 3 shifts x 5 ops, edge shift counts 0/31/32/-1)
  (func (export "shifted_alu") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32)
    ;; Pinned right operand: a OP (b SHIFT s)
    local.get $a local.get $b i32.const 2 i32.shl i32.add local.set $r
    local.get $r local.get $b i32.const 3 i32.shr_s i32.sub local.set $r
    local.get $r local.get $b i32.const 5 i32.shr_u i32.xor local.set $r
    local.get $r local.get $b i32.const 0 i32.shl i32.or local.set $r
    local.get $r local.get $b i32.const 31 i32.shr_s i32.and local.set $r
    ;; Edge shift counts: 32 (mod 32 = 0), 35 (mod 32 = 3), -1 (mod 32 = 31)
    local.get $r local.get $a i32.const 32 i32.shl i32.add local.set $r
    local.get $r local.get $b i32.const 35 i32.shr_u i32.sub local.set $r
    local.get $r local.get $a i32.const -1 i32.shr_s i32.xor local.set $r
    ;; Stack right operand (computed expression)
    local.get $r local.get $b local.get $c i32.xor i32.const 4 i32.shl i32.add local.set $r
    local.get $r local.get $a local.get $c i32.add i32.const 7 i32.shr_s i32.sub local.set $r
    local.get $r local.get $a local.get $b i32.or i32.const 11 i32.shr_u i32.xor local.set $r
    ;; Non-commutative sub check: must compute left - (right << s)
    local.get $c local.get $b i32.const 1 i32.shl i32.sub local.get $r i32.add
    ${large})

  ;; 7. Pinned-local destination & operand fusions (loads, globals, stores, pairs, unary, self-overwrite)
  (func (export "pin_fusions") (param $p i32) (param $q i32) (param $n i32) (result i32)
    (local $u0 i32) (local $u1 i32) (local $k i32)
    ;; Keep $q and $k hot for HPIN; leave $u0/$u1 cold (unpinned)
    i32.const 0 local.set $u0
    i32.const 42 local.set $k
    local.get $q global.set $g0
    global.get $g0 local.set $k
    ;; Pinned-to-pinned copy and self-copy
    local.get $k local.set $k
    local.get $k local.set $u1
    local.get $u1 local.set $k
    ;; Pinned-to-pinned ALU and compare
    local.get $k local.get $q i32.add local.set $k
    local.get $k local.get $q i32.sub local.set $k
    local.get $k local.get $q i32.mul local.set $k
    local.get $k local.get $q i32.lt_u
    if
      local.get $k i32.const 1 i32.add local.set $k
    end
    ;; Unary ops directly into pinned local
    local.get $k i32.clz local.set $k
    local.get $q i32.ctz local.get $k i32.add local.set $k
    local.get $q i32.extend8_s local.get $k i32.add local.set $k
    local.get $q i32.extend16_s local.get $k i32.add local.set $k
    ;; Store from pinned value to computed address
    local.get $p i32.const 4 i32.add local.get $k i32.store
    ;; Load directly into pinned local $k, AND self-overwrite $p = *(p+0)!
    local.get $p i32.load offset=4 local.set $k
    local.get $p i32.load offset=0 local.set $p
    ;; Subsequent load MUST use the NEW $p (X17 must have been invalidated!)
    local.get $p i32.load offset=0 local.get $k i32.add local.get $u0 i32.add
    ${large})

  ;; 8. Interleaved indirect loads between [p+4], [p+8], [p+12] -> MUST share 1 CCMP W16,W23!
  (func (export "indirect_breg") (param $p i32) (param $q i32) (param $n i32) (result i32)
    local.get $p i32.load offset=4
    local.get $p i32.load offset=8 i32.load i32.add
    local.get $p i32.load offset=12 i32.load i32.add
    local.get $p i32.load offset=16 i32.add
    ${large})

  ;; 9. Freeze safety across br_if and if: MUST NOT hoist OOB check above branch!
  (func (export "branch_freeze") (param $p i32) (param $cond i32) (param $mode i32) (result i32)
    (local $v i32)
    local.get $p i32.load offset=4 local.set $v
    block $out
      local.get $cond br_if $out
      ;; If cond != 0, we MUST NOT execute or hoist this OOB load at offset=12!
      local.get $p i32.load offset=12 local.get $v i32.add local.set $v
    end
    local.get $p i32.load offset=4 local.set $v
    local.get $mode
    if
      ;; If mode == 0, we MUST NOT execute or hoist this OOB load at offset=12!
      local.get $p i32.load offset=12 local.get $v i32.add local.set $v
    end
    local.get $v
    ${large})

  ;; 10. Lazy pinned-register aliasing & local.tee $pin hazards
  (func (export "lazy_alias_hazard") (param $p i32) (param $q i32) (param $n i32) (result i32)
    (local $k i32) (local $i i32) (local $acc i32)
    ;; Keep $q, $k, $i, $acc hot for HPIN!
    local.get $q local.set $k
    ;; Push $p and $q onto stack BEFORE mutating $p and $q -> must preserve OLD values!
    local.get $p
    local.get $q
    local.get $p i32.const 10 i32.add local.set $p
    local.get $q i32.const 20 i32.add local.tee $q
    drop
    ;; Stack has (old_p, old_q): add them
    i32.add local.set $acc
    ;; Push $k, mutate $k via load-into-pin, must preserve old $k!
    local.get $k
    local.get $p i32.const 0 i32.add i32.const 255 i32.and i32.load offset=0 local.set $k
    local.get $k i32.add local.get $acc i32.add local.set $acc
    ;; Shadow-stack idiom: global.get; sub 16; local.tee $k; global.set
    i32.const 1000 global.set $g0
    global.get $g0 i32.const 16 i32.sub local.tee $k global.set $g0
    local.get $acc local.get $k i32.add global.get $g0 i32.add local.set $acc
    ;; Loop with local.tee $i + compare + br_if, plus live aliased value across if/else!
    i32.const 0 local.set $i
    loop $lp
      local.get $p
      local.get $i i32.const 1 i32.and
      if (result i32)
        local.get $p i32.const 3 i32.add local.set $p
        local.get $p
      else
        local.get $q i32.const 5 i32.add local.set $q
        local.get $q
      end
      ;; Top of stack is (old_p_before_if, new_p_or_q)
      i32.xor local.get $acc i32.add local.set $acc
      local.get $i i32.const 1 i32.add local.tee $i
      local.get $n i32.const 7 i32.and i32.lt_u br_if $lp
    end
    ;; Cross-copy tee: local.get $q; local.set $k; local.get $k, then mutate $q
    local.get $q local.set $k local.get $k
    local.get $q i32.const 99 i32.add local.set $q
    local.get $acc i32.add
    ;; Self-copy & drop of pinned local
    local.get $p local.set $p
    local.get $q drop
    local.get $p i32.add local.get $q i32.add local.get $k i32.add
    ${large})

  ;; 11. Per-pinned-reg WF-PBMAX across X17 switch + br_if freeze + mutation invalidation
  (func (export "pbmax_reuse") (param $p i32) (param $q i32) (param $mode i32) (result i32)
    (local $v i32)
    ;; Touch $q enough to HPIN it
    local.get $p i32.load offset=16
    local.get $p i32.load offset=12 i32.add
    local.set $v
    ;; Switch X17 to $q (evicting $p from X17, but WF-PBMAX[p] stays 20!)
    local.get $q i32.load offset=0
    local.get $q i32.load offset=4 i32.add
    local.get $v i32.add local.set $v
    ;; br_if freezes WF-BPURE?, but WF-PBMAX[p]=20 is ALREADY validated!
    block $skip
      local.get $mode i32.const 1 i32.eq br_if $skip
      ;; $p+4 (extent 8 <= 20) MUST skip bounds check!
      local.get $p i32.load offset=4 local.get $v i32.add local.set $v
      ;; $q+0 (extent 4 <= 8) MUST skip bounds check!
      local.get $q i32.load offset=0 local.get $v i32.add local.set $v
    end
    ;; Mutate $p when mode==2 -> MUST invalidate WF-PBMAX[p] and trap if new $p+4 is OOB!
    local.get $mode i32.const 2 i32.eq
    if
      local.get $p i32.const 65500 i32.add local.set $p
    end
    local.get $p i32.load offset=4 local.get $v i32.add
    local.get $q i32.load offset=4 i32.add
    ${large})

  ;; 12. X17 LDP/STP pair fusion (ascending, descending, 32/64-bit, same-reg guard, imm7 boundary)
  (func (export "x17_pair_ldp_stp") (param $p i32) (param $a i32) (param $b i32) (result i32)
    (local $k i32) (local $w i64)
    ;; Keep $a, $b, $k hot
    ;; Ascending 32-bit LDP: [p+4], [p+8]
    local.get $p i32.load offset=4
    local.get $p i32.load offset=8
    i32.sub local.set $k
    ;; Descending 32-bit LDP: [p+16], [p+12]
    local.get $p i32.load offset=16
    local.get $p i32.load offset=12
    i32.sub local.get $k i32.add local.set $k
    ;; Same destination register ($k) on adjacent loads -> MUST NOT emit illegal LDP Wk,Wk!
    local.get $p i32.load offset=4 local.set $k
    local.get $p i32.load offset=8 local.set $k
    ;; Non-adjacent loads ([p+4], [p+12]) -> must NOT fuse!
    local.get $p i32.load offset=4
    local.get $p i32.load offset=12
    i32.add local.get $k i32.add local.set $k
    ;; 64-bit ascending LDP: [p+24], [p+32]
    local.get $p i64.load offset=24
    local.get $p i64.load offset=32
    i64.xor local.set $w
    ;; 32-bit ascending & descending STP: [p+40], [p+44] and [p+52], [p+48]
    local.get $p local.get $a i32.store offset=40
    local.get $p local.get $b i32.store offset=44
    local.get $p local.get $a i32.store offset=52
    local.get $p local.get $b i32.store offset=48
    ;; 64-bit STP: [p+56], [p+64]
    local.get $p local.get $w i64.store offset=56
    local.get $p local.get $w i64.const 1 i64.add i64.store offset=64
    ;; Boundary offset >= 256 (0x100, outside 32-bit LDP imm7 range!) -> must stay LDR!
    local.get $p i32.load offset=256
    local.get $p i32.load offset=260
    i32.add local.get $k i32.add local.get $w i32.wrap_i64 i32.add
    local.get $a i32.add local.get $b i32.add
    ${large})

  ;; 13. FP S0/D0 cross-domain FMOV cache + pinned FP dest/tee + reinterpret invalidation
  (func (export "fp_chain_cache") (param $a_bits i32) (param $b_bits i32) (param $c_bits i32) (result i32)
    (local $fa f32) (local $fb f32) (local $fc f32) (local $fd f32) (local $d f64)
    local.get $a_bits f32.reinterpret_i32 local.set $fa
    local.get $b_bits f32.reinterpret_i32 local.set $fb
    local.get $c_bits f32.reinterpret_i32 local.set $fc
    ;; Chain 1: ((fa + fb) * fc - fa) -> abs -> sqrt -> pinned $fd (eliminates intermediate FMOVs!)
    local.get $fa local.get $fb f32.add
    local.get $fc f32.mul
    local.get $fa f32.sub
    f32.abs f32.sqrt
    local.tee $fd
    ;; Chain 2: RHS in S0: fb + (fa * fc)
    local.get $fb
    local.get $fa local.get $fc f32.mul
    f32.add
    f32.add
    ;; Chain 3: GPR mutation via reinterpret MUST invalidate S0 cache!
    i32.reinterpret_f32 i32.const 1 i32.xor f32.reinterpret_i32
    local.get $fd f32.add
    ;; Chain 4: promote to f64, chain f64 ops, demote back to f32
    f64.promote_f32
    local.get $fa f64.promote_f32 f64.mul
    f64.const 1.5 f64.add
    local.tee $d
    local.get $d f64.add
    f32.demote_f64
    ;; Chain 5: copysign + f32.const into pinned local
    f32.const -2.5 local.set $fd
    local.get $fd f32.copysign
    i32.reinterpret_f32
    ${large})

  ;; 14. i32.const 0 zero-stores (global.set, computed store/8/16) & i64 small-imm ops + CBNZ X
  (func (export "i64_imm_zero_store") (param $p i32) (param $lo i32) (param $hi i32) (result i32)
    (local $x i64) (local $acc i32)
    ;; Zero-store to global & computed addresses (store, store8, store16)
    i32.const 12345 global.set $g0
    i32.const 0 global.set $g0
    local.get $p i32.const 12 i32.add i32.const 0 i32.store
    local.get $p i32.const 16 i32.add i32.const 0 i32.store8
    local.get $p i32.const 18 i32.add i32.const 0 i32.store16
    ;; Construct 64-bit value x = (hi << 32) | u32(lo)
    local.get $hi i64.extend_i32_u i64.const 32 i64.shl
    local.get $lo i64.extend_i32_u i64.or
    local.set $x
    ;; i64.const imm12 add/sub (pos, neg, boundary 4095, -4095, 4096, -4096)
    local.get $x i64.const 0 i64.add
    local.get $x i64.const 1 i64.add i64.add
    local.get $x i64.const 4095 i64.sub i64.add
    local.get $x i64.const -1 i64.add i64.add
    local.get $x i64.const -4095 i64.sub i64.add
    local.get $x i64.const 4096 i64.add i64.add
    local.get $x i64.const -4096 i64.add i64.add
    i32.wrap_i64 local.set $acc
    ;; All 10 i64 comparisons against 0, 1, -1, 4095, -4095, 4096
    local.get $acc
    local.get $x i64.const 0 i64.eq i32.add
    local.get $x i64.const 0 i64.ne i32.const 1 i32.shl i32.add
    local.get $x i64.const -1 i64.eq i32.const 2 i32.shl i32.add
    local.get $x i64.const -1 i64.lt_s i32.const 3 i32.shl i32.add
    local.get $x i64.const -1 i64.lt_u i32.const 4 i32.shl i32.add
    local.get $x i64.const 4095 i64.gt_s i32.const 5 i32.shl i32.add
    local.get $x i64.const 4095 i64.gt_u i32.const 6 i32.shl i32.add
    local.get $x i64.const -4095 i64.le_s i32.const 7 i32.shl i32.add
    local.get $x i64.const -4095 i64.le_u i32.const 8 i32.shl i32.add
    local.get $x i64.const 4096 i64.ge_s i32.const 9 i32.shl i32.add
    local.get $x i64.const -4096 i64.ge_u i32.const 10 i32.shl i32.add
    local.set $acc
    ;; i64.const 0; i64.ne; br_if -> folds to CBNZ Xn!
    block $nz
      local.get $x i64.const 0 i64.ne br_if $nz
      local.get $acc i32.const 0x10000 i32.or local.set $acc
    end
    local.get $acc global.get $g0 i32.add
    ${large})

  ;; 15 (func 16). Direct offset-table br_table (forward value-bearing, default, backward loop!)
  (func (export "offset_br_table") (param $idx i32) (param $mode i32) (param $lim i32) (result i32)
    (local $acc i32) (local $i i32)
    ;; 8-way value-bearing forward br_table + default
    block $res (result i32)
      block $c7
        block $c6
          block $c5
            block $c4
              block $c3
                block $c2
                  block $c1
                    block $c0
                      local.get $idx
                      br_table $c0 $c1 $c2 $c3 $c4 $c5 $c6 $c7 $c7
                    end
                    i32.const 101 br $res
                  end
                  i32.const 202 br $res
                end
                i32.const 303 br $res
              end
              i32.const 404 br $res
            end
            i32.const 505 br $res
          end
          i32.const 606 br $res
        end
        i32.const 707 br $res
      end
      i32.const 808
    end
    local.set $acc
    ;; 6-way br_table inside a loop with a BACKWARD branch target (negative LDRSW offset!)
    i32.const 0 local.set $i
    block $done
      loop $lp
        local.get $acc local.get $i i32.add local.set $acc
        local.get $i i32.const 1 i32.add local.tee $i
        local.get $lim i32.ge_u br_if $done
        block $b2
          block $b1
            block $b0
              local.get $i local.get $mode i32.add i32.const 7 i32.and
              br_table $lp $b0 $b1 $b2 $lp $b0 $done
            end
            local.get $acc i32.const 13 i32.add local.set $acc
            br $lp
          end
          local.get $acc i32.const 29 i32.add local.set $acc
          br $lp
        end
        local.get $acc i32.const 47 i32.add local.set $acc
        br $lp
      end
    end
    local.get $acc
    ${large})

  ;; 16 (func 17). Compact WF-MOV/WF-MOV64, MVN/BIC/BICS/ORN/EON (32&64), sh=1 imm12
  (func (export "mov_mvn_bic_sh12") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32) (local $w1 i64) (local $w2 i64)
    ;; Compact WF-MOV constants: MOVZ LSL#16, MOVN, MOVN LSL#16, ORR#mask, general
    local.get $a i32.const 0x12340000 i32.xor
    i32.const -1 i32.add
    i32.const -0x12340001 i32.xor
    i32.const 0x000fffff i32.add
    i32.const 0x12345678 i32.xor
    local.set $r
    ;; MVN / BIC / BICS / ORN / EON (32-bit, pinned and stack!)
    local.get $b i32.const -1 i32.xor local.get $r i32.add local.set $r
    local.get $r local.get $b i32.const -1 i32.xor i32.and local.set $r
    local.get $r local.get $c i32.const -1 i32.xor i32.or local.set $r
    local.get $r local.get $b i32.const -1 i32.xor i32.xor local.set $r
    local.get $r local.get $a local.get $c i32.add i32.const -1 i32.xor i32.and local.set $r
    local.get $r local.get $a local.get $c i32.xor i32.const -1 i32.xor i32.or local.set $r
    local.get $r local.get $a local.get $b i32.sub i32.const -1 i32.xor i32.xor local.set $r
    local.get $a local.get $b i32.const -1 i32.xor i32.and
    if
      local.get $r i32.const 0x1000 i32.add local.set $r
    end
    local.get $a local.get $b local.get $c i32.or i32.const -1 i32.xor i32.and i32.eqz
    if
      local.get $r i32.const 0xfff000 i32.sub local.set $r
    end
    ;; sh=1 shifted-by-12 immediates + boundaries (+0x1000, +0xfff000, -0x1000, -0xfff000, 0x1000000, 0x1001, INT_MIN)
    local.get $r
    local.get $a i32.const 0x1000 i32.add i32.add
    local.get $b i32.const -0x1000 i32.add i32.add
    local.get $a i32.const 0xfff000 i32.sub i32.add
    local.get $b i32.const -0xfff000 i32.sub i32.add
    local.get $a i32.const 0x1000000 i32.add i32.add
    local.get $b i32.const -0x1000000 i32.add i32.add
    local.get $a i32.const 0x1001 i32.add i32.add
    local.get $a i32.const 0x1000 i32.lt_u i32.add
    local.get $b i32.const -0x1000 i32.ge_s i32.const 1 i32.shl i32.add
    local.get $a i32.const -0xfff000 i32.lt_u i32.const 2 i32.shl i32.add
    local.get $b i32.const -2147483648 i32.lt_s i32.const 3 i32.shl i32.add
    local.set $r
    ;; Compact WF-MOV64 + 64-bit MVN/BIC/ORN/EON + sh=1 i64 imm12
    local.get $a i64.extend_i32_s i64.const -1 i64.xor local.set $w1
    local.get $b i64.extend_i32_u i64.const 0x1234000000000000 i64.xor
    i64.const -0x12345678 i64.add
    i64.const 0x0000567800000000 i64.xor
    i64.const 0x1000 i64.add
    i64.const -0xfff000 i64.sub
    local.set $w2
    local.get $w1 local.get $w2 i64.const -1 i64.xor i64.and
    local.get $w2 i64.const -1 i64.xor i64.or
    local.get $w1 i64.const -1 i64.xor i64.xor
    local.tee $w1
    i32.wrap_i64 local.get $w1 i64.const 32 i64.shr_u i32.wrap_i64 i32.xor
    local.get $r i32.add
    ${large})

  ;; 17 (func 18). i64 bitmasks/TST/shifted-ALU/CMP, i32 shifted-CMP, MADD/MSUB (32&64), (lo=0,hi=-1) edge!
  (func (export "i64_bits_shift_madd") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $x i64) (local $y i64) (local $z i64) (local $r i32)
    ;; Pack 64-bit values using shifted-register ORR X, X, X, LSL #32!
    local.get $a i64.extend_i32_u
    local.get $b i64.extend_i32_u i64.const 32 i64.shl i64.or
    local.set $x
    local.get $b i64.extend_i32_u
    local.get $c i64.extend_i32_u i64.const 32 i64.shl i64.or
    local.set $y
    ;; CRITICAL edge case: -0x100000000 (lo=0, hi=-1) MUST NOT fold to sub #0!
    local.get $x i64.const -4294967296 i64.add
    i64.const -4294967296 i64.sub
    i64.const -4294967296 i64.eq local.set $r
    ;; i64 logical immediates: all 4 WF-I64-MASK-BITS cases + non-encodable fallback + TST X
    local.get $x i64.const 0x7ff i64.and
    local.get $y i64.const 0xffffffff i64.and i64.xor
    local.get $x i64.const -4294967296 i64.and i64.xor
    local.get $y i64.const -9223372036854775808 i64.xor i64.xor
    local.get $x i64.const -2 i64.and i64.xor
    local.get $y i64.const 0x7fffffffffffffff i64.and i64.xor
    local.get $x i64.const 0x00ff0000 i64.or i64.xor
    local.get $y i64.const 0x5555555555555555 i64.and i64.xor
    local.set $z
    local.get $x i64.const 0x7ff i64.and i64.eqz
    if
      local.get $r i32.const 16 i32.or local.set $r
    end
    ;; i64 shifted-reg ALU & CMP + shr_u #32; wrap_i64
    local.get $z local.get $x i64.const 3 i64.shr_s i64.add local.set $z
    local.get $x local.get $y i64.const 5 i64.shr_u i64.lt_u
    if
      local.get $r i32.const 32 i32.or local.set $r
    end
    ;; i32 shifted-reg CMP (pinned & stack)
    local.get $a local.get $b i32.const 2 i32.shl i32.lt_u
    if
      local.get $r i32.const 64 i32.or local.set $r
    end
    local.get $a local.get $b local.get $c i32.xor i32.const 3 i32.shr_u i32.ge_s
    if
      local.get $r i32.const 128 i32.or local.set $r
    end
    ;; MADD / MSUB (32-bit and 64-bit, stack and pinned destination!)
    local.get $r local.get $a local.get $b i32.mul i32.add local.set $r
    local.get $r local.get $b local.get $c i32.mul i32.sub local.set $r
    local.get $z local.get $x local.get $y i64.mul i64.add local.set $z
    local.get $z local.get $y local.get $x i64.mul i64.sub local.set $z
    local.get $z i64.const 32 i64.shr_u i32.wrap_i64
    local.get $z i32.wrap_i64 i32.xor
    local.get $r i32.add
    ${large})

  ;; 18 (func 19). Load+extend, dirty-upper wrap_i64, generalized CCMP/CCMN chaining, pinned CSET & DIV
  (func (export "load_ext_wrap_ccmp") (param $p i32) (param $a i32) (param $b i32) (result i32)
    (local $w1 i64) (local $w2 i64) (local $w3 i64) (local $w4 i64) (local $r i32) (local $k i32)
    ;; Load + i64.extend_i32_u/s directly into pinned/wide locals (negative & positive bytes/halfs/words!)
    local.get $p i32.load offset=0 i64.extend_i32_u local.set $w1
    local.get $p i32.load offset=0 i64.extend_i32_s local.set $w2
    local.get $p i32.load8_u offset=4 i64.extend_i32_u local.set $w3
    local.get $p i32.load8_s offset=4 i64.extend_i32_s local.set $w4
    local.get $w1 local.get $w2 i64.xor
    local.get $w3 i64.add local.get $w4 i64.sub
    local.get $p i32.load16_u offset=6 i64.extend_i32_u i64.add
    local.get $p i32.load16_s offset=6 i64.extend_i32_s i64.sub
    local.set $w1
    ;; Dirty upper 32 bits in $w2 = (0xDEADBEEF << 32) | u32($a): wrap_i64 MUST ignore upper 32 bits!
    i64.const 0xdeadbeef00000000 local.get $a i64.extend_i32_u i64.or local.set $w2
    local.get $w2 i32.wrap_i64
    if
      local.get $r i32.const 1 i32.or local.set $r
    end
    local.get $w2 i32.wrap_i64 i32.eqz
    if
      local.get $r i32.const 2 i32.or local.set $r
    end
    local.get $w2 i32.wrap_i64 i32.clz local.get $r i32.add local.set $r
    local.get $w2 i32.wrap_i64 i32.ctz local.get $r i32.add local.set $r
    local.get $w2 i32.wrap_i64 i32.extend8_s local.get $r i32.add local.set $r
    local.get $w2 i32.wrap_i64 i32.extend16_s local.get $r i32.add local.set $r
    local.get $w2 i32.wrap_i64 i32.const 7 i32.rotl local.get $r i32.add local.set $r
    ;; wrap_i64 followed by i64.extend_i32_u MUST clear upper 32 bits (NOT elided!)
    local.get $w2 i32.wrap_i64 i64.extend_i32_u i64.const 32 i64.shr_u i32.wrap_i64
    local.get $r i32.add local.set $r
    ;; Generalized CCMP/CCMN chaining: 4-way || and && with reg-reg, eqz, negative imm!
    local.get $a i32.const 1 i32.eq
    local.get $a i32.const -5 i32.eq i32.or
    local.get $a local.get $b i32.lt_s i32.or
    local.get $b i32.eqz i32.or
    if
      local.get $r i32.const 0x100 i32.or local.set $r
    end
    local.get $a i32.const -3 i32.ne
    local.get $a local.get $b i32.ge_u i32.and
    local.get $b i32.eqz i32.and
    if
      local.get $r i32.const 0x200 i32.or local.set $r
    end
    ;; Pinned CSET + pinned DIV/REM (avoid div-by-0 with | 1)
    local.get $a local.get $b i32.lt_s local.set $k
    local.get $a local.get $b i32.const 1 i32.or i32.div_s local.set $k
    local.get $a local.get $b i32.const 1 i32.or i32.rem_s local.get $k i32.add local.set $k
    local.get $w1 i64.const 32 i64.shr_u i32.wrap_i64
    local.get $w1 i32.wrap_i64 i32.xor
    local.get $r i32.add local.get $k i32.add
    ${large})

  ;; 20. Cold local 0 + >32 locals hot-local pinning + retry ladder safety
  (func (export "cold_loc0_hpin64") (param $unused i32) (param $a i32) (param $b i32) (result i32)
    (local $l03 i32) (local $l04 i32) (local $l05 i32) (local $l06 i32) (local $l07 i32)
    (local $l08 i32) (local $l09 i32) (local $l10 i32) (local $l11 i32) (local $l12 i32)
    (local $l13 i32) (local $l14 i32) (local $l15 i32) (local $l16 i32) (local $l17 i32)
    (local $l18 i32) (local $l19 i32) (local $l20 i32) (local $l21 i32) (local $l22 i32)
    (local $l23 i32) (local $l24 i32) (local $l25 i32) (local $l26 i32) (local $l27 i32)
    (local $l28 i32) (local $l29 i32) (local $l30 i32) (local $l31 i32) (local $l32 i32)
    (local $l33 i32) (local $l34 i32) (local $l35 i32) (local $l36 i32) (local $l37 i32)
    ;; local 0 ($unused) is NEVER touched; hot locals live at indices 33..37 (>32!)
    local.get $a local.set $l33
    local.get $b local.set $l34
    i32.const 7 local.set $l35
    i32.const 11 local.set $l36
    i32.const 5 local.set $l37
    loop $lp
      local.get $l33 local.get $l34 i32.add local.set $l33
      local.get $l34 local.get $l35 i32.xor local.set $l34
      local.get $l35 local.get $l36 i32.add local.set $l35
      local.get $l36 local.get $l33 i32.xor local.set $l36
      local.get $l37 i32.const 1 i32.sub local.tee $l37
      br_if $lp
    end
    local.get $l33 local.get $l34 i32.add local.get $l35 i32.add local.get $l36 i32.add
    ${large})

  ;; 21. 1-byte offset-0 (cmp w,w23; b.hs) and non-zero offset (adds+ccmp+b.hs) bounds checks
  (func (export "byte_bounds") (param $mode i32) (param $addr i32) (param $val i32) (result i32)
    (local $r i32)
    local.get $mode i32.eqz
    if
      ;; offset-0 load8_u, load8_s, store8 on non-pinned expr addr
      local.get $addr i32.const 0 i32.or local.get $val i32.store8
      local.get $addr i32.const 0 i32.or i32.load8_u
      local.get $addr i32.const 0 i32.or i32.load8_s i32.add local.set $r
    else
      local.get $mode i32.const 1 i32.eq
      if
        ;; offset=1 store8 + load8_u + load8_s
        local.get $addr i32.const 0 i32.or local.get $val i32.store8 offset=1
        local.get $addr i32.const 0 i32.or i32.load8_u offset=1
        local.get $addr i32.const 0 i32.or i32.load8_s offset=1 i32.add local.set $r
      else
        ;; offset=7 i64.load8_u + i64.store8
        local.get $addr i32.const 0 i32.or local.get $val i64.extend_i32_u i64.store8 offset=7
        local.get $addr i32.const 0 i32.or i64.load8_s offset=7 i32.wrap_i64 local.set $r
      end
    end
    local.get $r
    ${large})

  ;; 22. mul/div_u/rem_u pow2 + ALU/CMP/TST, NEG (0 - local), K + pin, SBFX/UBFX (shl+shr_s/u)
  (func (export "pow2_neg_bfx") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32) (local $u i32)
    local.get $c local.set $u
    ;; mul 16 + add, mul 4 + sub, mul 8 + xor, div_u 4 + add, mul 4 + lt_u
    local.get $a local.get $b i32.const 16 i32.mul i32.add local.set $r
    local.get $r local.get $b i32.const 4 i32.mul i32.sub local.set $r
    local.get $r local.get $b i32.const 8 i32.mul i32.xor local.set $r
    local.get $r local.get $a i32.const 4 i32.div_u i32.add local.set $r
    local.get $a local.get $b i32.const 4 i32.mul i32.lt_u
    if
      local.get $r i32.const 101 i32.add local.set $r
    end
    ;; rem_u 2 / 8 + TST branch
    local.get $a i32.const 2 i32.rem_u
    if
      local.get $r i32.const 17 i32.add local.set $r
    end
    local.get $b i32.const 8 i32.rem_u i32.eqz
    if
      local.get $r i32.const 29 i32.add local.set $r
    end
    ;; NEG: 0 - pinned local, 0 - unpinned local
    i32.const 0 local.get $a i32.sub local.get $r i32.add local.set $r
    i32.const 0 local.get $u i32.sub local.get $r i32.xor local.set $r
    ;; Commutative K + pinned local (pos and neg imm12)
    i32.const 13 local.get $a i32.add local.get $r i32.add local.set $r
    i32.const -7 local.get $b i32.add local.get $r i32.add local.set $r
    ;; SBFX & UBFX from shl+shr_s/shr_u (including k2 < k1 non-folding case!)
    local.get $a i32.const 24 i32.shl i32.const 24 i32.shr_s local.get $r i32.add local.set $r
    local.get $a i32.const 16 i32.shl i32.const 16 i32.shr_s local.get $r i32.add local.set $r
    local.get $a i32.const 8 i32.shl i32.const 24 i32.shr_s local.get $r i32.add local.set $r
    local.get $b i32.const 8 i32.shl i32.const 24 i32.shr_u local.get $r i32.add local.set $r
    local.get $b i32.const 24 i32.shl i32.const 8 i32.shr_s local.get $r i32.add local.set $r
    local.get $a i32.const 0 i32.shl i32.const 5 i32.shr_s local.get $r i32.add local.set $r
    local.get $r
    ${large})

  ;; 23. Small body (<1 KiB) single-bit TST -> TBZ/TBNZ (bits 0, 1, 2, 15, 31, forward + loop)
  (func (export "tbz_bits") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32) (local $i i32)
    local.get $a i32.const 1 i32.and
    if
      local.get $r i32.const 1 i32.or local.set $r
    end
    local.get $a i32.const 4 i32.and i32.eqz
    if
      local.get $r i32.const 2 i32.or local.set $r
    end
    local.get $a i32.const 0x8000 i32.and
    if
      local.get $r i32.const 4 i32.or local.set $r
    end
    local.get $a i32.const -2147483648 i32.and
    if
      local.get $r i32.const 8 i32.or local.set $r
    end
    block $out
      local.get $b i32.const 2 i32.and br_if $out
      local.get $r i32.const 16 i32.or local.set $r
    end
    local.get $c i32.const 7 i32.and local.set $i
    loop $lp
      local.get $r i32.const 32 i32.add local.set $r
      local.get $i i32.const 1 i32.add local.tee $i
      i32.const 8 i32.and i32.eqz
      br_if $lp
    end
    local.get $r)

  ;; 24. SIMD v128.const / i8x16.shuffle zero-high elimination vs non-zero high lanes
  (func (export "simd_zero_hi") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32)
    ;; v128.const with zero high 64 bits: lanes 2 and 3 MUST be 0!
    v128.const i32x4 0x11223344 0x55667788 0 0
    i32x4.extract_lane 2
    v128.const i32x4 0x11223344 0x55667788 0 0
    i32x4.extract_lane 3 i32.or
    v128.const i32x4 0x11223344 0x55667788 0 0
    i32x4.extract_lane 0 i32.xor
    local.set $r
    ;; i8x16.shuffle with zero high 8 mask bytes + non-zero high 8 mask bytes
    local.get $a i32x4.splat local.get $b i32x4.splat
    i8x16.shuffle 0 1 2 3 16 17 18 19 0 0 0 0 0 0 0 0
    i32x4.extract_lane 1 local.get $r i32.xor local.set $r
    local.get $a i32x4.splat local.get $b i32x4.splat
    i8x16.shuffle 0 1 2 3 16 17 18 19 16 17 18 19 0 1 2 3
    i32x4.extract_lane 2 local.get $r i32.xor local.set $r
    local.get $r local.get $c i32.add
    ${large})

  ;; 25. Branching leaf helper with block + br_if (value-bearing) + if { br } + load
  (func $leaf_br_val (param $p i32) (param $mode i32) (result i32)
    (block $done (result i32)
      local.get $mode i32.eqz
      if
        local.get $p i32.load br $done
      end
      local.get $p i32.const 15 i32.and
      local.get $mode i32.const 1 i32.eq br_if $done
      drop
      local.get $p i32.const 4 i32.add i32.load local.get $mode i32.xor))

  ;; 26. Caller that MUST inline all 3 calls to $leaf_br_val (WF-SITES == 0!)
  (func (export "leaf_br_inline_caller") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $r i32)
    local.get $a i32.const 0 call $leaf_br_val
    local.get $b i32.const 1 call $leaf_br_val i32.add
    local.get $a local.get $c call $leaf_br_val i32.xor
    local.set $r
    local.get $r
    ${large})

  ;; 27. Padded non-leaf fallback callee (too large to inline)
  (func $slow_fallback (param $x i32) (result i32)
    local.get $x i32.const 3 i32.mul i32.const 7 i32.add
    ${large})

  ;; 28. Early-return leaf fast path + cold slow-path call (inlines fast path!)
  (func $leaf_early_ret_slow_call (param $p i32) (param $fast i32) (result i32)
    local.get $fast
    if
      local.get $p i32.load return
    end
    local.get $p call $slow_fallback)

  ;; 29. Callee-saved x11..x14 pinning + read-only param skipping + early-return leaf inlining
  (func (export "callee_saved_pin_caller") (param $a i32) (param $b i32) (param $c i32) (result i32)
    (local $acc i32) (local $cnt i32)
    local.get $c local.set $cnt
    local.get $a local.get $b i32.add local.set $acc
    local.get $a local.get $c call $leaf_early_ret_slow_call local.get $acc i32.add local.set $acc
    local.get $a local.get $b i32.xor call $slow_fallback local.get $acc i32.add local.set $acc
    local.get $cnt i32.const 1 i32.add local.tee $cnt
    local.get $a i32.add call $slow_fallback local.get $acc i32.add local.set $acc
    local.get $cnt local.get $b i32.add call $slow_fallback local.get $acc i32.add local.set $acc
    local.get $cnt local.get $a i32.xor local.get $b i32.add call $slow_fallback local.get $acc i32.add
    ${large})

  ;; 30. Deep operand stack (>10 live values) forcing WF-CS-ALL retry in WF-CHAIN-ABI
  (func (export "deep_opstack_cs_all") (param $a i32) (param $b i32) (param $c i32) (result i32)
    local.get $a
    local.get $b
    local.get $c
    local.get $a i32.const 1 i32.add
    local.get $b i32.const 2 i32.add
    local.get $c i32.const 3 i32.add
    local.get $a i32.const 4 i32.add
    local.get $b i32.const 5 i32.add
    local.get $c i32.const 6 i32.add
    local.get $a i32.const 7 i32.add
    local.get $b i32.const 8 i32.add
    local.get $c i32.const 9 i32.add
    local.get $a i32.const 10 i32.add
    i32.add i32.xor i32.add i32.sub i32.add i32.xor i32.add i32.sub i32.add i32.xor i32.add i32.add
    ${large})
)`;

fs.mkdirSync('build', { recursive: true });
fs.writeFileSync('build/codegenopt.wat', source);
execFileSync('wat2wasm', ['build/codegenopt.wat', '-o', 'build/codegenopt.wasm']);
const bytes = fs.readFileSync('build/codegenopt.wasm');
const api = new WebAssembly.Instance(new WebAssembly.Module(bytes)).exports;
const initial = Buffer.alloc(65536);
for (let i = 0; i < initial.length; i += 4) initial.writeUInt32LE((Math.imul(i + 13, 0x9e3779b1) ^ (i >>> 2)) >>> 0, i);
// For pin_fusions self-overwrite and indirect_breg, store valid aligned pointers in [64..80] and [128..144]
initial.writeUInt32LE(256, 64);     // [64] -> 256
initial.writeUInt32LE(320, 64 + 8); // [72] -> 320
initial.writeUInt32LE(384, 64 + 12);// [76] -> 384

const names = Object.keys(api).filter(name => name !== 'memory');
// Export indices in module: func 0..0 is fwd_branches(0), func 1 is $void_ret(1, unexported),
// test_void_ret is func 2, select_cmp is 3, select_float is 4, and_tst is 5,
// neg_imm is 6, shifted_alu is 7, pin_fusions is 8, indirect_breg is 9, branch_freeze is 10.
const fnIndex = {
  fwd_branches: 0, test_void_ret: 2, select_cmp: 3, select_float: 4,
  and_tst: 5, neg_imm: 6, shifted_alu: 7, pin_fusions: 8, indirect_breg: 9, branch_freeze: 10,
  lazy_alias_hazard: 11, pbmax_reuse: 12, x17_pair_ldp_stp: 13, fp_chain_cache: 14, i64_imm_zero_store: 15,
  offset_br_table: 16, mov_mvn_bic_sh12: 17, i64_bits_shift_madd: 18, load_ext_wrap_ccmp: 19,
  cold_loc0_hpin64: 20, byte_bounds: 21, pow2_neg_bfx: 22, tbz_bits: 23, simd_zero_hi: 24,
  leaf_br_inline_caller: 26, callee_saved_pin_caller: 29, deep_opstack_cs_all: 30,
};

const tests = [
  // fwd_branches: all branch paths + non-0/1 values
  ['fwd_branches', 5, 0, 0],
  ['fwd_branches', 5, 1, 0],
  ['fwd_branches', 5, 2, 0],
  ['fwd_branches', 5, 3, 1],
  ['fwd_branches', 5, 4, -1],
  ['fwd_branches', 5, 99, 0x80000000],
  // test_void_ret (skipped in direct WC-CALL since it has a call; tested separately via direct values? No, test_void_ret calls $void_ret -> WF-LEAF-TRY or call site, let's test via WASM-RUN or keep call-free! Wait: let's check!)
  // select_cmp: signed/unsigned boundaries, INT_MIN, INT_MAX, -1, 0, 1
  ['select_cmp', 0, 0, 0],
  ['select_cmp', 1, 0, 1],
  ['select_cmp', 0, 1, 2],
  ['select_cmp', -1, 0, -1],
  ['select_cmp', -2147483648, 2147483647, 0x80000000],
  ['select_cmp', 2147483647, -2147483648, 0],
  ['select_cmp', -1, -1, 7],
  ['select_cmp', 3, 4, 0],
  // select_float: NaN (0x7fc00000), -0.0 (0x80000000), +0.0, 1.0 (0x3f800000), -1.0 (0xbf800000), +Inf (0x7f800000), -Inf (0xff800000)
  ['select_float', 0x7fc00000, 0x3f800000, 0], // NaN vs 1.0
  ['select_float', 0x3f800000, 0x7fc00000, 0], // 1.0 vs NaN
  ['select_float', 0x7fc00000, 0x7fc00000, 0], // NaN vs NaN
  ['select_float', 0x80000000, 0x00000000, 0], // -0.0 vs +0.0
  ['select_float', 0xbf800000, 0x3f800000, 0], // -1.0 vs +1.0
  ['select_float', 0x7f800000, 0xff800000, 0], // +Inf vs -Inf
  // and_tst: bit patterns
  ['and_tst', 0, 0, 0],
  ['and_tst', -1, -1, 0],
  ['and_tst', 0x40000005, 0x80000008, 0x300],
  ['and_tst', 0xaaaaaaaa, 0x55555555, 0x100],
  ['and_tst', 0x80000000, 0x7fff, 0x200],
  // neg_imm: all boundary values around -1, -4095, -4096, INT_MIN, INT_MAX, 0
  ['neg_imm', 0, 0, 0],
  ['neg_imm', -1, -1, 0],
  ['neg_imm', -2, -4095, -5],
  ['neg_imm', -4095, -4096, 1],
  ['neg_imm', -4096, -2147483648, -6],
  ['neg_imm', -2147483648, 2147483647, 0],
  ['neg_imm', 2147483647, -2147483648, -2147483648],
  ['neg_imm', 1, 0xfffff001, 0x7ffffffe],
  // shifted_alu: positive, negative, INT_MIN, -1
  ['shifted_alu', 0x12345678, 0x9abcdef0, 0x55aa33cc],
  ['shifted_alu', -1, -2147483648, 1],
  ['shifted_alu', 0, 0, 0],
  ['shifted_alu', 0x80000001, 0x7fffffff, -42],
  // pin_fusions: normal & self-overwrite
  ['pin_fusions', 64, 17, 0],
  ['pin_fusions', 64, -1, 0],
  // indirect_breg: valid & OOB
  ['indirect_breg', 64, 0, 0],
  ['indirect_breg', 65520, 0, 0], // [65520+16..19] = 65536..65539 OOB
  // branch_freeze: MUST NOT trap when cond=1/mode=0 and offset=12 is OOB!
  ['branch_freeze', 64, 0, 1],
  ['branch_freeze', 65528, 1, 0], // offset=4 is [65532..65535] VALID; offset=12 is OOB, skipped by BOTH branches -> MUST SUCCEED!
  ['branch_freeze', 65528, 0, 0], // cond=0 -> offset=12 executes -> MUST TRAP (status=0)!
  ['branch_freeze', 65528, 1, 1], // cond=1 skips first, mode=1 enters if -> offset=12 executes -> MUST TRAP (status=0)!
  // lazy_alias_hazard: mutation/branch/tee/self-copy hazards
  ['lazy_alias_hazard', 64, 17, 5],
  ['lazy_alias_hazard', 128, -9, 0],
  ['lazy_alias_hazard', 0, 0x7fffffff, 7],
  // pbmax_reuse: X17 switch + br_if freeze + mutation invalidation (valid & OOB!)
  ['pbmax_reuse', 64, 256, 0],
  ['pbmax_reuse', 64, 256, 1],
  ['pbmax_reuse', 65516, 256, 0],  // 65516+20=65536 exact boundary -> VALID!
  ['pbmax_reuse', 65517, 256, 0],  // 65517+20=65537 -> OOB trap!
  ['pbmax_reuse', 64, 256, 2],     // mode=2 mutates $p to 65564 -> MUST re-check & TRAP!
  // x17_pair_ldp_stp: ascending/descending 32/64 LDP & STP, same-reg, imm7 boundary
  ['x17_pair_ldp_stp', 64, 0x11223344, 0x55667788],
  ['x17_pair_ldp_stp', 65272, -1, 0], // 65272+264=65536 exact boundary
  ['x17_pair_ldp_stp', 65273, -1, 0], // OOB trap
  // fp_chain_cache: normal, negative, zero, NaN, Inf
  ['fp_chain_cache', 0x3f800000, 0x40000000, 0x40400000], // 1.0, 2.0, 3.0
  ['fp_chain_cache', 0xbf800000, 0x40800000, 0x3f000000], // -1.0, 4.0, 0.5
  ['fp_chain_cache', 0x80000000, 0x00000000, 0x3f800000], // -0.0, +0.0, 1.0
  ['fp_chain_cache', 0x7fc00000, 0x3f800000, 0x40000000], // NaN, 1.0, 2.0
  ['fp_chain_cache', 0x7f800000, 0xbf800000, 0x3f800000], // +Inf, -1.0, 1.0
  // i64_imm_zero_store: 0, +1, -1, 4095, -4095, 4096, INT64_MIN, INT64_MAX
  ['i64_imm_zero_store', 64, 0, 0],
  ['i64_imm_zero_store', 64, 1, 0],
  ['i64_imm_zero_store', 64, -1, -1],
  ['i64_imm_zero_store', 64, 4095, 0],
  ['i64_imm_zero_store', 64, -4095, -1],
  ['i64_imm_zero_store', 64, 4096, 0],
  ['i64_imm_zero_store', 64, 0, 0x80000000],
  ['i64_imm_zero_store', 64, -1, 0x7fffffff],
  // offset_br_table: all 8 cases, default (8, 9, -1, INT_MIN), backward loop modes
  ['offset_br_table', 0, 0, 10],
  ['offset_br_table', 3, 2, 12],
  ['offset_br_table', 7, 5, 8],
  ['offset_br_table', 8, 1, 6],
  ['offset_br_table', -1, 3, 15],
  ['offset_br_table', -2147483648, 0, 1],
  // mov_mvn_bic_sh12: 0, -1, boundaries around 0x1000/0xfff000/INT_MIN/INT_MAX
  ['mov_mvn_bic_sh12', 0, 0, 0],
  ['mov_mvn_bic_sh12', -1, -1, -1],
  ['mov_mvn_bic_sh12', 0x1000, -0x1000, 0xfff000],
  ['mov_mvn_bic_sh12', -2147483648, 2147483647, 0x12345678],
  ['mov_mvn_bic_sh12', 0x1000000, -0xfff000, 0x80000001],
  // i64_bits_shift_madd: bitmasks, shifted ALU/CMP, MADD/MSUB, (lo=0,hi=-1)
  ['i64_bits_shift_madd', 0, 0, 0],
  ['i64_bits_shift_madd', -1, -1, -1],
  ['i64_bits_shift_madd', 0x12345678, 0x9abcdef0, 0x55aa33cc],
  ['i64_bits_shift_madd', -2147483648, 2147483647, -1],
  ['i64_bits_shift_madd', 0x800, 0x1000, 7],
  // load_ext_wrap_ccmp: negative/positive memory values, dirty upper wrap, 4-way CCMP/CCMN
  ['load_ext_wrap_ccmp', 64, 0, 0],
  ['load_ext_wrap_ccmp', 64, 1, 5],
  ['load_ext_wrap_ccmp', 64, -5, 10],
  ['load_ext_wrap_ccmp', 64, -3, 0],
  ['load_ext_wrap_ccmp', 64, 7, 3],
  ['load_ext_wrap_ccmp', 128, -2147483648, 17],
  // cold_loc0_hpin64: cold local 0, hot locals > 32
  ['cold_loc0_hpin64', 999, 13, 29],
  ['cold_loc0_hpin64', -1, -2147483648, 0x7fffffff],
  // byte_bounds: offset-0, offset=1, offset=7 in-bounds, exact boundary, OOB, and 32-bit wraparound traps!
  ['byte_bounds', 0, 0, 0x85],
  ['byte_bounds', 0, 65535, 0xfe],
  ['byte_bounds', 0, 65536, 0x11],       // OOB trap
  ['byte_bounds', 0, -1, 0x11],          // 0xFFFFFFFF trap
  ['byte_bounds', 1, 65534, 0x99],
  ['byte_bounds', 1, 65535, 0x99],       // offset=1 OOB trap
  ['byte_bounds', 1, -1, 0x99],          // 0xFFFFFFFF + 1 wraparound trap!
  ['byte_bounds', 2, 65528, 0xf0],
  ['byte_bounds', 2, 65529, 0xf0],       // offset=7 OOB trap
  ['byte_bounds', 2, -7, 0xf0],          // wraparound trap!
  // pow2_neg_bfx: boundaries, INT_MIN, -1, 0, sign bits
  ['pow2_neg_bfx', 0, 0, 0],
  ['pow2_neg_bfx', -1, -1, -1],
  ['pow2_neg_bfx', -2147483648, 2147483647, -2147483648],
  ['pow2_neg_bfx', 0x12807f81, 0x89abcdef, 0x76543210],
  // tbz_bits: single bits 0, 1, 2, 15, 31, combinations
  ['tbz_bits', 0, 0, 0],
  ['tbz_bits', 1, 2, 3],
  ['tbz_bits', 4, 0, 7],
  ['tbz_bits', 0x80008005, 0, 1],
  ['tbz_bits', -2147483648, 2, 6],
  // simd_zero_hi: zero vs non-zero high 64-bit lanes
  ['simd_zero_hi', 0x12345678, 0x9abcdef0, 5],
  ['simd_zero_hi', -1, 0, -7],
  // leaf_br_inline_caller: value-bearing br_if, if { br }, normal, exact boundary, and OOB trap
  ['leaf_br_inline_caller', 64, 123, 0],
  ['leaf_br_inline_caller', 64, 123, 1],
  ['leaf_br_inline_caller', 64, 123, 5],
  ['leaf_br_inline_caller', 65528, 7, 2],
  ['leaf_br_inline_caller', 65532, 7, 1],
  ['leaf_br_inline_caller', 65532, 7, 2], // $p+4 OOB trap
  ['leaf_br_inline_caller', 65536, 7, 0], // $p OOB trap
  // deep_opstack_cs_all: 13 live operand stack slots forcing WF-CS-ALL retry
  ['deep_opstack_cs_all', 0x12345678, 0x9abcdef0, 0x55aa33cc],
  ['deep_opstack_cs_all', -1, -2147483648, 0x7fffffff],
  ['deep_opstack_cs_all', 0, 0, 0],
];

const hex = n => '0' + (n >>> 0).toString(16);
const aligned = Buffer.concat([bytes, Buffer.alloc(-bytes.length & 3)]);
const data = [aligned, initial];
const checks = [];
const view = Buffer.from(api.memory.buffer);
for (const [name, a, b, c] of tests) {
  initial.copy(view);
  let result = 0, status = -1;
  try {
    result = api[name](a, b, c) >>> 0;
  } catch (error) {
    if (!(error instanceof WebAssembly.RuntimeError)) throw error;
    status = 0;
  }
  const end = data.reduce((sum, part) => sum + part.length, 0);
  data.push(Buffer.from(view));
  checks.push(`${hex(fnIndex[name])} ${hex(a)} ${hex(b)} ${hex(c)} CO-PREPARE ` +
    `CO-RUN ${hex(status)} ${hex(result)} DATA ${hex(end)} + CO-RESULT`);
}

// Also verify $void_ret (func 1) directly for void if { return } end!
const voidChecks = [
  [0, 0, 11],
  [1, 7, 22],
  [1, 8, 33],
  [-1, 0, 33],
].map(([a, b, wantG0]) =>
  `1 ${hex(a)} ${hex(b)} 0 CO-PREPARE CO-RUN DROP CO-CONTEXT C + @ -1 = WF-ASSERT CO-GLOBALS @ ${hex(wantG0)} = WF-ASSERT`
);

const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
const forth = String.raw`HEX
${fp}
FP-ON
DATA ${hex(bytes.length)} WASM-INSTANCE DROP
DATA ${hex(aligned.length)} + CONSTANT CO-INITIAL
CREATE CO-CONTEXT 10 ALLOT CO-CONTEXT 10 ERASE
CREATE CO-GLOBALS 10 ALLOT CO-GLOBALS 10 ERASE
CREATE CO-MEMORY 10000 ALLOT
CREATE CO-CODE 2000 ALLOT
CO-MEMORY CO-CONTEXT !
10000 CO-CONTEXT 4 + !
CO-GLOBALS CO-CONTEXT 8 + !
CODE WC-CALL
  A9BF4F12 A9BF6715 A9BF6F1A A9BF771C F81F8F1E 28C14EF0 F81F8F17 8B130293
  29405E72 8B120292 B9400A7D 8B1D029D 8B16029B D10012F6 5280801C 8B100290
  91001210 D63F0200 B9000E71 F8408717 F840871E A8C1771C A8C16F1A A8C16715 A8C14F12 ;
: CO-PREPARE ( id a b c -- )
  WF-LOCALS 3D8 ERASE  CO-GLOBALS 10 ERASE
  WF-LOCALS 168 + ! WF-LOCALS 160 + ! WF-LOCALS 158 + !
  WF-CHAIN-COMPILE WF-SITES @ 0= WF-ASSERT
  CO-CODE WF-PUBLISH CO-INITIAL CO-MEMORY 10000 MOVE ;
: CO-RUN ( -- result ) DI CO-CONTEXT CO-CODE WF-LOCALS WC-CALL EI ;
: CO-RESULT ( actual status expected expected-memory -- )
  >R >R CO-CONTEXT C + @ = WF-ASSERT
  CO-CONTEXT C + @ -1 = IF R@ = WF-ASSERT ELSE DROP THEN R> DROP
  CO-MEMORY R> 4000 FOR 2DUP @ SWAP @ = WF-ASSERT 4 + SWAP 4 + SWAP NEXT 2DROP ;
VARIABLE CO-M VARIABLE CO-V
: CO-OCCURS ( mask val -- n )
  CO-V ! CO-M ! 0 WF-BYTES 4 / FOR
    WF-BYTES 4 / R@ - 4 * WF-DRAFT + @ CO-M @ AND CO-V @ = IF 1+ THEN
  NEXT ;
\ Codegen assertions!
\ 1. select_cmp (func 3): at least 12 CSEL instructions and ZERO CSET (1A9F07E0) instructions!
3 WF-CHAIN-COMPILE
7FE00C00 1A800000 CO-OCCURS B > WF-ASSERT
FFFF0FE0 1A9F07E0 CO-OCCURS 0= WF-ASSERT
\ 2. select_float (func 4): 12 CSEL instructions and ZERO CSET!
4 WF-CHAIN-COMPILE
7FE00C00 1A800000 CO-OCCURS B > WF-ASSERT
FFFF0FE0 1A9F07E0 CO-OCCURS 0= WF-ASSERT
\ 3. and_tst (func 5): TST immediate (7200001F) and TST reg (6A00001F) emitted!
5 WF-CHAIN-COMPILE
FF80001F 7200001F CO-OCCURS 4 > WF-ASSERT
FFE0FC1F 6A00001F CO-OCCURS 2 > WF-ASSERT
\ 4. neg_imm (func 6): CMN immediate (3100001F) emitted for negative compares!
6 WF-CHAIN-COMPILE
FF80001F 3100001F CO-OCCURS A > WF-ASSERT
\ 5. indirect_breg (func 9): ONLY 1 CCMP W16,W23 across 4 loads interleaved with 2 indirect loads!
9 WF-CHAIN-COMPILE
FFFFFFFF 7A573202 CO-OCCURS 1 = WF-ASSERT
\ 6. pbmax_reuse (func 12): WF-PBMAX skips redundant checks on $p+4 and $q+0 after X17 switch + br_if!
C WF-CHAIN-COMPILE
FFFFFFFF 7A573202 CO-OCCURS 2 = WF-ASSERT
\ 7. x17_pair_ldp_stp (func 13): emits 32/64-bit LDP and STP on X17!
D WF-CHAIN-COMPILE
7FC003E0 29400220 CO-OCCURS 2 > WF-ASSERT
7FC003E0 29000220 CO-OCCURS 0 > WF-ASSERT
\ 8. fp_chain_cache (func 14): S0/D0 cache emits intra-FP FMOV S1,S0 (1E204001) and skips intermediate GPR round-trips!
E WF-CHAIN-COMPILE
FFFFFFFF 1E204001 CO-OCCURS 1 > WF-ASSERT
7FBE0000 1E260000 CO-OCCURS 18 U< WF-ASSERT
\ 9. i64_imm_zero_store (func 15): STR WZR,[X29], CMP/CMN X,#imm, and CBNZ Xn emitted!
F WF-CHAIN-COMPILE
FFC003FF B90003BF CO-OCCURS 1 = WF-ASSERT
FF80001F F100001F CO-OCCURS 3 > WF-ASSERT
FF80001F B100001F CO-OCCURS 3 > WF-ASSERT
FF000000 B5000000 CO-OCCURS 1 = WF-ASSERT
\ 10. offset_br_table (func 16): emits ADR X16,#28 + LDRSW X17,[X16,W,UXTW#2] + ADD X16,X16,X17 + BR X16!
10 WF-CHAIN-COMPILE
FFFFFFFF 100000F0 CO-OCCURS 2 = WF-ASSERT
FFE0FFFF B8A05A11 CO-OCCURS 2 = WF-ASSERT
FFFFFFFF 8B110210 CO-OCCURS 2 = WF-ASSERT
FFFFFFFF D61F0200 CO-OCCURS 2 = WF-ASSERT
\ 11. mov_mvn_bic_sh12 (func 17): emits MOVN W/X, MOVZ LSL#16/48, MVN, BIC, BICS, ORN, EON, and sh=1 imm12!
11 WF-CHAIN-COMPILE
FFE00000 12800000 CO-OCCURS 0 > WF-ASSERT
FFE00000 52A00000 CO-OCCURS 0 > WF-ASSERT
FFE00000 D2E00000 CO-OCCURS 0 > WF-ASSERT
7FE0FFE0 2A2003E0 CO-OCCURS 1 > WF-ASSERT
7FE0FC00 0A200000 CO-OCCURS 2 > WF-ASSERT
FFE0FC1F 6A20001F CO-OCCURS 1 > WF-ASSERT
7FC00000 11400000 CO-OCCURS 1 > WF-ASSERT
7FC00000 51400000 CO-OCCURS 1 > WF-ASSERT
\ 12. i64_bits_shift_madd (func 18): emits 64-bit AND/ORR/EOR/TST imm, shifted ORR X, shifted CMP W, MADD/MSUB!
12 WF-CHAIN-COMPILE
FFC00000 92400000 CO-OCCURS 3 > WF-ASSERT
FFC0001F F240001F CO-OCCURS 0 > WF-ASSERT
FFE0FC00 AA008000 CO-OCCURS 1 > WF-ASSERT
7FE08000 1B000000 CO-OCCURS 2 > WF-ASSERT
\ 13. load_ext_wrap_ccmp (func 19): emits LDRSW X, CCMN, reg-reg CCMP, STP XZR,XZR wide-clear, LDP pin-prologue!
13 WF-CHAIN-COMPILE
FFE00810 3A400800 CO-OCCURS 0 > WF-ASSERT
FFE00C10 7A400000 CO-OCCURS 1 > WF-ASSERT
FFC07FFF A9007C1F CO-OCCURS 0 > WF-ASSERT
FFC003E0 A9400000 CO-OCCURS 0 > WF-ASSERT
\ 14. cold_loc0_hpin64 (func 20): pins hot locals > 32 even when local 0 is completely unused!
14 WF-CHAIN-COMPILE
WF-PIN @ WF-ASSERT WF-HPIN# @ 3 > WF-ASSERT
\ 15. byte_bounds (func 21): emits CMP W,W23 (6B17001F) and B.HS (54000002) for 1-byte bounds checks!
15 WF-CHAIN-COMPILE
FFFFFC1F 6B17001F CO-OCCURS 2 > WF-ASSERT
FF00001F 54000002 CO-OCCURS 5 > WF-ASSERT
\ 16. pow2_neg_bfx (func 22): emits NEG (4B0003E0), SBFX/UBFX (13000000/53000000), shifted ADD/SUB/EOR, and TST from rem_u!
16 WF-CHAIN-COMPILE
FFE0FFE0 4B0003E0 CO-OCCURS 1 > WF-ASSERT
FFC00000 13000000 CO-OCCURS 2 > WF-ASSERT
FF80001F 7200001F CO-OCCURS 1 > WF-ASSERT
\ 17. tbz_bits (func 23): emits TBZ/TBNZ (36000000 / 37000000) for single-bit tests in small body!
17 WF-CHAIN-COMPILE
FE000000 36000000 CO-OCCURS 4 > WF-ASSERT
\ 18. simd_zero_hi (func 24): zero-high v128.const / i8x16.shuffle skips redundant MOV.D V0[1], X16 (4E181E00)!
18 WF-CHAIN-COMPILE
FFFFFFFF 4E181E00 CO-OCCURS 1 = WF-ASSERT
\ 19. leaf_br_inline_caller (func 26): ALL 3 calls to branching/value-br_if helper inline cleanly (0 sites)!
1A WF-CHAIN-COMPILE
WF-SITES @ 0= WF-ASSERT
\ 20. callee_saved_pin_caller (func 29): pins >=4 hot locals into callee-saved x11..x14 across 5 calls,
\     inlines early-return fast path of func 28, skips read-only params 0&1 in WF-LWR0, emits STP/LDP CS prologue/epilogue!
1D WF-CHAIN-COMPILE
WF-PIN @ WF-ASSERT WF-HPIN# @ 3 > WF-ASSERT
WF-CS-MASK @ 3 = WF-ASSERT
WF-YIELD-EXIT @ 0= 0= WF-ASSERT
WF-LWR0 @ 3 AND 0= WF-ASSERT WF-LWR0 @ 18 AND 18 = WF-ASSERT
FFFFFFFF A9BF330B CO-OCCURS 0 > WF-ASSERT
FFFFFFFF A9BF3B0D CO-OCCURS 0 > WF-ASSERT
FFFFFFFF A8C13B0D CO-OCCURS 0 > WF-ASSERT
FFFFFFFF A8C1330B CO-OCCURS 0 > WF-ASSERT
\ Also compile func 29 with WF-RETURN-REG on (browser direct-site ABI) and verify shared WF-UNWIND-EXIT too!
-1 WF-RETURN-REG ! 1D WF-CHAIN-COMPILE 0 WF-RETURN-REG !
WF-YIELD-EXIT @ 0= 0= WF-ASSERT WF-UNWIND-EXIT @ 0= 0= WF-ASSERT
\ 21. deep_opstack_cs_all (func 30): operand stack depth >10 triggers WF-CS-ALL retry and saves x11..x14!
1E WF-CHAIN-COMPILE
WF-SITES @ 0= WF-ASSERT WF-CS-ALL @ WF-ASSERT WF-CS-MASK @ 3 = WF-ASSERT
FFFFFFFF A9BF330B CO-OCCURS 1 = WF-ASSERT
FFFFFFFF A9BF3B0D CO-OCCURS 1 = WF-ASSERT
\ Execute all test cases!
${checks.join('\n')}
${voidChecks.join('\n')}
." PASS codegen-opt " ${hex(tests.length + 4)} U. CR BYE`;

run('arm', 'wasm-codegen-opt', ['web/wasm.fth'], forth, Buffer.concat(data), 60000).then(out => {
  assert.match(out, /PASS codegen-opt/, out.slice(-1200));
  console.log(`PASS ${tests.length + 4} codegen-opt execution, NaN/boundary, trap-order, full-memory, and codegen checks`);
}).catch(error => { console.error(error); process.exitCode = 1; });
