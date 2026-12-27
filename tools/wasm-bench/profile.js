#!/usr/bin/env node
// Regenerate the offline comparison from a paired USB capture and the exact
// same module built locally for the five reference configurations.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { cases, memory, assemble } = require('./fixture');
const { extract } = require('./engines');
const { disassemble, markLoops } = require('./disassemble');
const { sha256 } = require('./capture');
const { render } = require('./render');
const root = path.resolve(__dirname, '../../build/wasm-bench');
const read = name => fs.readFileSync(name, 'utf8');
const hex = value => '0x' + value.toString(16).padStart(8, '0');

const descriptions = [
  ['Word dispatch', 'Fetch the selector, read three register addresses, perform an add or XOR, then follow the guest jump. Each arithmetic record uses four 32-bit words.', 'ADD + XOR + JMP',
    'WF-TABLE WF-PIN-RECORD WF-RECORD-STEP WF-CHECK-END'],
  ['Packed dispatch', 'Decode a 12-bit selector and three 14-bit register indices from a 64-bit record. Mask and scale the fields to recover the register addresses.', 'ADD + XOR + JMP',
    'WF-TABLE WF-I32-BITS WF-CHECK-END WF-MEM-REG'],
  ['Local accumulator', 'Keep r0 in a Wasm local, fetch only the right operand from each packed record, then store r0 once on exit. This transformation depends on the fixed register roles in this input.', 'ADD + XOR + JMP',
    'WF-TABLE WF-BANK-GET WF-BANK-DST'],
  ['Segmented scan', 'Read one little-endian 16-bit guest value per step. Before reading, check for a segment crossing or the device aperture. A side exit records the index and partial sum.', 'one 16-bit element',
    'WF-BANK-OP WF-I32-CONSTANT WF-CHECK-END WF-MEM-REG'],
  ['Arithmetic', 'Repeat x = (x + step) XOR mask with 32-bit wraparound. This isolates the math shared by the three dispatch loops.', 'add and XOR',
    'WF-BANK-GET WF-BANK-OP WF-BANK-ADD WF-BANK-DST'],
  ['Tiny helper', 'Perform the same arithmetic through a direct Wasm call. The helper only reads its arguments, so the compiler can use the caller’s registers directly.', 'one helper call',
    'WF-EXPR-TRY WF-EXPR-BODY WF-BANK-OP WF-BANK-DST'],
  ['Float dot product', 'Load two f32 values, widen each to f64, multiply, then add to the running f64 sum. Round the final sum to f32 and return its bit pattern.', 'one pair of floats',
    'WF-PIN-LOAD WF-MEM-REG WF-FP1 WF-FP2'],
  ['Address calculation', 'Follow a linked record stream. Compute base + (index << shift) + displacement using two guest-register pointers. Add the result to a running sum and follow the next PC.', 'one address',
    'WF-PIN-RECORD WF-RECORD-STEP WF-CHECK-END WF-MEM-INDEX'],
];

function timing(record, i) {
  // Browser captures store elapsed milliseconds. The paired standalone
  // capture stores hardware counter ticks for a fixed number of rounds.
  const samples = record.rounds
    ? record.samples[i].map(ms => ms * 1e6 / record.rounds[i])
    : record.samples[i].map(ticks => ticks * 1e9 / (record.hz * 262144));
  assert.ok(samples.length >= 2 && samples.every(n => n > 0 && Number.isFinite(n)));
  const ordered = [...samples].sort((a, b) => a - b);
  const q = p => {
    const index = (samples.length - 1) * p, low = Math.floor(index);
    return ordered[low] + (ordered[Math.ceil(index)] - ordered[low]) * (index - low);
  };
  return { median: q(.5), p10: q(.1), p90: q(.9), samples };
}

function phoneVariant(record, i) {
  const bytes = Buffer.from(i < 8 ? record.functions[i].code : record.controls[i - 8], 'base64');
  const code = disassemble(bytes);
  assert.equal(code[0].hex, '00000005');
  for (const [j, row] of code.entries()) {
    if (row.hex === '00000005') {
      assert.ok(!j || code[j - 1].hex === 'd65f03c0');
      row.text = 'NATIVE';
      row.note = j ? 'Forth continuation header' : 'Forth word header';
    }
  }
  const notes = markLoops(code, 'phone', i);
  assert.ok(code.some(row => row.hot), 'Missing phone loop for function ' + i);
  if (i < 3 && !code.some(row => row.hot && /^br\s/.test(row.text))) {
    const short = code.filter(row => row.hot && /^b\.(?:cc|lo)\s/.test(row.text));
    assert.equal(short.length, 2, 'Expected two unsigned tests for the small switch');
    short[0].note = 'Select guest ADD for opcode zero';
    short[1].note = 'Select guest JMP for opcode two';
    notes.push('Two comparisons handle three cases. Direct conditional branches select ADD, XOR and JMP.');
  }
  if (i === 9) {
    // Normally the scheduler flag is clear and CBZ skips this BL.
    const poll = code.find(row => row.hot && /^bl\s/.test(row.text));
    if (poll) { poll.hot = false; poll.note = 'Call the Forth scheduler when requested'; }
  }
  if (i >= 8) notes.push(i === 8
    ? 'Hand-written ARM64 uses the Forth calling convention. There is no Wasm watchdog.'
    : 'Native Forth compiles the literal operands and FOR … NEXT. Its scheduler and stack conventions differ from Wasm.');
  const hot = code.filter(row => row.hot);
  const guard = hot.find(row => ['71000508', '71000610', '7100079c'].includes(row.hex));
  if (guard && code.some(row => row.hex === '51000508' || row.hex === '5100079c')) {
    guard.note = 'Decrement the remaining iterations in this batch';
    const first = hot[0];
    assert.equal(first.offset % 8, 0);
    first.note = 'Start of the aligned arithmetic loop';
    notes.push('The compiler splits the iteration count at each watchdog deadline. Each batch fits in the remaining budget. W16 counts down the batch. The original local holds the remaining work.');
  } else if (guard) guard.note = 'One watchdog check per Wasm loop entry';
  const check = hot.find(row => /^ccmp\s/.test(row.text));
  if (check) check.note = 'Compare the end address with the memory length and reject overflow';
  for (const row of hot) if (/^cmp\s+x22, w\d+, uxtw/.test(row.text)) {
    row.note = 'Compare memory length minus four with the unsigned byte address';
  }
  const math = hot.find(row => /^eor\s/.test(row.text));
  if ((i === 4 || i === 5) && math) math.note = 'Apply the XOR mask to the sum';
  const accesses = hot.filter(row => /^(?:ld|st)\w+\s/.test(row.text)).length;
  if (i >= 4 && i !== 6 && i !== 7) notes.unshift(hot.length + ' instructions on a normal iteration, including ' +
    accesses + ' load or store instructions.');
  if (i === 6 && hot.some(row => /^ldur\s+s/.test(row.text))) {
    notes.push('Both loads share a bounds check. Separate FP multiply and add instructions preserve two rounding steps.');
  }
  if (record.rounds) {
    notes.push('One table call per invocation. Each sample covers ' +
      record.rounds[i].toLocaleString('en-US') + ' rounds including JS setup per call and result checks.');
    const current = code[1].hex === 'aa1b03e0';
    code[1].note = current ? 'Use the activation in X27 directly' : 'Reconstruct the activation address from X22';
    notes.push(current
      ? 'The dispatcher reads the clock at each checkpoint and resumes this word directly until the four-millisecond scheduler interval has elapsed.'
      : 'Each checkpoint returns to Forth for a clock check and a fresh dispatch.');
  } else if (i < 8) notes.push('The slow path saves state and yields to the watchdog every 1,024 loop entries.');
  return { bytes: bytes.length, code, notes, timing: timing(record, i) };
}

function sources(file, compiler) {
  const wat = read(path.join(__dirname, 'kernels.wat'));
  const wasm = execFileSync('wasm-objdump', ['-d', file], { encoding: 'utf8' });
  const source = path.join(root, 'bench.c');
  const wabt = process.env.WABT_ROOT || '/opt/homebrew/opt/wabt';
  execFileSync(path.join(wabt, 'bin/wasm2c'), [file, '-n', 'bench', '-o', source]);
  const c = read(source), bench = read(path.join(__dirname, 'bench.fth'));
  function snippet(text, marker, end) {
    const index = text.indexOf(marker);
    assert.ok(index >= 0, marker);
    const body = text.slice(index);
    const count = body.search(end);
    return (count > 0 ? body.slice(0, count) : body).trim();
  }
  const watPart = name => snippet(wat, '(func $' + name + ' ', /\n  (?:;;|\(func)|\n\)/);
  const wasmPart = id => {
    const part = wasm.split(/(?=^[0-9a-f]+ func\[)/m).find(s => s.split('\n')[0].includes('func[' + id + ']'));
    assert.ok(part, 'Wasm body ' + id);
    return part.trim();
  };
  const cPart = name => snippet(c, '\nu32 w2c_bench_' + name + '(', /\n\}/) + '\n}';
  const forthPart = name => {
    const src = name.startsWith('KB-') ? bench : compiler;
    const body = snippet(src, '\n: ' + name + ' ', / ;(?:[ \t]*\\.*)?\n/);
    return body + ' ;';
  };
  return i => {
    const name = cases[i].name, helper = i === 5;
    const words = ['KB-COMPILE', 'WASM-FUNCTION', 'WF-COMPILE', ...descriptions[i][3].split(' '),
      'WF-LOOP', 'WF-LOOP-END', 'WF-CHECKPOINT'];
    if (i < 3 && compiler.includes(': WF-SHORT-TABLE ')) words.push('WF-SHORT-TABLE', 'WF-CASE-EDGE');
    if ((i === 4 || i === 5) && compiler.includes(': WF-COUNTED? '))
      words.push('WF-COUNTED?', 'WF-PLAIN-ALU?', 'WF-COUNTED', 'WF-BATCH-START');
    if ((i === 1 || i === 2) && compiler.includes(': WF-BANK-SHR '))
      words.push('WF-BANK-SHR', 'WF-WRAP-BITS?');
    if (i === 6 && compiler.includes(': WF-FP-PAIR ')) words.push('WF-FP-FIELDS', 'WF-FP-PAIR');
    if (i === 4) words.push('KB-FORTH');
    return {
      wat: watPart(name) + (helper ? '\n\n' + watPart('step_fn') : ''),
      wasm: wasmPart(i) + (helper ? '\n\n' + wasmPart(8) : ''),
      c: cPart(name + '_0') + (helper ? '\n\n' + cPart('f8') : ''),
      forth: '\\ Compiler excerpts for the optimized ARM64 word. The compiler emits\n' +
        '\\ instructions directly into a Forth word with a NATIVE header.\n' +
        words.map(forthPart).join('\n\n'),
    };
  };
}

function loadPair(tag, asm) {
  const sample = tag === '--sample';
  if (sample) tag = 'phone';
  assert.match(tag, /^[\w-]+$/);
  const folder = sample ? path.join(__dirname, 'sample') : root;
  const [before, after] = [tag + '-before', tag].map(id => {
    const record = JSON.parse(read(path.join(folder, id + '.json')));
    if (sample) assert.match(record.revision, /^[0-9a-f]{40}$/);
    const compiler = sample
      ? execFileSync('git', ['show', record.revision + ':web/wasm.fth'], { cwd: __dirname, encoding: 'utf8' })
      : read(path.join(folder, id + '.compiler.fth'));
    assert.equal(record.tag, id);
    assert.equal(record.paired, tag);
    assert.equal(record.wasmSha256, asm);
    assert.equal(record.compilerSha256, sha256(compiler));
    assert.equal(record.benchSha256, sha256(read(path.join(__dirname, 'bench.fth'))));
    return { ...record, compiler };
  });
  assert.deepEqual(before.controls, after.controls);
  assert.equal(before.hz, after.hz);
  const trials = after.samples[0].length;
  for (const record of [before, after]) {
    assert.equal(record.samples.length, cases.length + 2);
    assert.ok(record.samples.every(row => row.length === trials));
    assert.equal(record.functions.length, cases.length);
  }
  assert.deepEqual(before.controlOffsets, after.controlOffsets);
  return [before, after];
}

function browserSource(record) {
  assert.match(record.revision, /^[a-f0-9]{40}$/);
  const at = file => execFileSync('git', ['show', record.revision + ':' + file],
    { cwd: __dirname, encoding: 'utf8' });
  const compiler = at('web/wasm.fth'), dispatcher = at('tools/wasm-calls.s');
  const word = name => {
    const start = compiler.indexOf('\n: ' + name + ' ');
    const end = compiler.indexOf(' ;', start);
    assert.ok(start >= 0 && end > start, name);
    return compiler.slice(start + 1, end + 2);
  };
  const start = dispatcher.indexOf('Lcheckpoint:'), end = dispatcher.indexOf('Lstop:', start);
  assert.ok(start >= 0 && end > start);
  return [
    '\\ Compiled browser calls at ' + record.revision.slice(0, 7),
    '\\ X27 points to the activation. X22 holds the memory length minus four.',
    word('WF-WORD-ENTRY'), word('WF-CHECK-INDEX'), word('WF-CHECKPOINT'),
    '// ARM64 dispatcher in tools/wasm-calls.s', dispatcher.slice(start, end).trim(),
  ].join('\n\n');
}

function profile(tag) {
  const { file, bytes } = assemble(root);
  const asm = sha256(bytes);
  const [before, after] = loadPair(tag, asm);
  const source = sources(file, after.compiler);
  const calls = tag === '--sample' ? require('./sample/calls.json') : {};
  const browser = tag === '--sample' ? [
    ['chainbase', 'Browser · before', require('./sample/chain-before.json')],
    ['chain', 'Browser · optimized', require('./sample/chain.json')],
  ] : [];
  const browserText = browser.length ? browserSource(browser[1][2]) : undefined;
  const external = extract(path.join(root, 'engines'), file, memory, cases);
  const engines = [
    { id: 'before', label: 'Forth · before', detail: 'Reference Wasm compiler. Source SHA-256 ' + before.compilerSha256 },
    { id: 'forth', label: 'Forth · optimized', detail: 'Optimized Wasm compiler. Source SHA-256 ' + after.compilerSha256 },
    ...browser.map(([id, label, record]) => ({ id, label,
      detail: 'Phone browser at ' + record.revision.slice(0, 7) +
        '. The loop runs in a separate compiled word reached through a Wasm table. The listing covers the callee.' })),
    ...external.map(({ id, label, detail }) => ({ id, label, detail })),
    { id: 'arm', label: 'Hand ARM64', detail: 'KB-ARM in tools/wasm-bench/reference.s. Arithmetic control only.' },
    { id: 'colon', label: 'Native Forth', detail: 'KB-FORTH compiled with NATIVE-ON. Arithmetic control only.' },
  ];
  const kernels = [4, 5, 0, 1, 2, 7, 3, 6].map(i => {
    const { name, args, result } = cases[i], [label, logic, unit] = descriptions[i];
    const variants = { before: phoneVariant(before, i), forth: phoneVariant(after, i) };
    for (const [id, , record] of browser) {
      assert.equal(record.functions[i].name, name);
      variants[id] = phoneVariant(record, i);
    }
    for (const engine of external) {
      const buffer = engine.functions[i], code = disassemble(buffer);
      const notes = markLoops(code, engine.id, i);
      variants[engine.id] = { bytes: buffer.length, code, notes };
    }
    if (i === 4 || i === 5) {
      for (const [index, id] of [[8, 'arm'], [9, 'colon']]) {
        variants[id] = phoneVariant(after, index);
        variants[id].notes.push('Both compiler passes run this same word. This chart uses its measurements from the optimized pass.');
      }
    }
    return { id: name, label, logic, n: args[i === 3 ? 3 : 1], result: hex(result), unit,
      notes: ['Called as ' + name + '(' + args.map(hex).join(', ') + ').',
        'The Forth tab shows the relevant compiler definitions. The Wasm tab includes byte offsets in the module.'],
      calls: calls[name], ...source(i), browser: browserText, variants };
  });
  const gains = kernels.map(k => k.variants.before.timing.median / k.variants.forth.timing.median);
  const count = after.samples[0].length;
  return {
    title: 'Wasm loops on ARM64',
    summary: 'Eight Wasm loops. The optimized standalone Forth words ran ' +
      Math.min(...gains).toFixed(2) + '× to ' + Math.max(...gains).toFixed(2) +
      '× as fast on the phone. Compare the loop instructions, then open the whole word to see checks and continuations.',
    device: process.env.BENCH_DEVICE || 'Nexus 5X · Forth OS',
    wasmSha256: asm, engines, kernels,
    notes: [
      ...(tag === '--sample' ? [
        'This capture compares 468d42a and 1459d7d. The eight optimized browser words matched all 2,564 bytes of the standalone listings on the phone.',
        'Browser columns use the same loop bodies inside a larger module with table calls. The two builds ran in separate processes. Each has 16 samples per loop, timed with performance.now() including JS calls and result checks.',
        'Address placement matters. Across separate sessions the same indirect dispatch word ranged from 92 to 134 ns. Browser entries use the normal allocator. The standalone capture uses 64-byte alignment.',
      ] : []),
      'The two standalone compilers ran in one isolated phone process with identical Wasm bytes, inputs, invocation code and memory. The timed standalone loops run entirely in native words.',
      count + ' trials per standalone compiler alternate which build runs first and reverse the order of kernels. Each sample covers 262,144 rounds. The ' + (after.hz / 1e6) + ' MHz timer includes invocation, a register reset and a result check per batch. Compilation, bulk input initialization, warm-up and USB transfers are excluded.',
      'All eight outputs and the guest accumulator were checked on the phone and in each reference engine. Only the phone is timed. The ARM64 reference listings come from a separate Apple silicon host.',
      'The three dispatch loops use synthetic data shaped like ToyVM’s loop engine. They execute three guest instructions per round. The promoted variant assumes a known register assignment.',
      'Loop shading follows verified control flow. It includes alternate arithmetic and dispatch arms and omits ordinary exits and out-of-line slow paths. The number of highlighted lines is a static count. Unrolled loops can execute multiple rounds per backedge.',
      'Sizes cover the captured function extent, which can include entry code, literal pools, alignment and cold paths. Forth sizes include NATIVE headers and continuations. A line marked NATIVE is metadata consumed by the Forth VM.',
      'Interrupt polling, trap handling and stack checks differ among runtimes. These synthetic loops isolate compiler costs. They do not measure application or GPU frame rates.',
    ],
  };
}
if (require.main === module) {
  const data = profile(process.argv[2] || 'current');
  fs.writeFileSync(path.join(root, 'profile.json'), JSON.stringify(data, null, 2) + '\n');
  const report = path.join(root, 'index.html');
  fs.writeFileSync(report, render(data));
  for (const k of data.kernels) {
    const { before, forth } = k.variants;
    console.log(k.id.padEnd(20), before.timing.median.toFixed(2), '->', forth.timing.median.toFixed(2),
      'ns', (before.timing.median / forth.timing.median).toFixed(2) + 'x');
  }
  console.log(report);
}
module.exports = { profile, loadPair, phoneVariant, timing };
