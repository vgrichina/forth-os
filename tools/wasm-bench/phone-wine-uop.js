#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const { execFileSync, spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { parseArgs } = require('node:util');
const { fixture, digest, ITEMS, PC, BUDGET, MEMORY_BYTES, NAMES } = require('./phone-wine-uop-fixture');

const ROOT = path.resolve(__dirname, '../..');
const ENTRY_NAMES = ['_pw_word_dispatch', '_pw_packed_dispatch'];
const BACKENDS = ['Forth base', 'Forth memory fusions', 'wasm2c explicit bounds'];
const TARGET = ['-target', 'arm64-apple-macos11', '-march=armv8-a'];
const INSTANCE_BYTES = 0x8000;
const MASK = 0x16;
const ARTIFACTS = ['compiler.fth', 'program.fth', 'payload.bin'];
const hex = n => '0' + n.toString(16).toUpperCase();
const source = file => path.join(__dirname, file);
const read = file => fs.readFileSync(file, 'utf8');
const writeJson = (file, value) => fs.writeFileSync(file, JSON.stringify(value, null, 2) + '\n');

function run(command, args, options = {}) {
  try {
    return execFileSync(command, args, {
      cwd: ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'],
      timeout: 30000, maxBuffer: 16 << 20, ...options,
    });
  } catch (error) {
    if (error.stderr?.length) process.stderr.write(error.stderr);
    throw error;
  }
}

function bounded(value, min, max, label) {
  assert(value !== '' && Number.isSafeInteger(Number(value)) && Number(value) >= min && Number(value) <= max,
    `${label} must be an integer from ${min} to ${max}`);
  return Number(value);
}

function linkedImage(file, out) {
  const bytes = fs.readFileSync(file);
  const commands = run('otool', ['-l', file]);
  assert.doesNotMatch(commands, /cmd LC_(?:LOAD_|REEXPORT_|DYLD)/, 'Dynamic dependency in native image');
  assert.equal(run('nm', ['-u', file]).trim(), '', 'Native image imports');
  const sections = [...commands.matchAll(/sectname (\S+)\s+segname (\S+)\s+addr (0x[\da-f]+)\s+size (0x[\da-f]+)\s+offset (\d+)\s+align [^\n]+\s+reloff (\d+)\s+nreloc (\d+)/gi)]
    .map(([, name, segment, address, size, offset, reloff, relocs]) => {
      assert(['__text', '__const', '__data'].includes(name), `Unexpected native section ${segment},${name}`);
      assert(Number(reloff) === 0 && Number(relocs) === 0, `Relocations in ${name}`);
      return { name, address: Number(address), size: Number(size), offset: Number(offset) };
    }).sort((a, b) => a.address - b.address);
  assert.equal(sections.length, [...commands.matchAll(/^\s*sectname /gm)].length, 'Incomplete native section list');
  const code = sections.find(section => section.name === '__text');
  assert(code && sections.some(section => section.name === '__data'), 'Missing code or data');
  const base = Math.floor(sections[0].address / 4096) * 4096;
  const end = sections.at(-1).address + sections.at(-1).size;
  const length = end - base;
  // The entry thunks use a signed ARM branch displacement.
  assert(length > 0 && length < 0x7fff000 && length % 4 === 0, 'Native image cannot reach its entry thunks');
  const image = Buffer.alloc(length);
  let previousEnd = base;
  for (const { address, size, offset } of sections) {
    assert(size > 0 && offset + size <= bytes.length && address >= previousEnd, 'Invalid native section extent');
    bytes.copy(image, address - base, offset, offset + size);
    previousEnd = address + size;
  }
  const symbols = new Map([...run('nm', ['-n', file]).matchAll(/^([\da-f]+) T (\S+)$/gmi)]
    .map(([, address, name]) => [name, parseInt(address, 16)]));
  const entries = ENTRY_NAMES.map(name => {
    const addr = symbols.get(name);
    assert(addr >= code.address && addr < code.address + code.size && addr % 4 === 0, `Bad entry ${name}`);
    return addr - base;
  });
  const listing = run('otool', ['-tv', file]);
  assert.doesNotMatch(listing, /\b(?:[wx](?:25|27)|svc|hvc|smc|brk)\b/i, 'Unexpected native register or instruction');
  fs.writeFileSync(out('native.dis'), listing);
  return { image, entries, sections: sections.map(({ name, address, size }) => ({ name, offset: address - base, size })) };
}

function compile(out, simde) {
  assert(fs.existsSync(path.join(simde, 'simde/arm/neon.h')), 'Point --simde at the SIMDe source directory');
  const wabt = path.resolve(process.env.WABT_ROOT || '/opt/homebrew/opt/wabt');
  const wasm2c = path.join(wabt, 'bin/wasm2c');
  const clang = process.env.CLANG || 'clang';
  const linker = process.env.LD_CLASSIC || run('xcrun', ['--find', 'ld-classic']).trim();
  run(wasm2c, [out('replay.wasm'), '-n', 'bench', '-o', out('bench.c')]);
  const flags = [...TARGET, '-std=c99', '-ffreestanding', '-O2', '-ffp-contract=off',
    '-fno-stack-protector', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
    ...[25, 26, 27, 28].map(register => `-ffixed-x${register}`), '-DNDEBUG',
    '-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1', '-DWASM_RT_USE_MMAP=0',
    `-DWU_MEMORY_BYTES=${MEMORY_BYTES}`, `-DWU_INSTANCE_BYTES=${INSTANCE_BYTES}`];
  run(clang, [...flags, '-I', path.join(wabt, 'include'), '-I', simde, '-I', out('.'),
    '-c', source('phone-wine-uop.c'), '-o', out('replay.o')]);
  run(clang, [...TARGET, '-c', source('phone-wasm2c.s'), '-o', out('entry.o')]);
  for (const [name, defines] of [['sqrt.o', []], ['chain.o', ['-DWU_CHAIN']]]) {
    run(clang, [...TARGET, '-x', 'assembler-with-cpp', ...defines, '-c', source('phone-wine-uop.s'), '-o', out(name)]);
  }
  const native = out('replay-arm64');
  run(linker, ['-arch', 'arm64', '-static', '-platform_version', 'macos', '11.0', '11.0', '-dead_strip',
    '-e', ENTRY_NAMES[0], '-u', ENTRY_NAMES[1], '-o', native, out('entry.o'), out('replay.o'), out('sqrt.o')]);
  const chain = [...run('otool', ['-t', out('chain.o')]).matchAll(/^[\da-f]{16} ((?:[\da-f]{8} +)*[\da-f]{8}) *$/gmi)]
    .flatMap(([, row]) => row.trim().split(/ +/));
  assert(chain.length && chain.every(word => /^[\da-f]{8}$/i.test(word)), 'Missing native chain adapter');
  const simdeHeader = read(path.join(simde, 'simde/simde-common.h'));
  const simdeVersion = ['MAJOR', 'MINOR', 'MICRO'].map(part =>
    new RegExp(`^#define SIMDE_VERSION_${part} (\\d+)`, 'm').exec(simdeHeader)?.[1] ?? '?').join('.');
  return { ...linkedImage(native, out), chain, flags, simdeVersion,
    wabt: run(wasm2c, ['--version']).trim(), clang: run(clang, ['--version']).split('\n')[0] };
}

function prepare(options, out) {
  assert(options.input && options.compiler && options.simde, 'prepare requires --input, --compiler and --simde');
  const reps = bounded(options.reps ?? '64', 1, 4096, '--reps');
  const mask = bounded(options.mask ?? String(MASK), 1, MASK, '--mask');
  assert((mask & ~MASK) === 0, 'Mask must select memory fusion bits 0x02, 0x04 or 0x10');
  const index = options['function-index'] === undefined ? undefined
    : bounded(options['function-index'], 0, 0xffffffff, '--function-index');
  const input = fs.readFileSync(options.input);
  const compiler = fs.readFileSync(options.compiler);
  assert.match(compiler.toString('latin1'), /^VARIABLE WF-MEMORY-FUSIONS /m, 'Supply a compiler with WF-MEMORY-FUSIONS');
  const replay = fixture(input, index, reps);
  fs.mkdirSync(out('.'), { recursive: true });
  fs.writeFileSync(out('replay.wasm'), replay.wasm);
  const built = compile(out, path.resolve(options.simde));
  const offsets = {};
  const spans = { body: replay.body, flags: replay.flags, globals: replay.globals, wide: replay.wide,
    int: replay.cases[0].memory, fp: replay.cases[1].memory, native: built.image };
  let size = 0;
  const parts = [];
  for (const [name, bytes] of Object.entries(spans)) {
    offsets[name] = size;
    const padding = Buffer.alloc(-bytes.length & 7);
    parts.push(bytes, padding);
    size += bytes.length + padding.length;
  }
  const payload = Buffer.concat(parts);
  const constants = { REPS: reps, MASK: mask, GCOUNT: replay.count, SIZE: size, LENGTH: replay.body.length,
    'NATIVE#': built.image.length, 'MEMORY#': MEMORY_BYTES, 'INSTANCE#': INSTANCE_BYTES, PC, BUDGET,
    'SETUP-ENTRY': built.entries[0], 'CALL-ENTRY': built.entries[1] };
  for (const [name, offset] of Object.entries(offsets)) constants[`OFF-${name.toUpperCase()}`] = offset;
  const expected = replay.cases.map(({ exit, checksum }) => `${hex(exit)} , ${hex(checksum)} ,`).join(' ');
  const lines = [];
  for (let i = 0; i < built.chain.length; i += 8) lines.push(built.chain.slice(i, i + 8).join(' '));
  const code = lines.join('\n  ');
  const program = `HEX NATIVE-ON\n${Object.entries(constants).map(([name, n]) => `${hex(n)} CONSTANT WU-${name}`).join('\n')}
CREATE WU-EXPECT ${expected}
CODE WU-INVOKE\n  ${code} ;
${read(source('phone-wine-uop.fth'))}`;
  const files = [compiler, Buffer.from(program), payload];
  ARTIFACTS.forEach((name, i) => fs.writeFileSync(out(name), files[i]));
  const meta = { format: 1, reps, mask, items: ITEMS, functionIndex: replay.index, inputSha256: digest(input),
    bodySha256: digest(replay.body), moduleSha256: digest(replay.wasm), compilerSha256: digest(compiler),
    imageSha256: digest(built.image), wasm2c: built.wabt, clang: built.clang, simde: built.simdeVersion,
    flags: built.flags, sections: built.sections, entries: built.entries,
    bytes: payload.length, artifacts: Object.fromEntries(ARTIFACTS.map((name, i) => [name, digest(files[i])])),
    ex: replay.cases.map(item => item.exit), result: replay.cases.map(item => item.checksum) };
  writeJson(out('manifest.json'), meta);
  console.log(`Prepared Wine function ${replay.index}. Payload and verified source inputs are in ${out('.')}`);
  return { meta, files };
}

function load(out) {
  const meta = JSON.parse(read(out('manifest.json')));
  assert.equal(meta.format, 1, 'Unknown artifact format');
  const files = ARTIFACTS.map(name => {
    const bytes = fs.readFileSync(out(name));
    assert.equal(digest(bytes), meta.artifacts[name], `${name} differs from the prepared artifact`);
    return bytes;
  });
  return { meta, files };
}

function summarize(log, meta, passes) {
  const rows = [...log.matchAll(/^WU-TIME ((?:[0-9A-F]+ +){6}[0-9A-F]+) *$/gmi)]
    .map(([, row]) => row.trim().split(/ +/).map(value => parseInt(value, 16)));
  assert.equal(rows.length, (log.match(/^WU-TIME /gm) || []).length, 'Unreadable timed row');
  assert(rows.length && rows.length % 12 === 0, 'Expected complete forward and reverse passes');
  if (passes !== undefined) assert.equal(rows.length, passes * 6, 'Incomplete capture');
  const groups = Array.from({ length: 6 }, () => []);
  const frequencies = new Set();
  for (const [i, [mix, impl, reps, ticks, hz, result, checksum]] of rows.entries()) {
    const slot = Math.floor(i / 6) % 2 ? 5 - i % 6 : i % 6;
    assert.equal(mix, Math.floor(slot / 3), 'Workload order');
    assert.equal(impl, slot % 3, 'Implementation order');
    assert.equal(reps, meta.reps, 'Repetitions');
    assert.equal(result, meta.ex[mix], 'Exit PC');
    assert.equal(checksum, meta.result[mix], 'Linear memory checksum');
    assert(ticks > 0 && hz > 0, 'Invalid timer reading');
    frequencies.add(hz);
    groups[slot].push(ticks * 1e9 / (hz * (meta.items ?? ITEMS) * reps));
  }
  assert.equal(frequencies.size, 1, 'Timer frequency changed');
  const [hz] = frequencies;
  const describe = samples => {
    samples.sort((a, b) => a - b);
    const percentile = p => {
      const i = p * (samples.length - 1), lo = Math.floor(i);
      return (samples[lo] + (samples[Math.ceil(i)] - samples[lo]) * (i - lo)).toFixed(2);
    };
    return `${percentile(0.5)} (${percentile(0.1)}–${percentile(0.9)})`;
  };
  return [`${rows.length / 6} balanced passes, ${hz.toLocaleString('en-US')} Hz timer, ${meta.reps} replays per sample. Median ns per µop record (p10–p90).`,
    '', '| Workload | ' + BACKENDS.join(' | ') + ' |', '| --- | ---: | ---: | ---: |',
    ...NAMES.map((name, i) => `| ${name} | ${groups.slice(i * 3, i * 3 + 3).map(describe).join(' | ')} |`), ''].join('\n');
}

const sandbox = '2D000000 BROWSER-INSIDE DUP WASM-BOX ! WASM-NEED';
const prompt = 'S" HEX : WASM-PROMPT BEGIN S0 SP! 200000 DUP 100000 HEAR [\'] EVALUATE CATCH 2F00000 ! AGAIN ; WASM-PROMPT" WASM-SEND';
const pass = i => `S" ${i % 2} WU-PASS" WASM>`;
const passes = count => Array.from({ length: count }, (_, i) => pass(i));
const loadPayload = 'S" 3000004 3000000 @ WU-LOAD WU-VERIFY" WASM>';

function verifySetup(log, meta) {
  assert.match(log, /^WU-VERIFIED\s*$/m, 'Missing bounds-trap precheck');
  const sizes = [...log.matchAll(/^WU-BUILT ([0-9A-F]+) ([0-9A-F]+) *$/gmi)]
    .map(([, mask, size]) => ({ mask: parseInt(mask, 16), size: parseInt(size, 16) }));
  assert.deepEqual(sizes.map(({ mask }) => mask), [0, meta.mask], 'Wrong compiled modes');
  assert(sizes.every(({ size }) => size > 0), 'Missing compiled body');
}

async function runEmulator(out, args) {
  const child = spawn(process.env.QEMU || 'qemu-system-aarch64', args,
    { cwd: out('.'), stdio: ['ignore', 'pipe', 'pipe'] });
  let output = '';
  const append = bytes => {
    output += bytes;
    if (/CPU fault|[?] line [^\r\n]+/.test(output)) child.kill();
  };
  child.stdout.on('data', append);
  child.stderr.on('data', append);
  const timeout = setTimeout(() => child.kill(), 180000);
  let status;
  try {
    status = await new Promise((resolve, reject) => {
      child.once('error', reject);
      child.once('close', resolve);
    });
  } finally {
    clearTimeout(timeout);
    output = output.replace(/\r/g, '');
    fs.writeFileSync(out('emulator.log'), output);
  }
  assert.equal(status, 0, `Emulator did not exit cleanly. See ${out('emulator.log')}`);
  return output;
}

async function bootEmulator(out, bundle, count, tcg) {
  const parts = bundle.files.map(bytes => Buffer.concat([bytes, Buffer.alloc(-bytes.length & 3)]));
  const location = i => `DATA ${hex(parts.slice(0, i).reduce((sum, bytes) => sum + bytes.length, 0))} + ${hex(bundle.files[i].length)}`;
  const program = `HEX 0 VP !\n4C000000 PHYS CONSTANT DATA
: RESOLVE ; : FETCH ;
${read(path.join(ROOT, 'phone/wasm.fth'))}
${sandbox}
${prompt}
${location(0)} WASM>
${location(1)} WASM>
${location(2)} 3000004 WASM-COPY
${loadPayload}
${passes(2).join('\n')}
." WU-TIMED" CR
${passes(count).join('\n')}
: WU-STOP WASM-CLOSE WASM-BOX @ 0= WASM-NEED ;
WU-STOP
." WU-EMULATOR-PASS" CR BYE
`;
  fs.writeFileSync(out('emulator.bin'), Buffer.concat(parts));
  fs.writeFileSync(out('emulator.fth'), program);
  run('sh', ['tools/hex.sh', 'vm/arm64.hex', out('bootvm64')]);
  const vm = Buffer.alloc(4096);
  fs.readFileSync(out('bootvm64')).copy(vm);
  const boot = 'core boot arm64 lang virt console trap tasks room stitch64 stitch inside'
    .split(' ').map(name => `forth/${name}.fth`);
  run(process.execPath, ['tools/cross.js', out('boot.img'), ...boot, out('emulator.fth'), 'forth/start.fth']);
  fs.writeFileSync(out('emulator.img'), Buffer.concat([vm, fs.readFileSync(out('boot.img'))]));
  const cpu = tcg ? ['-cpu', 'cortex-a53', '-accel', 'tcg', '-icount', 'shift=0,align=off,sleep=off']
    : ['-cpu', 'host', '-accel', 'hvf'];
  const args = ['-M', 'virt', '-m', '512', ...cpu, '-kernel', 'emulator.img',
    '-device', 'loader,file=emulator.bin,addr=0x4C000000,force-raw=on',
    '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'];
  const text = await runEmulator(out, args);
  assert.match(text, /^WU-EMULATOR-PASS$/m);
  verifySetup(text, bundle.meta);
  const [warm, timed, rest] = text.split(/^WU-TIMED\n/m);
  assert(timed && rest === undefined, 'Missing timing boundary');
  summarize(warm, bundle.meta, 2);
  const summary = `QEMU ${tcg ? 'Cortex-A53 TCG instruction-clock model' : 'ARM64 HVF'} in an isolated EL0 box.\n\n${summarize(timed, bundle.meta, count)}`;
  fs.writeFileSync(out('emulator.md'), summary);
  process.stdout.write(summary);
}

function onPhone(out, bundle, lock, count) {
  assert(lock && require('../port').holder() === lock, 'Reserve the phone with tools/phone.js lock before using --lock');
  const dir = fs.mkdtempSync(out('phone-'));
  const save = (name, value) => fs.writeFileSync(path.join(dir, name), value);
  const command = (script, ...args) => run(process.execPath, [`tools/${script}.js`, ...args],
    { timeout: 180000, encoding: 'latin1', stdio: ['ignore', 'pipe', 'inherit'] }).replace(/\r/g, '');
  const phone = (...lines) => command('phone', 'run', lock, '-t', '30', ...lines);
  if (/\n(?:-1|FFFFFFFF)  ok/.test(phone('HEX S" WASM-BOX" FIND 0= .'))) phone('phone/wasm.fth');
  assert.match(phone('HEX WASM-BOX @ .'), /\n0  ok/, 'An existing Wasm box is in use');
  const tag = bundle.meta.artifacts['payload.bin'].slice(0, 5);
  const remote = [`/web/w${tag}c.fth`, `/web/w${tag}p.fth`, `/web/w${tag}b.bin`];
  ARTIFACTS.forEach((name, i) => save(name, bundle.files[i]));
  writeJson(path.join(dir, 'manifest.json'), { ...bundle.meta, passes: count });
  for (const name of ARTIFACTS) assert(!path.join(dir, name).includes('='), 'Output path contains a transfer delimiter');
  command('send', '-n', lock, ...ARTIFACTS.map((name, i) => `${path.join(dir, name)}=${remote[i]}`));
  console.log(`Phone capture in ${dir}`);
  try {
    const verified = phone(`HEX ${sandbox}`, prompt, `S" ${remote[0]}" WASM-FILE`, `S" ${remote[1]}" WASM-FILE`,
      `S" ${remote[2]}" 3000004 WASM-COPY`, loadPayload);
    verifySetup(verified, bundle.meta);
    const warm = phone(...passes(2));
    save('warmup.log', verified + warm);
    summarize(warm, bundle.meta, 2);
    const timed = phone(...passes(count));
    save('results.log', verified + timed);
    const summary = summarize(timed, bundle.meta, count);
    save('results.md', summary);
    process.stdout.write(summary);
  } finally {
    assert.match(phone('HEX WASM-CLOSE WASM-BOX @ .'), /\n0  ok/, 'Could not close the benchmark box');
  }
}

async function main() {
  const [mode, ...args] = process.argv.slice(2);
  const strings = ['out', 'input', 'compiler', 'simde', 'function-index', 'reps', 'mask', 'passes', 'manifest', 'log', 'lock'];
  const { values: options } = parseArgs({ args, options: { ...Object.fromEntries(strings.map(key => [key, { type: 'string' }])),
    tcg: { type: 'boolean' }, help: { type: 'boolean' } } });
  if (!mode || mode === '--help' || options.help) {
    console.log(`Usage: node tools/wasm-bench/phone-wine-uop.js MODE OPTIONS
  prepare --input WASM --compiler FORTH --simde DIR --out DIR [--function-index INDEX] [--reps N] [--mask 0x16]
  emulate --out DIR [--passes N] [--tcg]
  report --manifest JSON --log FILE
  phone --out DIR --lock NAME [--passes N]`);
    return;
  }
  if (mode === 'report') {
    assert(options.manifest && options.log, 'report requires --manifest and --log');
    const meta = JSON.parse(read(options.manifest));
    process.stdout.write(summarize(read(options.log).replace(/\r/g, '').split(/^WU-TIMED\n/m).at(-1), meta, meta.passes ?? meta.pairs));
    return;
  }
  assert(options.out, `${mode} requires --out`);
  const output = path.resolve(options.out);
  const out = name => path.join(output, name);
  if (mode === 'prepare') prepare(options, out);
  else if (mode === 'emulate' || mode === 'phone') {
    const count = bounded(options.passes ?? (mode === 'phone' ? '32' : '4'), 2, 64, '--passes');
    assert(count % 2 === 0, '--passes must be even');
    const bundle = load(out);
    if (mode === 'emulate') await bootEmulator(out, bundle, count, options.tcg);
    else onPhone(out, bundle, options.lock, count);
  } else throw new Error(`Unknown mode ${mode}`);
}

if (require.main === module) {
  main().catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = { summarize };
