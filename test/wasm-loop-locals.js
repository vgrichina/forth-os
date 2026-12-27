// Check the small-loop register bank under the ARM emulator.
// Pass --browser to exercise the browser's native call chain as well.
'use strict';
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { run } = require('./paint');

const compiler = process.env.WASM_FTH || 'web/wasm.fth';
const wat = `(module
  (import "env" "bump" (func $bump (param i32) (result i32)))
  (memory (export "memory") 1 1)

  ;; Keep an i64 operand live below the loop while i32 and i64 locals change.
  (func (export "preserve") (param $n i32) (param $seed i32) (result i32)
    (local $sum i64) (local $mix i32) (local $zero i64)
    local.get $zero
    local.get $seed i64.extend_i32_u i64.add i64.const 32 i64.shl
    loop $again
      local.get $sum i64.const 0x900000003 i64.add local.set $sum
      local.get $mix local.get $n i32.sub local.set $mix
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $sum i64.xor i64.const 32 i64.shr_u i32.wrap_i64
    local.get $mix i32.xor)

  ;; Both inputs of one ALU operation alias its destination. The inner
  ;; and outer loops have independently live counters and can both yield.
  (func (export "nested") (param $n i32) (param $seed i32) (result i32)
    (local $k i32) (local $mix i32) (local $sum i32)
    loop $outer
      local.get $n i32.const 31 i32.and i32.const 1 i32.add local.set $k
      loop $inner
        local.get $seed local.get $seed i32.add local.set $seed
        local.get $k local.get $n i32.sub local.set $mix
        local.get $sum local.get $mix i32.xor local.set $sum
        local.get $k i32.const 1 i32.sub local.tee $k br_if $inner
      end
      local.get $n i32.const 1 i32.sub local.tee $n br_if $outer
    end
    local.get $sum local.get $mix i32.sub local.get $seed i32.add)

  ;; Require six simultaneous operands in a function with just two locals.
  (func (export "pressure") (param $n i32) (param $seed i32) (result i32)
    loop $again
      i32.const 1 i32.const 2 i32.const 3 i32.const 4 i32.const 5
      i64.const 6 i32.wrap_i64
      i32.add i32.add i32.add i32.add i32.add
      local.get $seed i32.xor local.set $seed
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $seed)

  (func $delta (param $x i32) (result i32)
    (local $zero i32)
    local.get $x i32.const 5 i32.add local.get $zero i32.xor)

  (func (export "direct") (param $n i32) (param $seed i32) (result i32)
    loop $again
      local.get $seed call $delta local.set $seed
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $seed)

  ;; The accumulator remains live across the import as well as the loop tick.
  (func (export "host") (param $n i32) (param $seed i32) (result i32)
    loop $again
      local.get $seed local.get $n call $bump i32.add local.set $seed
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $seed)

  ;; Exercise cached memory after the watchdog and check the last valid address.
  (func (export "memory_loop") (param $n i32) (param $p i32) (result i32)
    (local $sum i64)
    loop $again
      local.get $p i64.load offset=1 local.get $sum i64.add local.set $sum
      local.get $p local.get $sum i64.store
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $sum i64.const 32 i64.shr_u i32.wrap_i64)

  ;; The loop fits the operand bank but has one more local than can be promoted.
  (func (export "slots") (param $n i32) (param $seed i32) (result i32)
    (local $a i32) (local $b i32) (local $c i32) (local $d i32) (local $e i32) (local $sum i32)
    loop $again
      local.get $sum local.get $seed i32.add local.set $sum
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $sum)

  ;; A nontrivial expression tree uses a borrowed argument repeatedly.
  ;; Arguments alias one another and the output. A value below them is live.
  (func $math (param i32 i32 i32) (result i32)
    local.get 2 local.get 0 i32.mul
    local.get 1 local.get 0 i32.sub i32.xor local.get 2 i32.add)
  (func (export "math") (param $n i32) (param $x i32) (result i32)
    loop $again
      local.get $n
      local.get $x local.get $n local.get $x call $math local.set $x
      local.get $x local.get $n local.get $x call $math i32.xor local.set $x
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $x)

  ;; Reject the pure-expression attempt after emitting one add. The
  ;; fallback must see the original operands, caller PC and memory.
  (func $impure (param i32 i32) (result i32)
    local.get 0 local.get 1 i32.add local.set 1
    i32.const 3 i32.load local.get 1 i32.xor)
  (func (export "fallback") (param $n i32) (param $x i32) (result i32)
    loop $again
      local.get $x local.get $n call $impure local.set $x
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $x)
  ;; A packed field can feed a narrower logical immediate. Also use
  ;; a non-encodable mask, signed shift and a full-width shifted result.
  (func (export "fields") (param $n i32) (param $seed i32) (result i32)
    (local $word i64) (local $high i64)
    local.get $seed i64.extend_i32_s i64.const 29 i64.shl
    i64.const 0x7654321 i64.or local.set $word
    loop $again
      local.get $word i64.const 102 i64.shr_u i32.wrap_i64
      i32.const 65532 i32.and
      local.get $word i64.const -29 i64.shr_s i32.wrap_i64
      i32.const 15 i32.or i32.add
      local.get $word i64.const 12 i64.shr_u i32.wrap_i64
      i32.const 0x83278235 i32.xor i32.xor
      local.get $word i64.const 77 i64.shr_s local.tee $high
      i32.wrap_i64 i32.const 0x7fff i32.xor i32.add
      local.get $seed i32.add local.set $seed
      local.get $high i64.const 7 i64.add local.set $word
      local.get $n i32.const 1 i32.sub local.tee $n br_if $again
    end
    local.get $seed)
)`;

function assemble(text) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-loop-locals-'));
  try {
    const source = path.join(dir, 'test.wat');
    const binary = path.join(dir, 'test.wasm');
    fs.writeFileSync(source, text);
    execFileSync('wat2wasm', [source, '-o', binary]);
    return fs.readFileSync(binary);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

const wasm = assemble(wat);
const reference = new WebAssembly.Instance(new WebAssembly.Module(wasm), {
  env: { bump: x => x * 3 + 1 },
}).exports;
const inputs = [
  { name: 'preserve', index: 1, bank: true, separate: true, args: [[1, -1], [1024, 12], [2501, 0x80000000]] },
  { name: 'nested', index: 2, bank: true, separate: true, args: [[2, 3], [2500, -17]] },
  { name: 'pressure', index: 3, bank: false, separate: false, args: [[1, 17], [2501, -1]] },
  { name: 'direct', index: 5, bank: true, separate: false, args: [[1, -3], [2501, 0x7fffffff]] },
  { name: 'host', index: 6, bank: false, separate: false, args: [[1, 11], [1250, -7]] },
  { name: 'memory_loop', index: 7, bank: true, separate: true, args: [[2501, 3], [1, 65527], [1, 65528], [1, -1]] },
  { name: 'slots', index: 8, bank: false, separate: false, args: [[3, 17], [2501, -3]] },
  { name: 'math', index: 10, bank: true, separate: true, args: [[3, 37], [2501, 65535]] },
  { name: 'fallback', index: 12, bank: true, separate: false, args: [[2, 43], [2501, -5]] },
  { name: 'fields', index: 13, bank: true, separate: true, args: [[1, -9], [1025, 0x7fffffff], [2049, 0x80000000]] },
];
const hex = n => '0' + (n >>> 0).toString(16);
const memorySeed = 0x12345678;
const expected = new Map();
const calls = [];
for (const { name, index, bank, separate, args } of inputs) {
  calls.push(`." CODE ${name} " ${hex(index)} MAKE-LEGACY . CR`);
  if (separate) calls.push(`." SEPARATE ${name} " ${hex(index)} MAKE-SEPARATE . CR`);
  calls.push(`." CHAIN ${name} " ${hex(index)} WF-CHAIN-COMPILE WF-BANK @ . CR`);
  expected.set(`CODE ${name}`, bank ? -1 : 0);
  if (separate) expected.set(`SEPARATE ${name}`, -1);
  expected.set(`CHAIN ${name}`, separate ? -1 : 0);
  for (const [i, [a, b]] of args.entries()) {
    const offset = name === 'memory_loop' ? Math.min(b >>> 0, 65528) : 3;
    const view = new DataView(reference.memory.buffer);
    new Uint8Array(reference.memory.buffer).fill(0);
    view.setUint32(offset, memorySeed, true);
    let result = 0, status = 0;
    try {
      result = reference[name](a, b) >>> 0;
    } catch (error) {
      assert.ok(error instanceof WebAssembly.RuntimeError);
      status = -0x457;
    }
    let entries = a;
    if (name === 'nested') {
      for (let n = a; n > 0; n--) entries += (n & 31) + 1;
    }
    const budget = 0x400 - Math.floor(entries / 1024);
    for (const abi of separate ? ['legacy', 'separate'] : ['legacy']) {
      const label = `${name}-${i}-${abi}`;
      calls.push(`." RUN ${label} " ${hex(a)} ${hex(b)} ${hex(offset)} PROBE-${abi.toUpperCase()}`);
      expected.set(`RUN ${label}`, [
        status, result, view.getUint32(offset, true), view.getUint32(offset + 4, true), budget,
      ]);
    }
  }
}

const forth = `HEX
50000000 PHYS CONSTANT MEMORY
DATA ${hex(wasm.length)} WASM-INSTANCE CONSTANT INSTANCE
CREATE ARGS 8 ALLOT
VARIABLE LEGACY VARIABLE SEPARATE VARIABLE OFFSET
: MAKE-LEGACY ( index -- bank ) INSTANCE SWAP WASM-FUNCTION LEGACY ! WF-BANK @ ;
: MAKE-SEPARATE ( index -- bank )
  WF-SEPARATE ALIGN DP @ WF-BYTES ALLOT DUP WF-PUBLISH SEPARATE ! WF-BANK @ ;
: BUMP ( argv argc import -- result ) 0= SWAP 1 = AND WF-ASSERT @ 3 * 1+ ;
: PREPARE ( arg0 arg1 offset -- )
  OFFSET ! ARGS 4 + ! ARGS ! MEMORY 10000 ERASE
  ${hex(memorySeed)} MEMORY OFFSET @ + ! ;
: PRINT-RESULT ( result error -- )
  DECIMAL . HEX U. MEMORY OFFSET @ + DUP @ U. 4 + @ U. WF-BUDGET @ U. CR ;
: RUN-LEGACY ( -- result )
  ARGS 2 MEMORY 10000 LEGACY @ ['] BUMP WASM-HOST-RUN ;
: PROBE-LEGACY ( arg0 arg1 offset -- )
  PREPARE ['] RUN-LEGACY CATCH DUP IF 0 SWAP THEN PRINT-RESULT ;
: DIRTY-FRAME ( -- ) WF-LOCALS F6 FOR -1 OVER ! 4 + NEXT DROP ;
: PROBE-SEPARATE ( arg0 arg1 offset -- )
  PREPARE DIRTY-FRAME
  ARGS @ WF-LOCALS 158 + ! 0 WF-LOCALS 15C + !
  ARGS 4 + @ WF-LOCALS 160 + ! 0 WF-LOCALS 164 + !
  MEMORY 10000 WF-MEMORY 400 WF-BUDGET !
  ['] WF-TIMEOUT 0 SEPARATE @ WF-APPLY
  WF-OK? -1 = IF 0 ELSE DROP 0 -457 THEN PRINT-RESULT ;
${calls.join('\n')}
." PASS Wasm loop locals" CR BYE`;

function testBrowser() {
  const wasm = assemble(wat.slice(0, -1) + `
    (type $unary (func (param i32) (result i32)))
    (table (export "dispatch") 1 funcref)
    (elem (i32.const 0) $delta)
    (func (export "indirect") (param $n i32) (param $seed i32) (result i32)
      loop $again
        local.get $seed local.get $n i32.const 0 call_indirect (type $unary)
        i32.add local.set $seed
        local.get $n i32.const 1 i32.sub local.tee $n br_if $again
      end
      local.get $seed)
    ;; Keep different values live below the two loop entries. The inner
    ;; loop leaves a result, so a spill at its end would use the wrong
    ;; depth. Eight slots keep this function out of the small local bank.
    (func (export "spills") (param $n i32) (param $seed i32) (result i32)
      (local $k i32) (local i32 i32 i32 i32 i32)
      i32.const 0x31b1a5e2
      loop $outer
        i32.const 2049 local.set $k
        local.get $n
        loop $inner (result i32)
          local.get $seed local.get $k i32.add local.set $seed
          local.get $k i32.const 1 i32.sub local.tee $k br_if $inner
          local.get $seed
        end
        i32.xor local.set $seed
        local.get $n i32.const 1 i32.sub local.tee $n br_if $outer
      end
      local.get $seed i32.add)
  )`);
  const inputs = [
    ['preserve', 2501, 0x80000000],
    ['nested', 2500, -17],
    ['pressure', 2501, -1],
    ['direct', 2501, 0x7fffffff],
    ['host', 1250, -7],
    ['slots', 2501, -3],
    ['indirect', 1177, 29],
    ['spills', 9, 0x76543210],
    ['math', 2501, 65535],
    ['fallback', 2501, -5],
    ['fields', 2501, -9],
  ];
  const imports = { env: { bump: x => x * 3 + 1 } };
  const vm = new WebAssembly.Instance(new WebAssembly.Module(wasm), imports).exports;
  const cases = inputs.map(([name, ...args]) => [name, args, vm[name](...args)]);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-loop-browser-'));
  try {
    const pages = path.join(dir, 'pages.json');
    fs.writeFileSync(pages, JSON.stringify([{
      name: 'wasm-loop-locals',
      html: `<!doctype html><script>
const bytes = new Uint8Array(${JSON.stringify([...wasm])});
const imports = { env: { bump: x => x * 3 + 1 } };
const vm = new WebAssembly.Instance(new WebAssembly.Module(bytes), imports).exports;
for (const [name, args, expected] of ${JSON.stringify(cases)}) {
  const value = vm[name](...args);
  console.log((value === expected ? 'ok ' : 'FAIL ') + name + ' ' + value);
}
</script>`,
      want: cases.map(([name, , value]) => `ok ${name} ${value}`),
      ms: 3000,
    }]));
    execFileSync(process.execPath, ['test/dom.js', 'arm', 'wasm-loop-locals'], {
      env: { ...process.env, PAGES: pages },
      stdio: 'inherit',
    });
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

run('arm', 'wasm-loop-locals', [compiler], forth, wasm, 20000).then(out => {
  assert.match(out, /PASS Wasm loop locals/, out);
  const lines = out.split('\n').filter(line => /^(CODE|SEPARATE|CHAIN|RUN) /.test(line));
  assert.equal(lines.length, expected.size, out);
  for (const line of lines) {
    const [type, name, status, ...values] = line.trim().split(/\s+/);
    const label = type + ' ' + name;
    const actual = type === 'RUN' ? [Number(status), ...values.map(value => parseInt(value, 16))] : Number(status);
    assert.deepEqual(actual, expected.get(label), label);
    expected.delete(label);
  }
  console.log('PASS Wasm loop locals');
  if (process.argv.includes('--browser')) testBrowser();
}).catch(error => { console.error(error); process.exitCode = 1; });
