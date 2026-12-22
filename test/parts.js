// node test/parts.js [case]: after phone/build.sh fake and phone/build.sh safe fake. An error is put into one driver after another: the prompt
// over USB must be there, the part named, with file and line, and all else must work. See SAFE-MODE.md.
const fs = require('fs'), { phone, computer, sleep } = require('./phone.js');
process.chdir(__dirname + '/..');
const image = fs.readFileSync('build/nc-fake.bin'), text = image.toString('latin1');
// part, where the error is, what fails with it: the GPU's firmware comes from the storage
const CASES = { none: [], first: ['gpu', 0], last: ['sensors', -1], deep: ['storage', 1, 'gpu'], disk: ['disk', 0, 'commander', 'store'], commander: ['commander', -1], start: ['start', 0] };
async function run(name) {
  let bad = 0, log = ''; const [part, where, also] = CASES[name];
  const check = (ok, what) => { log += `${ok ? 'ok  ' : 'FAIL'} parts ${name}: ${what}\n`; if (!ok) { bad++; log += screen() + '\n'; } };
  let file = 'build/nc-fake.bin';
  if (part) {
    const from = text.indexOf(`\n\\ PART ${part}`) + 1, next = text.indexOf('\n\\ PART ', from), end = next < 0 ? text.indexOf('START MAIN ;', from) + 12 : next;
    const b = Buffer.from(image), hurt = at => b.write('ZZZZ ', at, 'latin1');
    if (where === 0) { const at = text.indexOf('\nHEX', from); hurt(part === 'start' ? text.indexOf('\n: STRAY', from) + 1 : at < end && at > 0 ? at + 1 : text.indexOf('\n: ', from) + 1); }
    else if (where === 1) b.write(': Y ZZZZ', text.indexOf('\n: ', (from + end) >> 1) + 1, 'latin1');
    else hurt(text.lastIndexOf('\n: ', end) + 1);
    file = `build/parts-${name}.bin`; fs.writeFileSync(file, b);
  }
  const p = phone('parts-' + name, file, 'build/nc-fake.rd'), c = computer(p);
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32) + (i % 80 === 79 ? '\n' : ''); return s; };
  const say = async (s, ms = 1000) => { c.heard(); await c.type(s + '\r'); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  const until = async (f, ms) => { for (const t = Date.now(); Date.now() - t < ms;) { if (f()) return true; await sleep(100); } return false; };
  try {
    check(await c.running(), 'USB is there'); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    if (part) { check(await until(() => /Not all has started/.test(screen()), 12000), 'it says that not all has started');
      const l = screen().split('\n').find(l => RegExp('^' + part + ' .*FAILED').test(l)) || ''; check(/ZZZZ.* line \d/.test(l), 'and what: ' + l.trim()); }
    const nc = !['disk', 'commander'].includes(part) && name !== 'start';
    if (nc) check(await until(() => /10Quit/.test(screen()), 20000), 'the commander comes'); else await sleep(10000);
    const s = await say('HEX 2 3 + . .PARTS'); check(/5 /.test(s) && s.includes('rails') && (s.match(/FAILED/g) || []).length === CASES[name].filter((_, i) => i !== 1).length, 'the prompt answers, PARTS: ' + s.split('\n').slice(1, -1).map(l => l.replace(/ +/g, ' ').trim().slice(0, 60)).join(', '));
    const w = await say('S" GPU-START" FIND 0= . S" ACCEL" FIND 0= . S" FILE-SIZE" FIND 0= . S" BUZZ" FIND 0= .');
    const flags = (w.match(/\n(-?\d) (-?\d) (-?\d) (-?\d)/) || []).slice(1).map(Number);
    check(flags.join() === ['gpu', 'sensors', 'storage', '-'].map(x => x === part || x === also ? -1 : 0).join(), 'only the words of that part are missing');
    check(/\n-1 /.test(await say('S" BLOCKS" FIND 100000 U< .')), 'BLOCKS maps memory: the one of the store for SHA-256 is hidden');   // before any INCLUDE
    if (nc) { await say('TYPE-IN INCLUDE hello.fth', 1500); check(/ny key/.test(screen()), 'a program runs'); }
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); if (part) fs.rmSync(file, { force: true }); }
  console.log(log.trim()); return bad;
}
// The image that loads nothing: parts by hand, one that fails and is loaded again
async function safe() {
  let bad = 0; const p = phone('parts-safe', 'build/safe-fake.bin', 'build/safe-fake.rd'), c = computer(p);
  const say = async (s, ms = 1500) => { c.heard(); await c.type(s + '\r'); await sleep(ms); return c.heard().replace(/\r/g, ''); };
  const check = (ok, what, s) => { console.log(ok ? 'ok  ' : 'FAIL', 'parts safe:', what); if (!ok) { bad++; console.log(s); } };
  try {
    await c.running(); await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    let s = await say('.PARTS'); check((s.match(/not loaded/g) || []).length === 13, 'nothing is loaded', s);
    s = await say('LOAD nix'); check(/nix is no part/.test(s), 'it knows its parts', s);
    s = await say('LOAD gpu'); check(/gpu +FAILED \S+ \? GPU line/.test(s), 'the GPU needs rails and storage', s);
    s = await say('LOAD rails') + await say('LOAD storage'); check(/rails +ok/.test(s) && /storage +ok/.test(s), 'which load', s);
    s = await say('LOAD gpu', 3000); check(/gpu +ok/.test(s), 'then the GPU too', s);
    s = await say('REST', 6000) + await say('.PARTS .S'); check((s.match(/ ok\n/g) || []).length >= 10 && !/FAILED|not loaded/.test(s.split('.PARTS')[1]), 'then the rest', s);
    await say('TYPE-IN COMMANDER', 5000); const v = p.read(0x40081000 + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1'); check(/10Quit/.test(v), 'and the commander', v);
  } catch (e) { check(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); }
  return bad;
}
(async () => { const names = process.argv.slice(2); let bad = 0, l = names.length ? names : [...Object.keys(CASES), 'safe'];
  for (let i = 0; i < l.length; i += 4) bad += (await Promise.all(l.slice(i, i + 4).map(n => n === 'safe' ? safe() : run(n)))).reduce((a, b) => a + b, 0);
  process.exit(bad ? 1 : 0); })();
