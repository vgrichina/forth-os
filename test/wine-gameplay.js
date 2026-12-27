// Optional game-level check for the standard Quake II demo fixture.
// x=70..470 and y=150..320 in a 640×480 frame, above the HUD.
const width = 41, height = 18;

function changed(a, b) {
  let count = 0;
  for (let i = 0; i < a.length; i++) {
    if ([0, 8, 16].some(shift => Math.abs(((a[i] >>> shift) & 255) - ((b[i] >>> shift) & 255)) >= 20))
      count++;
  }
  return count / a.length;
}

module.exports = function (say, profile = () => {}) {
  say(`VARIABLE WINE-KEYS VARIABLE WINE-SEEN
    : WINE-ENTER
      WINE-KEYS @ 2 U< IF WINE-KEYS @ 1+ 3 * WINE-SWAPS @ SWAP U< 0= IF
        P1 @ BOX-SETTLED? IF D 0 6 P1 @ INPUT> IF 1 WINE-KEYS +! THEN THEN THEN THEN ;
    : WINE-KEY 0 6 P1 @ INPUT> IF ." wine-key" ELSE ." wine-busy" THEN ;
    : WINE-OBSERVE MENU-TURNS P1 @ GET> 0= IF .INSIDE ." wine-stopped" EXIT THEN
      WINE-ENTER
      WINE-SWAPS @ WINE-SEEN @ = 0= IF WINE-PIXELS WINE-SWAPS @ WINE-SEEN ! THEN
      ." wine-frame " WINE-SWAPS @ U. WINE-FRAME-DRAWS @ U. WINE-KEYS @ U. ;`, '');

  const status = /wine-frame ([0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+)$/;
  const healthy = s => !/Uncaught|CPU fault|dictionary is full|launchApp\] failed|GpsError|WASM crash|wine-stopped/.test(s);
  let baseline, turned, lastSwap;
  function frames(label, accept) {
    let settle = null;
    let done = false, diagnostic = '', turns = 0;
    const observe = s => {
      if (++turns % 100 === 0) console.log(label + ' waiting, ' + (diagnostic || 'no new frame'));
      if (!healthy(s)) return false;
      const match = status.exec(s);
      if (!match) return false;
      const [swap, draws, keys] = match.slice(1).map(x => parseInt(x, 16));
      if (swap === lastSwap) return true;
      lastSwap = swap;
      const values = /^wine-rgb (.+)$/m.exec(s)?.[1].trim().split(/\s+/).map(x => parseInt(x, 16));
      diagnostic = `swap ${swap}, draws ${draws}, keys ${keys}, samples ${values?.length ?? 0}`;
      if (process.env.WINE_GAMEPLAY_TRACE) console.log(label + ' ' + diagnostic + ' ' + s.slice(-120));
      if (keys !== 2 || draws < 16 || values?.length !== width * height
          || values.some(x => !Number.isInteger(x)) || new Set(values).size < 60) {
        settle = null;
        return true;
      }
      if (baseline) diagnostic += `, baseline delta ${(100 * changed(baseline, values)).toFixed(1)}%`;
      if (turned) diagnostic += `, turned delta ${(100 * changed(turned, values)).toFixed(1)}%`;
      done = !!accept(values, settle);
      settle = values;
      return true;
    };
    say('WINE-OBSERVE', { test() { console.log(label + ' ' + diagnostic); return done; } },
      label, observe, { pending: status, ready: () => done, remaining: 6999 });
  }
  function type(keys) {
    for (const key of keys) {
      say(`MENU-TURNS ${key.charCodeAt(0).toString(16).toUpperCase()} WINE-KEY`,
        /wine-key$/, 'deliver Quake II key ' + JSON.stringify(key), healthy,
        { pending: /wine-busy$/, remaining: 40 });
    }
  }

  frames('Quake II level baseline', (current, previous) => {
    if (!previous || changed(previous, current) > 0.10) return false;
    baseline = current;
    return true;
  });
  profile('play');
  type('`+right\r`');
  frames('Quake II camera turns right', (current, previous) => {
    if (!previous || changed(baseline, previous) < 0.18 || changed(baseline, current) < 0.18) return false;
    turned = current;
    return true;
  });
  type('`-right\r`');
  frames('Quake II camera settles after release', (current, previous) =>
    previous && changed(baseline, current) >= 0.18 && changed(previous, current) <= 0.08);
  profile('stop');
  say('P1 @ KILL-INSIDE BG-CLOSE', '');
};
