#!/usr/bin/env node
// Doom's sounds without a speaker: doom/sound.fth and forth/mix64.fth on the ARM box in
// QEMU, with a PCM that only writes down what it gets. This script mixes the same and compares.
// Run ./build.sh first. Without the WAD there is nothing to test.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
if (!fs.existsSync('build/doom1.wad')) { console.log('skip doom sounds: no WAD, see tools/getwad.sh'); process.exit(0); }
const RAM = 'build/test-doomsound.ram', SRC = 'build/test-doomsound.fth', TAPE = 0x8000000, PIECE = 512;   // frames
const wad = fs.readFileSync('build/doom1.wad'), sounds = {};
for (let i = 0, d = wad.readUInt32LE(8); i < wad.readUInt32LE(4); i++, d += 16) {
  const name = wad.toString('latin1', d + 8, d + 16).replace(/\0.*/, ''), at = wad.readUInt32LE(d);
  if (/^DS/.test(name)) sounds[name] = wad.subarray(at + 24, at + wad.readUInt32LE(d + 4) - 16).map(b => b ^ 128);
}
// TAPED: pieces written down; UNPLAYED: those not yet played; PRETENDED: what SOUND-ON says
const fake = `HEX VARIABLE PCM-LIVE VARIABLE UNPLAYED VARIABLE TAPED VARIABLE PRETENDED -1 PRETENDED !
: SOUND-ON PRETENDED @ DUP 1 = IF S" broken" ERROR-HOOK THEN ;  : SOUND-OFF ;  : PCM-LEFT UNPLAYED @ ;
: PCM-ON 1 = SWAP 5622 = AND DUP PCM-LIVE ! ;
: PCM ( a u -- ) TAPED @ 400 * ${(0x40000000 + TAPE).toString(16).toUpperCase()} PHYS + SWAP MOVE 1 TAPED +! 1 UNPLAYED +! ;`;
const tools = `HEX RENDER-INIT GAME-INIT SOUND-INIT  2 1 1 NEW-GAME QUIET
CREATE CROWD 10 /MOBJ * ALLOT  CROWD 10 /MOBJ * ERASE
: ONE ( distance n -- thing ) /MOBJ * CROWD + >R  10 LSHIFT MAN M.X @ + R@ M.X !  MAN M.Y @ R@ M.Y ! R> ;
: LISTEN ( pieces -- ) BEGIN DUP 0 > WHILE 0 UNPLAYED ! MORE-SOUND 3 - REPEAT DROP ;
: BUSY ( -- n ) 0 8 FOR R@ 1- SFX-BUSY? IF 1+ THEN NEXT ;
: .WHO 8 0 BEGIN 2DUP > WHILE DUP SFX-BUSY? IF DUP SPEAKER @ CROWD - /MOBJ / . ELSE ." - " THEN 1+ REPEAT 2DROP ;
: GO ( buttons forward tics -- ) SWAP CMD C.FORWARD ! SWAP CMD C.BUTTONS ! FOR TIC 0 UNPLAYED ! MORE-SOUND NEXT ;`;
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', 'doom sounds:', what); failed |= !ok; return ok; };
const sleep = ms => new Promise(r => setTimeout(r, ms));

(async () => {
  const files = 'arm64 defs trig wad map draw render things info play1 sound play2 play3 play4 play5 hud game'.split(' ');
  const parts = [fake, fs.readFileSync('forth/mix64.fth', 'latin1'), ...files.map(f => fs.readFileSync(`doom/${f}.fth`, 'latin1')), tools];
  const starts = []; let text = '';
  for (const p of parts) { starts.push([text.length, p.length]); text += p + '\n'; }
  fs.writeFileSync(SRC, text, 'latin1'); fs.rmSync(RAM, { force: true });
  const fd = fs.openSync(RAM, 'w+'); fs.ftruncateSync(fd, 2 ** 30);
  const q = spawn('qemu-system-aarch64', ['-M', 'virt,memory-backend=ram', '-cpu', 'cortex-a53', '-m', '1G', '-display', 'none', '-monitor', 'none',
    '-object', `memory-backend-file,id=ram,size=1G,share=on,mem-path=${RAM}`, '-serial', 'stdio', '-kernel', 'build/virt.img',
    '-device', 'loader,file=build/doom1.wad,addr=0x42000000,force-raw=on', '-device', `loader,file=${SRC},addr=0x43000000,force-raw=on`],
    { stdio: ['pipe', 'pipe', 'inherit'], timeout: 80000 });
  let out = ''; q.stdout.on('data', d => out += d.toString('latin1'));
  const say = async (line, ms = 20000) => {
    out = ''; q.stdin.write(line + '\r');
    for (const end = Date.now() + ms; Date.now() < end; await sleep(2)) {
      if (/ ok\r?\n$/.test(out)) return out.slice(out.indexOf('\n') + 1).replace(/ ok\r?\n$/, '').trim();
      if (/\?( .*)?\r?\n$/.test(out)) { await sleep(100); break; }
    }
    throw Error('after ' + line + ': ' + out.slice(-400));
  };
  const tape = n => { const b = Buffer.alloc(n * PIECE * 2); fs.readSync(fd, b, 0, b.length, TAPE); return new Int16Array(b.buffer, b.byteOffset, n * PIECE); };
  // [name, volume]: what they should sound like together, in the order of their mixing
  const mixed = (list, n) => Int16Array.from({ length: n }, (_, t) => list.reduce((sum, [name, v]) =>
    Math.max(-32768, Math.min(32767, sum + (t >> 1 < sounds[name].length ? (sounds[name][t >> 1] << 24 >> 24) * v : 0))), 0));
  const hears = async (list, what, pieces = 72) => {
    await say(`0 TAPED ! ${pieces.toString(16)} LISTEN`);
    const got = tape(pieces), want = mixed(list, got.length), bad = got.findIndex((s, i) => s !== want[i]);
    return check(bad < 0, what) || console.log('sample', bad, 'is', got[bad], 'not', want[bad]);
  };
  const FULL = 0xC0, volume = d => Math.min(FULL, Math.max(0, Math.trunc((0x4B0 - d) * FULL / 0x410)));
  try {
    await sleep(700); await say('HEX 400000 DP ! NATIVE-ON');
    for (const [at, n] of starts) await say(`${(0x43000000 + at).toString(16)} PHYS ${n.toString(16)} EVALUATE`, 40000);
    check(await say('AUDIBLE @ .') === '-1', 'on');
    for (const turn of ['first', 'second']) { await say('DSPISTOL SOUND0'); await hears([['DSPISTOL', FULL]], `a pistol, the ${turn} time`, 36); }
    for (const d of [0x50, 0xA0, 0x200, 0x4A0, 0x4A8]) {
      await say(`${d.toString(16)} 1 ONE DSPOPAIN SOUND`); await hears([['DSPOPAIN', volume(d)]], `${d} away: volume ${volume(d)}`); }
    await say('4B0 1 ONE DSPOPAIN SOUND'); check(await say('BUSY .') === '0', 'too far');
    await say('8 GAMEMAP !'); await say('4B0 1 ONE DSPOPAIN SOUND'); await hears([['DSPOPAIN', FULL / 8]], 'not in map 8'); await say('1 GAMEMAP !');
    await say('50 1 ONE DSBGACT SOUND 200 1 ONE DROP FOLLOW'); await hears([['DSBGACT', volume(0x200)]], 'it goes away');
    await say('50 1 ONE DSBGACT SOUND 50 1 ONE DSSHOTGN SOUND'); await hears([['DSSHOTGN', FULL]], 'one sound per thing');
    await say('50 1 ONE DSSHOTGN SOUND 50 2 ONE DSBAREXP SOUND 50 3 ONE DSPISTOL SOUND');
    await hears([['DSPISTOL', FULL], ['DSBAREXP', FULL], ['DSSHOTGN', FULL]], 'three at once, cut off where too loud', 75);
    await say(': FILL-UP 8 FOR 50 R@ ONE R@ 4 = IF DSPOSACT ELSE DSBRSSIT THEN SOUND NEXT ; FILL-UP');
    check(await say('.WHO') === '8 7 6 5 4 3 2 1', 'eight at once');
    await say('50 9 ONE DSSTNMOV SOUND'); check(await say('.WHO') === '8 7 6 5 9 3 2 1', 'a ninth takes the place of something less important');
    await say('50 A ONE DSPOSACT SOUND'); check(await say('.WHO') === '8 7 6 5 9 3 2 1', 'or is not heard');
    await say('QUIET 0 TAPED !'); check(await say('BUSY .') === '0', 'quiet');
    await say('1 0 23 GO'); check(tape(70).some(s => Math.abs(s) > 12000), 'shots in a game');
    for (const [key, name] of [['1B', 'DSSWTCHN'], ['D0', 'DSPSTOP'], ['D', 'DSPISTOL'], ['1B', 'DSSWTCHX']]) {
      await say(`QUIET ${key} MENU-KEY`); await hears([[name, FULL]], `menu, key ${key}: ${name}`, 36); }
    await say('0 PRETENDED ! SOUND-INIT DSPISTOL SOUND0'); check(await say('AUDIBLE @ . BUSY .') === '0 0', 'without a speaker the game is silent');
    await say('1 0 23 GO'); await say('1 PRETENDED !'); await say('SOUND-INIT'); check(await say('AUDIBLE @ .') === '0', 'also after an error');
  } catch (e) { check(false, e.stack); } finally { q.kill(); fs.closeSync(fd); fs.rmSync(RAM, { force: true }); fs.rmSync(SRC, { force: true }); }
  process.exit(failed);
})();
