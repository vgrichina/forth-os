#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { parseArgs } = require('node:util');
const { repo, engineInfo, hostInfo, git, integer, runNative } = require('../js-bench/engines');
const { median } = require('../js-bench/report');
const { fixture, PC, BUDGET, MEMORY_BYTES, ITEMS, NAMES, digest } = require('./phone-wine-uop-fixture');

// Pack only populated regions. The same self-contained script can run in
// the Forth browser, d8 and jsc, without any loader functions from Node.
function pack(bytes) {
  const chunks = [];
  for (let at = 0; at < bytes.length; at += 2048) {
    const b = bytes.subarray(at, at + 2048);
    if (b.some(x => x)) chunks.push([at, b.toString('hex')]);
  }
  return { size: bytes.length, chunks };
}

function replay(arm, input) {
  function nibble(x) { return x < 58 ? x - 48 : x - 87; }
  function unpack(bytes) {
    const data = new Uint8Array(bytes.size);
    for (let i = 0; i < bytes.chunks.length; i++) {
      const at = bytes.chunks[i][0], s = bytes.chunks[i][1];
      for (let j = 0; j < s.length; j += 2) {
        data[at + (j >> 1)] = (nibble(s.charCodeAt(j)) << 4) | nibble(s.charCodeAt(j + 1));
      }
    }
    return data;
  }
  const mod = new arm.Module(unpack(input.wasm));
  const e = new arm.Instance(mod, {}).exports;
  const bytes = new Uint8Array(e.m.buffer), words = new Int32Array(e.m.buffer);
  const cases = input.cases, reps = input.reps, pc = input.pc, budget = input.budget;
  const memory = [unpack(cases[0].memory), unpack(cases[1].memory)];
  const times = [[], []], hashes = [];
  for (let i = 0; i < input.samples + input.warmup; i++) {
    for (let k = 0; k < 2; k++) {
      const n = k ^ (i & 1), expected = cases[n].exit;
      bytes.set(memory[n]);
      let diff = 0;
      const start = performance.now();
      for (let j = 0; j < reps; j++) diff |= e.a(pc, budget) ^ expected;
      const elapsed = performance.now() - start;
      if (diff) throw Error('Wrong EXIT in replay ' + n);
      let sum = 0;
      for (let j = 0; j < words.length; j++) sum = Math.imul(sum, 31) ^ words[j];
      hashes[n] = sum >>> 0;
      if (hashes[n] !== cases[n].checksum) throw Error('Bad memory in replay ' + n + ' at pass ' + i + ': ' + hashes[n]);
      if (i >= input.warmup) times[n].push(elapsed);
    }
  }
  const line = 'WINEBENCH ' + JSON.stringify({ reps, hashes, times });
  if (typeof print === 'function') print(line);
  return line;
}

function makeScript(source, index, { reps, warmup, samples }) {
  const f = fixture(source, index, reps);
  const input = { reps, warmup, samples, pc: PC, budget: BUDGET, wasm: pack(f.wasm),
    cases: f.cases.map(c => ({ ...c, memory: pack(c.memory) })) };
  const script = '(' + replay + ')(WebAssembly, ' + JSON.stringify(input) + ');\n';
  const metadata = { index: f.index, bodyBytes: f.body.length, bodySha256: digest(f.body),
    moduleSha256: digest(f.wasm), memoryBytes: MEMORY_BYTES, items: ITEMS,
    cases: f.cases.map((c, i) => ({ name: NAMES[i], exit: c.exit, checksum: c.checksum })) };
  return { script, metadata };
}

function parseReplay(output, engine, metadata, options) {
  const lines = [...output.matchAll(/WINEBENCH (\{[^\r\n]+\})/g)];
  assert.equal(lines.length, 1, engine + ' expected one replay report');
  const result = JSON.parse(lines[0][1]);
  assert.equal(result.reps, options.reps);
  assert.deepEqual(result.hashes, metadata.cases.map(c => c.checksum), engine + ' memory checksums');
  assert.equal(result.times.length, metadata.cases.length);
  result.ns = result.times.map(row => {
    assert.equal(row.length, options.samples);
    assert(row.every(t => Number.isFinite(t) && t > 0), engine + ' invalid elapsed time');
    return median(row) * 1e6 / (ITEMS * options.reps);
  });
  if (engine === 'mac' || engine === 'phone') {
    const counts = output.match(/^WB ([0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+)\b/m);
    assert(counts, engine + ' missing Forth Wasm counters');
    const [runs, chains, hosts, errors] = counts.slice(1).map(x => parseInt(x, 16));
    const calls = (options.warmup + options.samples) * options.reps * metadata.cases.length;
    // Each export enters the indirect wrapper and the pinned function.
    assert.equal(runs, 2 * calls, engine + ' compiled function count');
    assert(chains >= calls - 1 && chains <= calls, engine + ' indirect chain count');
    assert.equal(hosts, 0, engine + ' unexpected imports');
    assert.equal(errors, 0, engine + ' page errors');
    result.counters = { runs, chains, hosts, errors };
  }
  return result;
}

function summary(results, metadata) {
  const rows = [['ns/record', ...metadata.cases.map(c => c.name)].join('\t')];
  for (const id of new Set(results.map(r => r.engine))) {
    const rounds = results.filter(r => r.engine === id);
    const times = metadata.cases.map((_, k) => {
      const values = rounds.map(r => r.ns[k]);
      return median(values).toFixed(2) + ' [' + Math.min(...values).toFixed(2) +
        '–' + Math.max(...values).toFixed(2) + ']';
    });
    rows.push([id, ...times].join('\t'));
  }
  return rows.join('\n');
}

function main() {
  const { values } = parseArgs({ options: {
    input: { type: 'string' }, 'function-index': { type: 'string' },
    engines: { type: 'string', default: 'mac,v8,jsc' },
    rounds: { type: 'string', default: '3' },
    samples: { type: 'string', default: '7' },
    reps: { type: 'string', default: '512' },
    warmup: { type: 'string', default: '3' },
    phone: { type: 'string' }, 'phone-build': { type: 'string' },
  } });
  assert(values.input, 'Supply --input path/to/wine.wasm containing the pinned $uop_fast body');
  const selected = values.engines.split(',');
  assert(selected.length === new Set(selected).size && selected.every(id => ['mac', 'v8', 'jsc', 'sm', 'phone'].includes(id)),
    '--engines expects a comma-separated selection from mac,v8,jsc,sm,phone');
  assert(!selected.includes('phone') || values.phone, 'Use --phone LOCK for a reserved handset');
  const options = { rounds: integer(values.rounds, 'rounds', 1, 9), reps: integer(values.reps, 'reps', 1, 2048),
    warmup: integer(values.warmup, 'warmup', 1, 9), samples: integer(values.samples, 'samples', 3, 31) };
  const bytes = fs.readFileSync(values.input);
  const index = values['function-index'] === undefined ? undefined :
    integer(values['function-index'], 'function-index', 0, 0x7fffffff);
  const { script, metadata } = makeScript(bytes, index, options);
  const revision = git('rev-parse', '--short', 'HEAD');
  const engines = engineInfo(selected.filter(id => id !== 'phone'), revision, 'Wasm');
  const root = path.join(repo, 'build/wasm-bench');
  fs.mkdirSync(root, { recursive: true });
  const dir = fs.mkdtempSync(path.join(root, 'browser-uop-'));
  const file = path.join(dir, 'script.js');
  fs.writeFileSync(file, script);
  const host = hostInfo();
  const source = { revision, inputSha256: digest(bytes), scriptSha256: digest(script),
    trackedChanges: git('diff', '--name-only', 'HEAD', '--', 'web', 'forth', 'mac', 'tools/js-bench',
      'tools/wasm-bench', 'test/pageinside.js').split('\n').filter(Boolean) };
  const results = [];
  const report = { host, source, metadata, options, engines, results };
  console.log('Host', host.cpu, host.release, host.arch);
  console.log('Results', path.relative(repo, dir));
  let measure;
  if (selected.includes('phone')) {
    engines.phone = { label: 'Forth Wasm', mode: 'physical device', version: values['phone-build'] || 'unspecified' };
    measure = require('../js-bench/phone-page')(values.phone, dir, file);
  }
  for (const id of selected) console.log(id, engines[id].version, engines[id].mode);
  for (let round = 0; round < options.rounds; round++) {
    const start = round % selected.length;
    for (const engine of selected.slice(start).concat(selected.slice(0, start))) {
      const log = path.join(dir, (round + 1) + '-' + engine + '.log');
      let output;
      if (engine === 'phone') {
        output = measure('HEX ." WB " S" HEX WB-RUNS @ U. WB-CHAINS @ U. WB-HOSTS @ U. ERRS @ U." PHONE-JS-BOX @ S" GIVE" PHONE-JS-WEB');
        fs.writeFileSync(log, output);
      } else {
        const args = engine === 'mac' ? [require.resolve('../../test/pageinside'), '--mac', '--wasm-replay', file] : [file];
        output = runNative(engines[engine], args, log);
      }
      const row = parseReplay(output, engine, metadata, options);
      results.push({ round: round + 1, engine, ...row });
      fs.writeFileSync(path.join(dir, 'results.json'), JSON.stringify(report, null, 2) + '\n');
      console.log('Round', round + 1, engine, 'checked', row.ns.map(n => n.toFixed(2)).join(' '));
    }
  }
  console.log('Median of round medians [range of round medians]');
  console.log(summary(results, metadata));
}

module.exports = { makeScript, parseReplay, summary };
if (require.main === module) {
  try { main(); }
  catch (error) { console.error(error.message); process.exitCode = 1; }
}
