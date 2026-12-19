// node test/quake.js [directory for pictures]: plays with keys and fingers, opens all 9 maps and
// draws them, fights, changes levels, dies, flies.
const Q = require('./quakebox.js'), dir = process.argv[2] || 'build/quake';
const { check, until, sleep } = Q;
const colors = b => new Set(Array.from({ length: b.length / 3 }, (_, i) => b.readUIntLE(i * 3, 3))).size;
const HELP = [': STEPS F# 0.05 STEP-TIME ! FOR GAME-STEP NEXT ;', ": LOOK-NOW ['] EVERYTHING THINGS ! PICTURE SHOW-IT ;",
  ': AT. PLAYER .ORIGIN V@ ROT F>S . SWAP F>S . F>S . ANGLES V@ F>S . F>S . F>S . ;',
  ': FIND-ONE 0 BEGIN NEXT-ENT DUP WHILE DUP .CLASSNAME @ 3 PICK 3 PICK IS? IF NIP NIP EXIT THEN REPEAT NIP NIP ;',
  ': PUT PLAYER .ORIGIN V! PLAYER .VELOCITY HALT PLAYER -1 RELINK ;', ': SHOOTS FOR 7 ACT! 1 STEPS NEXT ;',
  ': FLOWN F# 0.05 STEP-TIME ! FOR WORLD-STEP NEXT ;',
  ': MANY-BEEN 0 100 FOR BEEN R@ 1- 4 * + @ IF 1+ THEN NEXT ;',
  // every face, whatever the level says can be seen from here: nothing may be missing
  // a key acts for some time after it, here much longer than a step takes
  ': GATE 0 SWAP FOR BEGIN NEXT-ENT DUP .CLASSNAME @ S" trigger_changelevel" IS? UNTIL NEXT ;', ': IDLE ACTS 20 0 FILL ;',
  ': ALL-SEEN VISIBLE 400 FF FILL ;'];
(async () => {
  Q.build();
  const b = await Q.boot();
  const numbers = async s => ((await b.line(s)).match(/-?\d+(?=\s)/g) || []).map(Number);
  const stop = async () => { await b.c.type('\x03'); await until(() => /\^C/.test(b.c.heard()), 2000); };
  const play = async () => { await b.c.type('GO-ON\r'); await sleep(400); };
  try {
    check(await until(() => /Level loaded in \d+ ms/.test(b.c.heard()), 25000), 'quake: the sources load and the game starts') || console.log(b.c.heard().slice(-600));
    await sleep(1000); b.png(`${dir}/shot-menu.png`);
    for (const k of ['\x1b[B', '\x1b[B', '\x1b[C', '\r']) { await b.c.type(k); await sleep(250); } await sleep(500); await stop();        // down, down, right, Enter: e1m1
    check((await b.line('HEX PAK-SUM U. DECIMAL')).split(/\s+/)[0] === Q.sum().toString(16).toUpperCase(), 'quake: the PAK in memory is the file');
    const at = await b.line('LEVEL-NAME DUP ZLEN TYPE SPACE MENU? @ .'); check(/^e1m1 0/.test(at), 'quake: the menu starts e1m1 with keys: ' + at);
    await b.line('HEX'); for (const l of HELP) { const r = await b.line(l); if (!/(^| )ok$/.test(r)) check(false, 'quake: helper ' + r); }
    await b.line('DECIMAL');
    const fingers = parseInt((await b.line(": FAKE -1 ; ' FAKE LOOKING ! HEX FINGERS ORIGIN + U. DECIMAL")).match(/([0-9A-F]+)\s+ok/)[1], 16);
    // x from the left, y from the top as the phone is held; none: up
    const finger = (n, x, y) => { const d = Buffer.alloc(8); if (x !== undefined) { d[0] = 1; d.writeUInt16LE(1079 - y, 1); d.writeUInt16LE(x, 3); } b.p.write(fingers + 8 * n, d); };

    await b.line('S" e1m1" NEW-GAME'); const t0 = await numbers('AT.');
    await play(); for (let k = 0; k < 8; k++) { await b.c.type('w'); await sleep(100); } await sleep(300); await stop();
    const t1 = await numbers('AT.');
    check(t1[1] > t0[1] + 60 && Math.abs(t1[2] - t0[2]) < 60, `quake: w walks on the floor, ${t0} -> ${t1}`);
    await b.line('S" e1m1" NEW-GAME'); await play();
    finger(0, 400, 700); await sleep(300); finger(0, 400, 500); await sleep(500); finger(0); await sleep(300); await stop(); const t2 = await numbers('AT.');
    check(t2[1] > t0[1] + 60 && t2[4] === t0[4], `quake: the stick walks, ${t2}`);
    await play(); finger(1, 1200, 500); await sleep(300); finger(1, 1400, 400); await sleep(800); finger(1); await sleep(300); await stop(); const t3 = await numbers('AT.');
    check(Math.abs(t3[4] - t2[4] + 30) < 2 && Math.abs(t3[5] - t2[5] + 15) < 2, `quake: the right hand turns the view, ${t2} -> ${t3}`);

    const tap = async (x, y) => { finger(0, x, y); await sleep(250); finger(0); await sleep(250); };
    await play(); await tap(1850, 60); await tap(500, 540); await tap(1850, 60); await sleep(200); b.png(`${dir}/shot-menu2.png`); await stop();
    const q = await numbers('MENU? @ . THE-SKILL @ .'); check(q[0] === 1 && q[1] === 2, `quake: fingers open the menu and change the skill, ${q}`);
    await b.line('0 MENU? ! 1 THE-SKILL ! S" e1m1" NEW-GAME 3 PLAYER .ITEMS @ F>S OR 2 OR S>F PLAYER .ITEMS ! 1 STEPS'.replace('3 PLAYER', 'PLAYER').replace(' OR 2 OR', ' 2 OR')); await play();
    await tap(240 + 36 * 4.5, 1080 - 36 * 4.5); await sleep(700); await stop();
    const gun = await numbers('PLAYER .WEAPON @ F>S .'); check(gun[0] === 2, 'quake: a tap on a gun in the bar takes it: ' + gun);
    const say = await b.line('NOTES# @ 1 - NOTE-AT 8 + 23 TYPE'); check(/player entered the game/.test(say), 'quake: messages: ' + say);
    for (const m of ['start', ...[1, 2, 3, 4, 5, 6, 7, 8].map(n => 'e1m' + n)]) {
      const r = await b.line(`S" ${m}" NEW-GAME 20 STEPS LOOK-NOW ENTS @ /ENT U/MOD NIP . MONSTERS @ F>S . HUNK> @ . ARENA> @ .`);
      const seen = b.picture(); check(/ ok$/.test(r) && colors(seen) > 100, `quake: ${m} ${r}`);
      b.png(`${dir}/shot-${m}.png`);
      await b.line('ALL-SEEN LOOK-NOW'); const all = b.picture(); let other = 0;
      for (let i = 0; i < all.length; i += 3) if (all.readUIntLE(i, 3) !== seen.readUIntLE(i, 3)) other++;
      console.log(`     ${m}: ${other} pixels differ when all leaves count as seen`);
    }

    await b.line('S" e1m1" NEW-GAME');
    await b.line('S" monster_army" FIND-ONE DUP .ORIGIN V@ ROT F# 100 F- ROT ROT PUT 10 STEPS');
    const f = await numbers('F# 999 PLAYER .HEALTH ! DUP .ORIGIN PLAYER .ORIGIN LOOKED V- LOOKED YAW-OF ANGLES 4 + ! 0 ANGLES ! DUP .HEALTH @ F>S . 60 SHOOTS .HEALTH @ F>S . KILLED @ F>S .');
    check(f[0] === 30 && f[1] <= 0 && f[2] === 1, `quake: a soldier is shot, health ${f}`);
    const d = await numbers(': DOOR S" door" FIND-ONE ; DOOR .ORIGIN V@ F>S . F>S . F>S . DOOR DUP .USE @ SWAP PLAYER PERFORM-AS 40 STEPS DOOR .ORIGIN V@ F>S . F>S . F>S .');
    check(d.length >= 6 && d.slice(-6, -3).join() !== d.slice(-3).join(), `quake: a door opens, ${d.slice(-6)}`);

    const e = await numbers('IDLE F# 77 PLAYER .SHELLS ! F# 77 PLAYER .AMMO ! S" trigger_changelevel" FIND-ONE DUP .TOUCH @ SWAP PLAYER PERFORM-AS 10 STEPS OVER? @ 0= 0= .');
    check(e[0] === -1, 'quake: the end of e1m1 shows its numbers');
    const g = await b.line('200 STEPS 1 SHOOTS IDLE 20 STEPS LEVEL-NAME DUP ZLEN TYPE SPACE PLAYER .SHELLS @ F>S .');
    check(/e1m2 7\d/.test(g), 'quake: then e1m2 starts, with the same shells: ' + g);
    const h = await numbers('IDLE F# -10 PLAYER .HEALTH ! S" PlayerDie" KNOWN >Z FUNCTION PLAYER 0 PERFORM-AS 60 STEPS PLAYER .HEALTH @ F>S . 1 SHOOTS IDLE 20 STEPS PLAYER .HEALTH @ F>S .');
    check(h.length >= 2 && h.at(-2) <= 0 && h.at(-1) === 100, `quake: dies and starts again, health ${h}`);

    const w = [];
    for (let n = 0; n < 5; n++) { const s = await b.line(`S" start" NEW-GAME ${n + 1} GATE DUP .TOUCH @ SWAP PLAYER PERFORM-AS 10 STEPS LEVEL-NAME DUP ZLEN TYPE SPACE`); w.push(s.split(' ')[0]); }
    check(w.filter(x => x === 'e1m1').length === 1 && w.filter(x => x === 'start').length === 4, 'quake: of the gates in start one leads to e1m1, the others are not in the shareware: ' + w);
    const way = [];
    for (const [l, n] of [[1, 1], [2, 1], [3, 1], [4, 1], [4, 2], [5, 1], [6, 1], [7, 1], [8, 1]]) {
      const s = await b.line(`IDLE S" e1m${l}" NEW-GAME ${n} GATE DUP .TOUCH @ SWAP PLAYER PERFORM-AS 200 STEPS 1 SHOOTS IDLE 10 STEPS LEVEL-NAME DUP ZLEN TYPE SPACE OVER? @ .`);
      way.push(s.split(' ').slice(0, 2).join(' ')); }
    check(way.join() === 'e1m2 0,e1m3 0,e1m4 0,e1m5 0,e1m8 0,e1m6 0,e1m7 0,e1m7 2,e1m5 0', 'quake: every exit leads on, the last one to the closing text: ' + way);
    const fl = await numbers('S" e1m3" LIFT-OFF 2000 FLOWN EYE CONTENTS . MANY-BEEN .');
    check(fl[0] === -1 && fl[1] > 60, `quake: the flight goes round e1m3, ${fl[1]} places`);
    const bad = await numbers('BAD @ .'); check(bad[0] === 0, 'quake: no fault in all this');
  } catch (e) { check(false, 'quake: ' + (e && e.message || e)); console.log(b.c.heard().slice(-800)); }
  await b.stop();
  process.exitCode = Q.failed() ? 1 : 0;
})();
