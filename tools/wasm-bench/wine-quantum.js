// Run in the visible Quake II demo after the first room has settled.
// This is a diagnostic only. See WINE-ENGINE.md for the comparisons.
// Read or stop early with JSON.stringify(window.wineQuantumResults()).
(() => {
  const wine = wineShell.currentWine;
  const target = '_cooperativeQuantumBlocks';
  const method = '_runCooperativeSlice';
  const settings = [0, 1024, 512, 2048, 2048, 512, 1024, 0];
  const descriptor = Object.getOwnPropertyDescriptor(wine, target);
  const ownMethod = Object.getOwnPropertyDescriptor(wine, method);
  const original = wine[method];
  if (window.wineQuantumResults || !descriptor || !descriptor.writable ||
      !descriptor.configurable || typeof original !== 'function') {
    throw Error('Need an idle probe and a running cooperative Wine instance');
  }
  let value = wine[target], index = 0, done = false;
  const results = [];
  const start = performance.now();
  let time = start;
  const make = () => ({
    floor: settings[index], start: Math.round(time - start), calls: 0,
    blocks: 0, main: 0, max: 0, over: 0, over50: 0
  });
  let sample = make(), bins = new Uint32Array(512);
  function percentile(p) {
    let needed = Math.ceil(p * sample.calls);
    for (let i = 0; i < bins.length; i++) if ((needed -= bins[i]) <= 0) return i;
    return -1;
  }
  function restore() {
    if (done) return;
    descriptor.value = value;
    Object.defineProperty(wine, target, descriptor);
    if (ownMethod) Object.defineProperty(wine, method, ownMethod);
    else delete wine[method];
    done = true;
  }
  function finish(now) {
    sample.end = Math.round(now - start);
    sample.p95 = percentile(0.95);
    sample.p99 = percentile(0.99);
    results.push(sample);
    bins = new Uint32Array(512);
    time = now;
    if (++index === settings.length) restore();
    else sample = make();
  }
  window.wineQuantumResults = () => {
    if (!done) finish(performance.now());
    restore();
    delete window.wineQuantumResults;
    return results;
  };
  // Both arms pay for the getter. Keep the adaptive estimate as Wine
  // writes it, including any changes made during the final interval.
  try {
    Object.defineProperty(wine, target, {
      configurable: true,
      enumerable: descriptor.enumerable,
      get() { return Math.max(value, settings[index]); },
      set(x) { value = x; }
    });
    wine[method] = function (budget) {
      try {
        const r = original.call(this, budget);
        sample.blocks += r.blocks;
        sample.calls++;
        bins[Math.min(511, Math.ceil(r.elapsedMs))]++;
        sample.main += Math.round(r.elapsedMs * 1000);
        sample.max = Math.max(sample.max, Math.round(r.elapsedMs));
        if (r.elapsedMs > 1000 / 60) sample.over++;
        if (r.elapsedMs > 50) sample.over50++;
        const now = performance.now();
        if (now - time >= 22000) finish(now);
        return r;
      } catch (error) {
        restore();
        throw error;
      }
    };
    if (wine[method] === original) throw Error('Cannot install Wine slice probe');
  } catch (error) {
    restore();
    delete window.wineQuantumResults;
    throw error;
  }
  return 'measuring';
})();
