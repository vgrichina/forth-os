#!/usr/bin/env node
// node test/http.js [arm|x86] [url|gzip|http|tcp|speed ...]: the network part of the browser, web/ and forth/net.fth, in QEMU.
// Both CPUs and all parts if none is named, two emulators at a time; JOBS=n: n. Speed comes last, alone. V=1 says more, TCG=1 emulates the ARM CPU on an ARM Mac, SEED=n repeats a run. Run ./build.sh first. Only servers on this computer are asked: to the box
// it is 10.0.2.2. The network card is a virtio one with a driver here, which can also lose, double, delay and mix up packets.
const { spawn, execFileSync } = require('child_process'), fs = require('fs'), http = require('http'), net = require('net'), zlib = require('zlib'), crypto = require('crypto');
process.chdir(__dirname + '/..');
const args = process.argv.slice(2), cpus = ['arm', 'x86'].filter(c => !args.some(a => /^(arm|x86)$/.test(a)) || args.includes(c));
const parts = ['url', 'gzip', 'http', 'tcp', 'speed'].filter(p => !args.some(a => /^(url|gzip|http|tcp|speed)$/.test(a)) || args.includes(p));
const sleep = ms => new Promise(r => setTimeout(r, ms)), dir = 'build/http-test', NET = process.env.NET || 'forth/net.fth';
const H = n => n.toString(16).toUpperCase();
let seed = Number(process.env.SEED || Date.now() % 1e6);
const random = n => { seed = (seed * 1103515245 + 12345) % 2 ** 31; return Math.floor(seed / 65536) % n; };

// --- the card: registers differ between the CPUs, the rings in memory do not ---
const card = {
  arm: String.raw`
CODE BARRIER D5033FBF ;
VARIABLE NIC
: FIND-NIC 20 FOR A000000 PHYS R@ 1- 200 * + DUP 8 + @ 1 = IF NIC ! R> DROP EXIT THEN DROP NEXT ;
: NIC-ON! ( n -- ) NIC @ 70 + ! ;   : NOTIFY ( q -- ) BARRIER NIC @ 50 + ! ;
: QUEUE! ( a q -- ) NIC @ 30 + ! 100 NIC @ 38 + ! 1000 NIC @ 3C + ! ORIGIN + C RSHIFT NIC @ 40 + ! ;
: NIC-START 1000 NIC @ 28 + ! 0 NIC @ 20 + ! ;
: BUS ORIGIN + ;  46000000 PHYS CONSTANT BLOB`,
  x86: String.raw`
CODE P! 89DA 58 EF 5B ;
CODE TICKS 53 0F31 0FACD008 89C3 ;
: BARRIER ; : ORIGIN 200000 ; VARIABLE NIC
: PCI ( reg -- ) 80002000 OR CF8 P! ;
: FIND-NIC 4 PCI 7 CFC P! 10 PCI CFC P@ -4 AND NIC ! ;
: NIC-ON! ( n -- ) NIC @ 12 + PC! ;   : NOTIFY ( q -- ) NIC @ 10 + PW! ;
: QUEUE! ( a q -- ) NIC @ E + PW! 200000 + C RSHIFT NIC @ 8 + P! ;
: NIC-START 0 NIC @ 4 + P! ;
: BUS 200000 + ;  4000000 PHYS CONSTANT BLOB
VARIABLE HZ-IS 100000 HZ-IS !   : HZ HZ-IS @ ;`}
const driver = cpu => String.raw`HEX
${card[cpu]}
400000 DP !
CREATE OUR-MAC 52 C, 54 C, 0 C, 12 C, 34 C, 56 C, 0 C, 0 C,
VARIABLE TX-AT   VARIABLE ON-PACKET
2000000 CONSTANT RINGS                  \ two of 3 pages each, then their buffers
: RXD 10 * RINGS + ;  : TXD 10 * RINGS 3000 + + ;
: RX-ROOM 800 * RINGS 10000 + + ;  : TX-ROOM 800 * RINGS 90000 + + ;
VARIABLE RX-USED   VARIABLE RX-GIVEN   VARIABLE TX-GIVEN
: GIVE ( id -- ) RX-GIVEN @ FF AND 2* RINGS 1004 + + 2DUP C! 1+ 0 SWAP C! DROP
  1 RX-GIVEN +! BARRIER RX-GIVEN @ 10 LSHIFT RINGS 1000 + ! ;
: NIC-UP
  RINGS 6000 ERASE  FIND-NIC 0 NIC-ON! 1 NIC-ON! 3 NIC-ON! NIC-START RINGS 0 QUEUE! RINGS 3000 + 1 QUEUE!
  0 RX-USED ! 0 RX-GIVEN ! 0 TX-GIVEN !
  100 FOR R@ 1- RX-ROOM BUS R@ 1- RXD ! 800 R@ 1- RXD 8 + ! 2 R@ 1- RXD C + ! R@ 1- GIVE NEXT 7 NIC-ON! 0 NOTIFY ;
\ --- bad weather: of 1000 packets so many are lost, doubled or late; all take LAG ms ---
VARIABLE LOSS VARIABLE DOUBLES VARIABLE MIXED VARIABLE LAG VARIABLE DICE 1 DICE !  0 LOSS ! 0 DOUBLES ! 0 MIXED ! 0 LAG !
: ROLL ( n -- f ) DICE @ 41C64E6D * 3039 + DUP DICE ! 10 RSHIFT FFF AND SWAP < ;
: SINCE-T ( ticks -- ms ) TICKS SWAP - HZ 3E8 / 0 SWAP UM/MOD NIP ;
2200000 CONSTANT HELD   VARIABLE HELD<  VARIABLE HELD>  0 HELD< ! 0 HELD> !   \ 200 of 800: 1 waits, since, how long, length, data
: HELD-AT 1FF AND 800 * HELD + ;
: HOLD-IT ( a n -- ) HELD> @ HELD< @ - 200 < 0= IF 2DROP EXIT THEN
  HELD> @ HELD-AT 1 OVER ! TICKS OVER 4 + ! MIXED @ ROLL IF LAG @ 4 + ELSE LAG @ THEN HZ 3E8 / * OVER 8 + !
  2DUP C + ! 10 + SWAP BYTES> 1 HELD> +! ;
VARIABLE FRAMES-IN   0 FRAMES-IN !
: BE2@ COUNT 8 LSHIFT SWAP C@ OR ;
: HAND ( a n -- ) 1 FRAMES-IN +! DUP E < IF 2DROP EXIT THEN OVER C + BE2@ >R SWAP E + SWAP E - R> ON-PACKET @ EXECUTE ;
: RELEASE-HELD HELD> @ HELD< @ ( end i ) BEGIN 2DUP > WHILE DUP HELD-AT DUP @ IF
    TICKS OVER 4 + @ - OVER 8 + @ U< 0= IF 0 OVER ! DUP 10 + SWAP C + @ HAND ELSE DROP THEN ELSE DROP THEN 1+ REPEAT 2DROP
  BEGIN HELD> @ HELD< @ > IF HELD< @ HELD-AT @ 0= ELSE 0 THEN WHILE 1 HELD< +! REPEAT ;
: ARRIVES ( a n -- ) LOSS @ ROLL IF 2DROP EXIT THEN
  LAG @ MIXED @ OR HELD> @ HELD< @ - OR IF DOUBLES @ ROLL IF 2DUP HOLD-IT THEN HOLD-IT ELSE DOUBLES @ ROLL IF 2DUP HAND THEN HAND THEN ;
: WLAN-DO BEGIN BARRIER RINGS 2000 + @ 10 RSHIFT RX-USED @ FFFF AND = 0= WHILE
    RX-USED @ FF AND 8 * RINGS 2004 + + DUP @ SWAP 4 + @ ( id n ) OVER RX-ROOM A + SWAP A - ARRIVES GIVE 1 RX-USED +! REPEAT
  0 NOTIFY RELEASE-HELD ;
: T, TX-AT @ C! 1 TX-AT +! ;  : T,, DUP 8 RSHIFT T, T, ;  : T,S FOR COUNT T, NEXT DROP ;  : MAC, 6 T,S ;
VARIABLE FRAMES-OUT 0 FRAMES-OUT !
: TX-NOW TX-GIVEN @ FF AND TX-ROOM ;
: DATA[ ( to type -- ) TX-NOW DUP A ERASE A + TX-AT ! SWAP MAC, OUR-MAC MAC, T,, ;
: TX-IT TX-GIVEN @ FF AND DUP TX-ROOM BUS OVER TXD ! TX-AT @ TX-NOW - 46 MAX OVER TXD 8 + ! 0 OVER TXD C + !
  DUP 2* RINGS 4004 + + 2DUP C! 1+ 0 SWAP C! DROP 1 TX-GIVEN +! BARRIER TX-GIVEN @ 10 LSHIFT RINGS 4000 + ! 1 NOTIFY
  BEGIN BARRIER RINGS 5000 + @ 10 RSHIFT TX-GIVEN @ FFFF AND = UNTIL ;
: ]DATA 1 FRAMES-OUT +! LOSS @ ROLL 0= IF TX-IT THEN ;
NIC-UP
`;
// What the tests type: short words for the console
const words = String.raw`HEX
: NET-ON ['] NET-IN ON-PACKET ! DHCP ;
CREATE NAMES 100 ALLOT
: TESTNET NET-ON . OUR-IP @ .IP ;
: SUM-OF ( a n -- ) 0 ROT ROT FOR COUNT ROT 1F * + SWAP NEXT DROP U. ;
VARIABLE N  VARIABLE T0  VARIABLE SUM  CREATE BUF2 10000 ALLOT
: SUM+N ( a n -- ) DUP N +! FOR COUNT SUM @ 1F * + SUM ! NEXT DROP ;
: ASK-RAW ( port bytes -- ok? ) SWAP A000202 SWAP TCP-OPEN DUP IF DROP WEB-BUF SWAP OVER ! WEB-BUF 4 TCP-SEND ELSE NIP THEN ;
: ALL-RAW ( -- ) 0 N ! 0 SUM ! BEGIN BUF2 4000 TCP-READ DUP WHILE BUF2 SWAP SUM+N REPEAT DROP ;
: TIMED-RAW ( -- ) 0 N ! TICKS T0 ! BEGIN BUF2 4000 TCP-READ DUP WHILE N +! REPEAT DROP T0 @ SINCE-T . ;
`;
const sum = b => { let s = 0; for (const c of b) s = (Math.imul(s, 31) + c) >>> 0; return s; };

fs.mkdirSync(dir, { recursive: true });
function image(cpu, files = ['gzip', 'url', 'http'].map(f => `../web/${f}.fth`)) {
  const x86 = cpu === 'x86', w = (n, t) => { fs.writeFileSync(`${dir}/${cpu[0]}-${n}.fth`, t); return `../${dir}/${cpu[0]}-${n}.fth`; };
  const cut = fs.readFileSync(NET, 'latin1').split('\\ --- all of it')[0].replace(/^: NET-ON.*$/m, '');   // what is only for the phone
  const list = [...(x86 ? 'core boot x86 lang text pc console guard stitch86 stitch' : 'core boot arm64 lang virt console trap stitch64 stitch').split(' ').map(f => f + '.fth'),
    w('0', '0 VP !\nNATIVE-ON\n'), 'wpa.fth', w('driver', driver(cpu)), w('net', cut), ...process.env.NET ? [] : files,
    w('words', words), w('1', 'NATIVE-OFF\n'), 'start.fth'];
  process.chdir('forth'); execFileSync('node', ['../tools/cross.js', `../${dir}/${cpu}.img`, ...list]); process.chdir('..');
  if (!x86) { const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm); fs.writeFileSync(`${dir}/arm.img`, Buffer.concat([vm, fs.readFileSync(`${dir}/arm.img`)])); }
}
const own = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
const running = new Set(); process.on('exit', () => running.forEach(q => q.kill())); for (const s of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(s, () => process.exit(9));
async function box(cpu, name, blob) {
  const file = `${dir}/${cpu}-${name}.blob`; if (blob) fs.writeFileSync(file, blob);
  const q = spawn(cpu === 'x86' ? 'qemu-system-i386' : 'qemu-system-aarch64', [...cpu === 'x86' ? ['-kernel', 'build/bootvm', '-initrd', `${dir}/x86.img`]
    : ['-M', 'virt', ...own ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'], '-kernel', `${dir}/arm.img`], '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
    '-netdev', 'user,id=n', '-device', cpu === 'x86' ? 'virtio-net-pci,netdev=n,addr=4,romfile=' : 'virtio-net-device,netdev=n',
    ...blob ? ['-device', `loader,force-raw=on,addr=${cpu === 'x86' ? '0x4000000' : '0x46000000'},file=${file}`] : []]);
  running.add(q); let got = ''; const log = fs.createWriteStream(`${dir}/${cpu}-${name}.out`);
  for (const s of [q.stdout, q.stderr]) s.on('data', d => { got += d.toString('latin1'); log.write(d); });
  const b = { bad: 0, good: 0, q, get got() { return got; }, kill() { running.delete(q); q.kill(); },
    async raw(text, want, ms = 20000) { const n = got.length; q.stdin.write(text); for (const end = Date.now() + ms; !want.test(got.slice(n)); await sleep(2)) if (Date.now() > end) return got.slice(n) + ' [no more came]'; return got.slice(n); },
    async do(line, ms) { const r = await b.raw(line + '\r', / (ok|\.\.)\r\n|\?\r\n|\^C\r\n|fault[^\r]*\r\n/, ms); return r.replace(/\r/g, '').replace(line, '').replace(/ (ok|\.\.)\n$/, '').trim(); },
    is(what, r, want) { const ok = want instanceof RegExp ? want.test(r) : r === want; b[ok ? 'good' : 'bad']++; if (!ok) console.log(`FAIL ${cpu} ${name}: ${what}\n  got    ${JSON.stringify(r).slice(0, 600)}\n  wanted ${want instanceof RegExp ? want : JSON.stringify(want).slice(0, 600)}`); return ok; },
    async say(line, want, what, ms) { return b.is(what || line, await b.do(line, ms), want); } };
  for (const end = Date.now() + 40000; !/forth-os \S+\r\n/.test(got); await sleep(10)) if (Date.now() > end || /\?\s/.test(got)) { console.log('FAIL', cpu, name, 'does not start:', got.slice(-500)); b.kill(); throw Error('no start'); }
  await sleep(50); await b.do('HEX');
  if (cpu === 'x86') { const at = async () => [parseInt(await b.do('TICKS U.'), 16), performance.now()], [t0, m0] = await at(); await sleep(500); const [t1, m1] = await at(); await b.do(`${H(Math.round(((t1 - t0) >>> 0) / (m1 - m0) * 1000))} HZ-IS !`); }   // its clock has no known speed
  return b;
}
const listen = s => new Promise(r => s.listen(0, '127.0.0.1', () => r(s.address().port)));
const tests = {};

// --- TCP ---
const noise = n => { const b = Buffer.alloc(n); for (let i = 0, s = n + 7; i < n; i++) { s = (Math.imul(s, 1103515245) + 12345) >>> 0; b[i] = s >> 16; } return b; };
// asked with 4 bytes: a length. Sends so many and closes
const source = () => net.createServer(s => { let q = Buffer.alloc(0); s.on('error', () => {}); s.on('data', d => { q = Buffer.concat([q, d]); if (q.length === 4) s.end(noise(q.readUInt32LE(0))); }); });
tests.speed = async (cpu) => {
  const port = await listen(source()), b = await box(cpu, 'speed'); await b.say('TESTNET', '-1 10.0.2.15');
  const out = [];
  for (const lag of [0, 5, 20, 50]) {
    const n = lag > 20 ? 3e6 : 8e6, ms = parseInt(await b.do(`${H(lag)} LAG ! ${H(port)} ${H(n)} ASK-RAW . TIMED-RAW`, 60000).then(r => r.split(' ')[1]), 16);
    b.is('length', await b.do('N @ .'), H(n)); out.push(`${lag} ms away: ${(n / ms / 1000).toFixed(2)} MB/s`); await b.do('TCP-CLOSE');
  }
  console.log(cpu, 'TCP', out.join(', ')); return b;
};

tests.tcp = async (cpu) => {
  const port = await listen(source()), b = await box(cpu, 'tcp'); await b.say('TESTNET', '-1 10.0.2.15');
  const get = async (n, what) => b.say(`${H(port)} ${H(n)} ASK-RAW . ALL-RAW N @ U. SUM @ U. TCP-CLOSE`, `-1 ${H(n)} ${H(sum(noise(n)))}`, what, 60000);
  for (const n of [0, 1, 1460, 65535, 65536, 65537, 1000003]) await get(n, n + ' bytes');
  const weather = async (loss, doubles, mixed, lag, n) => { const t = Date.now(); await b.do(`${H(loss)} LOSS ! ${H(doubles)} DOUBLES ! ${H(mixed)} MIXED ! ${H(lag)} LAG ! ${random(1e6)} DICE !`);
    await get(n, `${n} bytes, of 4096 packets ${loss} lost, ${doubles} twice, ${mixed} late`); if (process.env.V) console.log(cpu, loss, doubles, mixed, lag, Date.now() - t, 'ms'); };
  await weather(0, 400, 0, 0, 1e6); await weather(0, 0, 400, 1, 1e6); await weather(0, 400, 800, 3, 1e6);
  await weather(40, 0, 0, 0, 1e6); await weather(120, 100, 100, 1, 4e5); await weather(200, 0, 0, 0, 6e4); await weather(0, 0, 0, 0, 1e5);
  // what we send, in bad weather too; a server that only adds up
  let heard = []; const sink = await listen(net.createServer(s => { const all = []; s.on('error', () => {}); s.on('data', d => all.push(d)); s.on('end', () => { heard.push(Buffer.concat(all)); s.end(); }); }));
  await b.do(`: FILL-UP BUF2 10000 FOR R@ 7 * OVER C! 1+ NEXT DROP ; FILL-UP`); const up = Buffer.from(Array.from({ length: 65536 }, (_, i) => (65536 - i) * 7 & 255));
  for (const loss of [0, 200]) { await b.do(`${H(loss)} LOSS ! ${H(loss)} DOUBLES !`); await b.say(`A000202 ${H(sink)} TCP-OPEN . BUF2 ${H(loss ? 12000 : 65536)} TCP-SEND . TCP-CLOSE TCP-STATE @ .`, '-1 -1 0', 'sending', 60000);
    await sleep(100); b.is('what arrived', H(sum(heard.pop() || [])), H(sum(up.subarray(0, loss ? 12000 : 65536)))); }
  await b.do('0 LOSS ! 0 DOUBLES !');
  // six at once, read in turn, and one that is not read for a while: its window closes and opens
  await b.do(`CREATE NS 18 ALLOT CREATE SUMS 18 ALLOT`);
  await b.do(`: SIX 6 FOR R@ 1- TCP-USE ${H(port)} R@ 30D40 * ASK-RAW . 0 NS R@ 1- 4 * + ! 0 SUMS R@ 1- 4 * + ! NEXT ;`);
  await b.do(`: ROUND 0 6 FOR R@ 1- TCP-USE BUF2 1000 TCP-READ DUP IF 1 ROT DROP SWAP N 0 ! R@ 1- 4 * DUP SUMS + @ SUM ! NS + @ N ! BUF2 SWAP SUM+N R@ 1- 4 * DUP SUMS + SUM @ SWAP ! NS + N @ SWAP ! ELSE DROP THEN NEXT ;`.replace('N 0 ! ', ''));
  await b.say('SIX', '-1 -1 -1 -1 -1 -1'); await b.do(': POLL 12C FOR TCP-DO 1 MS NEXT ; POLL'); await b.do('BEGIN-ALL'.replace(/.*/, ': ROUNDS BEGIN ROUND 0= UNTIL ; ROUNDS'), 60000);
  await b.say(': .ALL 6 FOR NS R@ 1- 4 * + @ U. SUMS R@ 1- 4 * + @ U. R@ 1- TCP-USE TCP-STATE @ . TCP-CLOSE NEXT ; .ALL', [6, 5, 4, 3, 2, 1].map(i => `${H(i * 200000)} ${H(sum(noise(i * 200000)))} 3`).join(' '), 'six connections at once');
  await b.say('A000202 1 TCP-OPEN .', '0', 'a closed port'); await b.say(`0 TCP-USE ${H(port)} 4C4B40 ASK-RAW . BUF2 1000 TCP-READ 0= . TCP-HANG-UP TCP-STATE @ . POLL TCP# @ 10000 > .`, '-1 0 0 0', 'hanging up while they send');
  await get(5000, 'and again');
  await b.say(`S" 10.0.2.2" DOTTED U. S" 1.2.3" DOTTED . S" 1.2.3.256" DOTTED . S" 1.2.3.4x" DOTTED . S" 255.255.255.255" DOTTED U.`, 'A000202 0 0 0 FFFFFFFF'); return b;
};

// --- HTTP: servers that behave, and raw ones that do not ---
tests.http = async (cpu) => {
  const b = await box(cpu, 'http'); await b.say('TESTNET', '-1 10.0.2.15');
  let asked = [], sockets = new Set(), port2;
  const page = Buffer.from(Array.from({ length: 3000 }, (_, i) => `<p>line ${i} of a page</p>\n`).join(''));
  const good = http.createServer((q, s) => {
    const n = sockets.size; sockets.add(q.socket); const all = []; q.on('data', d => all.push(d)); q.on('end', async () => {
      const body = Buffer.concat(all), [path, arg] = q.url.slice(1).split('?'); asked.push({ url: q.url, method: q.method, headers: q.headers, body: body.toString('latin1'), raw: q.rawHeaders, fresh: sockets.size > n });
      const type = { 'Content-Type': 'text/html; charset="UTF-8"', ETag: 'abc  ' };
      const ways = {
        plain: () => { s.writeHead(200, { ...type, 'Content-Length': page.length }); s.end(page); },
        chunked: async () => { s.writeHead(200, type); for (let i = 0; i < page.length;) { const n = 1 + (i * 7 + 13) % 5000; s.write(page.subarray(i, i += n)); if (i % 3 === 0) await sleep(1); } s.end(); },
        gzip: () => { s.writeHead(200, { ...type, 'Content-Encoding': 'gzip' }); s.end(zlib.gzipSync(page)); },
        deflate: () => { s.writeHead(200, { ...type, 'Content-Encoding': 'deflate' }); s.end(zlib.deflateSync(page)); },
        rawdeflate: () => { s.writeHead(200, { ...type, 'Content-Encoding': 'deflate' }); s.end(zlib.deflateRawSync(page)); },
        badgzip: () => { const z = zlib.gzipSync(page); z[z.length >> 1] ^= 64; s.writeHead(200, { ...type, 'Content-Encoding': 'gzip' }); s.end(z); },
        bomb: () => { s.writeHead(200, { ...type, 'Content-Encoding': 'gzip' }); s.end(zlib.gzipSync(Buffer.alloc(3e7))); },
        brotli: () => { s.writeHead(200, { ...type, 'Content-Encoding': 'br' }); s.end('xx'); },
        none: () => { s.writeHead(204); s.end(); },
        missing: () => { s.writeHead(404, { 'Content-Type': 'text/plain' }); s.end('no such page'); },
        to: () => { s.writeHead(+arg || 302, { Location: '../x/./plain' }); s.end('look there'); },
        away: () => { s.writeHead(301, { Location: `//10.0.2.2:${port2}/other?a b` }); s.end(); },
        ever: () => { s.writeHead(302, { Location: '/ever?' + (+arg + 1) }); s.end('x'.repeat(100)); },
        nowhere: () => { s.writeHead(302, { Location: 'http://' }); s.end(); },
        secure: () => { s.writeHead(302, { Location: 'https://10.0.2.2/' }); s.end(); },
        mail: () => { s.writeHead(302, { Location: 'mailto:a@b' }); s.end(); },
        heads: () => { for (let i = 0; i < 100; i++) s.setHeader('X-' + i, 'y'.repeat(150)); s.end('many lines'); },
        echo: () => { s.writeHead(201, { 'Content-Type': 'application/json' }); s.end(body); },
        events: async () => { s.writeHead(200, { 'Content-Type': 'text/event-stream' }); for (let i = 0; i < 4; i++) { s.write(`event: tick\r\ndata: {"n":${i}`); await sleep(150); s.write(`}\n\n`); await sleep(150); } s.end('data: [DONE]'); },
      };
      (ways[path.replace('x/', '')] || (() => s.end('you asked ' + q.url)))();
    });
  });
  good.keepAliveTimeout = 60000; good.maxHeaderSize = 1 << 20; const port = await listen(good), at = `http://10.0.2.2:${port}/`; let second = 0;
  port2 = await listen(http.createServer((q, s) => { second++; s.end('the other says ' + q.url); }));
  await b.do('4000000 100000 REGION : G GET 2DUP SUM-OF U. DROP HTTP-CODE @ U. WHY TYPE ; : GT GET TYPE SPACE HTTP-CODE @ U. WHY TYPE ;'.replace('4000000', cpu === 'x86' ? '3000000' : '3000000'));
  const G = (path, want, what, ms) => b.say(`S" ${at}${path}" G`, want, what || path, ms), GT = (url, want, what, ms) => b.say(`S" ${url}" GT`, want, what || url, ms);
  const whole = `${H(sum(page))} ${H(page.length)} C8`;
  await G('plain', whole); await b.say('MIME TYPE SPACE CHARSET TYPE SPACE S" ETAG" HTTP-FIELD TYPE S" nix" HTTP-FIELD . .', 'text/html UTF-8 abc0 0');
  for (const w of ['chunked', 'gzip', 'deflate', 'rawdeflate']) await G(w, whole);
  b.is('one connection for all of it', sockets.size, 1);
  const h = asked[0]; b.is('what it says about us', JSON.stringify(h.raw), JSON.stringify(['Host', `10.0.2.2:${port}`, 'User-Agent', 'Mozilla/5.0', 'Accept', '*/*', 'Accept-Encoding', 'gzip']));
  await GT(at + 'none', 'CC'); await GT(at + 'missing', 'no such page 194'); await b.say('MIME TYPE CHARSET TYPE', 'text/plain');
  await GT(at + 'some thing?q=1#frag', 'you asked /some%20thing?q=1 C8'); await G('badgzip', /the packed data is|check sum/); await G('bomb', /^0 100000 C8 it is larger than its room/);
  await G('brotli', /packed in an unknown way/); await G('plain', whole, 'after those');
  for (const c of [301, 302, 303, 307, 308]) await G('x/to?' + c, whole); await b.say('PAGE-URL TYPE', at + 'x/plain');
  await GT(at + 'away', 'the other says /other?a%20b C8', 'a redirect to another host'); await b.say('PAGE-URL TYPE', `http://10.0.2.2:${port2}/other?a%20b`);
  await GT(at + 'ever?0', /^12E too many redirects/); await GT(at + 'nowhere', /nowhere/); await GT(at + 'secure', /^12E https: not yet/); await GT(at + 'mail', /not an address/);
  await GT('https://10.0.2.2/', '0 https: not yet'); await GT('mailto:x', /^0 not an address/); await GT('', /^0 not an address/); await GT('http://10.0.2.2:1/', /^0 no such host/);
  await GT(at + 'heads', 'many lines C8'); await b.say('S" x-99" HTTP-FIELD NIP .', '96');
  // an interface: a method, lines, a body, pieces as they come
  await b.do(`: SHOW TYPE ; : KEY$ S" sk-secret" ; : J S" POST" S" ${at}echo" HTTP[ S" application/json" S" content-type" +HEAD KEY$ S" x-api-key" +HEAD ;`.slice(0, 250));
  // lines for the head go over https, unless somebody wants it otherwise
  let before = asked.length; await b.say(`J S" {'a':1}" ' SHOW ]HTTP . WHY TYPE`, /^0 lines for the head go only over https/); await b.say('MINE MINE-ROOM FOR COUNT IF 1 N +! THEN NEXT DROP'.replace(/^/, ': LEFT-IN 0 N ! ') + ' N @ . ; LEFT-IN', '0', 'and they are wiped'); b.is('not asked', asked.length, before);
  await b.say(`S" POST" S" ${at}echo" HTTP[ S" plain" ' SHOW ]HTTP . HTTP-CODE @ .`, 'plain-1 C9', 'without lines it goes');
  await b.say(`J S" {'a':1}" ' SHOW ]HTTP-PLAIN . HTTP-CODE @ .`, "{'a':1}-1 C9", 'POST'); const p = asked.at(-1);
  b.is('as the server saw it', [p.method, p.body, p.headers['x-api-key'], p.headers['content-type'], p.headers['content-length'], p.headers['accept-encoding']].join(), "POST,{'a':1},sk-secret,application/json,7,");
  await b.say(': ZEROS ( a u -- n ) 0 ROT ROT FOR COUNT IF SWAP 1+ SWAP THEN NEXT DROP ; MINE MINE-ROOM ZEROS . ASK-BUF ASK-ROOM ZEROS .', '0 0', 'the key is wiped');
  await b.say(`: BIG S" PUT" S" ${at}echo" HTTP[ BLOB 0 + 13880 ['] SUM+N ]HTTP ; 0 N ! 0 SUM ! BIG . N @ U.`, '-1 13880', 'a large body'); b.is('its length there', asked.at(-1).body.length, 80000);
  await b.say(`S" POST" S" ${at}x/to?307" HTTP[ S" v" S" authorization" +HEAD S" x" ' SHOW ]HTTP-PLAIN . HTTP-CODE @ .`, 'look there-1 133', 'no redirect with a key'); b.is('it stayed', asked.at(-1).url, '/x/to?307');
  await b.say(`S" GET" S" ${at}none" HTTP[ S" a|b" S" x" +HEAD 0 0 ' SHOW ]HTTP-PLAIN .`, '-1'); b.is('a | stays in a line', asked.at(-1).headers.x, 'a|b');
  // a name cannot end its line, nor begin the value; a value cannot end it
  await b.do('CREATE ODD 41 C, 3A C, 20 C, 42 C, D C, A C, 43 C, 9 C, 44 C, 0 C, 7F C, 45 C, CREATE ODD2 76 C, D C, A C, 77 C, 3A C, 78 C,');
  await b.say(`S" GET" S" ${at}none" HTTP[ ODD2 6 ODD C +HEAD 0 0 ' SHOW ]HTTP-PLAIN .`, '-1'); b.is('an odd name', asked.at(-1).raw.slice(6).join('|'), 'ABCDE|vw:x');
  // what was asked for ends where the head ends
  await b.do(': ZS FOR 5A OVER C! 1+ NEXT DROP ; HEAD HEAD# @ + 20 ZS HEAD HEAD# @ + 4 + 3A SWAP C! CREATE BEHIND A C, A C, 5A C, 5A C, 5A C, 5A C,'); await b.say('BEHIND 1+ 5 HTTP-FIELD . .', '0 0', 'a field behind the end'); await b.say('HEAD 4000 HTTP-FIELD . . HEAD 7FFFFFFF HTTP-FIELD . . HEAD FFFFFFFF HTTP-FIELD . .', '0 0 0 0 0 0', 'names far too long');
  await b.do(`VARIABLE E0 : EV TYPE ." /" E0 @ SINCE-T 12C / . ; ' EV ON-LINE !`);
  await b.say(`TICKS E0 ! S" GET" S" ${at}events" HTTP[ 0 0 ' EVENT-LINES ]HTTP .`, /^event: tick\/0 data: {"n":0}\/0 \/\d event: tick\/\d data: {"n":1}\/\d \/\d event: tick\/\d data: {"n":2}\/\d \/\d event: tick\/[1-9] data: {"n":3}\/[1-9] \/[1-9] data: \[DONE\]\/[1-9] -1$/, 'events as they come');
  // servers with bad manners: each answers with these pieces, an x is a wait
  const ok = 'HTTP/1.1 200 OK\r\n', ch = ok + 'Transfer-Encoding: chunked\r\n\r\n';
  const rude = { lines: [['HTTP/1.1 200\nContent-Length: 3\n\nabc'], 'abc C8'], slow: [[...(ok + 'Content-Length: 5\r\n\r\nhello')], 'hello C8'], hints: ['HTTP/1.1 103 Hints\r\nLink: a\r\n\r\nHTTP/1.1 100 Go\r\n\r\n' + ok + 'content-LENGTH:2\r\n\r\nhi'].concat().length && [['HTTP/1.1 103 Hints\r\nLink: a\r\n\r\nHTTP/1.1 100 Go\r\n\r\n' + ok + 'content-LENGTH:2\r\n\r\nhi'], 'hi C8'],
    old: [['HTTP/1.0 200 OK\r\n\r\nuntil the end'], 'until the end C8'], oddchunks: [[ch + '0003;ext="a"\r\nabc\r\n1 \r\nd\r\n00\r\nTrailer: x\r\n\r\n'], 'abcd C8'], cutchunks: [[ch, '1', '0\r', '\nabcdefgh', 'ijklmnop', '\r', '\n3\r\n', 'xyz', '\r\n0\r\n\r', '\n'], 'abcdefghijklmnopxyz C8'],
    badsize: [[ch + 'zz\r\nabc'], ' C8 damaged chunks'], hugesize: [[ch + 'FFFFFFFFF\r\nabc'], ' C8 damaged chunks'], minus: [[ch + '-1\r\nabc'], ' C8 damaged chunks'], nocrlf: [[ch + '3\r\nabcd\r\n0\r\n\r\n'], 'abc C8 damaged chunks'],
    cut: [[ok + 'Content-Length: 10\r\n\r\nabc'], 'abc C8 it ended too early'], cut2: [[ch + '10\r\nabc'], 'abc C8 it ended too early'], cuthead: [[ok + 'Content-Le'], /C8 it ended too early/], nothing: [[], /^0 no answer/],
    garbage: [['SSH-2.0-OpenSSH\r\n\r\n'], /^0 this is not HTTP/], code: [['HTTP/1.1 2x0 OK\r\n\r\n'], / this is not HTTP/], length: [[ok + 'Content-Length: -5\r\n\r\nabc'], / strange length/], long: [[ok + 'Content-Length: 99999999999\r\n\r\nabc'], / far too long/],
    hugehead: [[ok, ...Array(60).fill('X: ' + 'a'.repeat(1000) + '\r\n')], / its head is too long/], oneline: [[ok + 'X: ', ...Array(60).fill('a'.repeat(1000))], / its head is too long/], reset: [[ok + 'Content-Length: 10\r\n\r\nabc', 'reset'], /^(abc)? (C8|0) (the connection broke|no answer)/],
    silent: [[ok + 'Content-Length: 10\r\n\r\nabc', 'hang'], /^abc C8 the connection broke, or it was silent/], dripping: [[ok + 'Content-Length: 100\r\n\r\n', ...Array(99).fill('a')], /^a+ C8 it takes too long/], endless: [['HTTP/1.1 100 Go\r\n\r\n', 'again'], / it takes too long/] };
  for (const [name, [pieces, want]] of Object.entries(rude)) {
    const s = net.createServer(c => { c.setNoDelay(true); c.on('error', () => {}); c.once('data', async () => { for (const p of pieces) { if (p === 'reset') return c.resetAndDestroy(); if (p === 'hang') return; if (p === 'again') { while (!c.destroyed) { c.write(pieces[0]); await sleep(5); } return; } c.write(p); if (pieces.length > 1) await sleep(name === 'dripping' ? 50 : 3); } c.end(); }); });
    const p = await listen(s), limit = { silent: '5DC TIME-LIMIT !', dripping: '5DC GET-LIMIT !', endless: '5DC GET-LIMIT !' }[name]; if (limit) await b.do(limit);
    const t = Date.now(); await GT(`http://10.0.2.2:${p}/`, typeof want === 'string' ? want.trim() : want, name); if (limit) { b.is(name + ' in time', Date.now() - t < 4000, true); await b.do('7530 TIME-LIMIT ! 1D4C0 GET-LIMIT !'); } s.close();
  }
  // a kept connection that died meanwhile; many hosts; Ctrl-C; names
  await GT(at + 'a', 'you asked /a C8'); good.closeAllConnections(); await sleep(100); await GT(at + 'b', 'you asked /b C8', 'after the server has closed'); await GT(at + 'c', 'you asked /c C8');
  const eight = []; for (let i = 0; i < 8; i++) { let n = 0, s = http.createServer((q, r) => { n++; r.end('host ' + i); }); s.on('connection', () => s.count = (s.count || 0) + 1); eight.push([s, await listen(s)]); }
  for (let k = 0; k < 2; k++) for (let i = 0; i < 8; i++) await GT(`http://10.0.2.2:${eight[i][1]}/`, `host ${i} C8`, 'eight hosts');
  const quiet = await listen(net.createServer(c => { c.on('error', () => {}); })); b.q.stdin.write(`S" http://10.0.2.2:${quiet}/" GT\r`); await sleep(700);
  b.is('Ctrl-C', await b.raw('\x03', /\^C\r\n/, 5000), /\^C/); await sleep(200); await b.say('HEX TCP-STATE @ .', '0', 'and the connection is closed'); await GT(at + 'd', 'you asked /d C8');
  await b.do('A000202 3 NEIGHBORS DROP DROP DROP'); return b;
};

// --- URLs, against Node's ---
const pack = cases => Buffer.concat([...cases.flat().flatMap(s => { const t = Buffer.from(s), n = Buffer.alloc(4); n.writeUInt32LE(t.length); return [n, t, Buffer.alloc(-t.length & 3)]; }), Buffer.from([255, 255, 255, 255])]);
tests.url = async (cpu) => {
  const bases = ['http://a.com/b/c/d?q#f', 'https://x.org', 'http://h.de:8080/dir/', 'http://a.com/b/..%2e/c?/../x', 'mailto:me@x'];
  const links = ['', '#top', '?x=1', 'g', './g', 'g/', '/g', '//g', '//g/h', '../g', '../../../g', '..', '.', './', '../', 'g;x=1/../y', 'g?y/./x', 'g#s/../x', '/./g', '/../g', 'g.', '..g', 'http:g', 'http:/g', 'http:///g', 'https:g', 'HTTP://WWW.Example.COM/Path', 'http://a.com:80/', 'http://a.com:443/', 'https://a.com:443/', 'https://a.com:0080/x',
    'http://a.com:65535', 'http://a.com:65536', 'http://a.com:x/', 'http://a.com:/', 'http://u:p@a.com/x', 'http://u@p@a.com:81/x', 'http://127.1/', 'http://0x7f.0.0.1', 'http://017700000001', 'http://1.2.3.4.5/', 'http://1.2.3.256', 'http://256.1', 'http://4294967295', 'http://4294967296', 'http://1.2.3.', 'http://1.2.3.4.', 'http://1..2', 'http://a.1', 'http://a.0x', 'http://09.1', 'http://1.2.3.4a/',
    'http://a b/', 'http://a%20b/', 'http://%61%2Ecom/', 'http://a%2fb/', 'http://a<b', 'http://', 'http://?x', 'http:', 'https:', '  http://a.com/x  ', 'ht\ntp://a.\tcom/a\r\nb', 'a b c', 'ä/ö?ü#ß', '/a"b<c>d`e{f}g|h\\i^j[k]l\'m', '?a"b<c>d`e{f}g|h\\i^j[k]l\'m#a"b<c>d`e{f}g|h\\i^j[k]l\'m', '%2e%2e/x', '.%2E/x', '%2e', '/a/%2E%2e/b', '%zz%', '\\\\a.com\\b\\..\\c', '/\\a.com/b', '\\x',
    'javascript:void(0)', 'MAILTO:Me@X.com', 'data:text/plain,hi', 'tel:+1', 'a:b', '1a:b', 'a/b:c', ':x', '//', '///', '///x.com/y', '/a//b//../c', '//a.com:81?x', 'x?y?z#a#b', 'http://a.com?x', 'http://a.com#x', 'http://a_b.com/', 'http://a.com./', 'http://-a.com/', 'http://a.com/\x01\x7f', 'x'.repeat(3000), 'http://' + 'y'.repeat(60) + '.com/'];
  const cases = []; for (const b of bases) for (const l of links) cases.push([b, l]);
  const bits = ['http:', 'https:', '/', '//', '..', '.', 'a', 'b.c', '?', '#', ':', '%2e', '\\', '@', '80', ' ', 'x y', '%41', '1.2', '0x1', '"', '\t', '[', ';', '=', '&', 'Z'];
  for (let i = 0; i < 4000; i++) cases.push([bases[random(4)], Array.from({ length: 1 + random(8) }, () => bits[random(bits.length)]).join('')]);
  const b = await box(cpu, 'url', pack(cases));
  const want = cases.map(([base, link]) => { try { const u = new URL(link, base); if (/^https?:$/.test(u.protocol)) { u.username = u.password = ''; if (/\[|xn--/.test(u.host)) return null; } else return null; return [u.href, u.hostname, u.port || (u.protocol === 'http:' ? 80 : 443), u.href.slice(u.origin.length).replace(/#[^]*/, ''), u.hash.slice(1)].join(' '); } catch { return 'no'; } });
  await b.do(`: ITEM ( a -- a' a u ) DUP @ OVER 4 + SWAP 2DUP + 3 + -4 AND >R ROT DROP R> ROT ROT ;`);
  await b.do(`: D. BASE @ >R DECIMAL 0 U.R R> BASE ! ; : PARTS SPACE URL-HOST TYPE SPACE URL-PORT D. SPACE URL-PATH TYPE SPACE URL-HASH TYPE ;`);
  await b.do(`: ONE 2DUP + 0= IF 2DROP ." no" ELSE TYPE URL-WEB? IF PARTS THEN THEN ; VARIABLE TWO`);
  await b.do(`: ALL-URLS BLOB BEGIN DUP @ 1+ WHILE ITEM ROT TWO ! TWO @ ITEM ROT TWO ! URL-JOIN ." ~" ONE ." ;" CR TWO @ REPEAT DROP ." done" ;`);
  const r = await b.do('ALL-URLS', 60000), got = ('\n' + r).split('\n~').slice(1).map(s => s.replace(/;\n?(done)?$/, ''));
  b.is('how many', got.length, cases.length);
  let shown = 0; cases.forEach((c, i) => { if (want[i] === null) return; if (got[i] === want[i]) b.good++; else { b.bad++; if (shown++ < 15) console.log(`FAIL ${cpu} url ${JSON.stringify(c)}\n  got    ${got[i]}\n  wanted ${want[i]}`); } });
  await b.say('S" http://a.b" S" mailto:X y" URL-JOIN TYPE S" MAILTO:X" URL-PARSE TYPE URL-WEB? .', 'mailto:X ymailto:X0'); return b;
};

// --- gzip, zlib, raw deflate, against Node's ---
tests.gzip = async (cpu) => {
  const text = Buffer.concat(fs.readdirSync('forth').map(f => fs.readFileSync('forth/' + f))), from = (n, kind) => { const b = Buffer.alloc(n), at = random(text.length - n); for (let i = 0; i < n; i++) b[i] = [() => random(256), () => text[at + i], () => 65, () => random(3) ? 48 + random(4) : b[Math.max(0, i - 1 - random(32768))]][kind](); return b; };
  const cases = [], add = (kind, data, want) => cases.push({ kind, data, want: want ?? undo(kind, data) });
  const undo = (kind, d) => { try { return [zlib.inflateRawSync, zlib.inflateSync, zlib.gunzipSync][kind](d); } catch (e) { return null; } };
  const make = [zlib.deflateRawSync, zlib.deflateSync, zlib.gzipSync], Z = zlib.constants;
  const sizes = [0, 1, 2, 3, 4, 5, 63, 64, 65, 257, 258, 259, 1000, 32767, 32768, 32769, 65535, 65536, 65537, 99999];
  for (const n of sizes) for (let kind = 0; kind < 4; kind++) add(random(3), make[cases.length % 3](from(n, kind), { level: random(10), strategy: random(5), memLevel: 1 + random(9) }), 0);
  for (const c of cases) { c.kind = c.data[0] === 31 && c.data[1] === 139 ? 2 : undo(1, c.data) ? 1 : 0; c.want = undo(c.kind, c.data); }
  const two = Buffer.concat([zlib.gzipSync('first '), zlib.gzipSync('second')]);
  add(2, Buffer.concat([Buffer.from([31, 139, 8, 12, 1, 2, 3, 4, 5, 6, 3, 0, 1, 2, 3]), Buffer.from('name\0'), zlib.gzipSync('with a name').subarray(10)]));
  const good = cases.length; add(2, two); add(2, Buffer.concat([two, Buffer.from('rubbish')]), Buffer.from('first second'));   // Node refuses that, browsers do not
  // cut, one bit or byte changed, rubbish
  for (let i = 0; i < 1500; i++) { const c = cases[random(good)], d = Buffer.from(c.data.subarray(0, 3000)); if (!d.length || c.data.length > 3000 && i % 4) { i--; continue; }
    if (i % 5 === 0) add(c.kind, d.subarray(0, random(d.length))); else { const at = random(i % 2 ? Math.min(d.length, 60) : d.length); d[at] = i % 3 ? d[at] ^ 1 << random(8) : random(256); add(c.kind, d); } }
  for (let i = 0; i < 500; i++) add(0, Buffer.from(Array.from({ length: 1 + random(200) }, () => random(256))));
  const big = Buffer.concat([text, text, text].map((t, i) => t.subarray(i * 1000))), packed = zlib.gzipSync(big);
  const num = n => { const b = Buffer.alloc(4); b.writeUInt32LE(n >>> 0); return b; };
  const b = await box(cpu, 'gzip', Buffer.concat([...cases, { kind: 2, data: packed }].flatMap(c => [num(c.kind), num(c.data.length), c.data, Buffer.alloc(-c.data.length & 3)]).concat(num(-1))));
  // in pieces of changing size, so that each place meets an end
  await b.do('3000000 CONSTANT THERE VARIABLE SIZE');
  await b.do(`: ONE-Z ( a -- a' ) >R R@ 8 + R@ 4 + @ THERE 800000 R@ @ UNPACK-AS WHY NIP IF DROP ." no" ELSE THERE SWAP DUP U. SUM-OF THEN CR R> DUP 4 + @ + B + -4 AND ;`);
  await b.do(`: ALL-Z BLOB ${H(cases.length)} FOR ONE-Z NEXT DROP ." done" ;`);
  let shown = 0; const check = (r, what) => { const got = r.split('\n').map(s => s.trim()); b.is(what + ': how many', got.length, cases.length + 1);
    cases.forEach((c, i) => { const want = c.want ? `${H(c.want.length)} ${H(sum(c.want))}` : 'no'; if (got[i] === want) b.good++; else { b.bad++; if (shown++ < 10) console.log(`FAIL ${cpu} gzip ${what}: case ${i} of ${good} good ones, kind ${c.kind}, ${c.data.length} bytes ${c.data.subarray(0, 40).toString('hex')}\n  got ${got[i]} wanted ${want}`); } }); };
  check(await b.do('ALL-Z', 60000), 'whole'); b.is('some damaged ones are fine', cases.slice(good).filter(c => c.want).length > 20, true);
  await b.do(`: U-PIECES U-FROM @ U-FROM# @ SIZE @ 1+ 7 AND DUP SIZE ! 1+ MIN DUP NEGATE U-FROM# +! DUP U-FROM +! ; 0 SIZE !`);
  await b.do(`: UNPACK-AS >R U-TO# ! U-TO ! U-FROM# ! U-FROM ! 0 U-GOT ! 0 WHY# ! ['] U-PIECES 'MORE ! ['] U-OUT 'SPILL ! R> ['] INFLATE CATCH DUP IF NIP THEN DROP U-GOT @ ;`);
  await b.do(`: ONE-Z ( a -- a' ) >R R@ 8 + R@ 4 + @ THERE 800000 R@ @ UNPACK-AS WHY NIP IF DROP ." no" ELSE THERE SWAP DUP U. SUM-OF THEN CR R> DUP 4 + @ + B + -4 AND ;`);
  await b.do(`: ALL-Z BLOB ${H(cases.length)} FOR ONE-Z NEXT DROP ." done" ;`); check(await b.do('ALL-Z', 90000), 'in small pieces');
  await b.do(`: LAST BLOB ${H(cases.length)} FOR DUP 4 + @ + B + -4 AND NEXT ;`); await b.do(`: BIG LAST DUP 8 + SWAP 4 + @ THERE 800000 2 ; : U-WHOLE U-FROM @ U-FROM# @ 0 U-FROM# ! ; ' U-WHOLE CONSTANT W`);
  await b.do(`: RUN-BIG BIG DROP U-TO# ! U-TO ! U-FROM# ! U-FROM ! 0 U-GOT ! W 'MORE ! ['] U-OUT 'SPILL ! 2 INFLATE U-GOT @ ; VARIABLE T1`);
  const [n, s, ms] = (await b.do('TICKS T1 ! RUN-BIG T1 @ SINCE-T SWAP THERE SWAP DUP U. SUM-OF U.', 60000)).split(' '); b.is('a large one', n + ' ' + s, `${H(big.length)} ${H(sum(big))}`);
  console.log(cpu, 'gzip', (big.length / parseInt(ms, 16) / 1000).toFixed(1), 'MB/s unpacked,', cases.filter(c => c.want).length, 'good and', cases.filter(c => !c.want).length, 'damaged, twice');
  await b.say(`BLOB 8 + 0 THERE 10 UNPACK . WHY TYPE`, /^0 (this is not|the packed data)/); await b.say(`S" 123456789" 2DUP 0 -1 0 2DROP DROP -1 ROT ROT CRC+ -1 XOR U. S" 123456789" -1 ROT ROT CRC-PLAIN -1 XOR U. S" Wikipedia" 1 ROT ROT ADLER+ U. 2DROP`, 'CBF43926 CBF43926 11E60398'); return b;
};

module.exports = { driver, image, box, sleep, dir };
if (require.main === module) (async () => {
  for (const c of cpus) image(c);
  let bad = 0, t0 = Date.now();
  const run = async ([c, p]) => {
    try { const b = await tests[p](c); b.kill(); bad += b.bad; console.log(b.bad ? 'FAIL' : 'PASS', c, p, b.good, 'right,', b.bad, 'wrong,', ((Date.now() - t0) / 1000).toFixed(0), 's'); }
    catch (e) { bad++; console.log('FAIL', c, p, e.stack); } };
  const all = cpus.flatMap(c => parts.map(p => [c, p])), jobs = all.filter(j => j[1] !== 'speed');
  await Promise.all(Array.from({ length: Number(process.env.JOBS || 2) }, async () => { while (jobs.length) await run(jobs.shift()); }));
  for (const j of all) if (j[1] === 'speed') await run(j);
  process.exit(bad ? 1 : 0);
})();
