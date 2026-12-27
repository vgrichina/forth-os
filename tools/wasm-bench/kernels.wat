;; Small, import-free loops for the Forth OS Wasm compiler.
;; Guest registers r0, r1, r2 live at 512, 516, 520. A round of the first
;; three loops executes ADD r0,r0,r1, XOR r0,r0,r2 and JMP to the start.
;; Word and packed records follow the operand shapes of ToyVM's E1 loop.
(module
  (memory (export "memory") 1 1)

  (func $word_dispatch (export "word_dispatch") (param $pc i32) (param $n i32) (result i32)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        block $invalid
          block $jump
            block $xor
              block $add
                local.get $pc i32.load
                br_table $add $xor $jump $invalid
              end
              local.get $pc i32.load offset=4
              local.get $pc i32.load offset=8 i32.load
              local.get $pc i32.load offset=12 i32.load
              i32.add i32.store
              local.get $pc i32.const 16 i32.add local.set $pc
              br $next
            end
            local.get $pc i32.load offset=4
            local.get $pc i32.load offset=8 i32.load
            local.get $pc i32.load offset=12 i32.load
            i32.xor i32.store
            local.get $pc i32.const 16 i32.add local.set $pc
            br $next
          end
          local.get $n i32.const 1 i32.sub local.tee $n i32.eqz br_if $done
          local.get $pc i32.load offset=4 local.set $pc
          br $next
        end
        unreachable
      end
    end
    i32.const 512 i32.load)

  ;; A packed record holds a 12-bit selector and three 14-bit slot
  ;; indices. Shift by two fewer bits to obtain a byte offset.
  (func $packed_dispatch (export "packed_dispatch") (param $pc i32) (param $n i32) (result i32)
    (local $word i64)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        block $invalid
          block $jump
            block $xor
              block $add
                local.get $pc i64.load local.tee $word
                i32.wrap_i64 i32.const 4095 i32.and
                br_table $add $xor $jump $invalid
              end
              local.get $word i64.const 10 i64.shr_u i32.wrap_i64
              i32.const 65532 i32.and i32.const 512 i32.add
              local.get $word i64.const 24 i64.shr_u i32.wrap_i64
              i32.const 65532 i32.and i32.const 512 i32.add i32.load
              local.get $word i64.const 38 i64.shr_u i32.wrap_i64
              i32.const 65532 i32.and i32.const 512 i32.add i32.load
              i32.add i32.store
              local.get $pc i32.const 8 i32.add local.set $pc
              br $next
            end
            local.get $word i64.const 10 i64.shr_u i32.wrap_i64
            i32.const 65532 i32.and i32.const 512 i32.add
            local.get $word i64.const 24 i64.shr_u i32.wrap_i64
            i32.const 65532 i32.and i32.const 512 i32.add i32.load
            local.get $word i64.const 38 i64.shr_u i32.wrap_i64
            i32.const 65532 i32.and i32.const 512 i32.add i32.load
            i32.xor i32.store
            local.get $pc i32.const 8 i32.add local.set $pc
            br $next
          end
          local.get $n i32.const 1 i32.sub local.tee $n i32.eqz br_if $done
          local.get $pc i32.load offset=8 local.set $pc
          br $next
        end
        unreachable
      end
    end
    i32.const 512 i32.load)

  ;; Only valid for this stream where the destination and left operand
  ;; are always r0 and the right operand never aliases it.
  (func $promoted_dispatch (export "promoted_dispatch") (param $pc i32) (param $n i32) (result i32)
    (local $acc i32) (local $word i64)
    i32.const 512 i32.load local.set $acc
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        block $invalid
          block $jump
            block $xor
              block $add
                local.get $pc i64.load local.tee $word
                i32.wrap_i64 i32.const 4095 i32.and
                br_table $add $xor $jump $invalid
              end
              local.get $acc
              local.get $word i64.const 38 i64.shr_u i32.wrap_i64
              i32.const 65532 i32.and i32.const 512 i32.add i32.load
              i32.add local.set $acc
              local.get $pc i32.const 8 i32.add local.set $pc
              br $next
            end
            local.get $acc
            local.get $word i64.const 38 i64.shr_u i32.wrap_i64
            i32.const 65532 i32.and i32.const 512 i32.add i32.load
            i32.xor local.set $acc
            local.get $pc i32.const 8 i32.add local.set $pc
            br $next
          end
          local.get $n i32.const 1 i32.sub local.tee $n i32.eqz br_if $done
          local.get $pc i32.load offset=8 local.set $pc
          br $next
        end
        unreachable
      end
    end
    i32.const 512 local.get $acc i32.store
    local.get $acc)

  ;; A 16-bit guest load must exit before segment wrap or the synthetic
  ;; device aperture at 0xf000. On exit save the failing index and sum.
  (func $guarded_scan (export "guarded_scan") (param $seg i32) (param $base i32)
      (param $i i32) (param $n i32) (result i32)
    (local $off i32) (local $linear i32) (local $sum i32)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        local.get $base local.get $i i32.const 1 i32.shl i32.add
        i32.const 65535 i32.and local.set $off
        local.get $seg local.get $off i32.add
        i32.const 65535 i32.and local.set $linear
        local.get $off i32.const 65535 i32.eq
        local.get $linear i32.const 61439 i32.ge_u i32.or
        if
          i32.const 0 local.get $i i32.store
          i32.const 4 local.get $sum i32.store
          i32.const -1 return
        end
        local.get $sum local.get $linear i32.load16_u i32.add local.set $sum
        local.get $i i32.const 1 i32.add local.set $i
        local.get $n i32.const 1 i32.sub local.tee $n br_if $next
      end
    end
    local.get $sum)

  ;; Isolate the same arithmetic from fetch and dispatch.
  (func $arithmetic (export "arithmetic") (param $x i32) (param $n i32)
      (param $step i32) (param $mask i32) (result i32)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        local.get $x local.get $step i32.add local.get $mask i32.xor local.set $x
        local.get $n i32.const 1 i32.sub local.tee $n br_if $next
      end
    end
    local.get $x)

  (func $call_step (export "call_step") (param $x i32) (param $n i32)
      (param $step i32) (param $mask i32) (result i32)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        local.get $x local.get $step local.get $mask call $step_fn local.set $x
        local.get $n i32.const 1 i32.sub local.tee $n br_if $next
      end
    end
    local.get $x)

  ;; Accumulate products of two f32 columns in f64, then round once.
  (func $dot (export "dot") (param $p i32) (param $n i32) (result i32)
    (local $acc f64)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        local.get $acc
        local.get $p f32.load f64.promote_f32
        local.get $p f32.load offset=4 f64.promote_f32
        f64.mul f64.add local.set $acc
        local.get $p i32.const 8 i32.add local.set $p
        local.get $n i32.const 1 i32.sub local.tee $n br_if $next
      end
    end
    local.get $acc f32.demote_f64 i32.reinterpret_f32)

  ;; Like a Wine memory operand, a record holds pointers to two guest
  ;; registers followed by a shift and displacement. Follow the next PC.
  (func $address (export "address") (param $pc i32) (param $n i32) (result i32)
    (local $sum i32)
    block $done
      local.get $n i32.eqz br_if $done
      loop $next
        local.get $sum
        local.get $pc i32.load offset=8 i32.load
        local.get $pc i32.load offset=12 i32.load
        local.get $pc i32.load offset=16 i32.shl i32.add
        local.get $pc i32.load offset=20 i32.add i32.add local.set $sum
        local.get $pc i32.load local.set $pc
        local.get $n i32.const 1 i32.sub local.tee $n br_if $next
      end
    end
    local.get $sum)

  (func $step_fn (param $x i32) (param $step i32) (param $mask i32) (result i32)
    local.get $x local.get $step i32.add local.get $mask i32.xor)
)
