#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { assemble, cases, memory } = require('./fixture');

process.chdir(path.resolve(__dirname, '../..'));
fs.mkdirSync('build/wasm-bench', { recursive: true });
const out = fs.mkdtempSync('build/wasm-bench/engines-');
const root = path.resolve(out);
const shell = name => path.join(os.homedir(), '.jsvu/bin', name);
const groupCount = option('GROUPS', 3, 1, 12);
const trialCount = option('TRIALS', 7, 1, 32);
const warmupCount = option('WARMUPS', 2, 1, 16);
const batchRounds = option('ROUNDS', 1 << 22, 1 << 16, 1 << 26);
const useForth = process.env.WASM_TIMING_FORTH !== '0';
const seed = memory.readUInt32LE(512);
const tests = cases.map((test, id) => {
  const rounds = test.args[id === 3 ? 3 : 1];
  assert.equal(batchRounds % rounds, 0, 'ROUNDS must be divisible by the kernel trip counts');
  return { ...test, rounds, repetitions: batchRounds / rounds };
});

function option(name, value, min, max) {
  const input = Number(process.env['WASM_TIMING_' + name] ?? value);
  assert.ok(Number.isInteger(input) && input >= min && input <= max, `invalid WASM_TIMING_${name}`);
  return input;
}

function run(command, args, options) {
  return execFileSync(command, args, {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 4 << 20,
    timeout: 180000, ...options,
  });
}

function toolVersion(command, flag = '--version') {
  return run(command, [flag]).trim().split('\n').find(line => line.trim());
}

const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const write = (name, value) => fs.writeFileSync(path.join(out, name), value);
const source = name => fs.readFileSync(path.join(__dirname, name), 'utf8');

function order(count, phase) {
  const ids = Array.from({ length: count }, (_, index) => (index + phase) % count);
  return phase % 2 ? ids.reverse() : ids;
}

function plan(group) {
  return Array.from({ length: warmupCount + trialCount }, (_, pass) => ({
    measure: pass >= warmupCount,
    ids: order(tests.length, group + pass),
  }));
}

function jsDriver(readBinary, plan) {
  return `'use strict';
${readBinary}
const wasm = readBinary(${JSON.stringify(path.join(root, 'kernels.wasm'))});
const initial = readBinary(${JSON.stringify(path.join(root, 'memory.bin'))});
const api = new WebAssembly.Instance(new WebAssembly.Module(wasm)).exports;
const memory = new Uint8Array(api.memory.buffer);
const view = new DataView(api.memory.buffer);
const tests = ${JSON.stringify(tests)};
const plan = ${JSON.stringify(plan)};
const clock = typeof performance === 'object' ? () => performance.now() : () => Date.now();
const seed = ${seed};

function checkMemory(test) {
  if (view.getUint32(512, true) !== test.r0) throw Error(test.name + ' accumulator');
  view.setUint32(512, seed, true);
  if (memory.length !== initial.length) throw Error(test.name + ' memory length');
  for (let byte = 0; byte < initial.length; byte++) {
    if (memory[byte] !== initial[byte]) throw Error(test.name + ' memory at ' + byte);
  }
}

function batch(id, repetitions) {
  const test = tests[id];
  const invoke = api[test.name];
  const args = test.args;
  memory.set(initial);
  const start = clock();
  for (let i = 0; i < repetitions; i++) {
    view.setUint32(512, seed, true);
    if ((invoke(...args) >>> 0) !== test.result) throw Error(test.name + ' return');
  }
  const ns = (clock() - start) * 1e6;
  checkMemory(test);
  return ns;
}

for (let id = 0; id < tests.length; id++) batch(id, 1);
let before = clock(), resolution = Infinity;
for (let i = 0; i < 2048; i++) {
  const now = clock();
  if (now > before) resolution = Math.min(resolution, (now - before) * 1e6);
  before = now;
}
print('CLOCK ' + resolution);
for (const { measure, ids } of plan) {
  for (const id of ids) {
    const repetitions = tests[id].repetitions;
    const ns = batch(id, repetitions);
    if (measure) print('SAMPLE ' + id + ' ' + repetitions + ' ' + ns);
  }
}
print('PASS');
`;
}

function cDriver() {
  const calls = tests.map(({ name, args }, id) =>
    `    case ${id}: return w2c_bench_${name}(instance, ${args.map(n => n + 'u').join(', ')});`).join('\n');
  return `#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "bench.h"

static uint8_t initial[65536];
static const uint32_t seed = ${seed}u;
static const uint32_t results[] = { ${tests.map(t => t.result + 'u').join(', ')} };
static const uint32_t accumulators[] = { ${tests.map(t => t.r0 + 'u').join(', ')} };
static const size_t repetitions[] = { ${tests.map(t => t.repetitions).join(', ')} };

static void check(int condition, const char *message, unsigned id) {
  if (!condition) {
    fprintf(stderr, "%s, case %u\\n", message, id);
    exit(1);
  }
}

static uint32_t invoke(unsigned id, w2c_bench *instance) {
  switch (id) {
${calls}
  }
  abort();
}

static uint64_t batch(unsigned id, size_t count, w2c_bench *instance, uint8_t *data) {
  memcpy(data, initial, sizeof(initial));
  uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  for (size_t i = 0; i < count; ++i) {
    memcpy(data + 512, &seed, sizeof(seed));
    check(invoke(id, instance) == results[id], "return", id);
  }
  uint64_t elapsed = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start;
  check(!memcmp(data + 512, &accumulators[id], sizeof(seed)), "accumulator", id);
  memcpy(data + 512, &seed, sizeof(seed));
  check(!memcmp(data, initial, sizeof(initial)), "memory", id);
  return elapsed;
}

int main(int argc, char **argv) {
  check(fread(initial, 1, sizeof(initial), stdin) == sizeof(initial), "initial memory", 0);
  wasm_rt_init();
  w2c_bench instance;
  wasm2c_bench_instantiate(&instance);
  wasm_rt_memory_t *memory = w2c_bench_memory(&instance);
  check(memory->size == sizeof(initial), "memory size", 0);
  for (unsigned id = 0; id < ${tests.length}; ++id) batch(id, 1, &instance, memory->data);

  uint64_t before = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), resolution = UINT64_MAX;
  for (unsigned i = 0; i < 2048; ++i) {
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    if (now > before && now - before < resolution) resolution = now - before;
    before = now;
  }
  printf("CLOCK %" PRIu64 "\\n", resolution);
  for (int i = 1; i < argc; ++i) {
    unsigned code = (unsigned)strtoul(argv[i], NULL, 10);
    unsigned id = code % ${tests.length};
    size_t count = repetitions[id];
    uint64_t elapsed = batch(id, count, &instance, memory->data);
    if (code >= ${tests.length}) printf("SAMPLE %u %zu %" PRIu64 "\\n", id, count, elapsed);
  }
  wasm2c_bench_free(&instance);
  wasm_rt_free();
  puts("PASS");
  return 0;
}
`;
}

function wasm2c(file) {
  const wabt = process.env.WABT_ROOT || '/opt/homebrew/opt/wabt';
  const tool = path.join(wabt, 'bin/wasm2c');
  const clang = process.env.CLANG || 'clang';
  const version = `WABT ${toolVersion(tool)}, ${toolVersion(clang)}`;
  const generated = path.join(root, 'bench.c');
  run(tool, [file, '-n', 'bench', '-o', generated]);
  write('driver.c', cDriver());
  return [
    ['wasm2c', 'wasm2c guard pages', '-DWASM_RT_MEMCHECK_GUARD_PAGES=1'],
    ['checked', 'wasm2c explicit bounds', '-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1'],
  ].map(([id, label, bounds]) => {
    const binary = path.join(root, id);
    const flags = ['-arch', 'arm64', '-O2', '-ffp-contract=off', bounds];
    run(clang, [...flags, '-I', path.join(wabt, 'include'), generated, path.join(root, 'driver.c'),
      path.join(wabt, 'share/wabt/wasm2c/wasm-rt-impl.c'), '-o', binary]);
    return { id, label, version, flags, clock: 'CLOCK_UPTIME_RAW', kind: 'direct',
      execute: plan => run(binary, plan.flatMap(({ measure, ids }) =>
        ids.map(id => String(id + (measure ? tests.length : 0)))), { input: memory, stdio: ['pipe', 'pipe', 'pipe'] }) };
  });
}

function jscVersion() {
  if (process.env.JSC) return process.env.JSC_VERSION || 'configured JSC shell';
  try {
    const status = JSON.parse(fs.readFileSync(path.join(os.homedir(), '.jsvu/status.json')));
    if (typeof status.javascriptcore === 'string') return `jsvu build ${status.javascriptcore}`;
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  return 'jsvu JSC shell';
}

function shells() {
  const v8 = process.env.D8 || shell('v8');
  const sm = process.env.SM || shell('sm');
  const jsc = process.env.JSC || shell('jsc');
  const qjs = process.env.QJS || 'qjs';
  const rows = [
    ['v8', 'V8 TurboFan', v8, toolVersion(v8), ['--no-liftoff', '--no-wasm-lazy-compilation'],
      'const readBinary = path => new Uint8Array(readbuffer(path));'],
    ['ion', 'SpiderMonkey Ion', sm, toolVersion(sm), ['--wasm-compiler=ion'],
      `const readBinary = path => new Uint8Array(os.file.readFile(path, 'binary'));`],
    ['baseline', 'SpiderMonkey Baseline', sm, toolVersion(sm), ['--wasm-compiler=baseline'],
      `const readBinary = path => new Uint8Array(os.file.readFile(path, 'binary'));`],
    ['jsc', 'JavaScriptCore BBQ/OMG', jsc, jscVersion(),
      ['--useConcurrentJIT=false', '--thresholdForOMGOptimizeAfterWarmUp=1000'],
      `const readBinary = path => new Uint8Array(readFile(path, 'binary'));`],
  ];
  let quickVersion;
  try { quickVersion = toolVersion(qjs, '--help'); }
  catch (error) {
    if (error.status !== 1 || !/^QuickJS version /.test(error.stdout)) throw error;
    quickVersion = error.stdout.split('\n')[0];
  }
  const quickWasm = run(qjs, ['-e', 'print(typeof WebAssembly !== "undefined" && typeof WebAssembly.Module === "function")']).trim();
  assert.match(quickWasm, /^(true|false)$/);
  const unsupported = [];
  if (quickWasm === 'true') {
    rows.push(['qjs', 'QuickJS', qjs, quickVersion, ['--std'], `
function readBinary(path) {
  const file = std.open(path, 'rb');
  file.seek(0, std.SEEK_END);
  const bytes = new Uint8Array(file.tell());
  file.seek(0, std.SEEK_SET);
  if (file.read(bytes.buffer, 0, bytes.length) !== bytes.length) throw Error(path);
  file.close();
  return bytes;
}`]);
  } else {
    unsupported.push({ id: 'qjs', label: 'QuickJS', version: quickVersion,
      reason: 'The installed shell does not expose a WebAssembly.Module constructor.' });
  }
  const engines = rows.map(([id, label, binary, version, flags, readBinary]) => ({
    id, label, version, flags, clock: id === 'qjs' ? 'performance.now or Date.now' : 'performance.now', kind: 'direct',
    execute(plan, group) {
      const script = `${id}-${group + 1}.js`;
      write(script, jsDriver(readBinary, plan));
      return run(binary, [...flags, path.join(root, script)]);
    },
  }));
  return { engines, unsupported };
}

function forth(bytes) {
  const qemu = process.env.QEMU || 'qemu-system-aarch64';
  const compiler = fs.readFileSync('web/wasm.fth', 'latin1');
  const stripComments = text => text.replace(/^\\ .*\n/gm, '').replace(/ {3,}\\ .*$/gm, '');
  const segments = [];
  for (const section of compiler.split(/(?=^\\ --- )/m).map(stripComments)) {
    if (!segments.length || segments.at(-1).length + section.length > 0x10000) segments.push(section);
    else segments[segments.length - 1] += section;
  }
  const compilerFiles = segments.map((segment, index) => {
    const file = `wasm${index}.fth`;
    fs.writeFileSync(path.join(out, file), segment, 'latin1');
    return path.join(out, file);
  });
  const hex = n => '0' + n.toString(16);
  const padding = Buffer.alloc(-bytes.length & 3);
  write('data.bin', Buffer.concat([bytes, padding, memory]));
  run('sh', ['tools/hex.sh', 'vm/arm64.hex', path.join(out, 'bootvm64')]);
  const vm = Buffer.alloc(4096);
  fs.readFileSync(path.join(out, 'bootvm64')).copy(vm);
  write('quiet.fth', 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n');
  const fp = fs.readFileSync('web/js64.fth', 'utf8').match(/^CODE FP-ON .*;/m)[0];
  const setup = `HEX 0 VP !\n4C000000 PHYS CONSTANT DATA\n${fp}\nFP-ON\n${source('bench.fth')}
DATA ${hex(bytes.length)} KB-LOAD
DATA ${hex(bytes.length + padding.length)} + CONSTANT KT-INITIAL
CREATE KT-DATA
${tests.map(({ args, repetitions, result, r0 }) =>
    [...args, ...Array(4 - args.length).fill(0), repetitions, result, r0, 0].map(n => hex(n) + ' ,').join(' ')).join('\n')}
${source('timings-forth.fth')}
KT-CHECK-ALL
KT-CLOCK
`;
  const flags = ['-M', 'virt', '-m', '512', '-cpu', 'host', '-accel', 'hvf'];
  return {
    id: 'forth', label: 'Forth ARM64 standalone', version: toolVersion(qemu),
    compilerSha256: sha256(Buffer.from(compiler, 'latin1')), flags,
    clock: 'CNTVCT_EL0 and CNTFRQ_EL0', kind: 'hvf',
    execute(plan, group) {
      const commands = plan.map(({ measure, ids }) => ids.map(id =>
        `${hex(id)} ${measure ? 'KT-SAMPLE' : 'KT-BATCH DROP'}`).join(' '));
      const script = path.join(out, 'bench.fth');
      fs.writeFileSync(script, setup + commands.join('\n') + '\n." PASS" CR BYE\n');
      const image = path.join(out, 'forth.img');
      const files = 'core boot arm64 lang virt text font console trap tasks stitch64 stitch'.split(' ')
        .flatMap(name => [...name === 'text' ? [path.join(out, 'quiet.fth')] : [], `forth/${name}.fth`]);
      run(process.execPath, ['tools/cross.js', image, ...files, ...compilerFiles, script, 'forth/start.fth']);
      const kernel = path.join(out, `forth-${group + 1}.img`);
      fs.writeFileSync(kernel, Buffer.concat([vm, fs.readFileSync(image)]));
      return run(qemu, [...flags, '-kernel', kernel, '-device',
        `loader,file=${path.join(out, 'data.bin')},addr=0x4C000000,force-raw=on`,
        '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']);
    },
  };
}

function readSamples(log, engine, plan, group) {
  const lines = log.replace(/\r/g, '').split('\n').map(line => line.trim());
  assert.ok(lines.includes('PASS'), `${engine.label} did not pass`);
  const guest = engine.kind === 'hvf';
  const number = guest ? n => parseInt(n, 16) : Number;
  const calibration = lines.filter(line => line.startsWith('CLOCK '));
  assert.equal(calibration.length, 1, `${engine.label} clock`);
  const [delta, hz] = calibration[0].split(/\s+/).slice(1).map(number);
  const nsPerTick = guest ? 1e9 / hz : 1;
  const quantumNs = delta * nsPerTick;
  assert.ok(Number.isFinite(quantumNs) && quantumNs > 0 && quantumNs < 1e8, `${engine.label} resolution`);
  const codeBytes = lines.filter(line => line.startsWith('CODE ')).map(line => line.split(/\s+/).slice(1).map(number)[1]);
  if (guest) assert.ok(codeBytes.length === tests.length && codeBytes.every(bytes => bytes > 0), 'Forth native compilation');
  const records = lines.filter(line => line.startsWith('SAMPLE '));
  const wanted = plan.filter(step => step.measure).flatMap(step => step.ids);
  assert.equal(records.length, wanted.length, `${engine.label} sample count`);
  const samples = records.map((line, i) => {
    const [id, repetitions, ticks] = line.split(/\s+/).slice(1).map(number);
    assert.equal(id, wanted[i], `${engine.label} kernel order`);
    assert.equal(repetitions, tests[id].repetitions, `${engine.label} repetitions`);
    const elapsedNs = ticks * nsPerTick;
    assert.ok(Number.isFinite(elapsedNs) && elapsedNs >= 32 * quantumNs,
      `${engine.label} ${tests[id].name} batch too short for the observed clock delta, increase WASM_TIMING_ROUNDS`);
    return { id, group, trial: Math.floor(i / tests.length), repetitions, elapsedNs, nsPerRound: elapsedNs / batchRounds };
  });
  return { samples, quantumNs, hz: hz ?? null, codeBytes };
}

function percentile(sorted, fraction) {
  const index = fraction * (sorted.length - 1);
  const base = Math.floor(index);
  return sorted[base] + (sorted[Math.ceil(index)] - sorted[base]) * (index - base);
}

function summarize(engine) {
  return tests.map(({ name }, id) => {
    const sorted = engine.sessions.flatMap(session => session.samples).filter(row => row.id === id)
      .map(row => row.nsPerRound).sort((a, b) => a - b);
    const [p10, median, p90] = [0.1, 0.5, 0.9].map(p => percentile(sorted, p));
    return { name, samples: sorted.length, p10, median, p90 };
  });
}

function readPhone(file, wasmSha256) {
  const capture = JSON.parse(fs.readFileSync(file, 'utf8'));
  const batchRounds = 262144;
  assert.equal(capture.wasmSha256, wasmSha256, 'Phone capture Wasm digest');
  assert.equal(capture.compilerSha256, sha256(fs.readFileSync('web/wasm.fth')), 'Phone capture compiler digest');
  assert.equal(capture.benchSha256, sha256(Buffer.from(source('bench.fth'))), 'Phone capture benchmark digest');
  assert.ok(Number.isSafeInteger(capture.hz) && capture.hz > 0, 'Phone capture counter Hz');
  assert.equal(capture.functions.length, tests.length, 'Phone capture compiled kernel count');
  assert.equal(capture.samples.length, tests.length + 2, 'Phone capture kernel and control sample groups');
  const trials = capture.samples[0].length;
  assert.ok(trials > 0, 'Phone capture sample count');
  const codeBytes = capture.functions.map(({ code }) => {
    const length = Buffer.from(code, 'base64').length;
    assert.ok(length > 0 && length % 4 === 0, 'Phone capture compiled kernel bytes');
    return length;
  });
  const samples = tests.flatMap(({ rounds }, id) => {
    assert.equal(capture.samples[id].length, trials, 'Phone capture samples per kernel');
    assert.equal(batchRounds % rounds, 0, 'Phone capture round count for kernel');
    return capture.samples[id].map((ticks, trial) => {
      assert.ok(Number.isSafeInteger(ticks) && ticks > 0, 'Phone capture counter delta');
      const elapsedNs = ticks * 1e9 / capture.hz;
      return { id, trial, repetitions: batchRounds / rounds, elapsedNs, nsPerRound: elapsedNs / batchRounds };
    });
  });
  const phone = { id: 'nexus5x', label: 'Nexus 5X Forth ARM64 standalone', tag: capture.tag,
    version: capture.revision ?? null, compilerSha256: capture.compilerSha256, benchSha256: capture.benchSha256,
    batchRounds, trials, codeBytes, sessions: [{ hz: capture.hz, samples }] };
  return { ...phone, summary: summarize(phone) };
}

function table(engines) {
  const labels = engines.map(e => e.label);
  const header = [`| Kernel | ${labels.join(' | ')} |`, `| --- |${labels.map(() => ' ---: |').join('')}`];
  const rows = tests.map(({ name }, id) => {
    const fields = engines.map(e => {
      const { median, p10, p90 } = e.summary[id];
      return `${median.toFixed(2)} (${p10.toFixed(2)}–${p90.toFixed(2)})`;
    });
    return `| ${name} | ${fields.join(' | ')} |`;
  });
  return [...header, ...rows].join('\n');
}

function report(data) {
  const { host, settings, engines, unsupported, phone } = data;
  const sections = ['# Wasm kernel timings', '',
    `${host.cpu}, ${host.platform} ${host.release}, ${host.arch}. Median nanoseconds per round with p10–p90 in parentheses.`,
    `${settings.groups} fresh processes per engine and ${settings.trials} measured trials per kernel in each process, following ${settings.warmups} warmup batches. Each sample covers ${settings.batchRounds.toLocaleString('en-US')} rounds.`, '',
    '## Direct Apple Silicon', '', table(engines.filter(e => e.kind === 'direct'))];
  const guests = engines.filter(e => e.kind === 'hvf');
  if (guests.length) sections.push('', '## ARM64 Forth OS guest using QEMU HVF', '',
    table(guests), '', 'Guest elapsed time includes standalone Forth invocation, loop watchdog work and host scheduling.');
  if (phone) sections.push('', '## Physical Nexus 5X', '', table([phone]), '',
    `${phone.trials} samples per kernel, each covering ${phone.batchRounds.toLocaleString('en-US')} rounds, using the ${phone.sessions[0].hz.toLocaleString('en-US')} Hz phone counter. The capture matches the current Wasm module, Forth compiler and phone benchmark source digests.`);
  sections.push('', '## Engine configurations', '');
  for (const engine of engines) sections.push(`- ${engine.label}, ${engine.version}, \`${engine.flags.join(' ')}\` and ${engine.clock}.`);
  for (const engine of unsupported) sections.push(`- ${engine.label}, ${engine.version}. Unsupported. ${engine.reason}`);
  sections.push('', `Module SHA-256 \`${data.wasmSha256}\`.`, '', 'Full per-trial readings and timer calibration are in [results.json](results.json).', '');
  return sections.join('\n');
}

function main() {
  assert.ok(process.platform === 'darwin' && process.arch === 'arm64', 'Run on native Apple Silicon');
  process.stderr.write(`Results in ${out}\n`);
  const { file, bytes } = assemble(out);
  const wasmSha256 = sha256(bytes);
  const phone = process.env.WASM_PHONE_CAPTURE ? readPhone(process.env.WASM_PHONE_CAPTURE, wasmSha256) : null;
  write('memory.bin', memory);
  const { engines, unsupported } = shells();
  engines.push(...wasm2c(file));
  if (useForth) engines.push(forth(bytes));
  for (const engine of engines) engine.sessions = [];
  for (let group = 0; group < groupCount; group++) {
    const rounds = plan(group);
    for (const index of order(engines.length, group)) {
      const engine = engines[index];
      process.stderr.write(`${engine.label}, process ${group + 1}/${groupCount}\n`);
      const log = engine.execute(rounds, group);
      write(`${engine.id}-${group + 1}.log`, log);
      const session = readSamples(log, engine, rounds, group);
      if (phone && engine.kind === 'hvf') assert.deepEqual(session.codeBytes, phone.codeBytes, 'Phone and guest code lengths');
      engine.sessions.push(session);
    }
  }
  const data = {
    host: { cpu: os.cpus()[0].model, platform: process.platform, release: os.release(), arch: process.arch },
    settings: { groups: groupCount, trials: trialCount, warmups: warmupCount, batchRounds },
    wasmSha256, memorySha256: sha256(memory), tests,
    engines: engines.map(({ execute, ...remaining }) => ({ ...remaining, summary: summarize(remaining) })), unsupported, phone,
  };
  write('results.json', JSON.stringify(data, null, 2) + '\n');
  write('results.md', report(data));
  process.stdout.write(report(data));
}

main();
