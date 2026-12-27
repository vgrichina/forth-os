// A reversible diagnostic for tools/mine-reaction.js. Leave Wine's own
// estimate intact so we can compare against the same getter at floor zero.
(() => {
  const wine = wineShell.currentWine;
  const key = '_cooperativeQuantumBlocks';
  const descriptor = Object.getOwnPropertyDescriptor(wine, key);
  if (!descriptor || !descriptor.writable || !descriptor.configurable ||
      window.mineQuantum || window.wineQuantumResults)
    throw Error('Need a cooperative Wine instance without another probe');
  let value = descriptor.value, floor = 0;
  const get = () => Math.max(value, floor);
  window.mineQuantum = n => {
    if (!Number.isInteger(n) || n < -1 || n > 65536) throw Error('Bad quantum floor');
    if (n >= 0) {
      floor = n;
      return 'minimum ' + floor;
    }
    delete window.mineQuantum;
    if (Object.getOwnPropertyDescriptor(wine, key)?.get !== get)
      throw Error('Wine quantum changed during measurement');
    descriptor.value = value;
    Object.defineProperty(wine, key, descriptor);
    return 'restored';
  };
  try {
    Object.defineProperty(wine, key, {
      enumerable: descriptor.enumerable, configurable: true,
      get, set(x) { value = x; }
    });
  } catch (error) {
    delete window.mineQuantum;
    throw error;
  }
  return 'installed';
})();
