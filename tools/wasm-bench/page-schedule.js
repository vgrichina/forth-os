#!/usr/bin/env node
// Compare guest work and time between successive foreground page slices.
'use strict';
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const names = ['', 'timer', 'message', 'idle', 'other'];
function analyze(log) {
  const marker = /^CLOCK64 (\d+) (\d+) *$/m.exec(log);
  assert.ok(marker, 'Missing page schedule clock');
  const hz = +marker[1], expected = +marker[2];
  assert.ok(hz >= 1000 && expected > 1 && expected <= 4096, 'Need at least two page exits');
  const rows = log.split(/\r?\n/).filter(s => /^T64 /.test(s)).map((s, i) => {
    const [now, exit, busy, work, left, why, alone, index] = s.trim().split(/ +/).slice(1).map(Number);
    assert.ok(index === i && names[why] && [now, exit, busy, work, left, alone].every(Number.isInteger), 'Bad page schedule row ' + i);
    return {now, exit, busy, work, left, why, alone};
  });
  assert.equal(rows.length, expected, 'Truncated page schedule');
  const ms = hz / 1000, slice = 4 * Math.floor(ms);
  let wall = 0, active = 0, negative = 0, late = 0, others = 0, large = 0;
  const splits = names.slice(1).map(reason => ({reason, count: 0, gapMs: 0, over1ms: 0, maxMs: 0}));
  for (let i = 1; i < rows.length; i++) {
    const prev = rows[i - 1], row = rows[i];
    const interval = (row.now - prev.now) >>> 0;
    // I-BUSY is cumulative until HEAR. IDLE clears I-LEFT even when
    // there was time remaining. Only use the budget when HEAR zeroes I-BUSY.
    const used = row.why === 2 ? slice - row.left :
      row.busy < prev.busy ? row.busy : row.busy - prev.busy;
    if (used < 0 || used > interval + ms / 20) negative++;
    if (used > slice + ms) late++;
    if (!prev.alone) others++;
    if (interval > 100 * ms) large++;
    const gap = (interval - used) / ms;
    const group = splits[prev.why - 1];
    group.count++;
    group.gapMs += gap;
    group.maxMs = Math.max(group.maxMs, gap);
    if (gap >= 1) group.over1ms++;
    wall += interval;
    active += used;
  }
  return {samples: rows.length, wallMs: wall / ms, pageMs: active / ms,
    gapMs: (wall - active) / ms, pagePercent: 100 * active / wall,
    competing: others, inconsistent: negative, longRuns: late, over100ms: large, after: splits};
}
function capture(mode, lock) {
  const tools = path.dirname(__dirname);
  function node(tool, ...args) {
    return execFileSync(process.execPath, [path.join(tools, tool), ...args], {
      encoding: 'latin1', timeout: 180000, maxBuffer: 8 << 20
    }).replace(/\r/g, '');
  }
  const run = line => node('phone.js', 'run', lock, '-t', '75', line);
  if (mode === '--start') {
    const probe = run('HEX ." INSTALLED " S" PS-ON" FIND 0= . CR').match(/^INSTALLED (-?\d+) *$/m);
    assert.ok(probe, 'Could not check the page scheduler sampler');
    if (+probe[1]) {
      node('send.js', '-n', lock, path.join(__dirname, 'page-schedule.fth') + '=/web/page-schedule.fth');
      run('HEX S" /web/page-schedule.fth" RESOLVE FETCH EVALUATE');
    }
    assert.match(run('HEX PS-ON ." ACTIVE " PS-BOX @ BOX? . CR'), /^ACTIVE -1 *$/m);
    console.log('Sampling the foreground page. Use --stop with the same lock.');
    return;
  }
  const out = run('HEX PS-SHOW');
  const dir = path.resolve('build/wasm-bench');
  fs.mkdirSync(dir, {recursive: true});
  const name = path.join(fs.mkdtempSync(path.join(dir, 'schedule-')), 'ticks.txt');
  // Do not save unrelated page console output.
  fs.writeFileSync(name, out.split('\n').filter(s => /^(CLOCK64|T64) [-0-9 ]+$/.test(s)).join('\n') + '\n');
  console.log(name);
  return analyze(out);
}
if (require.main === module) {
  const [, , mode, arg] = process.argv;
  if (!['--start', '--stop', '--read'].includes(mode) || !arg)
    throw Error('Use page-schedule.js --start LOCK | --stop LOCK | --read ticks.txt');
  const result = mode === '--read' ? analyze(fs.readFileSync(arg, 'latin1')) : capture(mode, arg);
  if (result) console.log(JSON.stringify(result, (_, value) =>
    typeof value === 'number' ? Math.round(value * 1000) / 1000 : value, 2));
}
module.exports = {analyze};
