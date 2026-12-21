// node test/room.js [safe]: after phone/build.sh fake (safe fake). A full dictionary is an error with a name and nothing
// is damaged; a write to the core or to address 0 is one that says where; both stacks end before others begin.
const { phone, computer, sleep } = require('./phone.js'), safe = process.argv[2] === 'safe', kind = safe ? 'safe-fake' : 'nc-fake';
(async () => {
  process.chdir(__dirname + '/..'); const p = phone('room', `build/${kind}.bin`, `build/${kind}.rd`), c = computer(p); let bad = 0;
  const check = (ok, what, got) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) { bad++; console.log(got); } };
  const say = async (s, ms = 700) => { c.heard(); await c.type(s + '\r'); await sleep(ms); return c.heard().split('\n').slice(1).join(' '); };
  const state = async () => (await say('HEX HERE U. LATEST @ U. SP@ U. DFFF0 @ U.')).trim();
  const full = async (what, line, name, next, ms) => {       // line fails with the name, and all is as before
    const before = await state(), got = await say(line, ms), after = await state();
    check(new RegExp(name + ' +does not fit, the dictionary is full').test(got) && after === before, what + ': an error, and as before', got + before + ' / ' + after);
    if (next) { const g = await say(next); check(/ok/.test(g), '  and it goes on', g); } };
  const fails = async (what, line, like) => { const got = await say(line); check(like.test(got), what + ': ' + got.trim().slice(0, 90), got); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(6000);
    await say('HEX VARIABLE T-DP'); const here = parseInt((await say('HERE U.')).trim(), 16);
    check(safe ? here < 0xE0000 : here > 0x2D00000 && here < 0x2D80000, 'where the dictionary is: ' + here.toString(16), here);
    await full('a big ALLOT', 'CREATE T-BIG 700000 ALLOT', 'T-BIG', safe ? '7 .' : 'HERE 500000 ALLOT DP !');
    await say(': T-TABLE CREATE BEGIN 1 , AGAIN ;'); await full('an endless table', 'T-TABLE T-LONG', 'T-LONG', '7 .', 5000);
    await full('letters', 'CREATE T-C ' + (safe ? 'DFEFF' : '337EEFF') + ' HERE - ALLOT 41 C, 42 C,', 'T-C', ': T-SQ DUP * ; 7 T-SQ .');
    await say('HERE T-DP ! DFE80 DP !');
    await full('a word below the stacks', ': T-LOW' + ' 11111111 DROP'.repeat(14) + ' ;', 'T-LOW', 'T-DP @ DP !');
    await say('HERE T-DP ! 2AFFD00 DP !'); await full('a house', 'CREATE T-HOUSE 400 ALLOT', 'T-HOUSE', 'T-DP @ DP !');
    if (!safe) { await say('HERE T-DP ! 47FFD00 DP !'); await full('the house of the browser', 'CREATE T-LARGE 400 ALLOT', 'T-LARGE', 'T-DP @ DP !'); }
    await fails('a write to 0', '1 0 !', /CPU fault: write to 0 +in what was typed/);
    await fails('a word that does it', ': T-BAD 5 SWAP ! ; 0 T-BAD', /CPU fault: write to 0 +in T-BAD/);
    await fails('C!', ': T-BAD2 10 + 41 SWAP C! ; 0 T-BAD2', /CPU fault: write to 10 +in T-BAD2/);
    await fails('MOVE', ': T-BAD3 HERE SWAP 90 MOVE ; 0 T-BAD3', /CPU fault: write to .* in .*T-BAD3/);
    await fails('the core', "1 ' DUP !", /CPU fault: write to/);
    await fails('reading is free', '0 @ DROP 5 .', /^5 +ok/);
    await say(": T-OLD 6 ; : T-NEW 7 ; ' T-NEW ' T-OLD REPLACE"); await fails('REPLACE', 'T-OLD .', /^7 +ok/);
    await say(": T-HANG 9 ; ' T-HANG ' HANG REPLACE"); await fails('REPLACE in the core', 'HANG .', /^9 +ok/);
    await say('FAST UPC'); await fails('FAST in the core', '61 UPC .', /^41 +ok/);
    await fails('the data stack', ': T-PILE BEGIN 1 AGAIN ; T-PILE', /Stack overflow +in T-PILE/);
    await fails('the return stack', ': T-DEEP RECURSE 1 DROP ; T-DEEP', /Stack overflow +in T-DEEP/);
    await fails('and the prompt lives', '2 3 + .', /^5 +ok/);
  } catch (e) { check(false, e.message); } finally { c.stop(); await sleep(50); p.stop(); }
  process.exit(bad ? 1 : 0);
})();
