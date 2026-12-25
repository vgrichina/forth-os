#!/usr/bin/env node
// FPS in the browser's normal viewer loop. ARM uses the software GPU of domgl.js;
// js uses the Node VM for 2D and page uses the web-os browser for real WebGL.
// tiles-arm exercises the 2D canvas layer with GPU images in emulated memory.
// Run ./build.sh first (or tools/hex.sh vm/arm64.hex build/bootvm64 for arm alone).
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const D = 'build/fps-test'; fs.mkdirSync(D, { recursive: true });
const src = f => fs.readFileSync(f, 'latin1'), hex = n => '0' + n.toString(16).toUpperCase();
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const say = (ok, ...s) => { console.log(ok ? 'ok  ' : 'FAIL', ...s); failed |= !ok; };
const demos = ['balls', 'cube'].map(name => ({ name, html: src(`web/${name}.htm`) }));
const quiet = { name: 'quiet', html: '<title>Quiet</title><canvas id=c width=30 height=30></canvas><script>document.getElementById("c").getContext("2d").fillRect(0,0,20,20); function tick(){requestAnimationFrame(tick)} tick();</script>' };
const timer = { name: 'timer', html: '<title>Timer</title><canvas id=c width=30 height=30></canvas><script>const g=document.getElementById("c").getContext("2d"); let n=0; const t=setInterval(()=>{g.fillStyle=n%2?"red":"blue";g.fillRect(0,0,30,30);if(++n===40)clearInterval(t)},50);</script>' };
const PRE = `HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED 2DROP ;  VARIABLE CWD VARIABLE WD VARIABLE BUF> : FOUND 2DROP 0 ; : PARENT ; : LOOKUP ; : FETCH ;
NATIVE-ON : 2SWAP ROT >R ROT R> ; : BYTES> MOVE ; : BLANK ERASE ; NATIVE-OFF 2D00000 DP !
`;
// The top right of the buttons is the readout's space. Count its dark pixels in the displayed ring.
const CHECK = `HEX
: FPS-INK ( -- n ) 0  28 FOR GLASS-H BUTTONS-H - 2A + R@ - ROW-AT GLASS-W A0 - 4 * +
  A0 FOR DUP @ FFFFFF AND 808080 U< IF SWAP 1+ SWAP THEN 4 + NEXT DROP NEXT ;
: FPS-SAMPLE ( -- ) CR ." SAMPLE " FPS-RATE @ . FPS-INK . FPS-ENABLED @ . FPS-TEXT$ TYPE CR ;
VARIABLE FPS-STAGE VARIABLE FPS-WHEN VARIABLE FPS-TIME VARIABLE FPS-MODE
: FPS-NEXT ( -- ) 1 FPS-STAGE +! TICKS FPS-WHEN ! ;
: FPS-READY? ( -- f ) FPS-RATE @ IF FPS-INK 0 > ELSE 0 THEN ;
: FPS-TEST-IDLE ( -- )
  NATIVE-OFF IN-TURN @ LEAVING @ OR IF EXIT THEN
  FPS-TIME @ MS-SINCE 7530 > IF ." TIMEOUT " FPS-STAGE @ . FPS-LAST @ . FPS-PENDING @ . CR -1 LEAVING ! EXIT THEN
  FPS-MODE @ 0= IF FPS-TIME @ MS-SINCE 9C4 > IF FPS-SAMPLE -1 LEAVING ! THEN EXIT THEN
  FPS-STAGE @ 0= IF FPS-READY? IF FPS-SAMPLE FPS-NEXT
    FPS-MODE @ 1 = IF FPS-OFF THEN THEN EXIT THEN
  FPS-MODE @ 2 = IF WAKE-AT @ -1 = FPS-RATE @ 0= AND IF FPS-INK 0= IF FPS-SAMPLE -1 LEAVING ! THEN THEN EXIT THEN
  FPS-STAGE @ 1 = IF FPS-WHEN @ MS-SINCE 12C > IF FPS-SAMPLE MENU 3A0 3 MENU-DOES FPS-NEXT THEN EXIT THEN
  FPS-STAGE @ 2 = IF FPS-READY? IF FPS-SAMPLE MENU 3A0 3 MENU-DOES FPS-NEXT THEN EXIT THEN
  FPS-STAGE @ 3 = IF FPS-WHEN @ MS-SINCE 12C > IF FPS-SAMPLE FPS-ON FPS-NEXT THEN EXIT THEN
  FPS-READY? IF FPS-SAMPLE -1 LEAVING ! THEN ;
' FPS-TEST-IDLE 'IDLE !
VARIABLE FPS-END-XT 'DOM-END @ FPS-END-XT !
: FPS-TEST-END ( -- ) CR ." SCRIPTS " AWAKE @ . FRAME? @ . CR .CONSOLE FPS-END-XT @ EXECUTE ;
' FPS-TEST-END 'DOM-END !
: FPS-PAGE ( url u mode -- ) FPS-MODE ! CR ." PAGE " 2DUP TYPE CR FPS-ON 0 FPS-STAGE !
  OPEN-TYPED DROP TICKS FPS-TIME ! EA60 SPENT ! ['] SHOW-CANVAS ['] VIEWER CATCH ?DUP IF ." threw " . CR DROP THEN ;
`;
const TILES_GPU = `HEX NATIVE-ON
VARIABLE TEX> VARIABLE GL-FRESH>
: GL-OPEN A800000 TEX> ! C800000 GL-FRESH> ! -1 ; : GL-OWN EXECUTE ;
: GL-IMAGE ( w h levels kind -- image ) 2DROP TEX> @ >R OVER 4 * 1F + -20 AND DUP R@ 8 + ! OVER * 10 + TEX> +! R@ 4 + ! R@ ! R> ;
: GL-LEVEL ( level image -- a w h line ) NIP DUP 10 + SWAP >R R@ @ R@ 4 + @ R> 8 + @ ;
: GL-FRESH GL-FRESH> @ SWAP GL-FRESH> +! ; : GL-FLOAT 10000 / ;
: GL-USE DROP ; : GL-MESH DROP ; : GL-BATCH 2DROP ; : GL-PLACE DROP ; : GL-SHADED ; : GL-CLEAR DROP ; : GL-BLEND DROP ;
: GL-SHOWN C800000 GL-FRESH> ! -1 ;
NATIVE-OFF
`;
const TILES_PIXEL = `HEX
VARIABLE TPIX-X VARIABLE TPIX-Y
: TILE-PIXEL ( x y -- p ) TPIX-Y ! TPIX-X ! TPIX-X @ TILE-W / COL ! TPIX-Y @ TILE-H / ROW !
  FIND-TILE ?DUP 0= IF -1 EXIT THEN TILE-IMAGE 0 SWAP GL-LEVEL ROT DROP SWAP DROP
  TPIX-Y @ TILE-H MOD * + TPIX-X @ TILE-W MOD 4 * + @ ;
`;
const TILES_CHECK = `HEX
VARIABLE STARTED VARIABLE REF-PIX VARIABLE TEX-PIXELS VARIABLE TEX-LINE
: REF-CORNER ( x y -- f ) 2DUP TILE-PIXEL >R -1 C2D-PATCHING ! >R >R REF-PIX 4 1 1 R> R> PAINT-PAGE 0 C2D-PATCHING ! REF-PIX @ R> = ;
: CHECK-CORNERS ( -- f ) C2D-X @ C2D-Y @ REF-CORNER
  C2D-RIGHT 1- C2D-Y @ C2D-R @ 2 / + REF-CORNER AND
  C2D-X @ C2D-R @ 2 / + C2D-BOTTOM 1- REF-CORNER AND
  C2D-RIGHT C2D-R @ 2 / - C2D-BOTTOM C2D-R @ 2 / - REF-CORNER AND ;
: CHECK-COPY ( -- f ) 0 C2D-IMAGE @ GL-LEVEL TEX-LINE ! 2DROP TEX-PIXELS !
  C2D-SOURCE @ @ TEX-PIXELS @ @ =
  C2D-SW @ C2D-SH @ * 1- 4 * C2D-SOURCE @ + @ C2D-SH @ 1- TEX-LINE @ * C2D-SW @ 1- 4 * + TEX-PIXELS @ + @ = AND ;
: REPORT-TILES ( -- ) TICKS STARTED @ - HZ 2* < IF EXIT THEN CR ." LAYER " C2D-ACTIVE @ . C2D-R @ . FPS-RATE @ .
  C2D-ACTIVE @ IF CHECK-COPY . CHECK-CORNERS . ELSE 0 . 0 . THEN CR -1 LEAVING ! ;
' REPORT-TILES 'IDLE !
: FPS-PAGE ( a u n -- ) DROP CR ." PAGE " 2DUP TYPE CR OPEN-TYPED DROP TICKS STARTED ! BROWSE-GPU ;
`;
const rounded = '<title>Canvas layer</title><style>body{margin:0;background:#204060}canvas{display:block;margin:10px;width:90px;height:60px;border-radius:8px}</style><canvas id=c width=90 height=60></canvas><script>const g=document.getElementById("c").getContext("2d");let n=0;function draw(){g.clearRect(0,0,90,60);g.fillStyle=n++%2?"rgba(255,0,0,0.5)":"rgba(0,255,0,0.5)";g.fillRect(0,0,90,60);requestAnimationFrame(draw)}draw()</script>';
async function vm(cpu) {
  const tiled = cpu === 'tiles-arm', arm = cpu === 'arm' || tiled, d = D + '/' + cpu; fs.mkdirSync(d, { recursive: true });
  const w = (n, s) => (fs.writeFileSync(d + '/' + n, s), d + '/' + n);
  const web = (...l) => l.map(f => [f, src(`web/${f}.fth`)]), engine = (...l) => l.map(f => [f, 'NATIVE-ON\n' + src(`web/${f}.fth`)]);
  const soft = src('test/gpusoft.fth').split(/^(?=\\ --- after glslcpu)/m);
  const sources = [['pre', PRE], ...arm ? [['gpusoft', soft[0]], ...web('glsl64', 'glslpre', 'glsl', 'glsla4', 'glslgpu', 'webgl', 'glslcpu'), ['gpusoft2', soft[1]], ['alone', 'GLSL-ALONE']] : [],
    ...web('gzip', 'url'), ['net', src('test/dom/net.fth')], ...web(...'http html text letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint pictures view'.split(' ')),
    ...engine(arm ? 'js64' : 'jsjs', 'jsheap', 'jsnum', ...arm ? [] : ['jsops'], 'jsval', 'jslex', 'jsparse', 'jsrun', 'jscoro', 'jsgen', 'jslib', 'jspre', 'jshost', 'jsmath', 'jstext', 'jsbytes', 'jsjson', 'jsdate', 'jsasync', 'jsmaps', 'jsproxy', 'jsuni', 'jsregexp', 'jsuri', 'jsbig', 'jsintl', 'jsiter', 'js', ...arm ? ['jsarm'] : [], 'jsmods'),
    ...web('wasm', 'waops', 'domjs', 'dom', 'domout', 'domnet', ...arm ? ['paint64', 'canvas64'] : ['canvasjs', 'canvaspl'], 'path2d', 'canvas2d', 'domcanvas', ...arm ? ['domgl'] : [], 'domapi')];
  // Resolve viewer words before any JavaScript-engine names can hide them.
  const at = sources.findIndex(([n]) => n === 'view');
  sources.splice(at + 1, 0, ['fps-ink', CHECK.slice(0, CHECK.indexOf('VARIABLE FPS-STAGE'))]);
  if (tiled) {
    sources.splice(at + 1, 0, ['tile-gpu', TILES_GPU], ...web('tiles'), ['tile-pixel', TILES_PIXEL]);
    sources.splice(sources.findIndex(([n]) => n === 'domapi'), 0, ...web('gltiles'));
  }
  // As in domgl.js arm, render at one device pixel per CSS pixel for the software GPU.
  const cube = { ...demos[1], html: demos[1].html.replace('<script>', '<script>Object.defineProperty(window,"devicePixelRatio",{value:1});</script><script>') };
  const pages = tiled ? [demos[0], { name: 'rounded', html: rounded },
    { name: 'rounded-static', html: rounded.replace('requestAnimationFrame(draw)', '') },
    { name: 'overlap', html: rounded + '<div style="position:absolute;left:20px;top:20px;width:20px;height:20px;background:green;z-index:2"></div>' },
    { name: 'opacity', html: rounded.replace('<canvas', '<div style="opacity:0.5"><canvas').replace('</canvas>', '</canvas></div>') },
    { name: 'clip', html: rounded.replace('<canvas', '<div style="overflow:hidden;width:60px;height:40px"><canvas').replace('</canvas>', '</canvas></div>') },
    { name: 'downsample', html: rounded.replace('width=90 height=60', 'width=400 height=300') }]
    : [demos[0], ...arm ? [cube] : [], quiet, timer, { name: 'static', html: '<title>Static</title><p>Nothing moves</p>' }];
  const blobs = []; let end = 0;
  const lay = b => { const a = end; blobs.push(b, Buffer.alloc(8 - b.length % 8)); end += b.length + 8 - b.length % 8; return [a, b.length]; };
  const { entries, bytes } = require('./dom/server.js');
  const files = [...entries(pages)].map(([n, e]) => [n, ...lay(bytes(e))]);
  const test = `HEX 4800000 JS-AT ! 2600000 JS-ROOM ! 3 SCRIPTS ! 7800000 CANVAS-AT ! 800000 CANVAS-ROOM ! ${arm ? '10000000 WEBGL-AT ! 2000000 WEBGL-ROOM !' : ''}
${files.map(([n,a,l]) => `S" ${n}" DATA ${hex(a)} + ${hex(l)} SERVED`).join('\n')}
${tiled ? TILES_CHECK : CHECK.slice(CHECK.indexOf('VARIABLE FPS-STAGE'))}
${pages.map(p => `S" http://127.0.0.1:1234/${p.name}/" ${p.name === 'timer' ? 2 : ['quiet', 'static'].includes(p.name) ? 0 : 1} FPS-PAGE`).join('\n')}
CR ." END " .S CR 4 EMIT BYE`;
  const texts = [...sources, ['test', test]].map(([n, s]) => [n, ...lay(Buffer.from(s.replace(/^\\ .*\n/gm, '\n').replace(/ {3,}\\ .*$/gm, '') + '\nDECIMAL\n', 'latin1'))]);
  w('data', Buffer.concat(blobs)); w('quiet.fth', 'HEX 118000 CONSTANT VGA : CRTC 2DROP ;\n'); w('vars.fth', '0 VP !\nHEX\n' + (arm ? '' : 'DISK? DROP\n'));
  w('load.fth', `HEX ${arm ? '4C000000 PHYS' : '4000000'} CONSTANT DATA DECIMAL\n${texts.map(([n,a,l]) => `CR ." ${n}" DATA ${a} + ${l} EVALUATE`).join('\n')}\n`);
  const boot = arm ? 'core boot arm64 lang virt text font console trap room tasks stitch64 stitch' : 'core boot js lang web-os/host text font web-os/screen console web-os/ticks web-os/tasks room source web-os/disk';
  const img = d + '/forth.img'; execFileSync('node', ['tools/cross.js', img, ...boot.split(' ').flatMap(f => [...arm && f === 'text' ? [d + '/quiet.fth'] : [], f.includes('/') ? f + '.fth' : `forth/${f}.fth`]), d + '/vars.fth', d + '/load.fth', ...arm ? ['forth/start.fth'] : []]);
  if (arm) { const boot = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(boot); fs.writeFileSync(img, Buffer.concat([boot, fs.readFileSync(img)])); }
  const own = process.platform === 'darwin' && process.arch === 'arm64';
  const q = arm ? spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', img, '-device', `loader,file=${d}/data,addr=1275068416,force-raw=on`, '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio']) : spawn('node', ['vm/js.js', img, d + '/data']);
  const chunks = [], timeout = setTimeout(() => q.kill('SIGKILL'), 180000); w('live', ''); let tail = '';
  for (const o of [q.stdout,q.stderr]) o.on('data', b => { chunks.push(b); fs.appendFileSync(d + '/live', b); tail = (tail + b.toString('latin1')).slice(-200); if (b.includes(4) || / \? line |CPU fault/.test(tail)) q.kill('SIGKILL'); });
  await new Promise((resolve, reject) => { q.on('close', resolve); q.on('error', reject); }); clearTimeout(timeout);
  const out = Buffer.concat(chunks).toString('latin1').replace(/\r/g, ''); w('out', out);
  // .S after END must be empty. A wrong bounds helper leaked three cells per frame.
  say(/\nEND *\n/.test(out) && !/threw|TIMEOUT| \? line|CPU fault/.test(out), cpu, 'viewer finishes all pages with an empty stack', out.slice(-500));
  const parts = out.split(/\nPAGE http:\S+\n/);
  pages.forEach((p,i) => {
    if (tiled) {
      const sample = /LAYER (-?[0-9A-F]+) ([0-9A-F]+) ([0-9A-F]+) (-?[0-9A-F]+) (-?[0-9A-F]+)/.exec(parts[i+1] || '');
      const [active, radius, rate, copied, corners] = (sample || []).slice(1).map(v => parseInt(v, 16));
      const direct = p.name === 'balls' || p.name.startsWith('rounded');
      say(direct ? active === -1 && radius > 0 && copied === -1 && corners === -1 && (p.name !== 'balls' || rate > 0) : active === 0, cpu, p.name, sample?.[0]);
      return;
    }
    const samples = [...(parts[i+1] || '').matchAll(/SAMPLE ([0-9A-F]+) ([0-9A-F]+) (-?[0-9A-F]+) (\d+) fps/g)].map(m => [...m.slice(1,4).map(v => parseInt(v,16)), +m[4]]);
    const visible = s => s && s[0] > 0 && s[0] <= 120 && s[1] > 0 && s[2] !== 0 && s[0] === s[3];
    const hidden = s => s && s[0] === 0 && s[1] === 0;
    const good = ['quiet','static'].includes(p.name) ? samples.length === 1 && hidden(samples[0]) : p.name === 'timer' ? samples.length === 2 && visible(samples[0]) && hidden(samples[1]) : samples.length === 5 && visible(samples[0]) && hidden(samples[1]) && samples[1][2] === 0 && visible(samples[2]) && hidden(samples[3]) && samples[3][2] === 0 && visible(samples[4]);
    say(good && (p.name !== 'quiet' || /SCRIPTS -1 -1/.test(parts[i+1])), cpu, p.name, JSON.stringify(samples));
  });
}

async function page() {
  const { browser } = require('./web.js');
  const server = spawn('node', ['tools/web.js', '0'], { stdio: ['ignore', 'pipe', 'inherit'] });
  const port = await new Promise((resolve, reject) => {
    server.stdout.on('data', b => { const m = String(b).match(/:(\d+)\//); if (m) resolve(m[1]); });
    server.on('exit', () => reject(Error('web server stopped')));
  });
  try {
    // Verify the server independently of CDP. A navigation timeout otherwise
    // leaves no evidence of whether the browser could reach the boot files.
    for (const [url, name] of [['/', 'index.html'], ['/js.js', 'js.js'], ['/js.img', 'js.img'], ['/disk.img', 'disk.img']]) {
      const res = await fetch(`http://127.0.0.1:${port}${url}`, { signal: AbortSignal.timeout(15000) });
      const bytes = (await res.arrayBuffer()).byteLength;
      if (!res.ok || bytes !== fs.statSync('build/page/' + name).size) throw Error(`web server: ${name}, HTTP ${res.status}, ${bytes} bytes`);
      console.log('page server:', name, bytes, 'bytes');
    }
    let booted = false;
    const exercise = async ({ open, see, keys, type, js, send, shot, screen, log }) => {
      const wait = async (f, ms = 30000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (await f()) return true; return false; };
      console.log('page: navigating to web-os');
      await open();
      if (!(await see('boots', '10Quit')).includes('10Quit')) throw Error('web-os boot did not reach the commander');
      booted = true;
      await keys('f10'); await type('include browser.fth');
      const glass = () => js('face !== canvas && !!face.getContext("2d") && !!face.onpointerdown');
      if (!await wait(glass, 60000)) throw Error('browser did not open: ' + await screen());
      await keys('q'); await sleep(400);
      // The prompt is back; this idle hook reports the live value and lets us invoke the two prompt words.
      await type("hex : fps-test-report wheel fps-rate @ 3f00000 ! fps-enabled @ 3f00004 ! 3f00008 @ ?dup if 0 3f00008 ! 1 = if fps-on else fps-off then then ; ' fps-test-report 'idle !");
      await js('I[0x3f0000c >> 2] = 0');
      await type('fps-test-report 1234 3f0000c !');
      if (!await wait(() => js('I[0x3f0000c >> 2] === 0x1234'), 5000)) throw Error('FPS prompt hook did not run: ' + await screen());
      await js('I[0x3f00008 >> 2] = 0');
      const state = () => js(`(() => {
        const rate = I[0x3f00000 >> 2], enabled = I[0x3f00004 >> 2], c = face.getContext('2d'); let ink = 0;
        if (c && face !== canvas) { const d = c.getImageData(920, 1778, 160, 40).data;
          for (let i = 0; i < d.length; i += 4) if (d[i] < 128 && d[i+1] < 128 && d[i+2] < 128) ink++; }
        return [rate, enabled, ink]; })()`);
      const shown = async () => { const [r,e,i] = await state(); return r > 0 && r <= 120 && e !== 0 && i > 0; };
      const hidden = async enabled => { const [r,e,i] = await state(); return r === 0 && i === 0 && !!e === enabled; };
      const tap = async (x,y) => { const r = await js('(r => [r.left,r.top,r.width,r.height])(face.getBoundingClientRect())');
        for (const type of ['mousePressed','mouseReleased']) { await send('Input.dispatchMouseEvent', { type, x:r[0]+x*r[2]/1080, y:r[1]+y*r[3]/1920, button:'left', buttons:type === 'mousePressed' ? 1 : 0, clickCount:1 }); await sleep(100); } };
      for (const p of demos) {
        await type(`s" /web/${p.name}.htm" browse-on`); say(await wait(shown), 'page', p.name, 'visible readout', await state()); await shot('fps-' + p.name);
        await js('I[0x3f00008 >> 2] = 2'); say(await wait(() => hidden(false)), 'page', p.name, 'FPS-OFF', await state());
        await tap(756,1860); await tap(850,1728); say(await wait(shown), 'page', p.name, 'menu on', await state());
        await tap(756,1860); await tap(850,1728); say(await wait(() => hidden(false)), 'page', p.name, 'menu off', await state());
        await js('I[0x3f00008 >> 2] = 1'); say(await wait(shown), 'page', p.name, 'FPS-ON', await state());
        await keys('q'); await sleep(400);
      }
      await type('s" /web/start.htm" browse-on'); await sleep(1500);
      say(await wait(() => hidden(true)), 'page static: readout gone', await state()); await shot('fps-static'); await keys('q');
      say(!log.length, 'page: no Chrome errors', log.join('\n'));
    };
    for (let attempt = 1; attempt <= 2; attempt++) {
      const host = attempt === 1 ? '127.0.0.1' : 'localhost';
      console.log('page startup attempt', attempt, host);
      try { await browser(port, exercise, host); break; }
      catch (e) {
        if (booted || attempt === 2) throw e;
        console.log('page startup attempt', attempt, 'failed:', e.message, '— retrying with a fresh Chrome profile and the other loopback address');
      }
    }
  } finally { server.kill(); }
}

(async () => {
  for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['arm', 'js']) {
    if (cpu === 'page') await page(); else if (cpu === 'arm' || cpu === 'js' || cpu === 'tiles-arm') await vm(cpu); else throw Error('use arm, js, tiles-arm or page');
  }
  process.exit(failed);
})().catch(e => { console.error(e); process.exit(1); });
