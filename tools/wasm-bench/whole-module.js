#!/usr/bin/env node
// Build a disposable browser tree for a full-module vs first-use comparison.
// The production image keeps its existing sizing, dispatch and compilation policy.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const root = path.resolve(__dirname, '../..');

function replaceOnce(source, before, after) {
  const parts = source.split(before);
  if (parts.length !== 2) throw new Error('Expected one benchmark anchor: ' + before);
  return parts.join(after);
}

function prepare(eager) {
  const changes = new Map();
  function edit(name, replacements) {
    let s = fs.readFileSync(path.join(root, name), 'utf8');
    for (const [before, after] of replacements) s = replaceOnce(s, before, after);
    changes.set(name, s);
  }
  const code = fs.readFileSync(path.join(__dirname, 'whole-module.fth'), 'utf8');
  const split = code.indexOf(': WBA-REPORT');
  if (split < 1) throw new Error('Cannot locate the benchmark declarations');
  let prelude = code.slice(0, split);
  if (eager) prelude = replaceOnce(prelude, '0 WBA-MODE !', '-1 WBA-MODE !');
  edit('web/wabridge.fth', [
    ['CREATE WB-WORDLIST 1000 4 * ALLOT', prelude + 'CREATE WB-WORDLIST 5000 4 * ALLOT'],
    ['WB-WORDS @ 1000 U<', 'WB-WORDS @ 5000 U<'],
    ['WB-USED @ + DUP 400000 U<', 'WB-USED @ + DUP 1400000 U<'],
    ['WB-DEPTH @ 0= WF-ASSERT WB-DESC', 'WB-DEPTH @ WBA-ACTIVE @ OR 0= WF-ASSERT WB-DESC'],
    [': WB-BIND ( -- )', code.slice(split) + ': WB-BIND ( -- )'],
    ['  WB-CONTEXT! ;', '  WBA-MODE @ IF WBA-FIRST THEN WB-CONTEXT! ;'],
  ]);
  // Both modes get the same larger dictionary in a newly created browser box.
  edit('forth/inside.fth', [
    ['DUP 2000000 U< IF DROP 0 EXIT THEN MOULD', 'DUP 2800000 U< IF DROP 0 EXIT THEN MOULD'],
    ['IF 2000000 OVER I-DICT !', 'IF 2800000 OVER I-DICT !'],
  ]);
  const areas = '  DUP 2 RSHIFT ARCH @ 1 = JS-PAGES-AT @ OR IF OVER 3 RSHIFT + THEN';
  edit('web/js.fth', [[areas, areas + '\n  JS-PAGES-AT @ IF OVER 3 RSHIFT + THEN']]);
  // Keep the profiler's sanity check in sync with the benchmark word table.
  edit('tools/wasm-bench/page-sample.js', [['words <= 4096', 'words <= 20480']]);
  const marker = '    // Only repeat explicit observation steps.';
  edit('test/pageinside.js', [[marker,
    '    for (const result of s.match(/AOT-RESULT [0-9A-F ]+/g) || []) console.log(result);\n' + marker]]);

  // Include tracked working-copy changes. Never copy downloaded test fixtures,
  // local boot images or unrelated files out of build/.
  const files = execFileSync('git', ['ls-files', '-z'], { cwd: root, encoding: 'utf8' });
  const base = path.join(root, 'build');
  fs.mkdirSync(base, { recursive: true });
  const dest = fs.mkdtempSync(path.join(base, 'whole-module-'));
  for (const name of files.split('\0').filter(Boolean)) {
    const from = path.join(root, name), to = path.join(dest, name);
    fs.mkdirSync(path.dirname(to), { recursive: true });
    if (changes.has(name)) fs.writeFileSync(to, changes.get(name));
    else if (fs.lstatSync(from).isSymbolicLink()) fs.symlinkSync(fs.readlinkSync(from), to);
    else fs.copyFileSync(from, to);
  }
  return dest;
}

function report(raw) {
  const rows = [...raw.matchAll(/\bAOT-RESULT[ \t]+([0-9A-F]+(?:[ \t]+[0-9A-F]+){10})(?![0-9A-F]|[ \t]+[0-9A-F]+\b)/g)];
  if (!rows.length) throw new Error('Missing or incomplete AOT-RESULT');
  return rows.map(([, hex]) => {
    const [bodies, standalone, resumable, decoded, failed, needsSpace, ticks, hz,
      nativeBytes, decodedBytes, availableBytes] = hex.split(/\s+/).map(x => parseInt(x, 16));
    if (!bodies || !hz || !ticks || nativeBytes > availableBytes ||
      standalone + resumable + decoded + failed + needsSpace !== bodies) {
      throw new Error('Inconsistent counters. Start with a fresh browser page.');
    }
    if (failed || needsSpace) throw new Error('Incomplete pass: ' + failed + ' failed, ' + needsSpace + ' need space');
    return { bodies, standalone, resumable, decoded, nativePercent: (standalone + resumable) * 100 / bodies,
      ticks, hz, seconds: ticks / hz, nativeBytes, decodedBytes, remainingCodeBytes: availableBytes - nativeBytes };
  });
}

if (require.main === module) {
  const [command, ...args] = process.argv.slice(2);
  if (command === '--prepare' && (!args.length || (args.length === 1 && args[0] === '--eager'))) {
    console.log(prepare(args.length !== 0));
  } else if (command === '--report' && args.length) {
    for (const file of args) {
      for (const result of report(fs.readFileSync(file, 'utf8'))) console.log(JSON.stringify({ file, ...result }));
    }
  } else {
    console.error('Usage: node tools/wasm-bench/whole-module.js --prepare [--eager] | --report LOG ...');
    process.exitCode = 2;
  }
}
module.exports = { report };
