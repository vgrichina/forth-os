// Evaluate in an isolated browser page. Same four-argument recurrence as
// kernels.js. Each timed batch returns the same result by a different path.
(function () {
  'use strict';
  const N = 16000;
  function step(x, add, key, tag) { return ((x + add + this.bias) ^ key) + tag | 0; }
  function fixed(x, add, key, tag) { return ((x + add + 41) ^ key) + tag | 0; }
  function forward(...args) { return step.apply(this, args); }
  const target = { bias: 41, step, fixed, forward };
  function arithmetic() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = ((x + (i & 15) + 41) ^ 0x87654321) + i | 0;
    return x >>> 0;
  }
  function inline() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = ((x + (i & 15) + target.bias) ^ 0x87654321) + i | 0;
    return x >>> 0;
  }
  function plain() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = fixed(x, i & 15, 0x87654321, i);
    return x >>> 0;
  }
  function method() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = target.fixed(x, i & 15, 0x87654321, i);
    return x >>> 0;
  }
  function direct() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = target.step(x, i & 15, 0x87654321, i);
    return x >>> 0;
  }
  function rest() {
    let x = 0x12345678;
    for (let i = 0; i < N; i++) x = target.forward(x, i & 15, 0x87654321, i);
    return x >>> 0;
  }
  const work = [arithmetic, inline, plain, method, direct, rest];
  const names = ['constant', 'inline', 'plain', 'method', 'direct', 'rest'];
  const samples = work.map(() => []);
  for (let i = -3; i < 12; i++) {
    for (let j = 0; j < work.length; j++) {
      const at = ((i + 6) + j) % work.length, fn = work[at];
      let sum = 0;
      const start = performance.now();
      for (let r = 0; r < 4; r++) sum += fn();
      const ns = (performance.now() - start) * 1e6 / (4 * N);
      if (sum !== 292191352 * 4) throw Error('Bad call result ' + names[at] + ' ' + sum);
      if (i >= 0) samples[at].push(ns);
    }
  }
  const result = {};
  for (let k = 0; k < names.length; k++) {
    const sorted = samples[k].sort((a, b) => a - b);
    result[names[k]] = Math.round((sorted[5] + sorted[6]) / 2);
  }
  return 'JS-CALLS ' + JSON.stringify(result);
})();
