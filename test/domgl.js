#!/usr/bin/env node
// getContext("webgl") for scripts, web/domgl.fth: in web-os in headless Chrome, where the WG- words are those of
// web-os/sys/webgl.fth over Chrome's WebGL. Pages: web/cube.htm .. and the checks in test/domgl/*.htm, which say themselves
// in the title what came out. Screenshots: build/shots/domgl-*.png
//   ARM_ONLY=1 WINE_GPS_DUMP=/path/to/capture.gps node test/domgl.js arm wine-replay
//   GL_BINDING_BENCH=1 times the ARM bindings and Wine replay fixtures.
//   Wine capture uses its matching source tree at WINE_ROOT (default ../wine-assembly).
//   test/domgl.js [page ..]          test/domgl.js arm [cube|plasma|small ..]: on the emulated ARM, see arm()
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const D = 'build/domgl-test'; fs.mkdirSync(D, { recursive: true });
let failed = 0; const say = (ok, ...what) => { console.log(ok ? "ok  " : "FAIL", ...what); failed |= !ok; return ok; };
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CHECKS = fs.existsSync('test/domgl') ? fs.readdirSync('test/domgl').filter(n => n.endsWith('.htm')).sort() : [];
const ARM = process.argv.includes('arm'), only = process.argv.slice(2).filter(a => a !== 'arm');

async function main() {
  fs.mkdirSync('build/out', { recursive: true });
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
    const look = (y0 = 0, h = 1700) => js(`(() => { const d = glass(0, ${y0}, 1080, ${h}); let h = 0; const k = {}, faces = {}; for (let i = 0; i < d.length; i += 4) { h = h * 31 + d[i] + d[i + 1] * 7 + d[i + 2] * 13 | 0;
      const c = (d[i] > 180 ? 'R' : d[i] > 60 ? 'r' : '-') + (d[i + 1] > 180 ? 'G' : d[i + 1] > 60 ? 'g' : '-') + (d[i + 2] > 180 ? 'B' : d[i + 2] > 60 ? 'b' : '-'); k[c] = (k[c] || 0) + 1;
      if (d[i] >= 73 && d[i+1] >= 73 && d[i+2] >= 73) {
        const bit = v => v >= 252 ? 1 : v <= 80 ? 0 : 8;
        const mask = bit(d[i]) + 2 * bit(d[i+1]) + 4 * bit(d[i+2]);
        if (mask > 0 && mask < 7) faces[mask] = (faces[mask] || 0) + 1;
      }
    } return [h, k, faces]; })()`);
    await type('include browser.fth'); if (!say(await up(60000), 'web-os: the browser is there')) { console.log(await screen()); return; } await still();
    await keys('q'); await sleep(300); await type(": said over c@ 111 = if 2drop exit then cr type ;  ' said 'logged !");
    if (process.env.HAND) { await type('s" /web/' + (only[0] || 'cube') + '.htm" browse-on'); await up(); await sleep(3000); await shot('domgl-hand'); await keys('q'); await sleep(500);
      for (const l of process.env.HAND.split(';;')) { await type(l); await sleep(1500); } console.log(await screen()); return; }
    if (!only.length || only.includes('cube')) {
      await type('s" /web/cube.htm" browse-on'); if (!say(await up(), 'cube: the page')) console.log(await screen());
      // The first canvas may still be blank. Check all six actual face colors
      // (including cyan, magenta and yellow) before sampling animation.
      const visible = frame => Object.values(frame[2]).filter(n => n > 2000).length >= 2;
      let one = await look();
      for (const end = Date.now() + 10000; !visible(one) && Date.now() < end;) { await sleep(100); one = await look(); }
      const two = (await sleep(700), await look()); await shot('domgl-cube');
      say(one[0] !== two[0], 'cube: it turns, by JavaScript', JSON.stringify(one[1]));
      say(visible(one), 'cube: faces of its colors are seen');
      // a finger stops it and turns it
      await mouse('mousePressed', 540, 700); await sleep(400); const held = await look(); await sleep(400); const held2 = await look();
      say(held[0] === held2[0], 'cube: held, it stands still');
      for (let i = 1; i <= 8; i++) { await mouse('mouseMoved', 540 + i * 30, 700); await sleep(40); } await sleep(300);
      say((await look())[0] !== held2[0], 'cube: a finger turns it'); await mouse('mouseReleased', 780, 700);
      console.log('     ', await forth('page-address type'), '\n' + await screen());
    }
    if (only.includes('boxes')) {
      // Inspect the compositor's own frame, before the host presents it.
      await type("hex : box-test gl-prepare 0 most-gl for r@ 1- entry gl-eligible? if 1+ then next 3f00000 ! ; ' box-test 'before-tiles ! decimal");
      await type('s" /web/boxes.htm" open-typed drop browse-gpu');
      const ready = async expected => {
        for (const end = Date.now() + 30000; Date.now() < end; await sleep(50)) {
          if (await js('typeof gl !== "undefined" && !!gl && face !== canvas && I[0x3f00000 >> 2] === ' + expected)) return true;
        }
        return false;
      };
      say(await ready(1), 'boxes: one direct canvas and one rounded fallback');
      const sample = () => js(`new Promise(resolve => {
        const p = picture;
        picture = () => {
          const last = I[0x10B0A4 >> 2]; p();
          if (I[0x10B0A4 >> 2] === last) return;
          const colors = [[35, 60], [55, 70], [100, 100], [35, 276], [100, 350], [35, 35]].map(([x,y]) => {
            const d = new Uint8Array(4); gl.readPixels(x, 1919-y, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, d); return [...d.slice(0,3)];
          });
          picture = p; resolve(colors);
        };
        setTimeout(() => { picture = p; resolve([]); }, 10000);
      })`);
      const pixels = await sample();
      say(JSON.stringify(pixels.slice(0, 3)) === JSON.stringify([[0,0,255],[0,255,0],[255,0,0]]), 'boxes: blue border, green padding, red content', JSON.stringify(pixels));
      say(JSON.stringify(pixels.slice(3, 5)) === JSON.stringify([[255,255,255],[255,0,0]]), 'boxes: rounded fallback retains its background and image');
      await shot('domgl-boxes-gpu');
      say(await ready(0), 'boxes: changing border radius disables direct composition');
      const changed = await sample();
      say(JSON.stringify(changed[2]) === JSON.stringify([255,0,0]) && JSON.stringify(changed[5]) === JSON.stringify([255,255,255]), 'boxes: updated fallback has a rounded corner and current image', JSON.stringify(changed));
      await keys('q'); await sleep(500);
      return;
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
// arm: our pages and known demos on the emulated ARM, the whole browser in one image: DOM, JavaScript, webgl.fth with glslcpu.fth
// drawing (test/gpusoft.fth stands for the GPU). Time stands still in the pages but for their frames, devicePixelRatio is 1, Math.random
// the same each time; after K frames each reads 12 x 12 pixels of its first canvas, and Chrome does the same with the same page from the
// same server.   test/domgl.js arm [cube|plasma|small|mdn|toy|crate|sparks|wire|stencil ..]
// mdn: MDN's tutorial "Using textures in WebGL" (sample6 of github.com/mdn/dom-examples, CC0) with gl-matrix 2.8.1 (MIT, its licence in
// the file) from here and not from cdnjs; its three modules as one classic script; mdn-modules: as
// it is, only when asked. The others are ours, written as such demos are.
async function arm() {
  const { entries, bytes, serve } = require('./dom/server.js'), { chrome } = require('./glsl.js'), src = f => fs.readFileSync(f, 'latin1'), hex = n => '0' + n.toString(16).toUpperCase();
  const own = process.arch === 'arm64' && process.platform === 'darwin', A = D + '/arm'; fs.mkdirSync(A, { recursive: true });
  const look = k => `<script>(() => { let t = 0, n = 0, q = []; const said = window.said = [], log = console.log; console.log = (...a) => { said.push(a.join(' ')); log(...a); };
  try { performance.now = () => t; } catch (e) {} let seed = 1; Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647; try { Object.defineProperty(window, 'devicePixelRatio', { value: 1 }); } catch (e) {} window.requestAnimationFrame = f => { q.push(f); return q.length; };
  const look = () => { const c = document.querySelector("canvas"), gl = c.getContext("webgl"), w = gl.drawingBufferWidth, h = gl.drawingBufferHeight, d = new Uint8Array(4), s = [];
    for (let j = 0; j < 12; j++) for (let i = 0; i < 12; i++) { gl.readPixels(Math.floor((i + .5) * w / 12), Math.floor((j + .5) * h / 12), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, d); s.push(d[0], d[1], d[2], d[3]); }
    console.log("@pixels " + w + " " + h + " " + s.join(",")); };
  const step = () => { const l = q; q = []; t += 40; n++; for (const f of l) f(t); if (n === ${k}) look(); else setTimeout(step, 0); };
  if (${k}) setTimeout(step, 50); try { console.log("@window " + window.innerWidth + " " + window.innerHeight + " " + (window.devicePixelRatio || 1)); } catch (e) { console.log("@window 0 360 640"); } })();</script>`;
  const M = 'test/domgl/mdn6/', cdn = h => h.replace('https://cdnjs.cloudflare.com/ajax/libs/gl-matrix/2.8.1/', ''),
    mdn = { 'gl-matrix-min.js': src(M + 'gl-matrix-min.js'), 'cubetexture.png': { body: fs.readFileSync(M + 'cubetexture.png') } }, sized = (w, h) => `<style>canvas { width: ${w}px !important; height: ${h}px !important }</style>`, small = sized(160, 120);  // as our CSS has no height: 100% and other vh yet
  const tries = h => JSON.parse(process.env.TRY || '[]').reduce((h, [a, b]) => h.replace(a, b), h);   // TRY='[["text", "other"], ..]': changes to try in the pages
  const replay = [];
  if (only.includes('wine-replay')) {
    const root = require('path').resolve(process.env.WINE_ROOT || '../wine-assembly');
    const dumpPath = process.env.WINE_GPS_DUMP;
    const max = Number(process.env.WINE_GPS_PRESENTS || 1);
    if (!dumpPath || !Number.isSafeInteger(max) || max < 1) throw new Error('Set WINE_GPS_DUMP and optionally a positive WINE_GPS_PRESENTS');
    const stream = require(root + '/lib/gpu-stream');
    const chunks = [], writer = new stream.DumpWriter(bytes => chunks.push(Buffer.from(bytes)));
    let present, frames = 0;
    for (const record of new stream.DumpReader(fs.readFileSync(dumpPath)).records()) {
      writer.writeRecord(record);
      if (record.name === 'PRESENT') {
        present = record.fields;
        if (++frames === max) break;
      }
    }
    if (frames !== max) throw new Error('Replay has fewer than ' + max + ' PRESENT records');
    const dump = Buffer.concat(chunks), files = {};
    for (const name of ['gpu-stream.generated', 'gpu-stream', 'd3d-shader-ir', 'd3d9-shader', 'gpu-backend', 'gpu-stream-webgl'])
      files[name + '.js'] = src(root + '/lib/' + name + '.js');
    const chunkSize = 128 * 1024, parts = Math.ceil(dump.length / chunkSize);
    for (let i = 0; i < parts; i++) files['part-' + i + '.bin'] =
      { status: 200, type: 'bin', body: dump.subarray(i * chunkSize, (i + 1) * chunkSize) };
    const setup = { frames, bytes: dump.length, parts, width: present.w, height: present.h };
    replay.push(['wine-replay', 'test/domgl/fixtures/wine-replay.htm', 0, '<script>const REPLAY = ' + JSON.stringify(setup) + ';</script>', files]);
  }
  const PAGES = [...replay, ['cube', 'web/cube.htm', 6, ''], ['small', 'test/domgl/small.htm', 21, ''], ['plasma', 'web/plasma.htm', 3, small],
    ['mdn', M + 'index.html', 60, '', { 'demo.js': tries(['init-buffers', 'draw-scene', 'webgl-demo'].map(n => src(M + n + '.js').replace(/^(import|export) .*$/gm, '')).join('\n')), ...mdn },
      h => cdn(h).replace('<script src="webgl-demo.js" type="module">', '<script src="demo.js" defer>')],
    ['mdn-modules', M + 'index.html', 60, '', { 'webgl-demo.js': src(M + 'webgl-demo.js'), 'init-buffers.js': src(M + 'init-buffers.js'), 'draw-scene.js': src(M + 'draw-scene.js'), ...mdn }, cdn],
    ['toy', 'test/domgl/classic-toy.htm', 4, small], ['crate', 'test/domgl/classic-textured.htm', 8, ''], ['sparks', 'web/sparks.htm', 12, ''],
    ['detached', 'test/domgl/detached.htm', 0, ''], ['bindings', 'test/domgl/fixtures/bindings.htm', process.env.ARM_ONLY ? 0 : 1, '<script>const bindingIterations = ' +
      (process.env.GL_BINDING_BENCH ? 300 : 2) + ';</script>'], ['lod', 'test/domgl/fixtures/lod.htm', 0, ''], ['blend-state', 'test/domgl/fixtures/blend-state.htm', 0, ''], ['vao', 'test/domgl/vao.htm', 2, ''], ['wire', 'test/domgl/demos/wire.htm', 6, ''], ['stencil', 'test/domgl/demos/stencil.htm', 4, '']]
    .filter(p => only.length ? only.includes(p[0]) : !['mdn', 'mdn-modules'].includes(p[0])).map(([name, f, k, more, files, fix = h => h]) => ({ name, files, selfCheck: !k, html: tries(fix(src(f))).replace(/<script\b/, more + look(k) + '$&') }));
  // the image: as test/dom.js makes it for arm, and the WebGL of the phone with glslcpu.fth for the GPU, first, as gl.fth on the phone (html.fth
  // has another PARSE); names of its own it hides
  const soft = src('test/gpusoft.fth').split(/^(?=\\ --- after glslcpu)/m), web = (...l) => l.map(f => [f, src(`web/${f}.fth`)]), engine = (...l) => l.map(f => [f, 'NATIVE-ON\n' + src(`web/${f}.fth`)]);
  const PRE = `HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;
NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;
NATIVE-OFF 2D00000 DP !
`;
  const sources = [['pre', PRE],
    ['gpusoft', soft[0]], ...web('glsl64', 'glslpre', 'glsl', 'glsla4', 'glslgpu', 'webgl', 'glslcpu'), ['gpusoft2', soft[1]], ['alone', 'GLSL-ALONE'],
    ...web('gzip', 'url'), ['net', src('test/dom/net.fth')], ...web(...'http html text letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint pictures view'.split(' ')),
    ...engine('js64', 'jsheap', 'jsnum', 'jsval', 'jslex', 'jsparse', 'jsrun', 'jscoro', 'jsgen', 'jslib', 'jspre', 'jshost', 'jsmath', 'jstext', 'jsbytes', 'jsjson', 'jsdate', 'jsasync', 'jsmaps', 'jsproxy', 'jsuni', 'jsregexp', 'jsuri', 'jsbig', 'jsintl', 'jsiter', 'js', 'jsmods'),
    ...web('wasm', 'waops', 'waread', 'wadecode', 'warun', 'domjs', 'dom', 'domout', 'domnet', 'paint64', 'canvas64', 'path2d', 'canvas2d', 'domcanvas', 'domgl', 'domapi')];
  const blobs = []; let at = 0; const lay = b => { const a = at; blobs.push(b, Buffer.alloc(8 - b.length % 8)); at += b.length + 8 - b.length % 8; return [a, b.length]; };
  const files = [...entries(PAGES)].map(([n, e]) => [n, ...lay(bytes(e))]);
  const loop = `HEX 4800000 JS-AT !  2600000 JS-ROOM !  3 SCRIPTS !  7800000 CANVAS-AT !  800000 CANVAS-ROOM !  10000000 WEBGL-AT !  2000000 WEBGL-ROOM !
${files.map(([n, a, l]) => `S" ${n}" DATA ${hex(a)} + ${hex(l)} SERVED`).join('\n')}
VARIABLE T0  VARIABLE ENDS  VARIABLE UP  VARIABLE DONE  VARIABLE DONE-AT
: FINISHED? ( a u -- f )
  ${process.env.ARM_ONLY ? 'DUP 4 = IF OVER S" done" SAME? IF 2DROP -1 EXIT THEN THEN' : ''}
  2 < IF DROP 0 ELSE S" @p" SAME? THEN ;
${process.env.GL_BINDING_BENCH ? `VARIABLE BENCH-AT
: BENCH-TAG? ( a u a u -- f ) ROT OVER = IF SAME? ELSE DROP 2DROP 0 THEN ;
: BENCH-SAMPLE ( a u -- ) 2DUP S" @bench-start" BENCH-TAG? IF TICKS BENCH-AT ! THEN
  S" @bench-end" BENCH-TAG? IF ." benchmark " DECIMAL BENCH-AT @ MS-SINCE . HEX ." ms" CR THEN ;
: SAID ( a u -- ) 2DUP BENCH-SAMPLE` : ': SAID ( a u -- )'} 2DUP FINISHED? IF -1 DONE ! TICKS DONE-AT ! THEN 1 EMIT TYPE 2 EMIT CR ;   ' SAID 'LOGGED !
VARIABLE DRAWERS0 'DRAWERS @ DRAWERS0 !   : IS-UP ( -- ) ." up after " T0 @ MS-SINCE . CR  TICKS T0 !  -1 UP !  EA60 SPENT !  DRAWERS0 @ EXECUTE ;   ' IS-UP 'DRAWERS !
: MY-IDLE ( -- ) NATIVE-OFF  DONE @ IF DONE-AT @ MS-SINCE 100 > ELSE 0 THEN T0 @ MS-SINCE ENDS @ > OR IF -1 LEAVING ! THEN ;   ' MY-IDLE 'IDLE !
: AT-END ( -- ) SLEEPS ;   ' AT-END 'DOM-END !
: NO-SHOW ( -- ) 0 MORE ! ;
: PAGE ( url u ends -- ) ENDS ! CR ." PAGE " 2DUP TYPE CR 0 UP ! 0 DONE !  EA60 SPENT !  OPEN-TYPED DROP TICKS T0 ! ['] NO-SHOW ['] VIEWER CATCH ?DUP IF ." threw " . THEN DROP ;
${PAGES.map(p => `S" http://127.0.0.1:1234/${p.name}/" ${hex(+process.env.TIME_PAGE || 240000)} PAGE`).join('\n')}
CR ." END " .S CR 4 EMIT BYE
`;
  const texts = [...sources, ['test', loop]].map(([n, s]) => [n, ...lay(Buffer.from(s.replace(/^\\ .*\n/gm, '\n').replace(/ {3,}\\ .*$/gm, '') + '\nDECIMAL\n', 'latin1'))]);
  const w = (n, t) => (fs.writeFileSync(A + '/' + n, t), A + '/' + n); w('data', Buffer.concat(blobs)); w('quiet.fth', 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n'); w('vars.fth', '0 VP !\nHEX\n');
  w('load.fth', `HEX 4C000000 PHYS CONSTANT DATA DECIMAL\n${texts.map(([n, a, l]) => `CR ." ${n}" DATA ${a} + ${l} EVALUATE`).join('\n')}\n`);
  const img = A + '/forth.img'; execFileSync('node', ['tools/cross.js', img, ...'core boot arm64 lang virt text font console trap room tasks stitch64 stitch'.split(' ').flatMap(f => [...f === 'text' ? [A + '/quiet.fth'] : [], `forth/${f}.fth`]), A + '/vars.fth', A + '/load.fth', 'forth/start.fth']);
  const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm); fs.writeFileSync(img, Buffer.concat([vm, fs.readFileSync(img)]));
  const t0 = Date.now(), q = spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', img, '-device', `loader,file=${A}/data,addr=${0x4C000000},force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { stdio: ['pipe', 'pipe', 'pipe'] });
  const stop = () => q.kill('SIGKILL'); process.on('exit', stop); const b = [], wind = setTimeout(stop, (+process.env.TIME || 900) * 1000); let end, tail = '';
  fs.writeFileSync(A + '/live', ''); for (const o of [q.stdout, q.stderr]) o.on('data', x => { b.push(x); fs.appendFileSync(A + '/live', x); if (x.includes(4)) return stop(); tail = (tail + x.toString('latin1')).slice(-300); if (end || / \? line [0-9A-F]/.test(tail)) { clearTimeout(end); end = setTimeout(stop, 1500); } });
  const out = await new Promise(done => q.on('close', () => { clearTimeout(wind); process.off('exit', stop); done(Buffer.concat(b).toString('latin1').replace(/\r/g, '')); }));
  w('out', out); console.log(`arm: ${((Date.now() - t0) / 1000).toFixed(0)} s, build/domgl-test/arm/out`);
  const parts = out.split(/\nPAGE http:\S+\n/); if (parts.length < 2) { say(false, 'arm: it does not load', out.slice(-800)); return; }
  const said = PAGES.map((p, i) => { const t = parts[i + 1] || ''; return { t, log: [...t.matchAll(/\x01([^\x02]*)\x02/g)].map(m => m[1]) }; });
  if (process.env.ARM_ONLY) {
    for (const [i, page] of PAGES.entries()) {
      const lines = said[i].log;
      const done = lines.indexOf('done');
      const checks = lines.slice(0, done);
      const emulatorErrors = said[i].t.match(/^GPUSOFT:.*$/gm) || [];
      say(page.selfCheck && done >= 0 && checks.some(line => line.startsWith('ok ')) && !emulatorErrors.length &&
        !checks.some(line => /^(FAIL|Uncaught)/.test(line)), 'arm ' + page.name,
        [...lines.filter(line => !line.startsWith('@')), ...emulatorErrors, ...(said[i].t.match(/^benchmark .*$/gm) || [])].join(' | ') || said[i].t.slice(-800));
    }
    return;
  }
  // Chrome, the same pages in a frame of the size that the box has; without antialias, as we have none
  const SHARP = '<script>HTMLCanvasElement.prototype.getContext = (g => function (t, o) { return g.call(this, t, { ...o, antialias: false }); })(HTMLCanvasElement.prototype.getContext);</script>';
  const all = entries(PAGES.map(p => ({ ...p, html: p.html.replace(/<script\b/, SHARP + '$&') }))); all.set('', { status: 200, type: 'html', body: '<!DOCTYPE html><body style="margin: 0">' });
  const srv = require("http").createServer(serve(all, () => srv.address().port)); await new Promise(r => srv.listen(0, '127.0.0.1', r));
  const theirs = []; try { await chrome(async ask => { await ask(`location.href = 'http://127.0.0.1:${srv.address().port}/'`); await sleep(500);
    for (const [i, p] of PAGES.entries()) { const win = said[i].log.find(l => l.startsWith('@window '))?.split(' ') || [0, 360, 640];
    await ask(`(() => { document.body.innerHTML = ''; const f = document.createElement('iframe'); f.style = 'border: 0; width: ${win[1]}px; height: ${win[2]}px'; f.src = '/${p.name}/'; document.body.append(f); return 0; })()`);
    let l; for (let n = 0; n < 200 && !(l = await ask(`(document.querySelector('iframe').contentWindow.said || []).slice()`)).some(s => s.startsWith('@pixels')); n++) await sleep(100); theirs.push(l); } }); } finally { srv.close(); }
  for (const [i, p] of PAGES.entries()) {
    const ours = said[i].log, px = l => l.find(s => s.startsWith('@pixels '))?.split(' '), a = px(ours), c = px(theirs[i]);
    const KNOWN = /Uncaught TypeError: Failed to construct .URL.: Invalid URL/;   // no decodeURIComponent in joined2 12942e7: messages.txt, 17:27
    if (ours.some(l => KNOWN.test(l))) console.log('     known, not ours:', p.name, ours.find(l => KNOWN.test(l)));
    const stop = l => p.selfCheck && /Uncaught the script was stopped/.test(l) && ours.includes('done');
    const other = ours.filter(l => !l.startsWith('@') && !/^(ok|done)\b/.test(l) && !KNOWN.test(l)), wrong = [...ours, ...said[i].t.split('\n')].filter(l => /^(FAIL|Uncaught)|threw|GPUSOFT| \? line/.test(l) && !KNOWN.test(l) && !stop(l));
    if (!say(a && c, `arm ${p.name}: pixels, ours and Chrome's`, a ? '' : said[i].t.slice(-600))) continue;
    const A4 = a[3].split(',').map(Number), C4 = c[3].split(',').map(Number); let off = 0, most = 0;
    for (let k = 0; k < A4.length; k += 4) { const d = Math.max(...[0, 1, 2, 3].map(j => Math.abs(A4[k + j] - C4[k + j]))); most = Math.max(most, d); if (d > 8) off++; }
    say(off <= 3, `arm ${p.name}: ${a[1]} x ${a[2]} (Chrome ${c[1]} x ${c[2]}), ${off} of 144 points more than 8 away, at most ${most}${(m => m ? `, scripts after ${parseInt(m[1], 16)} ms` : '')(said[i].t.match(/up after (\S+)/))}`);
    if (off > 3) for (const [n, X] of [['ours', A4], ['Chrome', C4]]) console.log(`      ${n}:`, Array.from({ length: 12 }, (_, j) => Array.from({ length: 12 }, (_, i) => X.slice((j * 12 + i) * 4, (j * 12 + i) * 4 + 3).map(v => (v >> 4).toString(16)).join('')).join(' ')).reverse().join('\n         '));
    say(!wrong.length, `arm ${p.name}: no errors`, wrong.slice(0, 4).join(' | '), other.length ? '(also: ' + other.slice(0, 3).join(' | ') + ')' : '');
  }
}

(ARM ? arm() : main()).then(() => { console.log(failed ? 'FAILED' : 'all right'); process.exit(failed ? 1 : 0); }, e => { console.log('FAIL', e.stack); process.exit(1); });
