#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { assemble, cases, memory } = require('./fixture');

process.chdir(path.resolve(__dirname, '../..'));
const work = 'build/phone-wasm2c';
const output = name => path.join(work, name);
const read = name => fs.readFileSync(name, 'utf8');
const source = name => path.join(__dirname, name);
const write = (name, value) => fs.writeFileSync(output(name), value);
const hex = x => '0' + x.toString(16).toUpperCase();
const hash = b => createHash('sha256').update(b).digest('hex');
const batchRounds = 262144;

function run(command, args, options) {
  return execFileSync(command, args, {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 30000, maxBuffer: 4 << 20, ...options,
  });
}

function image(file) {
  const binary = fs.readFileSync(file);
  const commands = run('otool', ['-l', file]);
  assert.doesNotMatch(commands, /cmd LC_(?:LOAD_|REEXPORT_|DYLD)/);
  assert.equal(run('nm', ['-u', file]).trim(), '', 'native imports');
  const sections = [...commands.matchAll(/sectname (\S+)\s+segname (\S+)\s+addr (0x[\da-f]+)\s+size (0x[\da-f]+)\s+offset (\d+)\s+align [^\n]+\s+reloff (\d+)\s+nreloc (\d+)/gi)]
    .map(([, name, segment, address, size, offset, reloff, relocs]) => {
      assert.ok(['__text', '__const', '__data'].includes(name), `unexpected linked section ${segment},${name}`);
      assert.equal(Number(relocs), 0, `relocations in ${name}`);
      assert.equal(Number(reloff), 0, `relocation offset for ${name}`);
      return { name, address: Number(address), size: Number(size), offset: Number(offset) };
    });
  assert.ok(sections.some(s => s.name === '__text') && sections.some(s => s.name === '__data'));
  assert.equal(sections.length, [...commands.matchAll(/^\s*sectname /gm)].length, 'linked section count');
  const base = Math.floor(Math.min(...sections.map(s => s.address)) / 4096) * 4096;
  const length = Math.max(...sections.map(s => s.address + s.size)) - base;
  assert.ok(length > 0 && length <= 0x10000 && length % 4 === 0, 'embedded image extent');
  const blob = Buffer.alloc(length);
  for (const { address, size, offset } of sections) {
    assert.ok(size > 0 && offset + size <= binary.length);
    binary.copy(blob, address - base, offset, offset + size);
  }
  const symbols = new Map([...run('nm', ['-n', file]).matchAll(/^([\da-f]+) T (\S+)$/gmi)]
    .map(([, address, name]) => [name, parseInt(address, 16)]));
  const code = sections.find(s => s.name === '__text');
  const entries = cases.map(({ name }) => {
    const address = symbols.get('_pw_' + name);
    assert.ok(address >= code.address && address < code.address + code.size && address % 4 === 0, name);
    return address - base;
  });
  const listing = run('otool', ['-tv', file]);
  assert.doesNotMatch(listing, /\b(?:[wx](?:25|27)|svc|hvc|smc|brk)\b/i);
  write('arm64.log', listing);
  return { blob, entries, sections: sections.map(({ name, address, size }) => ({ name, offset: address - base, size })) };
}

function prepare() {
  const wabt = process.env.WABT_ROOT || '/opt/homebrew/opt/wabt';
  const clang = process.env.CLANG || 'clang';
  const linker = process.env.LD_CLASSIC || run('xcrun', ['--find', 'ld-classic']).trim();
  const { file, bytes } = assemble(work);
  const module = new WebAssembly.Module(bytes);
  assert.deepEqual(WebAssembly.Module.imports(module), []);
  const features = run(path.join(wabt, 'bin/wasm-objdump'), ['-x', file]);
  assert.match(features, /memory\[0\] pages: initial=1 max=1/);
  assert.doesNotMatch(features, /^(?:Start|Data|DataCount|Global|Table|Elem)(?:\[|:)/m);
  const wasm2c = path.join(wabt, 'bin/wasm2c');
  run(wasm2c, [file, '-n', 'bench', '-o', output('bench.c')]);
  const target = ['-target', 'arm64-apple-macos11', '-march=armv8-a'];
  const flags = [...target, '-std=c99', '-ffreestanding', '-O2', '-ffp-contract=off',
    '-fno-stack-protector', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables',
    '-ffixed-x25', '-ffixed-x27', '-DNDEBUG', '-DWASM_RT_MEMCHECK_BOUNDS_CHECK=1', '-DWASM_RT_USE_MMAP=0'];
  for (const [input, object] of [[output('bench.c'), 'bench.o'], [source('phone-wasm2c.c'), 'runtime.o']]) {
    run(clang, [...flags, '-I', path.join(wabt, 'include'), '-I', work, '-c', input, '-o', output(object)]);
  }
  run(clang, [...target, '-c', source('phone-wasm2c.s'), '-o', output('entry.o')]);
  const targetFile = output('bench-arm64');
  run(linker, ['-arch', 'arm64', '-static', '-platform_version', 'macos', '11.0', '11.0', '-dead_strip',
    '-e', '_pw_word_dispatch', ...cases.slice(1).flatMap(({ name }) => ['-u', '_pw_' + name]),
    '-o', targetFile, ...['entry.o', 'runtime.o', 'bench.o'].map(output)]);
  const { blob, entries, sections } = image(targetFile);
  const padding = Buffer.alloc(-bytes.length & 3);
  const imageOffset = bytes.length + padding.length;
  const memoryOffset = imageOffset + blob.length;
  const payload = Buffer.concat([bytes, padding, blob, memory]);
  const program = `HEX\n${read(source('bench.fth'))}
${hex(bytes.length)} CONSTANT PW-WASM-SIZE
${hex(imageOffset)} CONSTANT PW-IMAGE-OFFSET
${hex(blob.length)} CONSTANT PW-IMAGE-SIZE
${hex(memoryOffset)} CONSTANT PW-MEMORY-OFFSET
${hex(payload.length)} CONSTANT PW-PAYLOAD-SIZE
CREATE PW-ENTRIES ${entries.map(entry => hex(entry) + ' ,').join(' ')}
CREATE PW-EXPECTED\n${cases.map(({ result, r0 }) => `${hex(result)} , ${hex(r0)} ,`).join('\n')}
${read(source('phone-wasm2c.fth'))}`;
  write('pwasm.fth', program);
  write('pwasm.bin', payload);
  const metadata = { wasmSha256: hash(bytes), imageSha256: hash(blob), memorySha256: hash(memory),
    payloadSha256: hash(payload), wabt: run(wasm2c, ['--version']).trim(),
    clang: run(clang, ['--version']).split('\n')[0], flags, sections, entries };
  write('manifest.json', JSON.stringify(metadata, null, 2) + '\n');
  console.log(`${work}/pwasm.bin and pwasm.fth, ${payload.length} payload bytes and ${blob.length} image bytes`);
  return { program, payload };
}

function sampleTable(log, expectedPairs) {
  assert.match(log, /^PW-VERIFIED\s*$/m, 'kernel, memory and trap precheck');
  const groups = cases.map(() => [[], []]);
  const rows = [...log.matchAll(/^PW-TIME ((?:[0-9A-F]+ +){7}[0-9A-F]+) *$/gm)];
  assert.ok(rows.length > 0 && rows.length % 16 === 0, 'complete paired trial count');
  assert.equal(rows.length, (log.match(/^PW-TIME /gm) || []).length, 'unreadable timed row');
  if (expectedPairs) assert.equal(rows.length, expectedPairs * 16, 'incomplete capture');
  const frequencies = new Set();
  for (const [i, [, row]] of rows.entries()) {
    const [backend, id, rounds, repetitions, ticks, hz, result, r0] = row.trim().split(/ +/).map(v => parseInt(v, 16));
    const at = i % 16;
    const reverse = Math.floor(i / 16) % 2;
    assert.equal(backend, reverse ? 1 - at % 2 : at % 2);
    assert.equal(id, reverse ? 7 - Math.floor(at / 2) : Math.floor(at / 2));
    assert.equal(rounds, cases[id].args[id === 3 ? 3 : 1]);
    assert.equal(rounds * repetitions, batchRounds);
    assert.equal(result, cases[id].result, 'result');
    assert.equal(r0, cases[id].r0, 'memory accumulator');
    assert.ok(ticks > 0 && hz > 0);
    frequencies.add(hz);
    groups[id][backend].push(ticks * 1e9 / hz / batchRounds);
  }
  assert.equal(frequencies.size, 1);
  const [hz] = frequencies;
  const render = samples => {
    const sorted = [...samples].sort((a, b) => a - b);
    const percentile = p => {
      const i = p * (sorted.length - 1), lo = Math.floor(i);
      return sorted[lo] + (sorted[Math.ceil(i)] - sorted[lo]) * (i - lo);
    };
    return `${percentile(0.5).toFixed(2)} (${percentile(0.1).toFixed(2)}–${percentile(0.9).toFixed(2)})`;
  };
  return [`${rows.length / 16} paired trials, ${hz.toLocaleString('en-US')} Hz counter, ${batchRounds.toLocaleString('en-US')} rounds per sample. Median ns per round (p10–p90).`, '',
    '| Kernel | Forth Wasm | wasm2c explicit bounds |', '| --- | ---: | ---: |',
    ...groups.map(([forth, c], id) => `| ${cases[id].name} | ${render(forth)} | ${render(c)} |`), ''].join('\n');
}

function hvf({ program, payload }, isolated) {
  const compiler = fs.readFileSync('web/wasm.fth');
  const script = Buffer.from(program);
  const parts = [compiler, script, payload].map(bytes => Buffer.concat([bytes, Buffer.alloc(-bytes.length & 3)]));
  const location = (n, bytes) => `DATA ${hex(parts.slice(0, n).reduce((sum, part) => sum + part.length, 0))} + ${hex(bytes.length)}`;
  const commands = isolated ? `
: RESOLVE ; : FETCH ;
${read('phone/wasm.fth')}
2D000000 BROWSER-INSIDE DUP WASM-BOX ! WASM-NEED
S" HEX : WASM-PROMPT BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH 2F00000 ! AGAIN ; WASM-PROMPT" WASM-SEND
${location(0, compiler)} WASM>
${location(1, script)} WASM>
${location(2, payload)} 3000004 WASM-COPY
S" 3000004 3000000 @ PW-LOAD PW-VERIFY" WASM>
S" 0 PW-PASS" WASM>
S" 1 PW-PASS" WASM>
WASM-CLOSE
` : `
${read('web/js64.fth').match(/^CODE FP-ON .*;/m)[0]}
FP-ON
${location(0, compiler)} EVALUATE
${location(1, script)} EVALUATE
${location(2, payload)} PW-LOAD PW-VERIFY
0 PW-PASS
1 PW-PASS
`;
  const mode = isolated ? 'el0' : 'stand';
  console.log(`Checking ${mode} in QEMU HVF`);
  write(`${mode}.bin`, Buffer.concat(parts));
  write('test.fth', `HEX 0 VP !\n4C000000 PHYS CONSTANT DATA\n${commands}\n." PW-HVF-PASS" CR BYE\n`);
  run('sh', ['tools/hex.sh', 'vm/arm64.hex', output('bootvm64')]);
  const vm = Buffer.alloc(4096);
  fs.readFileSync(output('bootvm64')).copy(vm);
  const boot = 'core boot arm64 lang virt console trap tasks room stitch64 stitch'
    .split(' ').concat(isolated ? ['inside'] : []).map(name => `forth/${name}.fth`);
  run(process.execPath, ['tools/cross.js', output('boot.img'), ...boot, output('test.fth'), 'forth/start.fth']);
  const kernel = `${mode}.img`;
  write(kernel, Buffer.concat([vm, fs.readFileSync(output('boot.img'))]));
  let log;
  try {
    log = run(process.env.QEMU || 'qemu-system-aarch64', ['-M', 'virt', '-m', '512', '-cpu', 'host', '-accel', 'hvf',
      '-kernel', output(kernel), '-device', `loader,file=${output(`${mode}.bin`)},addr=0x4C000000,force-raw=on`,
      '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { timeout: 45000 });
  } catch (error) {
    write(`${mode}.log`, String(error.stdout ?? '') + String(error.stderr ?? ''));
    throw error;
  }
  log = log.replace(/\r/g, '');
  write(`${mode}.log`, log);
  assert.match(log, /PW-HVF-PASS/);
  write(`${mode}.md`, sampleTable(log));
  console.log(`${mode}: 16 valid, 6 expected traps, recovery, 32 timed samples`);
}

// The RAM copies are private to this tool. Use the local compiler so we
// can measure a new revision without replacing the installed browser.
function onPhone(lock, pairs) {
  assert(lock && require('../port').holder() === lock, 'Reserve the phone with tools/phone.js lock first');
  assert(Number.isInteger(pairs) && pairs >= 2 && pairs <= 64 && pairs % 2 === 0,
    'Choose an even number of pairs from 2 to 64');
  prepare();
  const dir = fs.mkdtempSync(output('phone-'));
  const save = (name, data) => fs.writeFileSync(path.join(dir, name), data);
  const command = (script, ...args) => run(process.execPath, ['tools/' + script + '.js', ...args],
    { timeout: 180000, encoding: 'latin1', stdio: ['ignore', 'pipe', 'inherit'] }).replace(/\r/g, '');
  const phone = (...lines) => command('phone', 'run', lock, '-t', '30', ...lines);
  if (/\n(?:-1|FFFFFFFF)  ok/.test(phone('HEX S" WASM-BOX" FIND 0= .'))) phone('phone/wasm.fth');
  assert.match(phone('HEX WASM-BOX @ .'), /\n0  ok/, 'An existing Wasm process is in use');
  const compiler = fs.readFileSync('web/wasm.fth');
  save('compiler.fth', compiler);
  save('manifest.json', JSON.stringify({ ...JSON.parse(read(output('manifest.json'))),
    compilerSha256: hash(compiler), pairs }, null, 2) + '\n');
  command('send', '-n', lock, path.join(dir, 'compiler.fth') + '=/web/pwcomp.fth',
    output('pwasm.fth') + '=/web/pwasm.fth', output('pwasm.bin') + '=/web/pwasm.bin');
  console.log('Capture in ' + dir);
  const passes = Array.from({ length: pairs }, (_, i) => 'HEX S" ' + (i % 2) + ' PW-PASS" WASM>');
  try {
    const verified = phone('HEX 2D000000 BROWSER-INSIDE DUP WASM-BOX ! WASM-NEED',
      `S" HEX : WASM-PROMPT BEGIN S0 SP! 200000 DUP 100000 HEAR ['] EVALUATE CATCH 2F00000 ! AGAIN ; WASM-PROMPT" WASM-SEND`,
      'S" /web/pwcomp.fth" WASM-FILE', 'S" /web/pwasm.bin" 3000004 WASM-COPY',
      'S" /web/pwasm.fth" WASM-FILE', 'S" 3000004 3000000 @ PW-LOAD PW-VERIFY" WASM>');
    assert.match(verified, /^PW-VERIFIED\s*$/m);
    const warmup = verified + phone(...passes.slice(0, 2));
    save('warmup.log', warmup);
    sampleTable(warmup, 2);
    const log = verified + phone(...passes);
    save('results.log', log);
    const table = sampleTable(log, pairs);
    save('results.md', table);
    process.stdout.write(table);
  } finally {
    assert.match(phone('HEX WASM-CLOSE WASM-BOX @ .'), /\n0  ok/);
  }
}

const [mode, file, count = '32'] = process.argv.slice(2);
if (mode === '--read') {
  process.stdout.write(sampleTable(read(file).replace(/\r/g, '')));
} else if (mode === '--phone') {
  onPhone(file, Number(count));
} else {
  assert.ok(!mode || mode === '--hvf', 'Use --hvf, --phone LOCK [pairs] or --read FILE');
  const fixture = prepare();
  if (mode === '--hvf') {
    hvf(fixture, false);
    hvf(fixture, true);
  }
}
