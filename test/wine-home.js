#!/usr/bin/env node
// Run the public page and all its versioned desktop scripts in an isolated ARM page.
// node test/wine-home.js --capture  downloads public assets into build/wine-home.json.
// Add --notepad, --minesweeper or --quake2 to both commands for a full app launch.
// Add --play to exercise Game → Easy and check changing pixels.
// Add --gameplay to verify camera movement in the original first level.
// node test/wine-home.js            repeats the test offline.
// On Apple Silicon the replay uses cooperative native VMs by default.
// Only run trusted local fixtures. TCG=1 selects the full board.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const notepad = process.argv.includes('--notepad');
const mines = process.argv.includes('--minesweeper');
const quake = process.argv.includes('--quake2');
const gameplay = process.argv.includes('--gameplay');
const play = gameplay || process.argv.includes('--play');
if (play && !quake) throw new Error('Use --play or --gameplay with --quake2');
if ([mines, notepad, quake].filter(Boolean).length > 1) throw new Error('Choose one Wine app per run');
const app = quake ? 'quake2_demo' : mines ? 'winmine_wep' : notepad ? 'notepad' : '';
const file = path.resolve(process.env.WINE_FIXTURE || path.join(root,
  'build/wine-' + (quake ? 'quake2' : mines ? 'minesweeper' : app || 'home') + '.json'));
const origin = 'https://berrry.wine/';
function sources(html) {
  const list = /const WINE_RUNTIME_SCRIPTS\s*=\s*Object\.freeze\(\[([\s\S]*?)\]\)/.exec(html);
  if (!list) throw new Error('Wine runtime script list missing');
  const scripts = [...list[1].matchAll(/^\s*"([a-zA-Z0-9._/-]+\.js)"/gm)].map(m => m[1]);
  if (!scripts.includes('host.js')) throw new Error('Wine host missing');
  return ['build-info.js', ...scripts];
}
function capture() {
  if (quake && !process.env.QUAKE2_DATA) throw new Error('Set QUAKE2_DATA to the locally installed Quake II demo data directory');
  const get = (name, encoding = 'utf8') => execFileSync('curl', ['-fsSL', '--proto', '=https', '--max-time', '60', origin + name],
    { encoding, maxBuffer: 8 << 20 });
  const html = get(app ? '?app=' + app : ''), files = { 'build-info.js': get('build-info.js') };
  const version = /window\.WINE_BUILD\s*=\s*"([^"]+)"/.exec(files['build-info.js']);
  if (!version) throw new Error('No release ID');
  for (const name of sources(html).slice(1)) files[name] = get(name + '?v=' + encodeURIComponent(version[1]));
  const assets = {};
  if (app) {
    const binaries = quake ? ['lib/quake2-demo-source.txt', 'lib/quake2-modern-controls.ini']
      : mines ? ['binaries/entertainment-pack/winmine.exe', 'binaries/dlls/msvcrt.dll']
      : ['binaries/notepad.exe', 'binaries/help/notepad.hlp', 'binaries/help/notepad.cnt'];
    const versioned = name => name + '?v=' + encodeURIComponent(version[1]);
    const fonts = ['tahoma', 'tahomabd', 'marlett', 'symbol', 'wingding', 'webdings',
      'ComicRelief-Regular', 'ComicRelief-Bold'];
    for (const family of ['Sans', 'Serif', 'Mono'])
      for (const style of ['Regular', 'Bold', 'Italic', 'BoldItalic'])
        fonts.push('Liberation' + family + '-' + style);
    // The site probes tail calls before picking its runtime. Capture both
    // binaries so a change in engine support doesn't turn into a fake 404.
    for (const name of [versioned('build/wine-assembly.wasm'),
      versioned('build/wine-assembly.compat.wasm'), versioned('src/api_table.json'),
      versioned('fonts/substitutions.json'), ...binaries, ...fonts.map(f => 'fonts/subset/' + f + '.ttf'),
      ...['System', 'MSSansSerif', 'Fixedsys', 'Courier', 'Terminal'].map(f => 'fonts/' + f + '.fon')])
      assets[name] = get(name, null).toString('base64');
    if (quake) captureQuake(assets, path.resolve(process.env.QUAKE2_DATA));
  }
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ html, files, assets, app }));
}

function captureQuake(assets, directory) {
  const prefix = 'test/binaries/candidates/quake-2-demo-installer/installed-extracted/Install/Data/';
  const read = name => fs.readFileSync(path.join(directory, name));
  const put = (name, bytes) => { assets[prefix + name] = bytes.toString('base64'); };
  function addTree(relative) {
    for (const entry of fs.readdirSync(path.join(directory, relative), { withFileTypes: true })) {
      const name = relative + '/' + entry.name;
      if (entry.isDirectory()) addTree(name);
      else if (entry.isFile()) put(name, read(name));
    }
  }
  for (const name of ['quake2.exe', 'baseq2/gamex86.dll', 'ref_gl.dll', 'ref_soft.dll'])
    put(name, read(name));
  for (const name of ['3dfxgl.dll', 'pvrgl.dll'])
    if (fs.existsSync(path.join(directory, name))) put(name, read(name));
  for (const subtree of ['baseq2/players', 'DOCS'])
    if (fs.existsSync(path.join(directory, subtree))) addTree(subtree);
  const pak = 'baseq2/pak0.pak', bytes = read(pak), partBytes = 10 * 1024 * 1024;
  for (let at = 0, part = 0; at < bytes.length; at += partBytes, part++)
    put(pak + '.part' + String(part).padStart(3, '0'), bytes.subarray(at, at + partBytes));
}
if (require.main === module) {
  if (process.argv.includes('--capture')) capture();
  if (!fs.existsSync(file)) throw new Error('Run node test/wine-home.js --capture first');
  execFileSync(process.execPath, ['test/pageinside.js'], { cwd: root, stdio: 'inherit',
    env: { ...process.env, ONE: 'responsive', WINE_FIXTURE: file, WINE_QUAKE2: quake ? '1' : '0',
      WINE_QUAKE_PLAY: play ? '1' : '0', WINE_QUAKE_GAMEPLAY: gameplay ? '1' : '0' } });
}
module.exports = ({ add, say, hex }) => {
  const { html, files, assets, app: fixtureApp } = JSON.parse(fs.readFileSync(process.env.WINE_FIXTURE, 'utf8'));
  const launch = assets && Object.keys(assets).length;
  const id = fixtureApp || (launch ? 'notepad' : '');
  const gl = process.env.WINE_QUAKE2 === '1';
  if (process.env.MAC_PROFILE && !launch) throw new Error('MAC_PROFILE needs a fixture with app assets');
  if (gl !== (id === 'quake2_demo') || (gl && !launch))
    throw new Error('Use --quake2 with a populated quake2_demo fixture');
  const page = add(html), names = sources(html);
  const entries = names.map(name => [add(origin + name), add(files[name])]);
  say(`VARIABLE WX ${hex(entries[0][0])} WX ! : W-GET ( a n -- a n code a n ) 2DUP WX @ FILE# ROT OVER < IF DROP 2DROP 2DROP 0 0 0 0 0 EXIT THEN ROT SWAP SAME? 0= IF 2DROP 0 0 0 0 0 EXIT THEN >R >R WX @ 1+ FILE# 2 WX +! C8 R> R> ; ' W-GET 'BOX-GET !`, '');
  say(`PAGE-BOX P1 ! ${gl ? 'P1 @ WINE-GL-IN ' : ''}${launch ? '186A0 P1 @ LIMIT-INSIDE S" 15F90 SPENT !" P1 @ GIVE' : ''} S" ${origin}${launch ? '?app=' + id : ''}" P1 @ PAGE-ADDRESS! . ${hex(page)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 168 250 8 P1 @ INPUT> . MENU-TURNS`, '-1 -1 -1 -1', 'Wine document loads');
  for (const name of names)
    say('P1 @ GET> . GET-CODE @ . 0 0 0 P1 @ INPUT> .', /^-1 C8 [\s\S]*-1$/, 'Wine ' + name,
      s => !/Uncaught|dictionary is full|too much code|CPU fault/.test(s));
  if (launch) return launchApp({ id, assets, add, say, hex });
  const probe = add(`(() => {
    const start = document.getElementById('start-btn'), menu = document.getElementById('start-menu');
    const icons = document.querySelectorAll('.desktop-icon').length;
    const canvas = document.getElementById('screen');
    console.log('desktop', icons, canvas.width, canvas.height);
    if (typeof window.StorageImports?.createStorageImports !== 'function') return false;
    if (!icons || !canvas.getContext('2d') || canvas.width >= canvas.height) return false;
    if (start.getBoundingClientRect().bottom > innerHeight || innerHeight !== 592) return false;
    // Keep the populated desktop alive during a large contiguous allocation.
    const bytes = new Uint8Array(32 * 1024 * 1024);
    bytes[bytes.length - 1] = 123;
    if (bytes[bytes.length - 1] !== 123) return false;
    start.click();
    const link = menu.querySelector('a[href="apps/"]');
    if (!menu.classList.contains('open') || !link || link.getBoundingClientRect().height <= 0) return false;
    start.click();
    return !menu.classList.contains('open') && menu.getBoundingClientRect().height === 0;
  })()`);
  say(`MENU-TURNS ${hex(probe)} FILE# P1 @ SCRIPT> . P1 @ KILL-INSIDE`,
    /^(?:\[resize\][^\n]*\n)*desktop [1-9]\d* \d+ \d+\s+true\s+-1$/, 'Wine desktop, canvas and Start menu');
};

// Serve raw responses through the normal browser request port. Unknown URLs
// (including the optional bundle service) return 404. The page does its own
// Wasm loading, host linking, program launch, event processing and rendering.
function launchApp({ id, assets, add, say, hex }) {
  const profile = require('../mac/profile')({add, say, hex});
  const entries = Object.entries(assets).map(([name, data]) =>
    [add(origin + name), add(Buffer.from(data, 'base64'))]);
  say(': W-MATCH ( a u i -- a u f ) >R 2DUP R> FILE# ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;', '');
  say(`: W-ASSET ${hex(entries[0][0])} ${hex(entries.length)} FOR DUP >R W-MATCH IF R> 1+ R> DROP ROT ROT >R >R FILE# C8 R> R> EXIT THEN R> 2 + NEXT DROP >R >R 0 0 194 R> R> ; ' W-ASSET 'BOX-GET !`, '');
  profile('app');
  if (id === 'quake2_demo') return checkQuake({ add, say, hex, profile });
  for (let i = 0; i < (id === 'winmine_wep' ? 140 : 80); i++)
    say('MENU-TURNS P1 @ GET> .', /-1$/, null, s => !/Uncaught|CPU fault|dictionary is full|launchApp\] failed/.test(s));
  if (id === 'winmine_wep') return checkMinesweeper({ add, say, hex, profile });
  const check = expected => hex(add(`(() => {
    const windows = Object.values(wineShell.renderer.windows);
    const win = windows.find(w => w.visible && /Notepad/.test(w.title));
    if (!win || !win.wasm || document.body.classList.contains('app-booting')) return false;
    const e = win.wasm.exports, edit = e.get_focus_hwnd();
    if (!edit || edit === win.hwnd || e.get_edit_text_len(edit) !== ${expected.length}) return false;
    const address = e.guest_alloc(32), n = e.get_edit_text(edit, address, 32);
    const bytes = new Uint8Array(e.memory.buffer, e.guest_to_wasm(address), n);
    return String.fromCharCode(...bytes) === ${JSON.stringify(expected)};
  })()`));
  say(`MENU-TURNS ${check('')} FILE# P1 @ SCRIPT> .`, /true\s+-1$/, 'site launched Notepad and focused its edit control');
  say('78 96 5 P1 @ INPUT> MENU-TURNS . 1 P1 @ PAGE-WANTS .', /(?:^|\s)-1 -1$/, 'tap requests the phone keyboard');
  say('46 QUEUE-PAGE-KEY 6F QUEUE-PAGE-KEY 8 QUEUE-PAGE-KEY -1 PORT-HELD ! 1 PAGE-HURRY ! P1 @ PAGE-KEY> . 0 PORT-HELD ! KEY-TAIL @ KEY-HEAD @ - .',
    '0 3', 'busy browser keeps all three queued keys');
  for (const text of ['F', 'Fo', 'F'])
    say(`P1 @ PAGE-KEY> . MENU-TURNS MENU-TURNS ${check(text)} FILE# P1 @ SCRIPT> .`, /true\s+-1$/, 'browser key reaches the real Notepad buffer (' + text + ')');
  profile('stop');
  say('PAGE-KEY? . P1 @ KILL-INSIDE', '0', 'no queued key left');
}

function checkMinesweeper({ add, say, hex, profile }) {
  // Read the logical canvas. The site's phone view zooms the window to fit
  // the viewport, so input coordinates are different from bitmap coordinates.
  const board = hex(add(`(() => {
    const win = Object.values(wineShell.renderer.windows).find(w => w.visible && w.title === 'Minesweeper');
    if (!win || document.body.classList.contains('app-booting')) return 'loading';
    const ctx = document.getElementById('screen').getContext('2d');
    const pixels = ctx.getImageData(win.x + 15, win.y + 96, 128, 128).data;
    let raised = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
      const i = ((16 * y + 6) * 128 + x * 16) * 4;
      if (pixels[i] > pixels[i + 32] && pixels[i + 32] > pixels[i + 60]) raised++;
    }
    return raised;
  })()`));
  const healthy = s => !/Uncaught|CPU fault|dictionary is full|launchApp\] failed/.test(s);
  const observe = `MENU-TURNS MENU-TURNS MENU-TURNS MENU-TURNS ${board} FILE# P1 @ SCRIPT> .`;
  say(observe, /\b64\s+-1$/, 'Minesweeper paints 64 raised cells', healthy,
    { pending: /\b(?:loading|0)\s+-1$/, remaining: 60 });
  profile('play');
  say('CLEAR-PAGE-TOUCHES B4 16B 1 QUEUE-PAGE-TOUCH B4 16B 3 QUEUE-PAGE-TOUCH B4 16B 5 QUEUE-PAGE-TOUCH -1 PORT-HELD ! 1 PAGE-HURRY ! P1 @ PAGE-TOUCH> . 0 PORT-HELD ! TOUCH-TAIL @ TOUCH-HEAD @ - .',
    '0 3', 'busy page retains finger down, release and tap');
  say('P1 @ PAGE-TOUCH> P1 @ PAGE-TOUCH> AND P1 @ PAGE-TOUCH> AND . PAGE-TOUCH? .', /(?:^|\s)-1 0$/, 'deliver the gesture once in order', healthy);
  for (let i = 0; i < 16; i++) say('MENU-TURNS', /^[\s\S]*$/, null, s => !/Uncaught|CPU fault/.test(s));
  say(observe, /\b([1-9]|[1-5]\d|6[0-3])\s+-1$/, 'touch reveals cells and leaves the board visible', healthy,
    { pending: /\b64\s+-1$/, remaining: 30 });
  profile('stop');
  say('P1 @ KILL-INSIDE', '');
}

function checkQuake({ add, say, hex, profile }) {
  if (process.env.WINE_QUAKE_GAMEPLAY === '1') return require('./wine-gameplay.js')(say, profile);
  const play = process.env.WINE_QUAKE_PLAY === '1';
  // Compare sparse RGB samples on the site's visible compositor canvas. A
  // driver copy alone could be an empty buffer or an unchanged frame.
  const pixels = hex(add(`(() => {
    const renderer = wineShell.renderer;
    const win = Object.values(renderer.windows).find(
      w => w.visible && /Quake/i.test(w.title) && w._gpuFrameLayer?.api === 'gl-gps');
    if (!win) return 'waiting for the GL window';
    const { canvas, ctx } = renderer, colors = new Set();
    let hash = 0;
    for (let y = 1; y < 10; y++) for (let x = 1; x < 12; x++) {
      const p = ctx.getImageData((x * canvas.width / 12) | 0,
        (y * canvas.height / 10) | 0, 1, 1).data;
      const rgb = (p[0] << 16) | (p[1] << 8) | p[2];
      colors.add(rgb);
      hash = (hash * 31 + rgb) | 0;
    }
    return ['quake-pixels', canvas.width, canvas.height, colors.size, hash >>> 0].join(' ');
  })()`));
  say('VARIABLE WINE-LAST 0 WINE-LAST ! VARIABLE WINE-KEYS 0 WINE-KEYS !', '');
  if (play) {
    // Ordinary Enter presses select Game and then Easy in the original menu.
    // Wait for an idle input port and submit each press once.
    say(`: WINE-ENTER
      WINE-KEYS @ 2 U< IF WINE-KEYS @ 1+ 3 * WINE-SWAPS @ SWAP U< 0= IF
        P1 @ BOX-SETTLED? IF D 0 6 P1 @ INPUT> DROP 1 WINE-KEYS +! THEN THEN THEN ;`, '');
  }
  say(`: WINE-SAMPLE WINE-SWAPS @ DUP WINE-LAST @ = IF DROP EXIT THEN WINE-LAST ! ${pixels} FILE# P1 @ SCRIPT> DROP ;`, '');
  say(`: WINE-TURN MENU-TURNS P1 @ GET> 0= IF .INSIDE ." quake-stopped" EXIT THEN WINE-SAMPLE
    ${play ? 'WINE-ENTER ' : ''}WINE-SWAPS @ 18 U< IF ." quake-pending " ELSE ." quake-swaps " THEN
    WINE-SWAPS @ U. ." draws " WINE-DRAWS @ U. ." keys " WINE-KEYS @ U. ;`, '');
  const hashes = new Set();
  const postMenuHashes = new Set();
  const totals = /quake-(?:pending|swaps) ([0-9A-F]+) draws ([0-9A-F]+) keys ([0-9A-F]+)$/;
  let samples = 0, lastSample = '';
  const inspect = s => {
    if (/Uncaught|CPU fault|dictionary is full|launchApp\] failed|GpsError|WASM crash|quake-stopped/.test(s)) return false;
    const pixel = /quake-pixels 640 480 (\d+) (\d+)/.exec(s);
    const swap = totals.exec(s)?.[1];
    if (pixel && Number(pixel[1]) > 2 && swap && swap !== lastSample) {
      lastSample = swap;
      if (samples === 0) console.log('Quake II presented its first multicolor WebGL frame');
      samples++;
      hashes.add(pixel[2]);
      // The loading console can also satisfy this palette threshold.
      if (play && Number(pixel[1]) >= 60 && /keys 2$/.test(s)) {
        if (postMenuHashes.size === 0) console.log('Quake II presented a multicolor frame after Game → Easy');
        postMenuHashes.add(pixel[2]);
      }
    }
    return true;
  };
  const ready = s => {
    const done = totals.exec(s);
    return done && parseInt(done[1], 16) >= 24 && parseInt(done[2], 16) >= 24 && hashes.size >= 2 &&
      (!play || (done[3] === '2' && postMenuHashes.size >= 2));
  };
  const passed = { test(s) {
    console.log(`Quake II observed ${samples} multicolor 640×480 samples and ${hashes.size} different pixel hashes`);
    if (play) console.log(`Quake II observed ${postMenuHashes.size} distinct multicolor samples after both Enter events`);
    return ready(s);
  } };
  say('WINE-TURN', passed, 'Quake II WebGL swaps and changing visible pixels', inspect,
    { pending: totals, ready, remaining: play ? 6999 : 4199 });
  profile('stop');
  say('P1 @ KILL-INSIDE BG-CLOSE', '');
}
