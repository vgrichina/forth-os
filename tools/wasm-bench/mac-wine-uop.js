#!/usr/bin/env node
'use strict';

// Native Apple Silicon replay. The JS-hosted Forth VM is only the cross-compiler.
// The measured Forth loop executes directly out of the linked Mach-O text section.
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { parseArgs } = require('node:util');
const { fixture, digest, ITEMS, PC, BUDGET, MEMORY_BYTES, NAMES } = require('./phone-wine-uop-fixture');

const ROOT = path.resolve(__dirname, '../..');
const engines = ['V8', 'wasm2c', 'Forth base', 'Forth 0x16'];
const masks = [0, 0x16];
const hex = n => '0' + n.toString(16).toUpperCase();

async function emit(f) {
  const { run } = require('../../test/paint');
  const program = `HEX
: ARM-TARGET 2 ARCH ! ;
: DUMP-WORD ( mask -- )
  WF-MEMORY-FUSIONS ! 0 WF-CHAIN-COMPILE WF-SITES @ 0= WF-ASSERT
  CR ." WORD " WF-MEMORY-FUSIONS @ U. WF-BYTES U. WF-NARROW# @ U. CR
  WF-DRAFT WF-BYTES 4 / FOR DUP @ U. 4 + R@ 7 AND 1 = IF CR THEN NEXT DROP CR ." ENDWORD" CR ;
DATA WF-FUNCS 8 + ! ${hex(f.body.length)} WF-FUNCS C + !
2 WF-FUNCS ! 1 WF-FUNCS 4 + !
0 WF-INDEXED ! 0 WF-IMPORTS ! 1 WF-FUNC# ! -1 WF-HAS-MEM !
DATA ${hex(f.body.length)} + WF-GT ! ${hex(f.count)} WF-G# !
ARM-TARGET
0 DUMP-WORD 16 DUMP-WORD
BYE`;
  const text = await run('js', 'mac-wine-' + process.pid, ['web/wasm.fth'], program,
    Buffer.concat([f.body, f.flags]), 90000);
  const list = [...text.matchAll(/WORD ([0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+)\s+([0-9A-F\s]+?)ENDWORD/g)];
  assert.equal(list.length, masks.length, 'Missing native words');
  return list.map(([, name, length, narrow, body], i) => {
    const words = body.trim().split(/\s+/).map(x => parseInt(x, 16));
    assert.equal(parseInt(name, 16), masks[i]);
    assert.equal(words[0], 5, 'Missing Forth NATIVE header');
    assert.equal(words.length * 4, parseInt(length, 16));
    const clear = parseInt(narrow, 16) * 4;
    assert(clear <= 0x100);
    return { name, words, clear };
  });
}

function assembly(entries) {
  let text = '.text\n', offset = 0;
  for (const e of entries) {
    e.offset = offset = (offset + 4095) & -4096;
    text += `.p2align 12\n.long 5\n.globl _forth${e.name}\n_forth${e.name}:\n`;
    for (const w of e.words.slice(1)) text += '.long 0x' + w.toString(16) + '\n';
    offset += e.words.length * 4;
  }
  return text;
}

// Only the Rn field of an identified base use can change. Preserve instruction
// counts, offsets, immediates and branch targets. Reject ABI changes loudly.
function relocate(entries, listing) {
  const uses = [0, 0];
  for (const line of listing.split('\n')) {
    assert.doesNotMatch(line, /\b(?:[wx](?:19|20|21|24|25|26|30)|sp|[qdsv](?:[89]|1[0-5])|bl|blr|svc|smc|hvc)\b/);
    if (!/\b[wx](?:18|29)\b/.test(line)) continue;
    const mem = /\bx18\b/.test(line);
    if (mem) assert.match(line, /(?:\badd\s+x\d+, x18, w\d+, uxtw|\[x18, w\d+, uxtw\])$/);
    else assert.match(line, /\b(?:ldr|str)\s+w\d+, \[x29, (?:#0x[\da-f]+|w\d+, uxtw #2)\]$/);
    const address = parseInt(line, 16);
    const e = entries.find(e => address >= e.offset && address < e.offset + e.words.length * 4);
    assert(e, 'Missing instruction');
    const index = (address - e.offset) / 4;
    assert.equal((e.words[index] >>> 5) & 31, mem ? 18 : 29);
    e.words[index] += ((mem ? 25 - 18 : 26 - 29) << 5);
    uses[mem ? 0 : 1]++;
  }
  assert(uses.every(n => n > 0), 'Missing memory or globals register');
  return uses;
}


function build(out, simde, f, entries, reps) {
  const clang = process.env.CLANG || 'clang';
  const wabt = path.resolve(process.env.WABT_ROOT || '/opt/homebrew/opt/wabt');
  const wasm2c = path.join(wabt, 'bin/wasm2c');
  const includes = process.env.NODE_INCLUDE || path.resolve(path.dirname(process.execPath), '../include/node');
  const exec = (cmd, args) => execFileSync(cmd, args, { cwd: out, encoding: 'utf8', maxBuffer: 8 << 20 });
  const write = (file, data) => fs.writeFileSync(path.join(out, file), data);
  assert(fs.existsSync(path.join(includes, 'node_api.h')), 'Set NODE_INCLUDE to the Node headers directory');
  assert(fs.existsSync(path.join(simde, 'simde/arm/neon.h')), 'Point --simde at the SIMDe source directory');
  write('replay.wasm', f.wasm);
  exec(wasm2c, ['replay.wasm', '-n', 'bench', '-o', 'bench.c']);
  const object = (name) => {
    write(name + '.s', assembly(entries));
    exec(clang, ['-arch', 'arm64', '-c', name + '.s', '-o', name + '.o']);
    const listing = exec('otool', ['-tv', name + '.o']);
    write(name + '.dis', listing);
    return listing;
  };
  const [linear, globals] = relocate(entries, object('raw'));
  const linked = object('forth');
  assert.doesNotMatch(linked, /\b[wx](?:18|29)\b/);
  assert.equal(linked.match(/\bx25\b/g)?.length, linear);
  assert.equal(linked.match(/\bx26\b/g)?.length, globals);
  assert.equal(MEMORY_BYTES, 0x80000, 'Update mac-wine-uop.s to match the replay memory size');
  const constants = { MEMORY_BYTES, GLOBAL_BYTES: f.globals.length, CLEAR_BASE: entries[0].clear,
    CLEAR_FUSED: entries[1].clear, REPS: reps, BUDGET, PC };
  write('replay.h', Object.entries(constants).map(([k, v]) => '#define ' + k + ' ' + v + '\n').join(''));
  const flags = ['-arch', 'arm64', '-O2', '-ffp-contract=off', '-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1',
    '-DWASM_RT_USE_STACK_DEPTH_COUNT=1', '-bundle', '-undefined', 'dynamic_lookup'];
  exec(clang, [...flags, '-I.', '-I' + includes, '-I' + path.join(wabt, 'include'), '-I' + simde,
    'bench.c', path.join(wabt, 'share/wabt/wasm2c/wasm-rt-impl.c'), path.join(__dirname, 'mac-wine-uop.c'),
    path.join(__dirname, 'mac-wine-uop.s'), 'forth.o', '-o', 'replay.node']);
  return { linear, globals, flags, clang: exec(clang, ['--version']).split('\n')[0],
    wasm2c: exec(wasm2c, ['--version']).trim() };
}

function measure(f, run, reps, passes) {
  const mod = new WebAssembly.Module(f.wasm);
  const rows = [];
  function one(id, engine, pass) {
    const {memory, exit, checksum} = f.cases[id];
    const api = engine === 0 ? new WebAssembly.Instance(mod).exports : null;
    const data = api ? Buffer.from(api.m.buffer) : Buffer.alloc(memory.length);
    memory.copy(data);
    const [wall, cpu] = run(engine, data, f.globals, exit, () => {
      let bad = 0;
      const step = api.a;
      for (let i = 0; i < reps; i++) bad |= step(PC, BUDGET) ^ exit;
      return bad;
    });
    let check = 0;
    for (let p = 0; p < data.length; p += 4) check = Math.imul(check, 31) ^ data.readInt32LE(p);
    assert.equal(check >>> 0, checksum, 'Replay mismatch, engine ' + engine);
    if (pass >= 0) rows.push({pass, id, engine, wall: wall / (reps * ITEMS), cpu: cpu / (reps * ITEMS)});
  }
  for (let pass = -4; pass < passes; pass++) {
    for (let k = 0; k < 2; k++) {
      const id = (k + pass) & 1;
      // Each engine occupies every slot for each case. Reverse the order
      // every four passes and between workloads.
      const reverse = Boolean(pass & 4) !== Boolean(id);
      for (let slot = 0; slot < 4; slot++) one(id, (pass + (reverse ? 3 - slot : slot)) & 3, pass);
    }
  }
  return rows;
}

function summary(rows) {
  const table = [];
  for (const [engine, name] of engines.entries()) for (const [id, workload] of NAMES.entries()) {
    const group = rows.filter(x => x.engine === engine && x.id === id);
    const stats = key => {
      const times = group.map(x => x[key]).sort((a, b) => a - b);
      const n = times.length;
      const med = (times[(n - 1) >> 1] + times[n >> 1]) / 2;
      return [med, times[Math.floor(n * 0.1)], times[Math.floor(n * 0.9)]].map(x => +x.toFixed(3));
    };
    const [cpu, lo, hi] = stats('cpu'), [wall, low, high] = stats('wall');
    table.push({ name, workload, cpu, lo, hi, wall, low, high });
  }
  return table;
}

async function main() {
  const { values } = parseArgs({ options: {
    input: { type: 'string' }, simde: { type: 'string' }, passes: { type: 'string', default: '64' },
    reps: { type: 'string', default: '256' }, help: { type: 'boolean' },
  } });
  if (values.help || !values.input || !values.simde) {
    console.log('node --no-liftoff --no-wasm-lazy-compilation tools/wasm-bench/mac-wine-uop.js ' +
      '--input FILE.wasm --simde DIR [--passes 64] [--reps 256]');
    if (!values.help) process.exitCode = 1;
    return;
  }
  assert(process.platform === 'darwin' && process.arch === 'arm64', 'Use a native Apple Silicon Node binary');
  assert(process.execArgv.includes('--no-liftoff') && process.execArgv.includes('--no-wasm-lazy-compilation'),
    'Run Node with --no-liftoff --no-wasm-lazy-compilation for optimized V8 code');
  const reps = Number(values.reps), passes = Number(values.passes);
  assert(Number.isInteger(reps) && reps > 0 && reps <= 4096, 'Expected 1..4096 replays');
  assert(Number.isInteger(passes) && passes > 0 && passes <= 1024 && !(passes % 8), 'Pass count must be a multiple of 8 up to 1024');
  const input = fs.readFileSync(values.input);
  const simde = path.resolve(values.simde);
  process.chdir(ROOT);
  const dir = path.join(ROOT, 'build/wasm-bench');
  fs.mkdirSync(dir, { recursive: true });
  const out = fs.mkdtempSync(path.join(dir, 'mac-wine-'));
  console.log(path.relative(ROOT, out));
  const f = fixture(input, undefined, reps);
  const entries = await emit(f);
  const buildInfo = build(out, simde, f, entries, reps);
  const rows = measure(f, require(path.join(out, 'replay.node')), reps, passes);
  const results = summary(rows);
  const report = { model: os.cpus()[0].model, node: process.version, v8: process.versions.v8,
    input: digest(input), body: digest(f.body), replay: digest(f.wasm), index: f.index,
    compiler: digest(fs.readFileSync('web/wasm.fth')), words: entries.map(e => e.words.length * 4), buildInfo,
    passes, reps, items: ITEMS, checks: f.cases.map(({exit, checksum}) => ({exit, checksum})), results, rows };
  fs.writeFileSync(path.join(out, 'result.json'), JSON.stringify(report, null, 2) + '\n');
  console.log(rows.length, 'samples checked. CPU and wall ns per record, median with p10 and p90.');
  console.table(results);
}

if (require.main === module) main().catch(e => { console.error(e); process.exitCode = 1; });
module.exports = { assembly, relocate, summary };
