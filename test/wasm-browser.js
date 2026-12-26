#!/usr/bin/env node
// Verify the fixture with Node, or run `node test/wasm-browser.js arm js`
// against a Forth browser with a scalar WebAssembly implementation.
const fs = require('fs'), os = require('os'), path = require('path');
const { spawnSync } = require('child_process');

const name = text => [text.length, ...Buffer.from(text, 'ascii')];
const section = (id, data) => [id, data.length, ...data];
const body = [
  0,                  // no extra locals
  0x41, 0,            // i32.const 0
  0x20, 0,            // local.get 0
  0x10, 0,            // call env.bump
  0x36, 2, 0,         // i32.store
  0x41, 0,            // i32.const 0
  0x28, 2, 0,         // i32.load
  0x0b
];
const bytes = [
  0, 0x61, 0x73, 0x6d, 1, 0, 0, 0,
  ...section(0, [...name('wine-region-layout'), 0x31, 0x32, 0x33]),
  ...section(1, [1, 0x60, 1, 0x7f, 1, 0x7f]),
  ...section(2, [2, ...name('env'), ...name('bump'), 0, 0,
    ...name('env'), ...name('memory'), 2, 1, 1, 2]),
  ...section(3, [1, 0]),
  ...section(7, [2, ...name('run'), 0, 1, ...name('memory'), 2, 0]),
  ...section(10, [1, body.length, ...body])
];

async function probe(bytes, report) {
  const wasm = new Uint8Array(bytes);
  const broken = new Uint8Array(bytes.slice(0, -1));
  const w = globalThis.WebAssembly;
  if (!w) throw new Error('WebAssembly runtime unavailable');
  report(w.validate(wasm) && !w.validate(broken), 'validates complete binaries and rejects truncation');

  // Cross several ARM64 burst boundaries, then exit either the innermost
  // or outermost block. Only even iterations reach the increment.
  const inner=[1,1,127,3,64];
  for(let i=0;i<144;i++)inner.push(2,64);
  inner.push(32,0,65,1,113,14,1,0,143,1,11,32,1,65,1,106,33,1);
  for(let i=1;i<144;i++)inner.push(11);
  inner.push(32,0,65,1,107,34,0,13,0,11,32,1,173,11);
  const leb=n=>[128+(n%128),n>>7];
  const blocks=new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,126,
    3,2,1,0,7,5,1,1,102,0,0,10,...leb(inner.length+3),1,...leb(inner.length),...inner]);
  const dispatch=new w.Instance(new w.Module(blocks)).exports.f;
  report(dispatch(33)===16n && dispatch(2)===1n, 'mixed loop exits across 144 nested blocks');

  // Two mutually recursive i32 functions call directly and through
  // table slot zero. The nested caller has live work after the call.
  const tail = new Uint8Array([0,97,115,109,1,0,0,0,1,9,2,96,1,127,1,127,96,0,0,3,6,5,0,0,1,0,0,4,4,1,112,0,3,5,3,1,0,1,7,35,4,5,116,97,98,108,101,1,0,5,97,103,97,105,110,0,1,6,110,101,115,116,101,100,0,3,6,115,101,108,101,99,116,0,4,9,8,1,0,65,0,11,2,0,2,10,53,5,18,0,32,0,69,4,64,65,42,15,11,32,0,65,1,107,18,1,11,9,0,32,0,65,0,19,0,0,11,2,0,11,9,0,32,0,16,1,65,1,106,11,9,0,65,0,32,0,19,0,0,11]);
  const t = new w.Instance(new w.Module(tail)).exports;
  let traps=0;
  for (const i of [1,2,3]) { try { t.select(i); } catch (_) { traps++; } }
  report(w.validate(tail) && t.again(1000)===42 && t.nested(500)===43 && traps===3,
    'direct and indirect tail calls reuse frames and check targets');
  const mixed = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,127,1,126,3,2,1,0,7,8,1,4,100,111,119,110,0,0,10,21,1,19,0,32,0,69,4,64,66,251,0,15,11,32,0,65,1,107,18,0,11]);
  report(new w.Instance(new w.Module(mixed)).exports.down(250)===123n,
    'mixed tail calls do not grow the host stack');

  // Two linked i64 frames hold live operands across consecutive imports.
  // Reenter the same instance, then throw and retry on the same frame pool.
  const resume = new Uint8Array([0,97,115,109,1,0,0,0,1,6,1,96,1,126,1,126,2,9,1,1,104,3,105,110,99,0,0,3,4,3,0,0,0,7,5,1,1,102,0,3,10,32,3,8,0,32,0,16,0,16,0,11,9,0,66,5,32,0,16,1,124,11,11,0,66,2,32,0,16,2,124,16,0,11]);
  const nested = new w.Instance(new w.Module(resume), {h:{inc(x){
    if(x===-1n)throw new Error('stop');
    return x===99n?nested.f(0n):x+1n;
  }}}).exports;
  let stopped=false;
  try { nested.f(-1n); } catch (_) { stopped=true; }
  report(stopped && nested.f(99n)===19n && nested.f(32n)===42n,
    'linked helpers resume across imports, reentry and throws');

  const lock = new Int32Array(1), small = new Uint8Array([255]);
  report(Atomics.compareExchange(lock,0,0,7)===0 && Atomics.compareExchange(lock,0,0,8)===7 &&
    Atomics.add(lock,0,2)===7 && Atomics.load(lock,0)===9 && Atomics.store(lock,0,0)===0 &&
    Atomics.notify(lock,0)===0 && Atomics.compareExchange(small,0,-1,4)===255 && small[0]===4,
    'single-agent atomic operations and integer conversion');

  const leaf = new Uint8Array([0,97,115,109,1,0,0,0,
    1,6,1,96,1,127,1,127,3,2,1,0,7,7,1,3,97,100,100,0,0,
    10,9,1,7,0,32,0,65,1,106,11]);
  const add = new w.Instance(new w.Module(leaf)).exports.add;
  report(add(41) === 42 && add(2147483647) === -2147483648,
    'reuses an i32 word with wrapping arithmetic');
  // Sum n..1 with a loop calling another word. Store and reload at byte 3.
  const sum = new w.Instance(new w.Module(new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 10, 2, 96, 1, 127, 0, 96, 1, 127, 1, 127, 3, 3, 2, 0, 1, 5, 3, 1, 0, 1, 6, 6, 1, 127, 1, 65, 0, 11, 7, 7, 1, 3, 114, 117, 110, 0, 1, 10, 46, 2, 9, 0, 35, 0, 32, 0, 106, 36, 0, 11, 34, 0, 65, 0, 36, 0, 3, 64, 32, 0, 16, 0, 32, 0, 65, 1, 107, 34, 0, 13, 0, 11, 65, 3, 35, 0, 54, 2, 0, 65, 3, 40, 2, 0, 11]))).exports.run;
  report(sum(100) === 5050 && sum(11) === 66, 'nested calls, loops, mutable globals and unaligned memory');
  // Fill an unaligned range, copy overlapping bytes both ways, then read the copy.
  const bulk = new w.Instance(new w.Module(new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 5, 1, 96, 0, 1, 127, 3, 2, 1, 0, 5, 3, 1, 0, 1, 7, 16, 2, 6, 109, 101, 109, 111, 114, 121, 2, 0, 3, 114, 117, 110, 0, 0, 10, 48, 1, 46, 0, 65, 1, 65, 35, 65, 13, 252, 11, 0, 65, 2, 65, 0, 65, 14, 252, 10, 0, 0, 65, 18, 65, 2, 65, 14, 252, 10, 0, 0, 65, 0, 65, 2, 65, 14, 252, 10, 0, 0, 65, 28, 40, 2, 0, 11])));
  const b = new Uint8Array(bulk.exports.memory.buffer);
  report(bulk.exports.run() === 0x23232323 && b[0] === 0 && b[1] === 35 && b[13] === 35 &&
    b[18] === 0 && b[19] === 35 && b[32] === 0, 'bulk fill and overlapping copies');
  const module = await w.compile(wasm);
  const custom = w.Module.customSections(module, 'wine-region-layout');
  report(module instanceof w.Module && custom.length === 1 &&
    new Uint8Array(custom[0]).join(',') === '49,50,51', 'compile returns a module with readable custom sections');

  const memory = new w.Memory({ initial: 1, maximum: 2 });
  const imports = { env: { memory, bump(x) {
    'use strict';
    if (this !== undefined || arguments.length !== 1) throw new Error('import call shape');
    return x + 1;
  } } };
  const instance = await w.instantiate(module, imports);
  report(instance instanceof w.Instance && instance.exports.memory === memory &&
    instance.exports.run(-3, 99) === -2 && instance.exports.run() === 1 &&
    instance.exports.run(41) === 42 && new Int32Array(memory.buffer)[0] === 42,
    'executes a scalar export with a host call and imported memory');
  report(new w.Instance(new w.Module(wasm), imports).exports.run(12) === 13,
    'synchronous constructors execute the same module');
}

const expected = [
  'validates complete binaries and rejects truncation',
  'mixed loop exits across 144 nested blocks',
  'direct and indirect tail calls reuse frames and check targets',
  'mixed tail calls do not grow the host stack',
  'linked helpers resume across imports, reentry and throws',
  'single-agent atomic operations and integer conversion',
  'reuses an i32 word with wrapping arithmetic',
  'nested calls, loops, mutable globals and unaligned memory',
  'bulk fill and overlapping copies',
  'compile returns a module with readable custom sections',
  'executes a scalar export with a host call and imported memory',
  'synchronous constructors execute the same module'
];

const targets = process.argv.slice(2).filter(t => ['arm', 'js', 'x86'].includes(t));
if (targets.length) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-wasm-browser-'));
  const pages = path.join(dir, 'pages.json');
  try {
    const html = `<!doctype html><script>
(${probe})(${JSON.stringify(bytes)}, (ok, name) => console.log((ok ? 'ok ' : 'FAIL ') + name))
  .catch(error => console.log('FAIL ' + error.message));
</script>`;
    fs.writeFileSync(pages, JSON.stringify([{ name: 'wasm-scalar',
      html, want: expected.map(label => 'ok ' + label), ms: 2000,
      // The emulated x86 runs the complete probe through the portable VM.
      waitLoad: targets.includes('x86') }]));
    const result = spawnSync(process.execPath, ['test/dom.js', ...targets, 'wasm-scalar'], {
      cwd: path.resolve(__dirname, '..'), env: { ...process.env, PAGES: pages }, stdio: 'inherit'
    });
    if (result.error) throw result.error;
    process.exitCode = result.status ?? 1;
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
} else {
  probe(bytes, (ok, label) => {
    if (!ok) throw new Error(label);
    console.log('ok ' + label);
  }).catch(error => { console.error(error); process.exitCode = 1; });
}
