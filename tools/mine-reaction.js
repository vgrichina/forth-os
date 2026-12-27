#!/usr/bin/env node
// Repeated visible Nexus 5X tests. Requires tools/mine-latency.fth.
// This presses the face (New Game) and reveals the top left cell each time.
// node tools/mine-reaction.js WEB --reset 10 [hold-ms]
const { execFileSync } = require('child_process');
const [owner, reset, count, hold = '0', ...extra] = process.argv.slice(2);
if (!owner || reset !== '--reset' || !/^\d+$/.test(count) || +count < 1 || +count > 100 ||
    !/^\d+$/.test(hold) || +hold > 500 || extra.length)
  throw Error('usage: mine-reaction.js LOCK_NAME --reset 1..100 [hold-ms 0..500]');
const run = (...words) => execFileSync(process.execPath,
  [require.resolve('./phone.js'), 'run', owner, '-t', '16', ...words],
  { encoding: 'latin1', timeout: 25000 });
const status = 'HEX S" [location.search,screen.width,screen.height,wineShell.currentWine?.instance?.exports?.get_yield_reason()].join()" ' +
  'S" VIEW-BOX" WEB-RUN @ DUP AWAIT-INSIDE DROP S" SCRIPT>" WEB-RUN .';
// The guest can park before a reset has reached the display. During
// reset MI-X/Y point at the face. Read the top-left cell's left bevel
// directly at the coordinates MINE-TAP and MI-SAMPLE use for (1,1).
const resetState = 'HEX ." BOARD " MI-UP @ 0< . S" PAGE-TOUCH?" WEB-RUN . ' +
  'FB @ STRIDE @ 31A * + A4 32 - 3 * + C@ . CR';
function parked(afterReset = false) {
  for (let i = 0; i < 12; i++) {
    const out = afterReset ? run(status, resetState) : run(status);
    const page = out.match(/^(\?[^,\r\n]*),(\d+),(\d+),(\d*)\s*$/m);
    if (!page || new URLSearchParams(page[1]).get('app') !== 'winmine_wep' ||
        page[2] !== '360' || page[3] !== '592')
      throw Error('Open the winmine_wep sample in the portrait phone viewer first');
    if (page[4] === '7' && (!afterReset || /^BOARD 0 0 FF\s*$/m.test(out))) return;
  }
  if (afterReset) throw Error('Reset did not leave a released, idle board with a closed first cell');
  throw Error('Minesweeper did not reach the idle message loop');
}
function timing() {
  for (let i = 0; i < 10; i++) {
    const out = run('HEX ." CELL " MINE-TIMES MI-STAGE @ . MI-OLD @ . MI-SAMPLE . CR');
    const row = out.match(/^CELL (-?\d+) (-?\d+) (-?\d+) (\d+) (\d+) (\w+) (\w+)/m);
    if (!row) throw Error('No cell timing reported');
    const [, up, drained, pixel, paints, stage, old, current] = row;
    if (stage !== '0') continue;
    if (old !== 'FF' || current !== 'C0' || +pixel < 0 || +up < 0)
      throw Error('Expected a closed cell to open, got ' + row[0]);
    return { up: +up, drained: +drained, pixel: +pixel, afterUp: +pixel - up, paints: +paints };
  }
  throw Error('No completed cell change');
}
const samples = [];
parked();
for (let i = 0; i < +count; i++) {
  run('HEX 1 1 MINE-TAP 22E MI-X ! 225 MI-Y !');
  parked(true);
  run('HEX MI-STOP 1 1 ' + (+hold ? (+hold).toString(16).toUpperCase() + ' MINE-HOLD' : 'MINE-TAP'));
  const result = timing();
  samples.push(result);
  console.log(JSON.stringify({ sample: i + 1, ...result }));
  if (i + 1 < +count) parked();
}
function summary(field) {
  const times = samples.map(s => s[field]).sort((a, b) => a - b), n = times.length;
  return { min: times[0], median: (times[(n - 1) >> 1] + times[n >> 1]) / 2,
    p95: times[Math.ceil(.95 * n) - 1], max: times[n - 1] };
}
console.log(JSON.stringify({ n: samples.length, holdMs: +hold,
  pressToPixelMs: summary('pixel'), releaseToPixelMs: summary('afterUp') }));
