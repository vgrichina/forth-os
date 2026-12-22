#!/usr/bin/env node
// Pages with scripts on the emulated phone, by touch: from the start page to the list of things to do and to the game of
// pairs, as they lie on the disk. And who may run scripts: our own disk, not the network. Pictures: build/canvas-test/phone-*.ppm
//   test/scripts.js [N=1]
const fs = require('fs'); process.chdir(__dirname + '/..');
const { phone, say, sleep, until, failed } = require('./canvas.js'), D = 'build/canvas-test';
const EMOJI = fs.existsSync('build/emoji.bin');                   // tools/emoji.js made it
const DEMOS = ['web/todo.htm', 'web/pairs.htm', "web/balls.htm", "web/cube.htm"];
// a page of the network: its script must not run. pic.htm is what q.test has in canvas.js
const NET = '<!DOCTYPE html><title>Net</title><body style="margin:0;background:#fffbe8"><p id=a>words</p><script>document.body.style.background = "#ff0000"; document.title = "ran"</script>';
(async () => { fs.writeFileSync(D + '/net.htm', NET);
  await phone([...DEMOS.map(f => 'web/=' + f), `web/=${D}/net.htm`, ...EMOJI ? ['web/=build/emoji.bin'] : []], async ({ line, word, still, down, glass, shot, px, to }) => {
    await line('HEX DISK 48 + @ LATEST ! -1 SEEN !');
    // The emulated touch registers hold a snapshot, which a busy script may not poll in 100 ms.
    // Keep one press until the viewer has seen it, then release it once.
    const touch = async (x, y) => {
      down(x, y);
      try {
        if (!await until(async () => await word('HELD @ U.') === '1', 5000)) throw Error(`finger not seen at ${x},${y}`);
      } finally { down(); }
      if (!await until(async () => await word('HELD @ U.') === '0', 5000)) throw Error(`finger not released at ${x},${y}`);
    };
    const tap = async (x, y) => { await touch(x, y); return still(); };
    const atPage = name => until(async () => (await line('PAGE-ADDRESS TYPE')).includes('/web/' + name), 8000);
    const ask = async s => { const t = (await line(`S" ${s}" JS-ASK`)).split(/JS-ASK\s*/).pop().replace(/\s*ok\s*$/, '').trim(); return t; };
    // the middle of an element, in pixels of the glass
    const where = async s => { const m = (await ask(`(e => { const r = e.getBoundingClientRect(); return Math.round((r.left + r.width / 2) * 3) + ' ' + Math.round((r.top + r.height / 2) * 3) })(${s})`)).match(/(-?\d+) (-?\d+)/); return m ? [+m[1], +m[2]] : [0, 0]; };
    const press = async s => tap(...await where(s));
    if (EMOJI) { const n = await word('#EMOJIS @ U.'); say(parseInt(n, 16) > 100, 'emoji: their pictures come from the disk:', n);
      const m = await word('0 CAPITALS ! 1F600 AS-SHOWN U. 1F600 EMOJI# EMOJI-AT 843 + C@ U.'); say(/^F0[0-9A-F]{2} [1-9A-F]/.test(m), 'emoji: a line shows 1F600 as one of them, and its pixels are there:', m); }
    const asleep = await word('AWAKE @ U.'), start = await word('JS-ROOM @ U.'); say(asleep === '0' && parseInt(start, 16) >= 0x2000000, 'scripts: none run in the start page; room for them:', start);
    // the link in the start page, found as a finger finds it
    const link = async name => { await line(`: SEEK2 0 BEGIN DUP PAGE-H < WHILE 0 BEGIN DUP 400 < WHILE 2DUP SWAP LINK-AT-XY ?DUP IF NODE-URL S" ${name}" HOLDS? IF . . 7777 . -1 EXIT THEN THEN 20 + REPEAT DROP 10 + REPEAT DROP 0 ;`);
      const m = (await line('SEEK2 DROP')).match(/([0-9A-F]+) ([0-9A-F]+) 7777/); if (!m) return false; const x = parseInt(m[1], 16), y = parseInt(m[2], 16); await line(`${Math.max(0, y - 600).toString(16)} VIEW-Y ! KEEP-IN`); await still(); await tap(x + 4, y + 4 - parseInt(await word('VIEW-Y @ U.'), 16)); return atPage(name); };
    say(await link('todo.htm'), 'scripts: the start page has a link to the list'); await until(async () => { await sleep(100); return await word('AWAKE @ U.') !== '0'; }, 8000); await sleep(300);
    let b = await still(); shot('todo', b); const title = await ask('document.title'); say(title === 'To do (2)', 'todo: its script has run', title); if (title !== 'To do (2)') { console.log(await line('.CONSOLE')); console.log(await line('WHERE'), await line('PAGE-ADDRESS TYPE')); return; }
    console.log('     ' + (await line('.CONSOLE')).replace(/\s+/g, ' '));
    const text = async () => ask(`[...document.querySelectorAll('li')].map(l => l.className + ':' + l.children[1].textContent).join('|')`);
    await press(`document.querySelector('.box')`); let t = await text(); say(/^done:Tap a box\|:/.test(t), 'todo: a tap on a box', t); shot('todo-done', await still());
    say(await ask(`document.getElementById('left').textContent`) === '1 thing to do', 'todo: and the line below');
    await press(`document.getElementById('what')`); say(await word('TYPING @ U.') === '2', 'todo: a tap on the field brings the keyboard');
    for (const i of [6, 8]) await tap((i % 10) * 108 + 50, 120 + 1160 + 128 * (1 + Math.floor(i / 10)) + 64); shot('todo-keys', await still());
    t = await ask(`document.getElementById('what').value`); say(t === 'uo', 'todo: keys on the glass are typed into it', t);
    await tap(4 * 216 + 100, 1160 + 120 + 128 * 4 + 64); t = await text(); say(/\|:uo$/.test(t), 'todo: Enter adds a line', t); b = await still(); shot('todo-more', b);
    await press(`document.querySelector('[data-show=done]')`); t = await text(); say(t === 'done:Tap a box', 'todo: only what is done', t); await press(`document.querySelector('[data-show=all]')`);
    await press(`document.querySelectorAll('.x')[1]`); t = await text(); say(t === 'done:Tap a box|:uo', 'todo: a line away', t);
    // Back, and the game
    await tap(108, 1860); await sleep(300); say(await word('AWAKE @ U.') === '0', 'scripts: Back: the start page, and its scripts are over');
    say(await link('pairs.htm'), 'pairs: a link'); await until(async () => { await sleep(100); return await word('AWAKE @ U.') !== '0'; }, 8000); await sleep(300); shot('pairs', await still());
    const faces = (await ask(`[...document.querySelectorAll('.card')].map(c => c.dataset.face).join('')`)); say(/^[A-H]{16}$/.test(faces), 'pairs: 16 cards', faces);
    const card = i => press(`document.querySelectorAll('.card')[${i}]`);
    { const j = [...faces].findIndex((c, i) => i && c !== faces[0]); const up = () => ask(`document.querySelectorAll('.up').length`); await card(0); await touch(...await where(`document.querySelectorAll('.card')[${j}]`)); await sleep(150); shot('pairs-two', glass()); const n = await up(); await sleep(1100); say(n === '2' && await up() === '0', 'pairs: two that are not alike are turned back after a while', n); }
    for (const f of new Set(faces)) for (const [i, c] of [...faces].entries()) if (c === f) await card(i);
    t = await ask(`document.getElementById('say').textContent + ' ' + document.getElementById('tries').textContent + ' ' + document.getElementById('clock').textContent`); say(/^All found! 9 tries \d:\d\d$/.test(t) && !/ 0:00$/.test(t), 'pairs: the whole game', t); shot('pairs-end', await still());
    console.log('     ' + (await line('.CONSOLE')).replace(/\s+/g, ' '));
    // balls on a canvas
    await tap(108, 1860); await sleep(300); say(await link("balls.htm"), "balls: a link"); await until(async () => { await sleep(100); return await word("AWAKE @ U.") !== "0"; }, 8000); await sleep(500);
    { const a = glass(); await sleep(300); const c = glass(); shot("balls", c); const many = () => ask("document.getElementById('count').textContent"); say(!a.equals(c), "balls: they move"); const n = await many(), xy = await where("document.querySelector('canvas')");
      down(...xy); await sleep(1500); const d = glass(); shot("balls-held", d); down(); await sleep(200); t = await many(); say(n === "12 balls" && t === "13 balls", "balls: a finger makes one more", n, t);
      // a drag on a canvas that listens is the script's from the first touch: moves and the finger that goes, the page stays where it is
      await ask("globalThis.moves = 0, globalThis.ups = 0, document.querySelector('canvas').addEventListener('pointermove', () => moves++), addEventListener('pointerup', () => ups++), 1");
      const y0 = await word("VIEW-Y @ U."); for (let i = 0; i <= 8; i++) { down(xy[0], xy[1] + 300 - i * 75); await sleep(80); } await sleep(300); down(); await until(async () => { await sleep(200); return await ask("ups") !== "0"; }, 8000);
      const mv = (await ask("moves + ' ' + ups")).split(" ").map(Number), y1 = await word("VIEW-Y @ U."); say(y0 === y1 && mv[0] >= 4 && mv[1] === 1, "balls: a drag on the canvas goes to the script, not the page", y0, y1, mv.join(" "));
      const f = async () => +await ask("frames"); await ask("globalThis.frames = 0, (function f() { frames++; requestAnimationFrame(f); })()"); const t0 = Date.now(), f0 = await f(); await sleep(3000); const f1 = await f(); console.log("     here:", ((f1 - f0) * 1000 / (Date.now() - t0)).toFixed(0), "pictures a second with", t); console.log("     " + (await line(".CONSOLE")).replace(/\s+/g, " ")); }
    // the cube by WebGL, from the start page: in its middle a face, not the page
    await tap(108, 1860); say(await atPage("start.htm"), "scripts: Back from balls reaches Start"); say(await link("cube.htm"), "cube: a link"); await until(async () => { await sleep(100); return await word("AWAKE @ U.") !== "0"; }, 8000); await sleep(1500);
    { const a = glass(); await sleep(500); const c = glass(); shot("cube", c); t = await ask("document.getElementById('say').textContent"); const m = px(c, 540, 680);
      if (t === 'This browser has no WebGL.') say(m === '16,24,40', 'cube: no WebGL here (the emulated GPU has none of the memory of its shaders), and the page says so', t);
      else say(!a.equals(c) && /error 0$/.test(t) && m !== '16,24,40', 'cube: it turns, by WebGL', t, m);
      // the text after the script is the page's own line end, not what lies behind the page (the end of the text moved up with the tree)
      const tail = await ask("[...document.body.childNodes].filter(n => n.nodeType === 3).map(n => n.data.length).join(' ') + ' ' + /^(\\s*)$/.test(document.body.lastChild.data)"); say(/^(1 )+true$/.test(tail), 'cube: no more text than the page has', tail); console.log('     ' + (await line('.CONSOLE')).replace(/\s+/g, ' ')); }
    // the network
    await to('http://qnet.test/web/net.htm'); await sleep(500); b = await still(); say(px(b, 1000, 1000) === '255,251,232' && await word('AWAKE @ U.') === '0', 'scripts: a page of the network runs none', px(b, 1000, 1000));
    await line('3 SCRIPTS !'); await to('http://qnet.test/web/net.htm'); await sleep(500); b = await still(); say(px(b, 1000, 1000) === '255,0,0', 'scripts: with 3 SCRIPTS ! it would, here', px(b, 1000, 1000)); await line('1 SCRIPTS !');
  }).catch(e => say(false, 'phone', e.stack)); process.exit(failed()); })();
