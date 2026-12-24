#!/usr/bin/env node
// Verify the fixture with Node, or run `node test/wasm-browser.js arm`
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

  const module = await w.compile(wasm);
  const custom = w.Module.customSections(module, 'wine-region-layout');
  report(module instanceof w.Module && custom.length === 1 &&
    new Uint8Array(custom[0]).join(',') === '49,50,51', 'compile returns a module with readable custom sections');

  const memory = new w.Memory({ initial: 1, maximum: 2 });
  const imports = { env: { memory, bump: x => x + 1 } };
  const instance = await w.instantiate(module, imports);
  report(instance instanceof w.Instance && instance.exports.memory === memory &&
    instance.exports.run(41) === 42 && new Int32Array(memory.buffer)[0] === 42,
    'executes a scalar export with a host call and imported memory');
  report(new w.Instance(new w.Module(wasm), imports).exports.run(12) === 13,
    'synchronous constructors execute the same module');
}

const expected = [
  'validates complete binaries and rejects truncation',
  'compile returns a module with readable custom sections',
  'executes a scalar export with a host call and imported memory',
  'synchronous constructors execute the same module'
];

if (process.argv.includes('arm')) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-wasm-browser-'));
  const pages = path.join(dir, 'pages.json');
  try {
    const html = `<!doctype html><script>
(${probe})(${JSON.stringify(bytes)}, (ok, name) => console.log((ok ? 'ok ' : 'FAIL ') + name))
  .catch(error => console.log('FAIL ' + error.message));
</script>`;
    fs.writeFileSync(pages, JSON.stringify([{ name: 'wasm-scalar',
      html, want: expected.map(label => 'ok ' + label), ms: 2000 }]));
    const result = spawnSync(process.execPath, ['test/dom.js', 'arm', 'wasm-scalar'], {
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
