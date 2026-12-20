#!/usr/bin/env node
// node test/time.js [arm|x86|phone]: the clock and SNTP, forth/clock.fth and forth/time.fth, in QEMU with the network card of test/http.js.
// The servers are here, honest ones and others; no one else is asked. Run ./build.sh first.
// phone: the commander's clock and the dates of files; after phone/build.sh fake, which has no net.
const fs = require('fs'), dgram = require('dgram'), { image, box, sleep, dir } = require('./http.js');
const all = process.argv.length < 3, cpus = ['arm', 'x86'].filter(c => all || c === process.argv[2]), H = n => n.toString(16).toUpperCase();
const names = ['time.cloudflare.com', 'time.google.com', 'pool.ntp.org', 'time.apple.com', 'time.nist.gov'];
const ERA = 2 ** 32, SINCE1900 = 2208988800, now = () => performance.timeOrigin + performance.now();
const servers = names.map((name, i) => { const s = dgram.createSocket('udp4'), it = { name, s, how: 'good', asked: 0 };
  const stamp = (b, at, ms) => { b.writeUInt32BE((Math.floor(ms / 1000) + SINCE1900) % ERA, at); b.writeUInt32BE(Math.floor((ms % 1000 + 1000) % 1000 / 1000 * ERA) % ERA, at + 4); };
  s.on('message', async (q, from) => {
    const came = now(), [how, n = 0] = it.how.split(' '), a = Buffer.alloc(how === 'short' ? 40 : 48); it.asked++; it.q = q;
    if (how === 'silent') return; if (how === 'far') await sleep(+n);
    a[0] = 0x24; a[1] = 1 + i * 3; a[2] = 6; a[3] = 0xEC; q.copy(a, 24, 40, 48 - (a.length < 48 ? 8 : 0)); stamp(a, 16, came + shift - 9000);
    const lie = how === 'liar' ? +n * 1000 : 0; stamp(a, 32, came + shift + lie); if (how === 'slow') await sleep(+n); if (a.length === 48) stamp(a, 40, now() + shift + lie);
    if (how === 'kiss') { a[0] = 0xE4; a[1] = 0; a.write('RATE', 12); } if (how === 'stratum') a[1] = +n; if (how === 'leap') a[0] = 0xE4; if (how === 'mode') a[0] = 0x23; if (how === 'zero') a.fill(0, 40);
    const send = b => s.send(b, from.port, from.address);
    if (how === 'stamp') { a[27] ^= 1; return send(a); }
    if (how === 'attacked') { const b = Buffer.from(a); b.writeUInt32BE(5, 24); b.writeUInt32BE(7e8, 40); send(b); await sleep(60); }     // a forged one first
    send(a); });
  return it; });
let shift = 0;
async function commander() {
  const { phone, computer } = require('./phone.js'), p = phone('time', 'build/nc-fake.bin', 'build/nc-fake.rd'), c = computer(p); let bad = 0, good = 0;
  const check = (ok, what, got) => { if (ok) good++; else { bad++; console.log('FAIL phone time:', what, '\n  got', got); } };
  const top = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += String.fromCharCode(v[i * 2]); return s; };
  const say = async (s, ms = 900) => { c.heard(); for (const x of (s + '\r').match(/[^]{1,40}/g)) { await c.type(x); await sleep(60); } await sleep(ms); return c.heard().replace(/\r/g, ''); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    for (let i = 0; i < 150 && !/10Quit/.test(top()); i++) await sleep(100); await sleep(500);
    let r = await say('HEX .DATE BUILT U.'); const built = parseInt((r.match(/not known([0-9A-F]+) /) || [])[1], 16) * 1000; check(Date.now() - built < 864e5 && built <= Date.now(), 'no date yet, and when it was built', r);
    check(/00:0\d/.test(top().slice(70, 80)), 'the clock says how long it is on', top().slice(0, 80));
    const at = Date.UTC(2027, 10, 9, 15, 47, 30), zone = -210; r = await say('( tool ) BASE @ HEX ' + H(at / 1000) + ' -' + H(-zone) + ' USB-TIME .DATE BASE !');
    check(/2027-11-09 12:17:3\d -03:30/.test(r), 'told by the computer', r); await sleep(500); check(/12:17/.test(top().slice(70, 80)), 'the clock has it', top().slice(0, 80));
    await say('S" hello" S" /dated.txt" WRITE-FILE'); r = await say('S" /dated.txt" RESOLVE DUP 18 + W@ U. 16 + W@ U.');
    const d = (2027 - 1980) << 9 | 11 << 5 | 9, t = 12 << 11 | 17 << 5; check(r.includes(H(d) + ' ' + H(t)), 'a new file has it: ' + H(d) + ' ' + H(t), r);
    await say('HEX INCLUDE /sys/reside.fth', 1500); await say(': W S" wifi pcie wifi wpa wlan net time page "', 300); r = await say(' 0 HOUSE-IN ; W', 4000); check(/net time page/.test(r) && !/\?/.test(r), 'the house of Wi-Fi with it', r);
    r = await say('0 NOTE-OF @ LATEST ! -1 SEEN ! NET-TIME . NOW 0= .'); check(/not joined to a network\s+0 0/.test(r), 'no net, and the old time stays', r);
  } catch (e) { check(false, e.stack, top()); } finally { c.stop(); await sleep(50); p.stop(); }
  console.log(bad ? 'FAIL' : 'PASS', 'phone', 'time', good, 'right,', bad, 'wrong'); return bad > 0;
}
(async () => {
  for (const x of servers) await new Promise(r => x.s.bind(0, '127.0.0.1', r));
  let failed = 0;
  for (const cpu of cpus) {
    // the names lead here, each to its port
    fs.writeFileSync(`${dir}/${cpu[0]}-t.fth`, `HEX\nVARIABLE TO-PORT\n: RESOLVE ( name n -- ip ) NIP ${servers.map(x => `DUP ${H(x.name.length)} = IF ${H(x.s.address().port)} TO-PORT ! THEN`).join(' ')} DROP A000202 ;\n` +
      ': UDP-TO ( ip port -- ) DROP TO-PORT @ UDP[ ;\n: UDP[ UDP-TO ;\nCREATE SNONCE 20 ALLOT\n: SNONCE! 8 FOR TICKS 19660D * 3C6EF35F + SNONCE R@ 1- 4 * + ! NEXT ;\n');
    image(cpu, ['clock.fth', `../${dir}/${cpu[0]}-t.fth`, 'time.fth']);
    const b = await box(cpu, 'time'), want = (what, ok, got) => { b[ok ? 'good' : 'bad']++; if (!ok) console.log(`FAIL ${cpu} time: ${what}\n  got ${got}`); };
    // the calendar, each day until 2100
    let sum = 0; const last = Date.UTC(2100, 1, 28) / 864e5; for (let d = 0; d <= last; d++) { const t = new Date(d * 864e5); sum = (Math.imul(sum, 31) + t.getUTCFullYear() * 1024 + (t.getUTCMonth() + 1) * 32 + t.getUTCDate()) >>> 0; }
    await b.do(`: ALL-DAYS 0 0 BEGIN DUP ${H(last + 1)} < WHILE DUP >R YMD SWAP 5 LSHIFT + SWAP A LSHIFT + SWAP 1F * + R> 1+ REPEAT DROP U. ;`); await b.say('ALL-DAYS', H(sum), 'all days until 2100');
    await b.say('.DATE NOW . TIME-FROM .', 'the date is not known0 0'); await b.say('64 0 USB-TIME TIME-FROM .', /older than this system\s+0/);
    for (const [t, zone] of [['2026-12-31T23:59:30', 60], ['2028-02-29T12:00:05', 0], ['2027-01-01T03:04:05', -480], ['2032-06-30T20:00:00', 330], ['2040-03-01T00:10:00', -90]]) {
      const s = Date.parse(t + 'Z') / 1000, l = new Date((s + zone * 60) * 1000).toISOString(), a = Math.abs(zone), z = zone ? (zone < 0 ? '-' : '+') + [a / 60, a % 60].map(n => String(Math.floor(n)).padStart(2, '0')).join(':') : 'UTC';
      await b.say(`${H(s)} ${zone < 0 ? '-' : ''}${H(Math.abs(zone))} USB-TIME .DATE TIME-FROM .`, `${l.slice(0, 10)} ${l.slice(11, 19)} ${z}1`);
      const d = new Date(l); await b.say('9 DIAL . 8 DIAL . 7 DIAL . 4 DIAL . 2 DIAL .', [d.getUTCFullYear() % 100, d.getUTCMonth() + 1, d.getUTCDate(), d.getUTCHours(), d.getUTCMinutes()].map(H).join(' ')); }
    await b.say('TESTNET', /10\.0\.2\.15/); await b.do('0 TIME-ZONE');
    // how the five behave, whether the time is found, how many are asked, words that must be there, the true time
    const ask = async (how, ok, asked, says, at) => {
      shift = at ? Date.parse(at) - Date.now() : 0; servers.forEach((x, i) => { x.how = how[i] || 'good'; x.asked = 0; });
      await b.do('0 TIME-KIND ! 0 UNWANTED !'); const r = await b.do('NET-TIME .', 30000), label = how.join(', ') + (at || '');
      want(label + ': ok?', r.endsWith(ok ? '-1' : ' 0') || r.endsWith('\n0'), r); if (says) want(label + ': says ' + says, says.test(r), r);
      want(label + ': asked ' + asked, servers.map(x => x.asked).join('') === asked, servers.map(x => x.asked).join(''));
      if (ok) { const t0 = now(), v = await b.do('NOW-MS U. U. TIME-FROM .'), t1 = now(), [s, ms, f] = v.split(' ').map(x => parseInt(x, 16)), off = s * 1000 + ms - ((t0 + t1) / 2 + shift);
        want(label + ': right by ' + off.toFixed(0) + ' ms', Math.abs(off) < 80 + (t1 - t0) / 2 && f === 2, v); if (process.env.V) console.log(cpu, label, off.toFixed(0), 'ms'); }
      else await b.say('TIME-FROM .', '0'); };
    await ask(['good'], 1, '11100', /time\.google\.com answers in \d+ ms/);
    for (const x of servers.slice(0, 3)) { want('48 bytes', x.q.length === 48, x.q.length); want('nothing about us', x.q[0] === 0x23 && x.q.subarray(1, 40).every(c => !c), x.q.toString('hex')); }
    want('random numbers', new Set(servers.slice(0, 3).map(x => x.q.subarray(40).toString('hex'))).size === 3, 'twice the same');
    await ask(['slow 400', 'slow 300', 'slow 300'], 1, '11100');                    // they say how long they had it
    await ask(['far 400', 'far 400', 'good'], 1, '11100');                          // the nearest counts
    for (const at of ['2036-02-07T06:28:10Z', '2036-02-07T06:28:20Z', '2051-07-01T00:00:00Z']) await ask(['good'], 1, '11100', null, at);
    await ask(['liar 5000'], 1, '11100'); await ask(['good', 'liar -90'], 1, '11100'); await ask(['good', 'good', 'liar 4000000'], 1, '11100');
    await ask(['liar 100', 'liar 9000'], 1, '11111', /Others/); await ask(['liar 100', 'liar 300', 'liar 500', 'liar 700', 'liar 900'], 0, '11111', /No two servers agree/);
    await ask(['stamp'], 1, '11100', /cloudflare\.com does not answer/); await ask(['attacked', 'attacked', 'attacked'], 1, '11100');
    await ask(['kiss', 'stratum 16', 'stratum 255', 'leap'], 0, '11111', /cloudflare\.com wants no more questions[^]*google\.com does not know[^]*ntp\.org does not know[^]*apple\.com does not know/);
    await ask(['mode', 'zero', 'short'], 1, '11111', /strange[^]*does not know[^]*does not answer/);
    await ask(['good'], 0, '11111', /is in the past/, '2020-01-01T00:00:00Z');
    await ask(['silent', 'silent', 'silent', 'silent', 'silent'], 0, '11111', /does not answer/);
    // who sent us away is left alone; a failure leaves the time as it was
    await b.do('3 UNWANTED !'); servers.forEach(x => { x.how = 'good'; x.asked = 0; }); await b.say('NET-TIME .', /wants no more[^]*-1$/); want('not asked again', servers.map(x => x.asked).join('') === '00111', servers.map(x => x.asked).join(''));
    servers.forEach(x => { x.how = 'stratum 0'; }); await b.say('NET-TIME . TIME-FROM .', /stays as it was[^]*0 2$/); await b.say('0 OUR-IP ! NET-TIME .', /not joined[^]*0$/);
    b.kill(); console.log(b.bad ? 'FAIL' : 'PASS', cpu, 'time', b.good, 'right,', b.bad, 'wrong'); failed |= b.bad > 0;
  }
  if (all || process.argv[2] === 'phone') failed |= await commander();
  process.exit(failed);
})().catch(e => { console.log('FAIL', e.stack); process.exit(1); });
