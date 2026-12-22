#!/usr/bin/env node
// The home's network, web/ownnet.fth: what a page of the web asks goes out with OUT-GET, and no redirect and no answer of the
// name server leads it into the home. The emulated phone with a network card whose net is 203.0.113.0/24, so that this
// computer looks like a server of the web (203.0.113.2); the phone's browser, as test/get.js has it. Run ./build.sh and
// phone/build.sh fake first. Names: a.test is this computer, home.test 127.0.0.1, lan.test 192.168.1.1. Each connection to
// another address than this computer is counted: none may be made.
const fs = require('fs'), http = require('http'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const { phone, computer, sleep, until } = require('./phone.js');
const D = 'build/ownnet-test'; fs.mkdirSync(D, { recursive: true });
let failed = 0; const say = (ok, what, more = '') => { console.log(ok ? 'ok  ' : 'FAIL', what, ok ? '' : more); failed |= !ok; };
const text = f => fs.readFileSync(f, 'latin1'), w = (n, s) => { fs.writeFileSync(`${D}/${n}`, s); return `${D}/${n}`; };

// --- the disk, as test/get.js makes it, with other names and a counter of connections ---
const card = text('test/http.js'), part = (from, to) => card.split(from)[1].split(to)[0];
w('wlan.fth', text('forth/wlan.fth') + '\nHEX NATIVE-ON\n401 1FE000 ! 600000 1FE004 ! FORGET-MAP\n' + part('arm: String.raw`', '`') + part("${card[cpu]}\n400000 DP !", '\n`;').replace('2000000 CONSTANT RINGS', '2B00000 CONSTANT RINGS').replace(': TX-ROOM 800 * RINGS', ': TX-ROOM DROP 0 RINGS')
  + '\n: WELL? -1 ;   : WLAN-LEAVE ;   : SNONCE! ;   1 JOINING !   NATIVE-OFF\n');
const names = ': NAMED? ( a u a2 u2 -- a u f ) >R OVER R@ = IF >R OVER R> R> SAME? ELSE R> 2DROP 0 THEN ;\n' +
  ': RESOLVE ( a u -- ip ) S" a.test" NAMED? IF 2DROP CB007102 EXIT THEN  S" home.test" NAMED? IF 2DROP 7F000001 EXIT THEN  S" lan.test" NAMED? NIP NIP C0A80101 AND ;\n';
const count = 'VARIABLE ELSEWHERE  0 ELSEWHERE !\n: TCP-OPEN ( ip port -- ok? ) OVER CB007102 = 0= IF 1 ELSEWHERE +! THEN TCP-OPEN ;\n';
const net = text('forth/net.fth'); if (!net.includes('\n: TCP-DIAL') || !net.includes('\n\\ --- TCP: up to')) throw new Error('net.fth has changed');
w('net.fth', net.replace('\n\\ --- TCP: up to', '\n' + names + '$&').replace('\n: ANY-IP', '\n' + count + ': ANY-IP'));
w('time.fth', text('forth/time.fth') + `\nVARIABLE CLOCKS 1 CLOCKS !\n: NET-TIME ( -- ok? ) CLOCKS @ DUP IF 0 ${Math.floor(Date.now() / 1000).toString(16).toUpperCase()} 2 IT-IS THEN ;\n`);
w('random.fth', text('web/random.fth') + '\nVARIABLE DICE2\n: NOISY TICKS DICE2 @ 41C64E6D * + 3039 + DUP DICE2 ! -1 ;\n: RNG-ON [\'] NOISY \'RANDOM ! -1 ;\n');
const init = text('phone/sys/init.fth'), sys = ['phone/sys', 'disk/sys'].flatMap(p => fs.readdirSync(p).filter(n => p + n !== 'disk/sysinit.fth' && n !== 'write.fth' && (/^(init|reside|browse)\./.test(n) || init.includes(n))).map(n => `sys/=${p}/${n}`));
const browse = text('phone/sys/browse.fth'), list = s => browse.match(new RegExp(`"\\s+${s} ([^"]*)"`))[1].trim().split(' '), find = (n, ...dirs) => [D, ...dirs].map(p => `${p}/${n}.fth`).find(f => fs.existsSync(f));
if (!list('wifi').includes('ownnet')) throw new Error('browse.fth does not load ownnet');
execFileSync('node', ['tools/ramfat.js', D + '/rd', 'build/nc/forth.bin', 'sys/=build/nc/write.fth', ...sys, ...list('wifi').map(n => 'wifi/=' + find(n, 'phone/wifi', 'forth', 'web')),
  ...list('web').map(n => 'web/=' + find(n, 'web', 'phone/web')), 'web/=build/nc/roots.bin', 'web/=web/start.htm', 'phone/web.fth', 'phone/pixels.fth'], { stdio: 'ignore' });

(async () => {
  const asked = [], s = http.createServer((q, r) => { asked.push(q.url); const go = l => { r.writeHead(302, { Location: l }); r.end(); };
    if (q.url === '/fine') return r.end('fine');
    if (q.url === '/r-ok') return go(`http://a.test:${port}/fine`);
    if (q.url === '/r-loop') return go(`http://127.0.0.1:${port}/secret`);
    if (q.url === '/r-lan') return go('http://192.168.1.1/secret');
    if (q.url === '/r-name') return go(`http://home.test:${port}/secret`);
    if (q.url === '/r-lan-name') return go('http://lan.test/secret');
    if (q.url === '/r-plain') return go(`/secret`);
    r.end('secret'); });
  const port = await new Promise(y => s.listen(0, '127.0.0.1', () => y(s.address().port)));
  const p = phone('ownnet', D + '/rd.kernel', D + '/rd', ['-netdev', 'user,id=n,net=203.0.113.0/24', '-device', 'virtio-net-device,netdev=n'], 240000), c = computer(p);
  const line = async (l, ms = 30000) => { await c.type(l + '\r'); let h; await until(async () => { await sleep(10); return /( ok|\.\.|\?( line \S+)?)\r?\n$/.test(h = c.heard()); }, ms); h = h.replace(/\r/g, ''); if (process.env.V) console.log(h); return h.slice(l.length).replace(/ ok\n$/, '').trim(); };
  const has = async (l, want, what = l, ms) => { const h = await line(l, ms); say(want instanceof RegExp ? want.test(h) : h === want, what, JSON.stringify(h)); return h; };
  const at = `http://a.test:${port}`;
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(4000);
    await line("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! HERE ' TIMER 100 + DP ! INTERRUPTS DP !");
    await has('INCLUDE /web.fth', /The browser's words are here/, 'the browser opens, ownnet.fth in Wi-Fi\'s house', 60000);
    await line(`HEX : OF ( a u n -- xt ) 4 * DISK + 40 + @ LATEST @ >R LATEST ! -1 SEEN ! FIND R> LATEST ! -1 SEEN ! 4 + @ ;   : IT ( a u n -- x ) OF EXECUTE ;`);
    await has('S" NET-ON" 0 IT .', '-1', 'the network');
    await line('5DC S" GET-LIMIT" 0 IT !  3E8 S" TIME-LIMIT" 0 IT !');
    await line(': OG ( a u home? -- ) S" OUT-GET" 0 IT  TYPE SPACE . TYPE ;   : ELSEWHERE? ( -- ) S" ELSEWHERE" 0 IT @ . ;   DECIMAL');
    await has(`S" ${at}/fine" 0 OG`, `${at}/fine 200 fine`, 'a page of the web is asked');
    await has(`S" ${at}/r-ok" 0 OG`, `${at}/fine 200 fine`, 'a redirect on the web is followed');
    asked.length = 0;
    await has(`S" ${at}/r-loop" 0 OG`, `${at}/r-loop 0`, 'a redirect to 127.0.0.1 is not followed');
    await has(`S" ${at}/r-lan" 0 OG`, `${at}/r-lan 0`, 'a redirect to 192.168.1.1 is not followed');
    await has(`S" ${at}/r-name" 0 OG`, `http://home.test:${port}/secret 0`, 'a redirect to a name that the name server says is 127.0.0.1 is not followed');
    await has(`S" ${at}/r-lan-name" 0 OG`, 'http://lan.test/secret 0', 'nor one to a name of 192.168.1.1');
    await has(`S" http://127.0.0.1:${port}/secret" 0 OG`, '0', 'into the home by number nothing goes');
    await has(`S" http://home.test:${port}/secret" 0 OG`, `http://home.test:${port}/secret 0`, 'nor by a name of it');
    await has('ELSEWHERE?', '0', 'no connection was made to an address of the home');
    say(asked.join() === '/r-loop,/r-lan,/r-name,/r-lan-name', 'this computer was asked only for the redirects, never for what they lead to', asked.join());
    await has('S" \'HOP-OK?" 0 IT @ S" ANY-HOP" 0 OF = .  S" \'DIAL-OK?" 0 IT @ S" ANY-IP" 0 OF = .  S" \'LINK-OK?" 0 IT @ S" ANY-LINK" 0 OF = .', '-1 -1 -1', 'the hooks are as before');
    // the browser's own loader, text.fth's WHAT-IS-AT, for pages, pictures and what a page sends us to: the same guard
    await line(': WI ( a u -- ) S" WHAT-IS-AT" 2 OF CATCH IF 2DROP ." refused " S" NOTE" 2 IT @ S" NOTE#" 2 IT @ TYPE ELSE TYPE THEN ;');
    await has(`S" ${at}/fine" WI`, 'fine', 'the browser\'s loader gets a page of the web');
    asked.length = 0;
    await has(`S" ${at}/r-lan" WI`, /^refused/, 'its redirect to 192.168.1.1 is not followed');
    await has(`S" ${at}/r-name" WI`, /^refused/, 'nor one to a name of 127.0.0.1');
    await has(`S" http://192.168.1.1/x" WI`, /^refused into the home only by an address the user types$/, 'an address of the home is not asked: a link, a script or a picture of a page');
    await has(`S" http://home.test:${port}/secret" WI`, /^refused/, 'nor a name that the name server says is 127.0.0.1');
    await has('ELSEWHERE?', '0', 'no connection was made to an address of the home');
    say(asked.join() === '/r-lan,/r-name', 'this computer was asked only for the redirects', asked.join());
    await has('S" \'HOP-OK?" 0 IT @ S" ANY-HOP" 0 OF = .  S" \'DIAL-OK?" 0 IT @ S" ANY-IP" 0 OF = .  S" \'LINK-OK?" 0 IT @ S" ANY-LINK" 0 OF = .', '-1 -1 -1', 'the hooks are as before again');
    await has(`S" ${at}/r-plain" 0 OG`, `${at}/secret 200 secret`, 'a redirect to the same server is followed');
    await has(`S" ${at}/r-name" -1 OG`, /^http:\/\/home\.test:\d+\/secret (0|200 secret)$/, 'a page of the home may go there: home.test is asked');
    await has('ELSEWHERE?', '1', 'and only then a connection goes elsewhere');
    await has(`S" http://home.test:${port}/secret" S" KEEP-TYPED" 2 IT WI  0 S" TYPED#" 2 IT !`, /^(refused|secret)/, 'an address the user typed may lead into the home');
    await has('ELSEWHERE?', '2', 'and a connection goes there');
    await has('S" WENT-HOME" 0 IT @ RUNNING @ = .', '-1', 'the loader knows that it went into the home');
    await has(`-1 S" HOME-OK" 2 IT !  S" ${at}/fine" S" ADDRESS!" 2 IT  S" HOME-LOAD" 2 IT  S" HOME-OK" 2 IT @ .`, '0', 'a page that did not come from the home is not of the home: HOME-OK');
  } catch (e) { say(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); s.close(); s.closeAllConnections(); }
  process.exit(failed);
})();
