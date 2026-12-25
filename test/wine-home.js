#!/usr/bin/env node
// Run the public page and all its versioned desktop scripts in an isolated ARM page.
// node test/wine-home.js --capture  downloads public assets into build/wine-home.json.
// Add --notepad to both commands to launch the site’s own Notepad.
// node test/wine-home.js            repeats the test offline.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const notepad = process.argv.includes('--notepad');
const file = path.join(root, notepad ? 'build/wine-notepad.json' : 'build/wine-home.json');
const origin = 'https://berrry.wine/';
function sources(html) {
  const list = /const WINE_RUNTIME_SCRIPTS\s*=\s*Object\.freeze\(\[([\s\S]*?)\]\)/.exec(html);
  if (!list) throw new Error('Wine runtime script list missing');
  const scripts = [...list[1].matchAll(/^\s*"([a-zA-Z0-9._/-]+\.js)"/gm)].map(m => m[1]);
  if (!scripts.includes('host.js')) throw new Error('Wine host missing');
  return ['build-info.js', ...scripts];
}
function capture() {
  const get = (name, encoding = 'utf8') => execFileSync('curl', ['-fsSL', '--proto', '=https', '--max-time', '60', origin + name],
    { encoding, maxBuffer: 8 << 20 });
  const html = get(notepad ? '?app=notepad' : ''), files = { 'build-info.js': get('build-info.js') };
  const version = /window\.WINE_BUILD\s*=\s*"([^"]+)"/.exec(files['build-info.js']);
  if (!version) throw new Error('No release ID');
  for (const name of sources(html).slice(1)) files[name] = get(name + '?v=' + encodeURIComponent(version[1]));
  const assets = {};
  if (notepad) {
    const versioned = name => name + '?v=' + encodeURIComponent(version[1]);
    const fonts = ['tahoma', 'tahomabd', 'marlett', 'symbol', 'wingding', 'webdings',
      'ComicRelief-Regular', 'ComicRelief-Bold'];
    for (const family of ['Sans', 'Serif', 'Mono'])
      for (const style of ['Regular', 'Bold', 'Italic', 'BoldItalic'])
        fonts.push('Liberation' + family + '-' + style);
    for (const name of [versioned('build/wine-assembly.compat.wasm'), versioned('src/api_table.json'),
      versioned('fonts/substitutions.json'), 'binaries/notepad.exe', 'binaries/help/notepad.hlp',
      'binaries/help/notepad.cnt', ...fonts.map(f => 'fonts/subset/' + f + '.ttf'),
      ...['System', 'MSSansSerif', 'Fixedsys', 'Courier', 'Terminal'].map(f => 'fonts/' + f + '.fon')])
      assets[name] = get(name, null).toString('base64');
  }
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ html, files, assets }));
}
if (require.main === module) {
  if (process.argv.includes('--capture')) capture();
  if (!fs.existsSync(file)) throw new Error('Run node test/wine-home.js --capture first');
  execFileSync(process.execPath, ['test/pageinside.js'], { cwd: root, stdio: 'inherit',
    env: { ...process.env, ONE: 'responsive', WINE_FIXTURE: file } });
}
module.exports = ({ add, say, hex }) => {
  const { html, files, assets } = JSON.parse(fs.readFileSync(process.env.WINE_FIXTURE, 'utf8'));
  const launch = assets && Object.keys(assets).length;
  const page = add(html), names = sources(html);
  const entries = names.map(name => [add(origin + name), add(files[name])]);
  say(`VARIABLE WX ${hex(entries[0][0])} WX ! : W-GET ( a n -- a n code a n ) 2DUP WX @ FILE# ROT OVER < IF DROP 2DROP 2DROP 0 0 0 0 0 EXIT THEN ROT SWAP SAME? 0= IF 2DROP 0 0 0 0 0 EXIT THEN >R >R WX @ 1+ FILE# 2 WX +! C8 R> R> ; ' W-GET 'BOX-GET !`, '');
  say(`PAGE-BOX P1 ! ${launch ? '186A0 P1 @ LIMIT-INSIDE S" 15F90 SPENT !" P1 @ GIVE' : ''} S" ${origin}${launch ? '?app=notepad' : ''}" P1 @ PAGE-ADDRESS! . ${hex(page)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 168 250 8 P1 @ INPUT> . MENU-TURNS`, '-1 -1 -1 -1', 'Wine document loads');
  for (const name of names)
    say('P1 @ GET> . GET-CODE @ . 0 0 0 P1 @ INPUT> .', /^-1 C8 [\s\S]*-1$/, 'Wine ' + name,
      s => !/Uncaught|dictionary is full|too much code|CPU fault/.test(s));
  if (launch) return launchNotepad({ assets, add, say, hex });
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
function launchNotepad({ assets, add, say, hex }) {
  const entries = Object.entries(assets).map(([name, data]) =>
    [add(origin + name), add(Buffer.from(data, 'base64'))]);
  say(': W-MATCH ( a u i -- a u f ) >R 2DUP R> FILE# ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;', '');
  say(`: W-ASSET ${hex(entries[0][0])} ${hex(entries.length)} FOR DUP >R W-MATCH IF R> 1+ R> DROP ROT ROT >R >R FILE# C8 R> R> EXIT THEN R> 2 + NEXT DROP >R >R 0 0 194 R> R> ; ' W-ASSET 'BOX-GET !`, '');
  for (let i = 0; i < 80; i++)
    say('MENU-TURNS P1 @ GET> .', /-1$/, null, s => !/Uncaught|CPU fault|dictionary is full|launchApp\] failed/.test(s));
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
  say('78 96 5 P1 @ INPUT> . MENU-TURNS 1 P1 @ PAGE-WANTS .', /^-1\s+[\s\S]*-1$/, 'tap requests the phone keyboard');
  say('46 QUEUE-PAGE-KEY 6F QUEUE-PAGE-KEY 8 QUEUE-PAGE-KEY -1 PORT-HELD ! 1 PAGE-HURRY ! P1 @ PAGE-KEY> . 0 PORT-HELD ! KEY-TAIL @ KEY-HEAD @ - .',
    '0 3', 'busy browser keeps all three queued keys');
  for (const text of ['F', 'Fo', 'F'])
    say(`P1 @ PAGE-KEY> . MENU-TURNS MENU-TURNS ${check(text)} FILE# P1 @ SCRIPT> .`, /true\s+-1$/, 'browser key reaches the real Notepad buffer (' + text + ')');
  say('PAGE-KEY? . P1 @ KILL-INSIDE', '0', 'no queued key left');
}
