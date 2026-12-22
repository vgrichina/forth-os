#!/usr/bin/env node
// phone/browser.fth on the emulated phone: all its files load into their houses, then pages, taps, scrolling, the
// keyboard and the way out, with fingers and a network made up here. Run phone/build.sh fake first.
// OLD=folder: the system of an older tree, built there, with the programs of this one.
// browser.js name.ppm also saves the first page as a picture.
const fs = require('fs'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const { phone, computer, sleep, until } = require('./phone.js');
const old = process.env.OLD ? process.env.OLD + '/' : '', d = 'build/browser-test'; fs.mkdirSync(d, { recursive: true });
let failed = 0;
const check = (ok, what, more = '') => { console.log(ok ? 'ok  ' : 'FAIL', 'browser', what, ok ? '' : more); failed |= !ok; };
const w = (n, s) => { fs.writeFileSync(`${d}/${n}`, s); return `${d}/${n}`; };
w('fake.fth', `HEX  NATIVE-ON
: LOOK 1FF8000 FINGERS 10 MOVE -1 ;   : RNG-ON -1 ;   : ONLINE? C0A80002 OUR-IP ! -1 ;   : NET-TIME 0 ;   : TCP-DO ;   VARIABLE ASKED 0 ASKED !
: SITE-IN SITE 40 ACCEPT ;
: MATCH? ( a u b u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: FAKE-GET ( url u -- a u ) 1 ASKED +! 2DUP ADDRESS! URL-PARSE 2DROP
  URL-HOST S" old.test" MATCH? URL-SECURE? AND IF S" no connection" CANNOT THEN
  URL-HOST S" bad.test" MATCH? IF S" signed by nobody whom we trust" CANNOT THEN  BUF> @ >R WEB-ROOM DROP BUF> ! S" /web/big.htm" PARENT LOOKUP FETCH R> BUF> ! ;
' FAKE-GET 'GET !
`);
w('big.htm', '<title>Big page</title><h1>All lines</h1>' + Array.from({ length: 90 }, (_, i) => `<p>Line ${i + 1} <a href="/p${i + 1}">link ${i + 1}</a>`).join('\n'));
const real = fs.readFileSync('phone/browser.fth', 'latin1');
w('browser.fth', real.replace('tls page', 'tls fake page'));
execFileSync('node', ['tools/roots.js', d + '/roots.bin']);
const init = fs.readFileSync(old + 'phone/sys/init.fth', 'latin1');
const sys = ['phone/sys', 'disk/sys'].map(p => old + p).flatMap(p => fs.readdirSync(p).filter(n => (p + n).replace(old, '') !== 'disk/sysinit.fth' && n !== 'write.fth' && (/^(init|reside)\./.test(n) || init.includes(n))).map(n => `sys/=${p}/${n}`));
const names = s => real.match(new RegExp(`"\\s+${s} ([^"]*)"`))[1].trim().split(' ');
const wifi = names('wifi').map(n => 'wifi/=' + ['phone/wifi', 'forth', 'web'].map(p => `${p}/${n}.fth`).find(f => fs.existsSync(f))), web = names('web').map(n => `web/=web/${n}.fth`);
const image = (name, files) => { execFileSync('node', ['tools/ramfat.js', `${d}/${name}.rd`, old + 'build/nc/forth.bin', `sys/=${old}build/nc/write.fth`, ...sys, ...wifi.map(f => !fs.readFileSync(old + 'build/nc/forth.img', 'latin1').includes('TIME-FROM') && /time/.test(f) ? 'wifi/=' + w('time.fth', fs.readFileSync('forth/clock.fth', 'latin1') + fs.readFileSync('forth/time.fth', 'latin1')) : f), ...web, `web/=${d}/roots.bin`, 'web/=web/start.htm', ...files]);
  return phone('browser-' + name, `${d}/${name}.rd.kernel`, `${d}/${name}.rd`); };
// phone/models.fth and the browser share Wi-Fi's house, whoever comes first; its list of models stands for its questions
const store = fs.readFileSync(old + 'build/nc/forth.img', 'latin1').includes('KEPT?'), MODELS = [`${d}/models.fth`, 'sys/=web/models.fth', 'sys/=web/models.txt'];
w('models.fth', fs.readFileSync('phone/models.fth', 'latin1').replace(/S" JOIN-PAGE" 0 HOUSE-CALL.*/, 'CATALOG S" GET-ON" 0 HOUSE# ! 0 NOTE-OF @ LATEST @ SWAP LATEST ! -1 SEEN ! ROT ROT FIND SWAP LATEST ! -1 SEEN ! 0= 0= ." fetch " .'));
const session = async (first) => {
  console.log(first === 'models' ? 'models.fth first' : 'the browser first');
  const p = image('all', [`${d}/browser.fth`, `web/=${d}/fake.fth`, `web/=${d}/big.htm`, ...store ? MODELS : []]), c = computer(p);
  const screen = () => { const v = p.read(0x40081000 + 0x118000, 4000); let s = ''; for (let i = 0; i < 2000; i++) s += (i % 80 ? '' : '\n') + String.fromCharCode(v[i * 2] > 31 && v[i * 2] < 127 ? v[i * 2] : 32); return s.slice(1); };
  const sees = async (re, what, ms = 8000) => check(await until(async () => { await sleep(60); return re.test(screen()); }, ms), what, '\n' + screen());
  const line = async (s, ms = 30000) => { await c.type(s + '\r'); let h; await until(async () => { await sleep(20); return /( ok|\.\.|\?( line \S+)?)\r?\n/.test(h = c.heard()); }, ms); return h.replace(/\r/g, ''); };
  try {
    await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(5000);
    const any = async () => { await line('0 CONSOLE !'); await c.type(' '); await sleep(300); await c.type('\x1c'); await sleep(100); };
    const models = async () => { if (!store) return; await line('TYPE-IN INCLUDE /models.fth'); await sees(/Piper[^]*fetch -1/, 'models.fth finds its house', 20000); await any(); await sees(/10Quit/, 'and ends'); };
    if (first === 'models') await models();
    const at = 0x40081000 + 0x1FF8000;
    let t = Date.now(); const said = await line('TYPE-IN INCLUDE /browser.fth');
    await sees(/Where to\?[^]*example\.com[^]*Back[^]*Address[^]*Close/, 'the start page', 60000); console.log('     after', Date.now() - t, 'ms', said.includes('?') ? said : '');
    if (process.argv[2]) { await sleep(1500); const b = p.read(0x60000000, 1080 * 3 * 1920), o = Buffer.alloc(b.length);
      for (let y = 0, k = 0; y < 1080; y++) for (let x = 0; x < 1920; x++) { const i = (x * 1080 + 1079 - y) * 3; o[k++] = b[i + 2]; o[k++] = b[i + 1]; o[k++] = b[i]; }
      fs.writeFileSync(process.argv[2], Buffer.concat([Buffer.from('P6 1920 1080 255\n'), o])); }
    const at_ = (row, col) => { const x = 1079 - Math.round((row + .5) * 43), y = Math.round((col + .5) * 24); p.write(at, Buffer.from([1, x & 255, x >> 8, y & 255, y >> 8, 1, 1, 1])); };
    const up = async () => { p.write(at, Buffer.alloc(8)); await sleep(200); };
    const tap = async (row, col) => { at_(row, col); await sleep(120); await up(); };
    const find = s => { const i = screen().split('\n').findIndex(l => l.includes(s)); return [i, screen().split('\n')[i].indexOf(s) + 2]; };
    if (first === 'models') { await tap(24, 66); await sees(/Press any key/, 'Close'); await any(); await models(); return; }
    await tap(...find('Wikipedia about')); await sees(/All lines[^]*Line 1 link 1[^]*Big page/, 'a tap on a link opens it');
    at_(18, 40); await sleep(100); for (let r = 17; r >= 3; r--) { at_(r, 40); await sleep(50); } await up();
    const top = () => +screen().match(/Line (\d+)/)[1]; check(top() === 7 || top() === 8 || top() === 6, 'a finger moves the page by 15 lines', top() + '\n' + screen());
    check(/link 12/.test(screen()), 'and opens nothing');
    at_(3, 40); await sleep(100); for (let r = 4; r < 20; r++) { at_(r, 40); await sleep(50); } await up(); await sees(/All lines/, 'and back');
    const [r, k] = find('link 3'); await tap(r + 1, k); await sees(/\n *Big page/, 'a tap just below a link hits it');
    check(/\n5  ok/.test(await line('DECIMAL 2 3 + .')), 'the prompt answers meanwhile');
    await tap(24, 76); await sees(/Line 1[3-9]/, 'a tap on the number goes on by a page');
    await tap(24, 48); await sleep(300); await tap(24, 48); await sees(/Where to/, 'Back, twice');
    await tap(24, 58); await sees(/Address: /, 'Address');
    await c.type('TYPE-IN a.test/x\r'); await sees(/All lines/, 'an address, typed');
    const was = (await line('HEX LATEST @ DISK 48 + @ LATEST ! U.')).match(/([0-9A-F]+)  ok/)?.[1];
    await line(': TYPED ( a u -- ) OPEN-TYPED . PAGE-ADDRESS TYPE SPACE NOTE# @ IF 0 .NOTE NEW-ADDRESS NEW-ADDRESS# @ TYPE THEN ;');
    const typed = async (a, want) => { const s = await line(`S" ${a}" TYPED`); check(s.includes('\n' + want + '  ok') || s.includes('\n' + want + ' ok'), 'typed: ' + a, s); };
    await typed('Some.test. ', '-1 https://some.test/'); await typed('https;//some.test/a.', '-1 https://some.test/a.'); await typed('http;//some.test', '-1 http://some.test/');
    await typed('https;//Some.test.', '-1 https://some.test/');
    await typed('old.test/b', '-1 http://old.test/b'); await typed('https://old.test/b', '0 http://old.test/b no connection\nhttps://old.test/b');
    await typed('bad.test', '0 http://old.test/b signed by nobody whom we trust\nhttps://bad.test/');
    await line(`${was} LATEST ! -1 SEEN !`);
    await tap(24, 66); await sees(/Press any key/, 'Close'); await any();
    await sees(/10Quit/, 'and the commander is back');  await models();
    t = Date.now(); await line('TYPE-IN INCLUDE /browser.fth'); await sees(/Where to\?/, 'once more', 20000); console.log('     after', Date.now() - t, 'ms');
    await tap(24, 66); await sees(/Press any key/, 'closed'); await any(); await sees(/10Quit/, 'commander');
  } catch (e) { check(false, e.stack); console.log(screen()); } finally { c.stop(); await sleep(50); p.stop(); }
};
(async () => { await session('browser'); if (store) await session('models'); process.exit(failed); })();
