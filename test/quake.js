// node test/quake.js [directory for pictures]: opens all 9 maps, flies with keys and fingers.
const Q = require('./quakebox.js'), dir = process.argv[2] || 'build/quake';
const { check, until, sleep } = Q;
const colors = b => new Set(Array.from({ length: b.length / 3 }, (_, i) => b.readUIntLE(i * 3, 3))).size;
(async () => {
  Q.build();
  const b = await Q.boot();
  try {
    check(await until(() => /Level loaded in \d+ ms/.test(b.c.heard()), 25000), 'quake: the sources load and e1m1 opens') || console.log(b.c.heard());
    const rate = async (WAIT = 1000) => { await b.c.type('i'); await sleep(WAIT); await b.c.type('i'); await until(() => /at -?\d+ -?\d+ -?\d+/.test(b.c.heard()), 3000);
      const m = b.c.heard().match(/at (-?\d+) (-?\d+) (-?\d+)/); return { text: b.c.heard().trim(), at: m && m.slice(1).map(Number) }; };
    const still = await rate(); console.log('     ' + still.text);
    b.png(`${dir}/shot-e1m1.png`);
    for (let k = 0; k < 8; k++) { await b.c.type('w'); await sleep(100); }
    const moved = await rate();
    check(moved.at && moved.at[1] > still.at[1] + 100 && Math.abs(moved.at[0] - still.at[0]) < 3, 'quake: w flies forward, ' + still.at + ' -> ' + moved.at);
    b.png(`${dir}/shot-forward.png`);
    await b.c.type('\x03'); await until(() => /\^C/.test(b.c.heard()), 2000);

    check((await b.line('HEX PAK-SUM U. DECIMAL')).split(/\s+/)[0] === Q.sum().toString(16).toUpperCase(), 'quake: the PAK in memory is the file');
    // Fingers instead of the touch chip: x from the left, y from the top as the phone is held; none: up
    const fingers = parseInt((await b.line(": FAKE -1 ; ' FAKE LOOKING ! HEX FINGERS ORIGIN + U. DECIMAL")).match(/([0-9A-F]+)\s+ok/)[1], 16);
    const finger = (n, x, y) => { const d = Buffer.alloc(8); if (x !== undefined) { d[0] = 1; d.writeUInt16LE(1079 - y, 1); d.writeUInt16LE(x, 3); } b.p.write(fingers + 8 * n, d); };
    const turned = async () => (await b.line('EYE V@ F>S . F>S . F>S . ANGLES V@ F>S . F>S . F>S .')).match(/-?\d+/g).slice(-6).map(Number);   // z y x, tilt yaw pitch
    const stop = async () => { await b.c.type('\x03'); await until(() => /\^C/.test(b.c.heard()), 2000); };
    await b.line('S" maps/e1m1.bsp" LEVEL-FILE'); const t0 = await turned();
    await b.c.type('FLY\r'); await sleep(400);
    finger(0, 400, 700); await sleep(300); finger(0, 400, 500); await sleep(500); finger(0); await sleep(300); await stop(); const t1 = await turned();
    check(t1[1] > t0[1] + 80 && t1[4] === t0[4], `quake: the stick forward, ${t0} -> ${t1}`);
    await b.c.type('FLY\r'); await sleep(400);
    finger(1, 1200, 500); await sleep(300); finger(1, 1400, 400); await sleep(1500); finger(1); await sleep(300); await stop(); const t2 = await turned();
    check(Math.abs(t2[4] - (t1[4] - 30)) < 1.5 && Math.abs(t2[5] + 15) < 1.5 && t2[1] === t1[1], `quake: the right hand looks to the right and up, ${t1} -> ${t2}`);

    await b.line(': EVERYTHING VISIBLE VIS-BYTES @ 255 FILL VIEW! FRUSTUM 64 0 FILL 1 PICTURE# +! 0 INDICES# ! MARK-WORLD 0 CLEAR VIEWED PLACE 1 DEPTH 0 BACKS DRAW-WORLD SHOW-IT INDICES# @ . ;');
    for (const m of ['start', ...[1, 2, 3, 4, 5, 6, 7, 8].map(n => 'e1m' + n)]) {
      const r = await b.line(`S" maps/${m}.bsp" LEVEL-FILE RENDER SHOW-IT INDICES# @ . ATLAS-Y @ . HUNK> @ . ARENA> @ .`);
      check(/ ok$/.test(r) && colors(b.picture()) > 100, `quake: ${m} ${r}`);
      b.png(`${dir}/shot-${m}.png`);
      const seen = b.picture();          // the same with every leaf, also outside of the view: nothing may be missing
      const n = await b.line('EVERYTHING'); const all = b.picture(); let other = 0;
      for (let i = 0; i < all.length; i += 3) if (all.readUIntLE(i, 3) !== seen.readUIntLE(i, 3)) other++;
      check(other < 200, `quake: ${m} with all faces (${n.split(' ')[0]}) is the same picture but for ${other} pixels`);
    }
  } catch (e) { check(false, 'quake: ' + (e && e.message || e)); console.log(b.c.heard()); }
  await b.stop();
  process.exitCode = Q.failed() ? 1 : 0;
})();
