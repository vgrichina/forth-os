#!/usr/bin/env node
// Sampling a running foreground page on a Forth OS Nexus. See page-sample.md.
'use strict';
const {execFileSync} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const tools = path.dirname(__dirname);
const hex = n => '0' + n.toString(16).toUpperCase();
const num = s => parseInt(s, 16);
const read = file => fs.readFileSync(file, 'latin1').replace(/\r/g, '');
const write = (file, s) => fs.writeFileSync(file, s, 'latin1');
const counter = /^N64 ([0-9A-F]+) ([0-9A-F]+) *$/m;
function phone(lock) {
  function node(tool, ...args) {
    return execFileSync(process.execPath, [path.join(tools, tool), ...args], {
      encoding: 'latin1', timeout: 180000, maxBuffer: 8 << 20
    }).replace(/\r/g, '');
  }
  const run = (...args) => node('phone.js', 'run', lock, '-t', '45', ...args);
  function start() {
    const state = run('HEX ." INSTALLED " S" WSP-ON" FIND 0= . CR');
    const installed = state.match(/^INSTALLED (-?\d+) *$/m);
    assert.ok(installed, 'Could not check the phone sampler');
    if (+installed[1]) {
      node('send.js', '-n', lock, path.join(__dirname, 'page-sample.fth') + '=/web/page-sample.fth');
      run('HEX S" /web/page-sample.fth" RESOLVE FETCH EVALUATE');
    }
    const info = run('HEX WSP-ON ." ACTIVE " WSP-BOX @ BOX? . CR');
    assert.match(info, /^ACTIVE -1 *$/m);
    console.log('Sampling the visible browser page. Use --stop with the same lock.');
  }
  function stop() {
    const status = run('HEX ." SAME64 " WSP-BOX @ DUP BOX? SWAP S" VIEW-BOX" WEB-RUN @ = AND . CR WSP-OFF WSP.');
    const match = status.match(counter);
    assert.ok(match, 'Missing sample count. Is the phone sampler loaded?');
    const n = num(match[1]);
    assert.ok(n > 0 && n <= 8192, 'No timer exits sampled. Run --start on a busy foreground page first.');
    const root = path.resolve(__dirname, '../../build/wasm-bench');
    fs.mkdirSync(root, {recursive:true});
    const dir = fs.mkdtempSync(path.join(root, 'page-'));
    console.log(dir);
    fs.copyFileSync(path.join(tools, 'wasm-calls.s'), path.join(dir, 'wasm-calls.s'));
    const chunks = [];
    for (let i = 0; i < n; i += 512) chunks.push('HEX ' + hex(i) + ' 200 WSP-SHOW');
    const data = status + run(...chunks);
    write(path.join(dir, 'sample.log'), data);
    assert.equal((data.match(/^P64 /gm) || []).length, n, 'Incomplete USB transfer');
    assert.match(status, /^SAME64 -1 *$/m, 'Foreground page changed. Saved offsets only.');
    return dir;
  }
  function symbols(dir) {
    // Wait for a message boundary before sending any Forth into the page.
    const outer = 'HEX S" VIEW-BOX" WEB-RUN @ DUP AWAIT-INSIDE DROP ';
    const give = src => outer + src + ' ROT S" GIVE" WEB-RUN';
    const inside = text => give('S" HEX ' + text + '"');
    node('send.js', '-n', lock, path.join(__dirname, 'page-symbols.fth') + '=/web/page-symbols.fth');
    const ranges = run(give('S" /web/page-symbols.fth" RESOLVE FETCH'), inside('WSP-RANGES'));
    const marker = ranges.match(/^R64 ((?:[0-9A-F]+ ){5}[0-9A-F]+) *$/m);
    assert.ok(marker, 'Could not read browser code ranges');
    const [start, end, js, wasm, words, errors] = marker[1].split(' ').map(num);
    assert.ok(start < end && js <= 0x100000 && wasm <= 0x100000 && words <= 4096 && !errors);
    const log = path.join(dir, 'symbols.log');
    write(log, ranges);
    const append = out => fs.appendFileSync(log, out, 'latin1');
    if (wasm) append(run(inside('WSP-TABLES')));
    for (const [type, limit, stride] of [['W', wasm, 1536], ['J', js, 768]]) {
      const lines = [];
      for (let i = 0; i < limit; i += stride) {
        lines.push(inside(hex(i) + ' ' + hex(Math.min(limit-i, stride)) + ' WSP-' + type));
        if (lines.length === 16) append(run(...lines.splice(0)));
      }
      if (lines.length) append(run(...lines));
    }
    for (const [head, type] of [['CODE-LATEST', 'H'], ['LATEST', 'N']]) {
      let cursor = head + ' @';
      const seen = new Set();
      for (;;) {
        assert.ok(seen.size < 64 && !seen.has(cursor), 'Bad dictionary cursor');
        seen.add(cursor);
        const out = run(inside(cursor + ' 400 WSP-' + type));
        append(out);
        const next = out.match(/^NEXT64 ([0-9A-F]+) *$/m);
        if (!next || !num(next[1])) break;
        cursor = hex(num(next[1]));
      }
    }
    assert.match(run(inside('WSP-RANGES')), /^(R64 .+ 0) *$/m, 'Guest Forth reported an error');
  }
  return {start, stop, symbols};
}

function report(dir) {
  const log = read(path.join(dir, 'sample.log'));
  const symbols = read(path.join(dir, 'symbols.log'));
  const ranges = symbols.match(/^R64 ((?:[0-9A-F]+ ){5}[0-9A-F]+) *$/m);
  assert.ok(ranges, 'Missing code ranges');
  const [start, end] = ranges[1].split(' ').map(num);
  const m = [];
  for (const row of symbols.matchAll(/^([WJF]64|N64A) ([0-9A-F]+) +([^\n]*)/gm)) {
    const type = row[1][0], at = num(row[2]);
    let name = row[3].trim();
    if (type === 'W' || type === 'F') name = 'Wasm[' + num(name) + ']';
    if (type === 'J') {
      const [file, from, to, ...words] = name.split(' ');
      name = (words.join(' ') || 'anonymous') + ' @ ' + file + '+' + from;
    }
    // Page-defined names can contain control characters.
    m.push({type, at, name: name.replace(/[^ -~]/g, '?').slice(0, 96)});
  }
  // The JS compiler emits nested words first and finishes with the
  // enclosing function's entry. Walk the private dictionary newest first.
  // Captures without H64 retain their original entry-based attribution.
  const js = new Map(m.filter(s => s.type === 'J').map(s => [s.at, s]));
  let enclosing;
  for (const row of symbols.matchAll(/^H64 ([0-9A-F]+) *$/gm)) {
    const at = num(row[1]);
    // Use link order. The native entry may be elsewhere in the code area.
    if (at < start || at >= end) { enclosing = null; continue; }
    if (js.has(at)) enclosing = js.get(at);
    else if (enclosing) m.push({...enclosing, at});
  }
  m.sort((a,b) => a.at - b.at);
  const fly = m.find(v => v.name === 'WB-FLY' && v.type === 'N');
  assert.ok(fly, 'Missing WB-FLY symbol');
  // Captures refer to the freestanding build, with MAC_HOST undefined.
  const assembly = read(path.join(dir, 'wasm-calls.s'))
    .replace(/^\.ifdef MAC_HOST\n[\s\S]*?(?:^\.else\n([\s\S]*?))?^\.endif$/gm, '$1');
  const labels = [];
  let label = 'entry';
  for (const line of assembly.split('\n')) {
    const op = line.split('//')[0].trim();
    if (!op || op.startsWith('.')) continue;
    if (op.endsWith(':')) label = op.slice(0, -1);
    else labels.push(label);
  }
  function classify(pc) {
    const i = (pc - fly.at - 4) / 4;
    if (i >= 0 && i < labels.length) return ['Wasm dispatcher', labels[i]];
    if (pc >= 0xf0000000) return ['VM', 'VM'];
    if (pc >= end) return ['unmapped', '?'];
    let lo = -1, hi = m.length;
    while (lo+1 < hi) {
      const mid = (lo + hi) >> 1;
      if (m[mid].at <= pc) lo = mid;
      else hi = mid;
    }
    const sym = m[lo];
    if (pc < start) {
      // The dictionary includes primitive numbers and data words. Only
      // name intervals bounded on both sides by nearby dictionary entries.
      const next = m[lo+1];
      const near = sym?.type === 'N' && sym.at >= 256 && next?.type === 'N'
        && next.at - sym.at <= 4096;
      return ['Forth runtime', near ? sym.name : null];
    }
    if (!sym || sym.type === 'N' || sym.at < start) return ['unmapped', '?'];
    return [sym.type === 'J' ? 'compiled JS' : 'compiled Wasm', sym.name];
  }
  const pcs = [...log.matchAll(/^P64 ([0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+) *$/gm)]
    .map(row => num(row[1]));
  const rows = pcs.map(classify);
  const count = log.match(counter);
  assert.ok(count && rows.length === num(count[1]) && rows.length > 0);
  const out = [rows.length + ' timer samples in ' + num(count[2]) + ' ms through last sample'];
  function group(by) {
    const counts = new Map();
    for (const row of by) counts.set(row, (counts.get(row) || 0) + 1);
    const sorted = [...counts].sort((a,b) => b[1]-a[1]);
    for (const [key,n] of sorted.slice(0,12)) {
      out.push((100*n/rows.length).toFixed(2).padStart(6) + '% ' + String(n).padStart(5) + ' ' + key);
    }
  }
  group(rows.map(row => row[0]));
  for (const type of ['compiled Wasm', 'compiled JS', 'Wasm dispatcher']) {
    const list = rows.filter(row => row[0] === type);
    if (!list.length) continue;
    out.push('\n' + type + ' as a percentage of all page samples');
    group(list.map(row => row[1]));
  }
  const tables = [];
  for (const row of symbols.matchAll(/^BT64 ([0-9A-F]+) ([0-9A-F]+) *$/gm)) {
    const at = num(row[1]), n = num(row[2]), limit = at + 20 + 4 * (n + 1);
    const [type, name] = classify(at);
    if (type !== 'compiled Wasm' || n < 5 || limit > end || classify(limit - 4)[1] !== name) continue;
    tables.push({at, n, limit, name});
  }
  if (tables.length) {
    const hits = [];
    for (const pc of pcs) {
      const t = tables.find(t => pc >= t.at && pc < t.limit);
      if (!t) continue;
      const part = pc < t.at + 20 ? 'dispatch' : 'slots';
      hits.push(t.name + ' ' + t.n + '-way ' + part);
    }
    out.push('\nLarge br_table sites within compiled Wasm (' + tables.length + (tables.length === 1 ? ' site, ' : ' sites, ') +
      hits.length + ' samples, ' + (100 * hits.length / pcs.length).toFixed(2) + '% of all samples)');
    group(hits);
  }
  const helpers = rows.filter(([type, name]) => type === 'Forth runtime' && name);
  if (helpers.length) {
    out.push('\nForth runtime by nearest dictionary entry, as a percentage of all page samples');
    group(helpers.map(row => row[1]));
  }
  return out.join('\n') + '\n';
}

if (require.main === module) {
  const [mode, arg, ...rest] = process.argv.slice(2);
  if (!arg || rest.length || !['--start','--stop','--read'].includes(mode)) {
    throw Error('usage: node tools/wasm-bench/page-sample.js --start LOCK | --stop LOCK | --read DIR');
  }
  if (mode === '--start') phone(arg).start();
  else if (mode === '--read') process.stdout.write(report(arg));
  else {
    const device = phone(arg);
    const dir = device.stop();
    device.symbols(dir);
    const text = report(dir);
    write(path.join(dir, 'report.txt'), text);
    process.stdout.write(text);
  }
}
module.exports = {report};
