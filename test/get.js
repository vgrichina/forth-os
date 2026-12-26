#!/usr/bin/env node
// Pages at the phone's prompt, phone/web.fth and BROWSER.md: the emulated phone with a network card, the real TCP, TLS and
// certificates, and https servers on this computer. Run ./build.sh and phone/build.sh fake first.
// Made up here are only the card's driver, names (all of .test are this computer), the noise and the time.
const fs = require('fs'), https = require('https'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const { phone, computer, sleep, until } = require('./phone.js'), alone = require.main === module;                // or loading.js uses the same phone
const D = alone ? 'build/get-test' : 'build/loading-test'; fs.mkdirSync(D, { recursive: true });
let failed = 0; const say = (ok, what, more = '') => { console.log(ok ? 'ok  ' : 'FAIL', 'get', what, ok ? '' : more); failed |= !ok; };
const text = f => fs.readFileSync(f, 'latin1'), w = (n, s) => { fs.writeFileSync(`${D}/${n}`, s); return `${D}/${n}`; };

// --- certificates: a root we trust, one for a.test, and one by a root that nobody knows ---
const ssl = (...a) => execFileSync('openssl', a, { cwd: D, stdio: ['ignore', 'ignore', 'pipe'] });
w('ssl.cnf', '[req]\ndistinguished_name=n\n[n]\n[ca]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n[leaf]\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:a.test\n');
const pair = n => ssl('ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', n + '.key');
for (const n of ['root', 'stranger']) { pair(n); ssl('req', '-new', '-x509', '-config', 'ssl.cnf', '-extensions', 'ca', '-key', n + '.key', '-subj', '/CN=' + n, '-days', '9', '-out', n + '.pem'); }
for (const [n, by] of [['good', 'root'], ['bad', 'stranger']]) { pair(n); ssl('req', '-new', '-config', 'ssl.cnf', '-key', n + '.key', '-subj', '/CN=x', '-out', n + '.csr');
  ssl('x509', '-req', '-in', n + '.csr', '-CA', by + '.pem', '-CAkey', by + '.key', '-set_serial', '7', '-days', '9', '-sha256', '-extfile', 'ssl.cnf', '-extensions', 'leaf', '-out', n + '.pem'); }
execFileSync('node', ['tools/roots.js', D + '/roots.bin', D + '/root.pem'], { stdio: 'ignore' });

// --- the disk ---
const http = text('test/http.js'), part = (from, to) => http.split(from)[1].split(to)[0];
// its buffers lie in Bluetooth's house, one is enough to send from
w('wlan.fth', text('forth/wlan.fth') + '\nHEX NATIVE-ON\n401 1FE000 ! 600000 1FE004 ! FORGET-MAP\n' + part('arm: String.raw`', '`') + part("${card[cpu]}\n400000 DP !", '\n`;').replace('2000000 CONSTANT RINGS', '2B00000 CONSTANT RINGS').replace(': TX-ROOM 800 * RINGS', ': TX-ROOM DROP 0 RINGS')
  + '\n: WELL? -1 ;   : WLAN-LEAVE ;   : SNONCE! ;   1 JOINING !   NATIVE-OFF\n');
w('net.fth', text('forth/net.fth').replace('\n\\ --- TCP: up to', '\n: RESOLVE 2DUP + 5 - S" .test" SAME? IF 2DROP A000202 ELSE 2DROP 0 THEN ;$&'));
w('time.fth', text('forth/time.fth') + `\nVARIABLE CLOCKS 0 CLOCKS !\n: NET-TIME ( -- ok? ) CLOCKS @ DUP IF 0 ${Math.floor(Date.now() / 1000).toString(16).toUpperCase()} 2 IT-IS THEN ;\n`);
w('random.fth', text('web/random.fth') + '\nVARIABLE DICE2   VARIABLE CHIP 0 CHIP !\n: NOISY TICKS DICE2 @ 41C64E6D * + 3039 + DUP DICE2 ! -1 ;\n: RNG-ON CHIP @ DUP IF [\'] NOISY \'RANDOM ! THEN ;\n' + (alone ? '' : ': LOOK 1FF8000 FINGERS 10 MOVE -1 ;   1 CHIP !\n'));      // and fingers
const init = text('phone/sys/init.fth'), sys = ['phone/sys', 'disk/sys'].flatMap(p => fs.readdirSync(p).filter(n => p + n !== 'disk/sysinit.fth' && n !== 'write.fth' && (/^(init|reside|browse)\./.test(n) || init.includes(n))).map(n => `sys/=${p}/${n}`));
const browse = text('phone/sys/browse.fth'), names = s => browse.match(new RegExp(`"\\s+${s} ([^"]*)"`))[1].trim().split(' '), find = (n, ...dirs) => [D, ...dirs].map(p => `${p}/${n}.fth`).find(f => fs.existsSync(f));
w('own.fth', 'HEX : WORDS-OF-FILE 41 PARSE ;   WORDS-OF-FILE  of a file A TYPE DECIMAL\n');
w('eaten.fth', 'HEX 4000000 800000 ERASE DECIMAL\n');                     // as another program does that takes the house
execFileSync('node', ['tools/ramfat.js', D + '/rd', 'build/nc/forth.bin', 'sys/=build/nc/write.fth', ...sys, ...names('wifi').map(n => 'wifi/=' + find(n, 'phone/wifi', 'forth', 'web')),
  'web/=web/glclient.fth', ...names('web').map(n => 'web/=' + find(n, 'web', 'phone/web')), `web/=${D}/roots.bin`, 'web/=web/start.htm', 'phone/web.fth', 'phone/pixels.fth', `${D}/own.fth`, `${D}/eaten.fth`], { stdio: 'ignore' });

if (!alone) module.exports = { D, text, phone, computer, sleep, until };
else (async () => {
  let links = 0; const asked = [], servers = [];
  const serve = async cert => { const s = https.createServer({ key: text(`${D}/${cert}.key`), cert: text(`${D}/${cert}.pem`), minVersion: 'TLSv1.3' }, (q, r) => { asked.push(q.url);
    if (q.url === '/cut') { q.socket.write('HTTP/1.1 200 OK\r\nContent-Length: 999\r\n\r\nhalf'); return setTimeout(() => q.socket.destroy(), 100); }
    if (q.url === '/slow') return;
    if (/css$/.test(q.url)) { r.setHeader('Content-Type', 'text/css'); return r.end('h1 { width: 100px }'); }
    r.setHeader('Content-Type', 'text/html'); r.end('<!DOCTYPE html><title>T</title><link rel=stylesheet href=/one.css><link rel=stylesheet href=/two.css><h1>Hello over TLS</h1><a href="/x">a link</a> <a href="https://b.test/">b</a>'); });
    s.on('connection', c => { links++; c.on('error', () => {}); }); s.on('tlsClientError', () => {}); servers.push(s); return `https://a.test:${await new Promise(y => s.listen(0, '127.0.0.1', () => y(s.address().port)))}`; };
  const good = await serve('good'), bad = await serve('bad');
  const p = phone('get', D + '/rd.kernel', D + '/rd', ['-netdev', 'user,id=n', '-device', 'virtio-net-device,netdev=n'], 240000), c = computer(p);
  const line = async (s, ms = 30000) => { await c.type(s + '\r'); let h; await until(async () => { await sleep(10); return /( ok|\.\.|\?( line \S+)?)\r?\n$/.test(h = c.heard()); }, ms); h = h.replace(/\r/g, ''); if (process.env.V) console.log(h); return h.slice(h.indexOf('\n') + 1).replace(/ ok\n$/, '').trim(); };
  const has = async (s, want, what = s, ms) => { const h = await line(s, ms); say(want instanceof RegExp ? want.test(h) : h === want, what, JSON.stringify(h)); return h; };
  const off = async what => has('TLS-IS', '0 0 0', `after ${what}: http.fth points nowhere into the browser's house`);
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(4000);
    await line("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! HERE ' TIMER 100 + DP ! INTERRUPTS DP !");     // this board's timer, for Ctrl-C
    await line(`HEX : NOW-FINDS ( a u -- n ) FIND ;   : OLD S" LOOK" NOW-FINDS . S" NOTE" NOW-FINDS . S" EDGE" NOW-FINDS . S" DISK-AT" NOW-FINDS . ;`); await line('DECIMAL');
    await has('GET-ORDER . FORTH-WORDLIST = . GET-CURRENT FORTH-WORDLIST = .', '1 -1 -1', 'default search order and compilation wordlist');
    await has(': WL-SAMPLE 11 ; WORDLIST CONSTANT W-TEST FORTH-WORDLIST W-TEST 2 SET-ORDER DEFINITIONS : WL-SAMPLE 22 ; WL-SAMPLE .', '22', 'first wordlist shadows the root');
    await has(': OLD-SAMPLE WL-SAMPLE ; : WL-SAMPLE 33 ; WL-SAMPLE . OLD-SAMPLE .', '33 22', 'redefinition leaves compiled calls bound');
    await has('S" wl-sample" W-TEST SEARCH-WORDLIST . EXECUTE . S" DUP" W-TEST SEARCH-WORDLIST .', '-1 33 0', 'explicit lookup folds case and respects the wordlist boundary');
    await has('S" ;" FORTH-WORDLIST SEARCH-WORDLIST . DROP FORTH-WORDLIST SET-CURRENT GET-ORDER . W-TEST = . FORTH-WORDLIST = .', '1 2 -1 -1', 'immediate flag and search order survive changing compilation target');
    await has('VARIABLE CHILD-ORDER : CHILD-WL GET-ORDER CHILD-ORDER ! 2DROP ONLY PAUSE GET-ORDER CHILD-ORDER +! DROP ;', '', 'define search order task');
    await has(`' CHILD-WL S" test" RUN-TASK DROP PAUSE CHILD-ORDER @ . GET-ORDER . 2DROP WL-SAMPLE .`, '3 2 33', 'task inherits search order and changes only its own copy');
    await has('PREVIOUS WL-SAMPLE . ALSO FORTH GET-ORDER . 2DROP ONLY', '11 2', 'previous restores root and ALSO duplicates the first list');
    await has('HEX LATEST @ : FC 1234 ; : WL-PUBLIC FC ; S" WL-PUBLIC" FIND ! FC . WL-PUBLIC . DECIMAL', 'FC 1234',
      'relinking the indexed head hides the compiler private FC while keeping compiled calls bound');
    await has(': EMPTY-ORDER 0 SET-ORDER GET-ORDER ONLY ; EMPTY-ORDER .', '0', 'compiled words can restore an empty order');
    await has('1 NEW-WID CONSTANT W-TINY W-TINY SET-CURRENT : COLL-A 45 ; : COLL-B 67 ; FORTH-WORDLIST SET-CURRENT', '', 'prepare a full wordlist');
    await has('S" COLL-A" W-TINY SEARCH-WORDLIST DROP EXECUTE . S" COLL-B" W-TINY SEARCH-WORDLIST DROP EXECUTE . S" MISSING" W-TINY SEARCH-WORDLIST .', '45 67 0', 'full index falls back to bounded dictionary links');
    await has(': OVER-ORDER 9 SET-ORDER ; \' OVER-ORDER CATCH . GET-ORDER . DROP', '-49 1', 'reject excessive order depth without losing the prompt');
    const old = await line('OLD'), base = await line('SP@ .');
    await has('INCLUDE /web.fth', /The browser's words are here/, 'web.fth on a fresh boot, the browser never opened', 60000);
    // SELECT and GET used to evict each other from the 256-slot REPL cache.
    await has('S" SELECT" WEB-XT S" select" WEB-WORDLIST SEARCH-WORDLIST . = . S" DUP" WEB-WORDLIST SEARCH-WORDLIST .', '-1 -1 0', 'browser wordlist excludes the system dictionary');
    await has('S" GET" WEB-XT DROP : SAME-ROOT SEEN @ S" GET" WEB-XT DROP S" SELECT" WEB-XT DROP SEEN @ = ; SAME-ROOT .', '-1', 'browser lookups leave the prompt index intact');
    await has('S" SELECT" WEB-XT S" GET" WEB-XT OVER = . S" select" WEB-XT = .', '0 -1', 'browser lookup checks names on collisions and folds case');
    say(await line('OLD') === old, 'the commander\'s LOOK, NOTE, EDGE and DISK-AT are still those', old); await has('SP@ .', base, 'the stack is as deep as before');
    // a word of house n; in http.fth: TLS, the wire in use, and how many links are open over TLS
    await line(`HEX : OF ( a u n -- xt ) 4 * DISK + 40 + @ LATEST @ >R LATEST ! -1 SEEN ! FIND R> LATEST ! -1 SEEN ! 4 + @ ;`);
    await line(`: IT ( a u n -- x ) OF EXECUTE ;   : 0! ( n a u house -- ) IT ! ;`);
    await line(`: TLS-IS S" TLS" 0 IT @ .  S" WIRE" 0 IT @ S" BARE" 0 IT = 0= .  0 6 FOR R@ 1- S" USE-LINK" 0 IT S" LINK" 0 IT 4 + @ S" OPEN?" 0 IT AND - NEXT . ; DECIMAL`); await off('loading');
    const example = `S" ${good}/" GET PARSE`;
    await has(example, 'no network: wifi.fth joins one', 'without a network it says so'); await has('S" NET-ON" 0 IT .', '-1', 'the network');
    await has(example, 'no good random numbers', 'without random numbers it says so'); await line(`1 S" CHIP" 2 0!`);
    await has(example, 'the date is not known, see DATE!', 'without the time, too'); await line(`1 S" CLOCKS" 0 0!`); say(!asked.length, 'and nobody was asked'); await off('refusing');
    await has(example, '', example); say(asked.join() === '/', 'the server was asked', asked.join()); await off('success');
    await has('S" a" SELECT EACH .HREF', '/x\nhttps://b.test/', 'S" a" SELECT EACH .HREF'); await has('S" h1" SELECT EACH .TEXT', /^Hello over TLS$/, 'EACH .TEXT');
    await has('360 LAYOUT .BOXES', /html 0 0 360 .*\n[^]*h1 8 21 344 /, '360 LAYOUT .BOXES');
    asked.length = links = 0; await has('SHEETS 360 LAYOUT .BOXES', /h1 8 21 100 /, 'SHEETS: the width of its sheet counts'); say(asked.join() === '/one.css,/two.css' && links === 1, 'both sheets over one connection', asked.join() + ' ' + links); await off('SHEETS');
    await has(': LINKS-OF ( a u -- ) GET PARSE S" a" SELECT [\'] .HREF', /\.\.$|^$/, 'in a definition'); await line('S" FOR-EACH" 2 IT ;'.replace('S" FOR-EACH" 2 IT', 'DROP')); await has(`S" ${good}/" LINKS-OF S" a" SELECT EACH .HREF`, '/x\nhttps://b.test/', 'and it works');
    // refused, cut, stopped
    asked.length = 0; await has(`S" ${bad}/" GET PARSE`, 'signed by nobody whom we trust', 'a stranger\'s certificate is refused'); await has(`S" ${good.replace('a.test', 'b.test')}/" GET PARSE`, 'the certificate is for another name', 'another name, too'); say(!asked.length, 'nothing was asked there', asked.join()); await off('refusals');
    await has(`S" ${good}/cut" GET TYPE`, 'half', 'cut in the middle: what came until then'); await off('a cut');
    await line(`HEX : THROWS 4D THROW ; ' THROWS S" WITH-TLS" 2 OF ' CATCH EXECUTE .`); await off('a THROW'); await has(`DECIMAL ' THROWS S" WITH-TLS" 2 OF ' CATCH EXECUTE . DROP`, '77', 'which goes on'); await off('it');
    asked.length = 0; c.heard(); await c.type(`S" ${good}/slow" GET PARSE\r`); await until(async () => { await sleep(10); return asked.length; }, 30000); await c.type('\x03'); let h = ''; await until(async () => { await sleep(10); return /\^C/.test(h += c.heard()); }, 9000); say(/\^C/.test(h), 'Ctrl-C while it waits', JSON.stringify(h)); await sleep(500); await line(''); await off('Ctrl-C'); await has('SP@ .', base, 'the stack is as deep as before');
    await line(`HEX 5DC S" GET-LIMIT" 0 0! 3E8 S" TIME-LIMIT" 0 0! DECIMAL`); await has(`S" ${good}/slow" GET PARSE`, 'no answer', 'a silent server'); await off('silence');
    await has(example, '', 'and then the good one again'); await has('SP@ .', base, 'the stack is as deep as before');
    // the browser is open: its connection stays
    await line(': OPENED S" SECURE" 2 IT S" TLS" 0 0! ;  OPENED'); await line(example); links = 0; const on = await line('TLS-IS'); await line(example); say(/^[1-9]\d* -1 1$/.test(on) && on === await line('TLS-IS') && links === 0, 'with TLS on already it stays on, and its connection open', on + ' ' + links); await line(`S" ${bad}/" GET PARSE`); say((await line('TLS-IS')).split(' ')[0] === on.split(' ')[0], 'also after a refusal'); await line('S" OFF-TLS" 2 IT'); await off('the browser');
    // names that Forth has, too: a line gets the browser's, a file Forth's
    await has('INCLUDE /own.fth', 'of a file', 'a file gets the PARSE of Forth');
    await has('INCLUDE /web.fth', /are here/, 'twice'); say(await line('OLD') === old, 'the same words then', old); await has(example, '', 'works then'); await has('INCLUDE /own.fth', 'of a file', 'and a file'); await off('that');
    await has('INCLUDE /eaten.fth', '', 'its house goes'); await has('.BOXES', /house is gone: INCLUDE \/web.fth/, 'and the words say so'); await has(`S" ${good}/" LINKS-OF`, /house is gone/, 'those in a definition, too'); await has('INCLUDE /own.fth', 'of a file', 'a file does not mind');
    await has('INCLUDE /web.fth', /are here/, 'the house comes back', 60000); await line('1 S" CHIP" 2 0!'); await has(example, '', 'and works'); await has('S" a" SELECT EACH .HREF', '/x\nhttps://b.test/', 'as before'); await off('all'); await has('BASE @ .', '10', 'BASE is as it was');
  } catch (e) { say(false, e.stack); } finally { c.stop(); await sleep(50); p.stop(); for (const s of servers) { s.close(); s.closeAllConnections(); } }
  process.exit(failed);
})();
