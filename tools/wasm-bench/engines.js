'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const kernelCount = 8;
const r0Offset = 512;
const wabt = process.env.WABT_ROOT || '/opt/homebrew/opt/wabt';
const sm = process.env.SM || path.join(os.homedir(), '.jsvu/bin/sm');
const d8 = process.env.D8 || path.join(os.homedir(), '.jsvu/bin/v8');
const v8Flags = ['--no-liftoff', '--no-wasm-lazy-compilation'];

function run(program, args, options) {
  return execFileSync(program, args, {
    encoding: 'utf8',
    stdio: ['pipe', 'pipe', 'pipe'],
    timeout: 30000,
    ...options,
  });
}

function checkResults(output, cases, label) {
  const results = output.split('\n').filter(line => line.startsWith('RESULT '));
  assert.equal(results.length, cases.length, `${label} result count`);
  for (const [index, test] of cases.entries()) {
    const expected = `RESULT ${index} ${test.result} ${test.r0}`;
    assert.equal(results[index], expected, `${label} ${test.name}`);
  }
}

function kernelNames(native, wasmBytes) {
  const { imports, defined, exports } = native.moduleFunctionFacts(wasmBytes);
  assert.equal(imports, 0, 'kernel import count');
  assert.ok(defined >= kernelCount, 'kernel function count');
  const names = Array(kernelCount);
  for (const [name, index] of exports) {
    assert.ok(index < kernelCount && names[index] === undefined, 'kernel export index');
    assert.match(name, /^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$/, 'kernel export name');
    names[index] = name;
  }
  assert.equal(names.filter(Boolean).length, kernelCount, 'kernel export count');
  return names;
}

function cDriver(cases) {
  const checks = cases.map(({ name, args }, index) => `
  memcpy(memory->data, initial, sizeof(initial));
  result = w2c_bench_${name}(&instance, ${args.map(arg => `${arg}u`).join(', ')});
  memcpy(&r0, memory->data + ${r0Offset}, sizeof(r0));
  printf("RESULT ${index} %" PRIu32 " %" PRIu32 "\\n", result, r0);`).join('\n');
  return `#include <inttypes.h>
#include <stdio.h>
#include <string.h>
#include "bench.h"

int main(void) {
  static uint8_t initial[65536];
  if (fread(initial, 1, sizeof(initial), stdin) != sizeof(initial)) return 1;
  wasm_rt_init();
  w2c_bench instance;
  wasm2c_bench_instantiate(&instance);
  wasm_rt_memory_t *memory = w2c_bench_memory(&instance);
  if (memory->size != sizeof(initial)) return 1;
  uint32_t result, r0;
${checks}
  wasm2c_bench_free(&instance);
  wasm_rt_free();
  return 0;
}
`;
}

function cFunctionBytes(binary, names) {
  const symbols = [...run('nm', ['-n', binary]).matchAll(/^([0-9a-f]+) [Tt] (\S+)$/gm)]
    .map(([, address, name]) => ({ address: Number.parseInt(address, 16), name }));
  // otool prints each ARM64 instruction as a 32-bit word rather than file byte order.
  const text = new Map();
  for (const [, address, words] of run('otool', ['-t', binary]).matchAll(
    /^([0-9a-f]+)((?:[ \t]+[0-9a-f]{8})+)\s*$/gm
  )) {
    const base = Number.parseInt(address, 16);
    words.trim().split(/\s+/).forEach((word, i) => {
      text.set(base + i * 4, Number.parseInt(word, 16));
    });
  }
  return names.map(name => {
    const exported = `_w2c_bench_${name}`;
    // Clang normally inlines the generated body into the exported wrapper.
    const symbol = symbols.find(s => s.name === exported + '_0') ||
      symbols.find(s => s.name === exported);
    assert.ok(symbol, `missing wasm2c symbol ${exported}`);
    const end = symbols.find(s => s.address > symbol.address);
    assert.ok(end && (end.address - symbol.address) % 4 === 0, `invalid extent for ${symbol.name}`);
    const bytes = Buffer.alloc(end.address - symbol.address);
    for (let i = 0; i < bytes.length; i += 4) {
      const word = text.get(symbol.address + i);
      assert.notEqual(word, undefined, `missing instruction in ${symbol.name}`);
      bytes.writeUInt32LE(word, i);
    }
    return bytes;
  });
}

function wasm2cBackends(work, wasmPath, memory, cases, names) {
  const tool = path.join(wabt, 'bin/wasm2c');
  const source = path.join(work, 'bench.c');
  const driver = path.join(work, 'check.c');
  const runtime = path.join(wabt, 'share/wabt/wasm2c/wasm-rt-impl.c');
  const include = path.join(wabt, 'include');
  const version = run(tool, ['--version']).trim();
  run(tool, [wasmPath, '-n', 'bench', '-o', source]);
  fs.writeFileSync(driver, cDriver(cases));
  const modes = [
    ['wasm2c', 'wasm2c guard pages', '-DWASM_RT_MEMCHECK_GUARD_PAGES=1'],
    ['checked', 'wasm2c explicit bounds', '-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1'],
  ];
  return modes.map(([id, label, flag]) => {
    const binary = path.join(work, id);
    run('clang', [
      '-arch', 'arm64', '-O2', '-ffp-contract=off', flag, '-I', include,
      source, driver, runtime, '-o', binary,
    ]);
    checkResults(run(binary, [], { input: memory }), cases, label);
    return {
      id, label,
      detail: `WABT ${version} and Clang -O2 -ffp-contract=off with ${flag}` +
        (id === 'checked' ? '. Includes WABT stack-depth checks' : ''),
      functions: cFunctionBytes(binary, names),
    };
  });
}

function jsDriver(work, wasmPath, memoryPath, cases, v8) {
  const read = file => v8 ? `readbuffer(${JSON.stringify(file)})`
    : `os.file.readFile(${JSON.stringify(file)}, 'binary')`;
  const script = path.join(work, v8 ? 'check-v8.js' : 'check-sm.js');
  fs.writeFileSync(script, `
const { exports: api } = new WebAssembly.Instance(new WebAssembly.Module(${read(wasmPath)}));
const initial = new Uint8Array(${read(memoryPath)});
const memory = new Uint8Array(api.memory.buffer);
const view = new DataView(api.memory.buffer);
const cases = ${JSON.stringify(cases.map(({ name, args }) => ({ name, args })))};
for (const [index, { name, args }] of cases.entries()) {
  memory.set(initial);
  const result = api[name](...args) >>> 0;
  print('RESULT ' + index + ' ' + result + ' ' + view.getUint32(${r0Offset}, true));
}
`);
  return script;
}

function v8Extents(output) {
  // The perf jitdump includes the whole allocation for each function, including
  // metadata and padding. Match its body size to d8's reported instruction size.
  const extents = new Map();
  for (const block of output.split('--- WebAssembly code ---').slice(1)) {
    const m = block.match(/^index: (\d+)\nkind: wasm function\ncompiler: TurboFan\nBody \(size = (\d+) [^\n]+\nInstructions \(size = (\d+),/m);
    if (m) {
      const [index, body, instructions] = m.slice(1).map(Number);
      assert.ok(!extents.has(index), `duplicate TurboFan function ${index}`);
      extents.set(index, { body, instructions });
    }
  }
  return extents;
}

function vmFunctionBytes(bin, segments, extents) {
  const bytes = fs.readFileSync(bin);
  return Array.from({ length: kernelCount }, (_, index) => {
    const segment = segments.find(s => s[0] === index);
    assert.ok(segment, `missing native kernel ${index}`);
    const [, begin, end] = segment;
    let length = end - begin;
    if (extents) {
      const extent = extents.get(index);
      assert.ok(extent, `missing TurboFan instruction extent for kernel ${index}`);
      assert.equal(extent.body, length, `TurboFan body size for kernel ${index}`);
      length = extent.instructions;
    }
    assert.ok(length > 0 && length % 4 === 0 && begin + length <= end && end <= bytes.length,
      `invalid native kernel extent for ${index}`);
    return bytes.subarray(begin, begin + length);
  });
}

function vmBackends(native, work, wasmPath, memory, cases) {
  const memoryPath = path.join(work, 'memory.bin');
  fs.writeFileSync(memoryPath, memory);
  const smScript = jsDriver(work, wasmPath, memoryPath, cases, false);
  const v8Script = jsDriver(work, wasmPath, memoryPath, cases, true);
  const smVersion = run(sm, ['--version']).trim();
  const v8Version = run(d8, ['--version']).trim();
  const spiderMonkey = ['ion', 'baseline'].map(id => {
    const label = id === 'ion' ? 'SpiderMonkey Ion' : 'SpiderMonkey Baseline';
    const flag = `--wasm-compiler=${id}`;
    checkResults(run(sm, [flag, smScript]), cases, label);
    const bin = path.join(work, `${id}.bin`);
    const segments = native.extract(sm, wasmPath, id, bin);
    return { id, label, detail: `${smVersion} with ${flag}`, functions: vmFunctionBytes(bin, segments) };
  });
  const label = 'V8 TurboFan';
  const report = run(d8, [...v8Flags, '--print-wasm-code', v8Script]);
  checkResults(report, cases, label);
  const bin = path.join(work, 'v8.bin');
  const segments = native.extractV8(d8, wasmPath, bin);
  return [...spiderMonkey, {
    id: 'v8', label,
    detail: `${v8Version} with ${v8Flags.join(' ')}. Instruction extents from d8`,
    functions: vmFunctionBytes(bin, segments, v8Extents(report)),
  }];
}

function extract(dir, wasmPath, memory, cases) {
  assert.ok(process.arch === 'arm64' && process.platform === 'darwin',
    'engine comparison needs a macOS ARM64 host');
  assert.ok(Buffer.isBuffer(memory) && memory.length === 65536, 'expected one Wasm memory page');
  const sibling = process.env.WINE_ASSEMBLY || path.resolve(__dirname, '../../../wine-assembly');
  const native = require(path.resolve(sibling, 'tools/wasm-native.js'));
  const wasmBytes = fs.readFileSync(wasmPath);
  const names = kernelNames(native, wasmBytes);
  assert.ok(cases.length, 'expected benchmark cases');
  for (const { name, args, result, r0 } of cases) {
    assert.ok(names.includes(name), `unknown kernel ${name}`);
    assert.ok([...args, result, r0].every(value => value === (value >>> 0)), `invalid i32 in ${name}`);
  }
  fs.mkdirSync(dir, { recursive: true });
  const work = fs.mkdtempSync(path.join(dir, 'run-'));
  try {
    const input = path.join(work, 'kernels.wasm');
    fs.writeFileSync(input, wasmBytes);
    return [
      ...wasm2cBackends(work, input, memory, cases, names),
      ...vmBackends(native, work, input, memory, cases),
    ];
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}

module.exports = { extract };
