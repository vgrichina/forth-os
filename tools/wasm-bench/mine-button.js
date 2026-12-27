// Wine's built-in minimum press time. Zero still waits for the guest
// message pump to observe a press. Keep the physical finger hold separate.
(() => {
  const key = '__waMinButtonHoldMs', renderer = wineShell.renderer;
  if (typeof renderer?.inputHoldDeadlineMs !== 'function' ||
      Number.isFinite(renderer._buttonHoldFloorMs) ||
      key in window || 'mineButton' in window)
    throw Error('Need a renderer without a button hold override');
  let last;
  window.mineButton = ms => {
    if (!Number.isInteger(ms) || ms < -1 || ms > 500) throw Error('Bad button hold');
    if (ms === -1) delete window.mineButton;
    if (last === undefined ? key in window : window[key] !== last)
      throw Error('Button hold changed during measurement');
    if (ms === -1) {
      delete window[key];
      return key in window ? 'still set' : 'restored';
    }
    window[key] = last = ms;
    return 'minimum ' + window[key];
  };
  return 'installed';
})();
