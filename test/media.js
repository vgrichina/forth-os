#!/usr/bin/env node
// Playback of synthetic local WAV and WebM data in web-os, using Chrome's actual media decoder.
require('./ends');
const fs = require('fs'), { spawn, execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const D = 'build/media-test', W = D + '/page'; fs.mkdirSync(D, { recursive: true });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const say = (ok, ...s) => { console.log(ok ? 'ok  ' : 'FAIL', ...s); failed |= !ok; };
const wav = Buffer.alloc(44 + 16000 * 2);
wav.write('RIFF'); wav.writeUInt32LE(wav.length - 8, 4); wav.write('WAVEfmt ', 8); wav.writeUInt32LE(16, 16);
wav.writeUInt16LE(1, 20); wav.writeUInt16LE(1, 22); wav.writeUInt32LE(8000, 24); wav.writeUInt32LE(16000, 28);
wav.writeUInt16LE(2, 32); wav.writeUInt16LE(16, 34); wav.write('data', 36); wav.writeUInt32LE(wav.length - 44, 40);
for (let i = 0; i < 16000; i++) wav.writeInt16LE(Math.round(Math.sin(i * 2 * Math.PI * 440 / 8000) * 4000), 44 + 2 * i);
const video = D + '/video.webm';
execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'lavfi', '-i', 'color=c=red:s=64x48:r=15:d=1',
  '-f', 'lavfi', '-i', 'color=c=green:s=64x48:r=15:d=1', '-filter_complex', '[0:v][1:v]concat=n=2:v=1:a=0',
  '-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p', video]);
const source = (mime, b) => 'data:' + mime + ';base64,' + b.toString('base64');
fs.writeFileSync(D + '/media.htm', `<!DOCTYPE html><title>Media</title>
<style>body{margin:0;background:white}button{display:block;width:160px;height:40px}video{display:block}</style>
<button id=play>Play</button><video id=v width=160 height=120 muted></video><p id=state>waiting</p>
<script>
const a = new Audio("${source('audio/wav', wav)}"), v = document.getElementById("v");
v.src = "${source('video/webm', fs.readFileSync(video))}";
let ended = 0;
for (const m of [a,v]) m.addEventListener("ended", () => { if (++ended === 2) document.body.style.backgroundColor = "#0000ff"; });
document.getElementById("play").onclick = () => Promise.all([a.play(),v.play()]).then(() => {
  document.body.style.backgroundColor = a.duration > 1 && v.videoWidth === 64 && v.videoHeight === 48 && a.buffered.length > 0 ? "#00ff00" : "#ffff00"; document.getElementById("state").textContent = "playing";
}, e => { document.body.style.backgroundColor = "#ff0000"; document.getElementById("state").textContent = e.name; });
</script>`);
let build = fs.readFileSync('web-os/build.sh', 'latin1').replace('cd "$(dirname "$0")/.."', '').replace('W=build/page', 'W=' + W)
  .replaceAll('build/js.img', W + '/js.img').replace('web-os/sw.js ' + W + '/js.img $W', 'web-os/sw.js $W');
build = build.replace(/^node tools\/ramfat/m, `put web ${D}/media.htm\nnode tools/ramfat`);
fs.writeFileSync(D + '/build.sh', build); execFileSync('sh', [D + '/build.sh']);
fs.mkdirSync(D + '/tools', { recursive: true }); fs.writeFileSync(D + '/tools/web.js', fs.readFileSync('tools/web.js', 'latin1').replace("'../build/page'", "'../page'").replace("(html|js|img)", "(html|js|img|wav)").replace("'.js': 'text/javascript'", "'.js': 'text/javascript', '.wav': 'audio/wav'"));
fs.writeFileSync(W + '/tone.wav', wav);
fs.writeFileSync(W + '/remote-media.html', '<!DOCTYPE html><title>Remote Media</title><style>body{margin:0}button{width:160px;height:40px}</style><button id=play>Play</button><script>const a=new Audio("/tone.wav"); document.getElementById("play").onclick=()=>a.play();</script>');
const { browser } = require('./web.js');
(async () => {
  const server = spawn('node', [D + '/tools/web.js', '0'], { stdio: ['ignore','pipe','inherit'] });
  const port = await new Promise((resolve, reject) => { server.stdout.on('data', b => { const m = String(b).match(/:(\d+)\//); if (m) resolve(m[1]); }); server.on('exit', reject); });
  try {
    await browser(port, async ({ open, see, keys, type, js, send, shot, screen, log }) => {
      const wait = async (f, ms = 15000) => { for (const end = Date.now() + ms; Date.now() < end; await sleep(50)) if (await f()) return true; return false; };
      const state = () => js('typeof forthMedia === "undefined" ? [] : [...forthMedia.values()].map(({el}) => [el.localName, el.readyState, el.currentTime, el.duration, el.paused, el.ended, el.error?.code || 0, el.error?.message || ""])');
      const pixel = (x,y) => js(`[...face.getContext("2d").getImageData(${x},${y},1,1).data].slice(0,3)`);
      await open(); await see('boots', '10Quit'); await keys('f10'); await type('include browser.fth');
      if (!await wait(() => js('face !== canvas && !!face.onpointerdown'), 60000)) throw Error('browser did not open: ' + await screen());
      await keys('q'); await sleep(250);
      await type('s" /web/media.htm" browse-on');
      const loaded = await wait(async () => { const l = await state(); return l.length === 2 && l.every(x => x[1] >= 2); }, 30000);
      say(loaded, 'real audio and video metadata loaded', await state()); if (!loaded) { await shot('media-failed'); return; }
      // Chrome can decode both streams before Forth has painted the page and enabled input.
      say(await wait(async () => { const p = await pixel(240,300); return p[0] > 180 && p[1] < 70 && p[2] < 70; }), 'first video frame painted before tapping Play');
      const r = await js('(r => [r.left,r.top,r.width,r.height])(face.getBoundingClientRect())');
      const point = { x:r[0]+240*r[2]/1080, y:r[1]+60*r[3]/1920 };
      for (const type of ['mousePressed','mouseReleased']) { await send('Input.dispatchMouseEvent', { type, ...point, button:'left', buttons:type==='mousePressed'?1:0, clickCount:1 }); await sleep(60); }
      const playing = await wait(async () => { const l = await state(); return l.length === 2 && l.every(x => x[2] > .12 && !x[4]); });
      say(playing, 'native play advances both media clocks', await state());
      const green = await wait(async () => (await pixel(1000,1500)).join() === '0,255,0', 1500);
      say(green, 'page received successful play promises');
      const red = await wait(async () => { const p = await pixel(240,300); return p[0] > 180 && p[1] < 70 && p[2] < 70; }, 1000);
      say(red, 'decoded video painted on the Forth glass', await pixel(240,300)); await shot('media-playing');
      const ended = await wait(async () => { const l = await state(); return l.length === 2 && l.every(x => x[5]); });
      say(ended, 'both native media objects reached the end', await state());
      say(await wait(async () => (await pixel(1000,1500)).join() === '0,0,255'), 'page received both ended events');
      say(await wait(async () => { const p = await pixel(240,300); return p[0] < 70 && p[1] > 70 && p[2] < 70; }), 'the last decoded green frame remains on the glass', await pixel(240,300));
      await keys('q'); say(await wait(() => js('forthMedia.size===0')), 'leaving the page releases playback');
      await sleep(250); await type('3 SCRIPTS !'); await type('s" http://localhost:' + port + '/remote-media.html" browse-on');
      const remote = await wait(async () => { const l = await state(); return l.length === 1 && l[0][1] >= 2; }, 30000);
      say(remote && await js('[...forthMedia.values()][0].el.src.startsWith("data:audio/wav;base64,")'), 'same-origin media is fetched by Forth and supplied as bytes', await state());
      if (remote) {
        const r = await js('(r => [r.left,r.top,r.width,r.height])(face.getBoundingClientRect())'), point = { x:r[0]+240*r[2]/1080,y:r[1]+60*r[3]/1920 };
        for (const type of ['mousePressed','mouseReleased']) { await send('Input.dispatchMouseEvent', { type, ...point, button:'left', buttons:type==='mousePressed'?1:0, clickCount:1 }); await sleep(60); }
        say(await wait(async () => { const l = await state(); return l.length === 1 && l[0][2] > .1; }), 'the fetched audio really plays', await state());
      }
      await keys('q'); await wait(() => js('forthMedia.size===0')); await type('1 SCRIPTS !');
      say(!log.length, 'no Chrome errors', log.join('\n'));
    });
  } finally { server.kill(); }
})().catch(e => { console.error(e); failed = 1; }).finally(() => process.exit(failed));
