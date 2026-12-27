#!/usr/bin/env node
// Read one completed tools/webgl-ports.fth window from the Nexus REPL.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

function results(log) {
  const table = fs.readFileSync(path.join(__dirname, '../web/glcalls.fth'), 'utf8');
  const names = ['state-only flush'];
  for (const row of table.matchAll(/^[\dA-F ]+ BG[CQW] (WG-\S+)/gm)) names.push(row[1]);
  const windows = [...log.matchAll(/^GLFRAMES (\d+) (\d+) *$/gm)];
  assert.equal(windows.length, 1, 'Expected one completed WPG. window');
  const [n, hz] = windows[0].slice(1).map(Number);
  assert(n > 0 && hz > 0);
  const ops = new Map();
  for (const row of log.matchAll(/^GLPORT (\d+) (\d+) (\d+) (\d+) *$/gm)) {
    const [index, count, ticks, extra] = row.slice(1).map(Number);
    const name = names[index];
    assert(name && !ops.has(name), 'Unexpected or repeated port operation ' + index);
    assert(count > 0 && ticks > 0 && extra <= 32 * count, 'Invalid counts or stopped timer');
    ops.set(name, {name, count: count/n, state: extra/n, ms: ticks * 1000 / hz / n});
  }
  assert.equal(ops.get('WG-PIXELS')?.count, 1, 'Expected one readback per interval');
  const sorted = [...ops.values()].sort((a,b) => b.ms - a.ms);
  const sum = key => sorted.reduce((acc, op) => acc + op[key], 0);
  return {frames:n, ops:sorted, total:{name:'Total', count:sum('count'), state:sum('state'), ms:sum('ms')}};
}
if (require.main === module) {
  if (process.argv.length !== 3) throw Error('Usage: node tools/webgl-ports.js LOG');
  const {frames, ops, total} = results(fs.readFileSync(process.argv[2], 'latin1'));
  console.log('Mean per frame over ' + frames + ' complete readback intervals');
  console.log('Operation             Calls    Queued   Port ms');
  for (const op of [...ops, total]) {
    console.log(op.name.padEnd(19), op.count.toFixed(2).padStart(7),
      op.state.toFixed(2).padStart(8), op.ms.toFixed(3).padStart(9));
  }
}
module.exports = {results};
