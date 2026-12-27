#!/usr/bin/env node
// Repeated visible Nexus 5X tests. Requires tools/mine-latency.fth.
// This presses the face (New Game) and reveals the top left cell each time.
// node tools/mine-reaction.js WEB --reset 10 [hold-ms]
// node tools/mine-reaction.js WEB --paired 32
// MINE_QUANTUM=512 node tools/mine-reaction.js WEB --paired 16
// MINE_BUTTON_MS=0 MINE_QUANTUM=512 node tools/mine-reaction.js WEB --paired 16
const { execFileSync } = require('child_process');
const [owner, reset, count, hold = '0', ...extra] = process.argv.slice(2);
const paired = reset === '--paired';
const floor = process.env.MINE_QUANTUM;
const button = process.env.MINE_BUTTON_MS;
if (button !== undefined && (!paired || !/^\d+$/.test(button) || +button > 500))
  throw Error('MINE_BUTTON_MS needs --paired and a minimum of 0..500 ms');
if (floor !== undefined && (!paired || !/^\d+$/.test(floor) || +floor > 65536))
  throw Error('MINE_QUANTUM needs --paired and a floor of 0..65536');
if (!owner || (!paired && reset !== '--reset') || !/^\d+$/.test(count) || +count < 1 ||
    (paired ? +count % 4 || +count > 128 || +hold : +count > 100) ||
    !/^\d+$/.test(hold) || +hold > 500 || extra.length)
  throw Error('usage: mine-reaction.js LOCK_NAME --reset 1..100 [hold-ms 0..500] | --paired 4..128 (multiple of 4)');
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
function summary(samples, field) {
  const times = samples.map(s => s[field]).sort((a, b) => a - b), n = times.length;
  return { min: times[0], median: (times[(n - 1) >> 1] + times[n >> 1]) / 2,
    p95: times[Math.ceil(.95 * n) - 1], max: times[n - 1] };
}
function report(samples, group) {
  console.log(JSON.stringify({ n: samples.length, holdMs: +hold, group,
    minimumBlocks: floor === undefined ? undefined : +floor,
    minimumButtonMs: button === undefined ? undefined : +button,
    resetToPressMs: group && summary(samples, 'delay'),
    pressToPixelMs: summary(samples, 'pixel'), releaseToPixelMs: summary(samples, 'afterUp') }));
}
function pairs() {
  if (/^(?:-1|FFFFFFFF) +ok/m.test(run('HEX S" MINE-PAIRS" FIND 0= .')))
    run(require.resolve('./mine-pairs.fth'));
  const idle = run('HEX ." IDLE " MP-TURN @ . MI-STAGE @ . CR');
  if (!/^IDLE 0 0\s*$/m.test(idle)) throw Error('Another touch probe is running');
  // The first reset needs a real change from open to closed. Otherwise
  // an untouched board could satisfy the bevel check before the reset.
  if (/^CLOSED (?:-1|FFFFFFFF)\s*$/m.test(run('HEX ." CLOSED " MP-CLOSED? . CR'))) {
    run('HEX 1 1 MINE-TAP');
    timing();
    parked();
  }
  const groups = [[], []];
  try {
    run('HEX 0' + (+count).toString(16).toUpperCase() + ' MINE-PAIRS');
    // Each trial has two deadlines of four seconds. Keep USB out of the
    // tap sequence and check progress between groups.
    const end = Date.now() + 8000 * count + 20000;
    for (;;) {
      if (Date.now() > end) throw Error('Timed out waiting for paired samples');
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 4000);
      if (/^LEFT 0\s*$/m.test(run('HEX ." LEFT " MP-LEFT @ . CR'))) break;
    }
    const out = run('HEX MINE-PAIRS.');
    const status = out.match(/^PAIRS (\d+) (\d+) (-?\d+)/m);
    if (!status || +status[1] !== +count || +status[2] || +status[3])
      throw Error('Incomplete paired run ' + (status?.[0] || 'without status'));
    let sample = 0;
    for (const row of out.matchAll(/^MINE ([01]) (\d+) (\d+) (-?\d+) (\d+)/gm)) {
      const [, group, delay, up, drained, pixel] = row.map(Number);
      if (group !== [0, 1, 1, 0][sample % 4]) throw Error('Out of order sample');
      const result = { delay, up, drained, pixel, afterUp: pixel - up };
      groups[group].push(result);
      console.log(JSON.stringify({ sample: ++sample, ...result }));
    }
    if (sample !== +count) throw Error('Missing sample');
  } finally {
    run('HEX MINE-PAIRS-STOP');
  }
  report(groups[0], 'short');
  report(groups[1], 'long');
}
function experiment(name, setter, value, measure) {
  if (value === undefined) return measure();
  const file = 'mine-' + name + '.js';
  const script = source => run('HEX ' + source +
    ' S" VIEW-BOX" WEB-RUN @ DUP AWAIT-INSIDE DROP S" SCRIPT>" WEB-RUN .');
  const set = n => script('S" window.' + setter + '(' + n + ')"');
  execFileSync(process.execPath, [require.resolve('./send.js'), '-n', owner,
    require.resolve('./wasm-bench/' + file) + '=/web/' + file]);
  if (!/^installed\s*$/m.test(script('S" /web/' + file + '" RESOLVE FETCH')))
    throw Error('Could not install ' + name + ' probe');
  try {
    if (set(+value).match(/^minimum (\d+)\s*$/m)?.[1] !== String(+value))
      throw Error('Could not set ' + name + ' minimum');
    measure();
  } finally {
    if (!/^restored\s*$/m.test(set(-1)))
      throw Error(name + ' probe failed to restore the setting. Reload the page.');
  }
}
parked();
if (paired) experiment('button', 'mineButton', button,
  () => experiment('quantum', 'mineQuantum', floor, pairs));
else {
  const samples = [];
  for (let i = 0; i < +count; i++) {
    run('HEX 1 1 MINE-TAP 22E MI-X ! 225 MI-Y !');
    parked(true);
    run('HEX MI-STOP 1 1 ' + (+hold ? (+hold).toString(16).toUpperCase() + ' MINE-HOLD' : 'MINE-TAP'));
    const result = timing();
    samples.push(result);
    console.log(JSON.stringify({ sample: i + 1, ...result }));
    if (i + 1 < +count) parked();
  }
  report(samples);
}
