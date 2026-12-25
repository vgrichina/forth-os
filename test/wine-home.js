#!/usr/bin/env node
// Run the public page and all its versioned desktop scripts in an isolated ARM page.
// node test/wine-home.js --capture  downloads public assets into build/wine-home.json.
// node test/wine-home.js            repeats the test offline.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const root = path.resolve(__dirname, '..');
const file = path.join(root, 'build/wine-home.json');
const origin = 'https://berrry.wine/';
function sources(html) {
  const list = /const WINE_RUNTIME_SCRIPTS\s*=\s*Object\.freeze\(\[([\s\S]*?)\]\)/.exec(html);
  if (!list) throw new Error('Wine runtime script list missing');
  const scripts = [...list[1].matchAll(/^\s*"([a-zA-Z0-9._/-]+\.js)"/gm)].map(m => m[1]);
  if (!scripts.includes('host.js')) throw new Error('Wine host missing');
  return ['build-info.js', ...scripts];
}
function capture() {
  const get = name => execFileSync('curl', ['-fsSL', '--proto', '=https', '--max-time', '60', origin + name],
    { encoding: 'utf8', maxBuffer: 8 << 20 });
  const html = get(''), files = { 'build-info.js': get('build-info.js') };
  const version = /window\.WINE_BUILD\s*=\s*"([^"]+)"/.exec(files['build-info.js']);
  if (!version) throw new Error('No release ID');
  for (const name of sources(html).slice(1)) files[name] = get(name + '?v=' + encodeURIComponent(version[1]));
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ html, files }));
}
if (require.main === module) {
  if (process.argv.includes('--capture')) capture();
  if (!fs.existsSync(file)) throw new Error('Run node test/wine-home.js --capture first');
  execFileSync(process.execPath, ['test/pageinside.js'], { cwd: root, stdio: 'inherit',
    env: { ...process.env, ONE: 'responsive', WINE_FIXTURE: file } });
}
module.exports = ({ add, say, hex }) => {
  const { html, files } = JSON.parse(fs.readFileSync(process.env.WINE_FIXTURE, 'utf8'));
  const page = add(html), names = sources(html);
  const entries = names.map(name => [add(origin + name), add(files[name])]);
  say(`VARIABLE WX ${hex(entries[0][0])} WX ! : W-GET ( a n -- a n code a n ) 2DUP WX @ FILE# ROT OVER < IF DROP 2DROP 2DROP 0 0 0 0 0 EXIT THEN ROT SWAP SAME? 0= IF 2DROP 0 0 0 0 0 EXIT THEN >R >R WX @ 1+ FILE# 2 WX +! C8 R> R> ; ' W-GET 'BOX-GET !`, '');
  say(`PAGE-BOX P1 ! S" ${origin}" P1 @ PAGE-ADDRESS! . ${hex(page)} FILE# 1 168 P1 @ SHOW-INSIDE . P1 @ WAKE-PAGE . 168 250 8 P1 @ INPUT> . MENU-TURNS`, '-1 -1 -1 -1', 'Wine document loads');
  for (const name of names)
    say('P1 @ GET> . GET-CODE @ . 0 0 0 P1 @ INPUT> .', /^-1 C8 [\s\S]*-1$/, 'Wine ' + name,
      s => !/Uncaught|dictionary is full|too much code|CPU fault/.test(s));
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
