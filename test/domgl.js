#!/usr/bin/env node
// getContext("webgl") for scripts, web/domgl.fth: in web-os in headless Chrome, where the WG- words are those of
// web-os/sys/webgl.fth over Chrome's WebGL. Pages: web/cube.htm .. and the checks in test/domgl/*.htm, which say themselves
// in the title what came out. Screenshots: build/shots/domgl-*.png
//   test/domgl.js [page ..]
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const D = 'build/domgl-test'; fs.mkdirSync(D, { recursive: true });
let failed = 0; const say = (ok, ...what) => { console.log(ok ? "ok  " : "FAIL", ...what); failed |= !ok; return ok; };
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CHECKS = fs.existsSync('test/domgl') ? fs.readdirSync('test/domgl').filter(n => n.endsWith('.htm')).sort() : [];
const only = process.argv.slice(2);

async function main() {
  const W = D + '/page';
  let b = fs.readFileSync('web-os/build.sh', 'latin1').replace('cd "$(dirname "$0")/.."', '').replace('W=build/page', 'W=' + W).replaceAll('build/js.img', W + '/js.img').replace('web-os/sw.js ' + W + '/js.img $W', 'web-os/sw.js $W');
  b = b.replace(/^node tools\/ramfat/m, `put web ${CHECKS.map(n => 'test/domgl/' + n).join(' ')}\nnode tools/ramfat`);
  fs.writeFileSync(D + '/build.sh', b); execFileSync('sh', [D + '/build.sh'], { stdio: ['ignore', 'ignore', 'inherit'] });
  fs.mkdirSync(D + '/tools', { recursive: true }); fs.writeFileSync(D + '/tools/web.js', fs.readFileSync('tools/web.js', 'latin1').replace("'../build/page'", "'../page'"));
  const { browser } = require('./web.js'), server = spawn('node', [D + '/tools/web.js', '0'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise(r => server.stdout.on('data', d => r(String(d).match(/:(\d+)\//)[1])));
  try { await browser(port, async ({ open, see, keys, type, js, shot, send, screen }) => {
    await open(); await see('boots', '10Quit'); await keys('f10');
    await js(`window.glass = (x, y, w, h) => face.getContext('2d').getImageData(x, y, w, h).data`);
    const up = async (ms = 30000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(50)) if (await js(`face !== canvas && !!face.onpointerdown && glass(5, 1915, 1, 1)[0] === 242`)) return true; return false; };
    const still = async () => { for (let last, same = 0, n = 0; same < 8 && n++ < 300; await sleep(25)) { const s = await js('frames'); same = s === last ? same + 1 : 0; last = s; } };
    const at = async (x, y) => { const r = await js('(r => [r.left, r.top, r.width, r.height])(face.getBoundingClientRect())'); return { x: r[0] + x * r[2] / 1080, y: r[1] + y * r[3] / 1920 }; };
    const mouse = async (type, x, y) => send('Input.dispatchMouseEvent', { type, ...await at(x, y), button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 });
    // what Forth says, and the console of the page: LOG-TEXT of dom.fth
    const forth = async s => { await keys('q'); await sleep(300); await type(s); await sleep(500); return (await screen()).split('\n').filter(l => l.trim()).slice(-6).join(' | '); };
    // pixels of the page's colors in a part of the glass: a hash and how many are of each kind
    const look = (y0 = 0, h = 1700) => js(`(() => { const d = glass(0, ${y0}, 1080, ${h}); let h = 0; const k = {}; for (let i = 0; i < d.length; i += 4) { h = h * 31 + d[i] + d[i + 1] * 7 + d[i + 2] * 13 | 0;
      const c = (d[i] > 180 ? 'R' : d[i] > 60 ? 'r' : '-') + (d[i + 1] > 180 ? 'G' : d[i + 1] > 60 ? 'g' : '-') + (d[i + 2] > 180 ? 'B' : d[i + 2] > 60 ? 'b' : '-'); k[c] = (k[c] || 0) + 1; } return [h, k]; })()`);
    await type('include browser.fth'); if (!say(await up(60000), 'web-os: the browser is there')) { console.log(await screen()); return; } await still();
    await keys('q'); await sleep(300); await type(": said over c@ 111 = if 2drop exit then cr type ;  ' said 'logged !");
    if (process.env.HAND) { await type('s" /web/' + (only[0] || 'cube') + '.htm" browse-on'); await up(); await sleep(3000); await shot('domgl-hand'); await keys('q'); await sleep(500);
      for (const l of process.env.HAND.split(';;')) { await type(l); await sleep(1500); } console.log(await screen()); return; }
    if (!only.length || only.includes('cube')) {
      await type('s" /web/cube.htm" browse-on'); if (!say(await up(), 'cube: the page')) console.log(await screen()); await sleep(1500);
      const one = await look(), two = (await sleep(700), await look()); await shot('domgl-cube');
      say(one[0] !== two[0], 'cube: it turns, by JavaScript', JSON.stringify(one[1]));
      say(Object.entries(one[1]).filter(([k, n]) => /[RG][-g][-b]|[-r][G][-b]|[-r][-g]B/.test(k) && n > 2000).length >= 2, 'cube: faces of its colors are seen');
      // a finger stops it and turns it
      await mouse('mousePressed', 540, 700); await sleep(400); const held = await look(); await sleep(400); const held2 = await look();
      say(held[0] === held2[0], 'cube: held, it stands still');
      for (let i = 1; i <= 8; i++) { await mouse('mouseMoved', 540 + i * 30, 700); await sleep(40); } await sleep(300);
      say((await look())[0] !== held2[0], 'cube: a finger turns it'); await mouse('mouseReleased', 780, 700);
      console.log('     ', await forth('page-address type'), '\n' + await screen());
    }
    for (const n of CHECKS.filter(n => !only.length || only.includes(n.replace('.htm', '')))) {
      await type(`s" /web/${n}" browse-on`); await up(); let t = '';
      await sleep(3000); await keys("q"); await sleep(500); t = await screen(); t = t.slice(Math.max(0, t.lastIndexOf("/web/" + n)));
      const KNOWN = /Uncaught TypeError: Failed to construct .URL.: Invalid URL/;   // JS has no decodeURIComponent now: messages.txt, 17:27
      if (KNOWN.test(t)) console.log("     known, not ours:", n, t.match(KNOWN)[0]);
      const lines = t.split('\n').filter(l => /^(ok|FAIL|done|Uncaught)/.test(l.trim()) && !KNOWN.test(l)); const names = t.match(/names (\d+) (-?\d+)/); if (names) { const mine = await js(`(() => { const k = Object.keys(WebGLRenderingContext.prototype).concat(Object.getOwnPropertyNames(WebGLRenderingContext.prototype)).filter((x, i, a) => x[0] >= "A" && x[0] <= "Z" && x === x.toUpperCase() && a.indexOf(x) === i).sort(); let h = 0; for (const x of k) for (const c of x + "=" + WebGLRenderingContext.prototype[x]) h = h * 31 + c.charCodeAt(0) | 0; return k.length + " " + h; })()`); say(mine === names[1] + " " + names[2], "the constants are those of Chrome", names[0], "Chrome:", mine); const theirs = await js(`Object.getOwnPropertyNames(WebGLRenderingContext.prototype).filter(x => x[0] >= "A" && x[0] <= "Z" && x === x.toUpperCase())`); fs.writeFileSync("build/out/chrome-names.txt", theirs.join("\n")); }
      if (!say(/done/.test(t) && !lines.some(l => /^(FAIL|Uncaught)/.test(l.trim())), n, lines.filter(l => !/^ok/.test(l.trim())).join(' | '))) console.log(t.split("\n").map(l => "      " + l).join("\n"), "\n" + (await screen()).split("\n").filter(l => l.trim()).slice(-8).join("\n")); await shot('domgl-' + n.replace('.htm', ''));
    }
  }); } finally { server.kill(); }
}
main().then(() => { console.log(failed ? 'FAILED' : 'all right'); process.exit(failed ? 1 : 0); }, e => { console.log('FAIL', e.stack); process.exit(1); });
