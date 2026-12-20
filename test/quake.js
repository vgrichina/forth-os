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
  ': ALL-SEEN VISIBLE 400 FF FILL ;',
  // a square seen straight on, 200 ahead, 100 wide and high
  'VECTOR FAR-CORNER : TO-SIDE ( 0|1 vector -- ) SWAP IF F# 50 ELSE F# -50 THEN FAR-CORNER DUP V*+ ;',
  ': SQUARE-CORNER V-AHEAD F# 200 EYE FAR-CORNER V*+ DUP 1 RSHIFT DUP V-UP TO-SIDE SWAP 1 AND XOR V-RIGHT TO-SIDE FAR-CORNER V@ 0 0 0 0 8 PICK 8 PICK VERTEX! NIP ;',
  ': SQUARE VIEWED PLACE 0 DEPTH 1 BACKS 0 BLEND PLAIN FFFF00FF 80 FRESH DUP MESH 4 FOR R@ 1- SQUARE-CORNER NEXT 2DROP 18 FRESH QUAD OVER 18 COPIED 6 BATCH ;',
  ": LOOK-SQUARE ['] SQUARE THINGS ! RENDER SHOW-IT ;",
  ": ONLY-GUN 0 CLEAR 1 DEPTH DRAW-WEAPON ;", ": LOOK-GUN ['] ONLY-GUN THINGS ! RENDER SHOW-IT ;"];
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
    // what has been heard is now signed, see quake/sound.fth: take those files out of the comparison
    const { same, signed, wavs } = Q.pakCheck(b.p.read(parseInt(await b.line('HEX PAK ORIGIN + U. DECIMAL'), 16), Q.PAK_SIZE));
    check(same, `quake: the PAK in memory is the file, ${signed} sounds made ready`);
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
    const say = await b.line('NOTES# @ 1 - SAID-AT 8 + 23 TYPE'); check(/player entered the game/.test(say), 'quake: messages: ' + say);
    for (const m of ['start', ...[1, 2, 3, 4, 5, 6, 7, 8].map(n => 'e1m' + n)]) {
      const r = await b.line(`S" ${m}" NEW-GAME 20 STEPS LOOK-NOW ENTS @ /ENT U/MOD NIP . MONSTERS @ F>S . HUNK> @ . ARENA> @ .`);
      const seen = b.picture(); check(/ ok$/.test(r) && colors(seen) > 100, `quake: ${m} ${r}`);
      b.png(`${dir}/shot-${m}.png`);
      await b.line('ALL-SEEN LOOK-NOW'); const all = b.picture(); let other = 0;
      for (let i = 0; i < all.length; i += 3) if (all.readUIntLE(i, 3) !== seen.readUIntLE(i, 3)) other++;
      console.log(`     ${m}: ${other} pixels differ when all leaves count as seen`);
    }

    // the proportions: a square is one, whatever the angle of view, and as large as that says
    const guns = [];
    for (const [say, degrees] of [['', 106.26], ['90 FOV', 90], ['HEX 90 FOV DECIMAL', 90], ['120 FOV', 120], ['106 FOV', 106]]) {
      await b.line(say + ' 0 ANGLES ! LOOK-SQUARE'); const a = b.picture(), xs = [], ys = [];
      for (let y = 0; y < 270; y++) for (let x = 0; x < 480; x++) if (a.readUIntBE((y * 480 + x) * 3, 3) === 0xFF00FF) { xs.push(x); ys.push(y); }
      const long = v => Math.max(...v) - Math.min(...v) + 1, w = long(xs), h = long(ys), want = 120 / Math.tan(degrees * Math.PI / 360);
      check(Math.abs(w - want) < 2 && Math.abs(h - want) < 2, `quake: ${say || 'at first'}: a square is ${w} x ${h} pixels, ${want.toFixed(1)} expected`);
      await b.line('LOOK-GUN'); guns.push(b.picture());
      await b.line('LOOK-NOW'); b.png(`${dir}/shot-fov${say ? degrees : ''}.png`); }
    const ink = guns[0].filter(x => x).length, other = guns.map(g => g.filter((x, i) => Math.abs(x - guns[0][i]) > 8).length);
    check(ink > 3000 && other.every(n => n < ink / 50), `quake: the gun is as large at each angle, ${ink} bytes of it, ${other} differ`);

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
    { // --- sounds: every sample against the files ---
    await b.line(': WAITED FOR MORE-SOUND 2 MS NEXT ; : QUIET HUSH 8 FOR MORE-SOUND 20 MS NEXT 0 HEARD# ! ; VECTOR FAR-OFF 2 AHEAD !');
    await b.line(': AWAY ( units -- place ) EYE FAR-OFF V>V S>F FAR-OFF +F! FAR-OFF ;');
    const heard = async (what, n) => { await b.line('QUIET ' + what); await b.line(`${n / 4 | 0} WAITED`); await b.line(`${n / 4 | 0} WAITED`);
      const u = parseInt(await b.line('HEX HEARD# @ U. DECIMAL'), 16), d = Buffer.from(b.p.read(0x55000000, u)); return Array.from({ length: u >> 1 }, (_, i) => d.readInt16LE(i * 2)); };
    const same = (got, from, n, volume) => { let bad = 0; for (let i = 0; i < n; i++) if (got[i] !== from[i >> 1] * volume) bad++; return got.length >= n && !bad; };
    await b.line('-1 HAS-SPEAKER ! 0 TRIED ! SPEAKER'); const w = wavs;
    let h = await heard('S" misc/menu2.wav" CLICKS', 1400);
    check(same(h, w['misc/menu2.wav'], 21000, 256) && !h[21070], 'quake: a sound of the player, every sample');
    h = await heard('S" weapons/r_exp3.wav" 500 AWAY MAKES-AT', 1000); check(same(h, w['weapons/r_exp3.wav'], 15000, 128), 'quake: half as loud at half of the way');
    h = await heard('S" weapons/r_exp3.wav" 1001 AWAY MAKES-AT', 300); check(h.length > 2000 && h.every(x => !x), 'quake: nothing from 1000 on');
    h = await heard('S" weapons/lhit.wav" CLICKS', 1000); check(same(h, w['weapons/lhit.wav'], Math.min(15000, 2 * w['weapons/lhit.wav'].length), 256), 'quake: one with 16 bits');
    h = await heard('S" doors/doormv1.wav" CLICKS', 3000); const dm = w['doors/doormv1.wav'];
    check(same(h, Array.from({ length: 25000 }, (_, i) => dm[i < 13795 ? i : 4730 + (i - 4730) % 9065]), 46000, 256), 'quake: the sound of a door goes on from its mark');
    h = await heard('S" misc/menu2.wav" CLICKS S" weapons/r_exp3.wav" 0 AWAY MAKES-AT S" weapons/sgun1.wav" 0 AWAY MAKES-AT S" player/gib.wav" 0 AWAY MAKES-AT', 800);
    const cut = x => Math.max(-32768, Math.min(32767, x)); let wrong = 0, most = 0;
    for (let i = 0; i < 12000; i++) { let x = 0; for (const n of ['player/gib.wav', 'weapons/sgun1.wav', 'weapons/r_exp3.wav', 'misc/menu2.wav']) x = cut(x + (w[n][i >> 1] || 0) * 256); if (h[i] !== x) wrong++; if (Math.abs(x) > 32766) most++; }
    check(!wrong && most > 0, `quake: four at once, too loud is cut off: ${wrong} wrong, ${most} cut`);
    // whose voice
    await b.line(': FROM ( ent channel -- ) S" weapons/r_exp3.wav" 2SWAP 1.0 0 MAKES ; : WHOSE 6 FOR 6 R@ - >HEARD H.ENT @ /ENT / . NEXT ; : THE ( n -- ent ) /ENT * ;');
    const who = async s => (await numbers(`QUIET ${s} WHOSE`)).join();
    const v = [await who('PLAYER 1 FROM PLAYER 2 FROM PLAYER 1 FROM 5 THE 0 FROM 5 THE 0 FROM'), await who('PLAYER 1 FROM 2 THE 1 FROM 3 THE 1 FROM 4 THE 1 FROM 5 THE 1 FROM 6 THE 1 FROM 1 WAITED 7 THE 1 FROM 8 THE 1 FROM')];
    check(/^(\d+),\1,5,5,0,0$/.test(v[0]) && /^(\d+),[2-8],[2-8],/.test(v[1]) && v[1][0] === v[0][0], 'quake: each takes its own voice again, and nobody the player\'s: ' + v.join(' / '));
    await b.line('3 AHEAD ! S" e1m3" NEW-GAME 0 GAPS ! 0 PIECES-SEEN !'); await b.c.type('GO-ON\r'); await sleep(1500); for (let k = 0; k < 10; k++) { await b.c.type('f'); await sleep(300); } await stop();
    const g = await numbers('GAPS @ . PIECES-SEEN @ . SPEAKER? @ . 7 >HEARD H.ENT @ 0= .'); check(g[0] <= 1 && g[1] > 120 && g[2] === -1 && g[3] === 0, `quake: sound all the time while it plays, gaps and pieces ${g}`);
    await b.line(': BROKEN S" the ADSP does not listen" ERROR ; \' PCM-PIECE @ \' PCM-PIECE 4 + @ \' BROKEN \' PCM-PIECE INSTEAD'); await b.c.type('GO-ON\r'); await sleep(700); await stop();
    const n0 = await numbers('SPEAKER? @ . FRAMES @ .'); check(n0[0] === 0 && n0[1] > 5, 'quake: the driver gives up, the game goes on: ' + n0);
    await b.line('0 TRIED ! 0 HAS-SPEAKER !'); check(/No sound/.test(await b.line('SPEAKER')), 'quake: no speaker'); await b.c.type('GO-ON\r'); await sleep(700); await stop();
    const n1 = await numbers('SPEAKER? @ . FRAMES @ .'); check(n1[0] === 0 && n1[1] > 5, 'quake: and the game goes on: ' + n1); }
    const fl = await numbers('S" e1m3" LIFT-OFF 2000 FLOWN EYE CONTENTS . MANY-BEEN .');
    check(fl[0] === -1 && fl[1] > 60, `quake: the flight goes round e1m3, ${fl[1]} places`);
    const bad = await numbers('BAD @ .'); check(bad[0] === 0, 'quake: no fault in all this');
  } catch (e) { check(false, 'quake: ' + (e && e.message || e)); console.log(b.c.heard().slice(-800)); }
  await b.stop();
  process.exitCode = Q.failed() ? 1 : 0;
})();
