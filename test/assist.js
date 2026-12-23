#!/usr/bin/env node
// node test/assist.js [local|https|phone] — by default all three. Build with ./build.sh and sh phone/build.sh fake first.
// node test/assist.js phone core exercises the native panel and all four rotations.
// Local runs without network; https needs loopback sockets.
// The optional recorded-speech test uses ffmpeg, build/speech/eco.fwts and the LibriSpeech fixture below.
const fs = require('fs'), { spawn, execFileSync } = require('child_process'), assert = require('node:assert/strict');
const f = require('../tools/fakeclaude.js'), { StringDecoder } = require('string_decoder');
const asciiJSON = s => JSON.stringify(s).replace(/[^\x00-\x7f]/g, c => '\\u' + c.charCodeAt(0).toString(16).padStart(4, '0'));
process.chdir(__dirname + '/..');
const dir = 'build/assist-test'; fs.mkdirSync(dir, { recursive: true });
const write = (name, source) => { fs.writeFileSync(`${dir}/${name}.fth`, source); return `../${dir}/${name}.fth`; };
const source = name => `../phone/sys/${name}.fth`;
const literal = value => `AJ" ${value}|`;
const sandbox = write('sandbox', `DECIMAL
' SANDBOXED CONSTANT REAL-STUB
VARIABLE TEST-TOOLS
: SANDBOXED ( a u -- a u error ) 1 TEST-TOOLS +! 2DUP S" cancel tool" AJ-EQUAL IF 2DROP 1777 THROW THEN 2DUP S" ${f.code}" AJ-EQUAL IF 2DROP S" 5 " 0 EXIT THEN
  2DUP ${literal(f.unusual)} AJ-EQUAL IF 2DROP ${literal(f.unusualOut)} 0 EXIT THEN
  2DROP S" Refused" -1 ;\n`);
const scenarios = Object.entries(f.scenarios);
const setup = write('setup', `DECIMAL
: AS-TEST-NOTE 2DUP S" No connection, trying again." AJ-EQUAL IF CR ." NOTICE:" TYPE CR ELSE 2DROP THEN ;
: AS-TEST-SAY CR ." ANSWER:" TYPE CR ;
: AS-TEST-WAIT CR ." WAIT:" . CR ;
' AS-TEST-NOTE AS-NOTE-XT ! ' AS-TEST-SAY AS-SAY-XT ! ' AS-TEST-WAIT AS-WAIT-XT !
: RESET-AS 0 TEST-TOOLS ! 0 AS-H# ! 0 AS-R# ! 0 AS-A# ! AS-KEY-CLEAR S" ${f.key}" DUP AS-KEY# ! AS-KEY SWAP MOVE AS-PROMPT ;
`);
const localTransport = write('fakeapi', `DECIMAL
VARIABLE AS-CASE VARIABLE AS-STEP
: TEST-POST CR ." REQUEST:" TYPE CR 1 AS-STEP +!
${scenarios.map(([name, scenario], i) => `  AS-CASE @ ${i} = IF ${scenario.steps.map((step, j) => `AS-STEP @ ${j + 1} = IF ${literal(step.body)} AS-PIECE ${step.retry ? `${step.retry * 1000} AS-DELAY ! ` : ''}${step.status} EXIT THEN`).join('\n    ')} THEN`).join('\n')}
  S" Unexpected test request" ERROR ;
' TEST-POST AS-POST-XT !
`);
const mockHTTP = write('mockhttp', `DECIMAL
: AS-WEB-XT FIND DUP IF 4 + @ THEN ;
: AS-WEB AS-WEB-XT EXECUTE ;
VARIABLE AS-WEB-OK -1 AS-WEB-OK !
VARIABLE TLS 123 CONSTANT SECURE
VARIABLE TEST-ONLINE VARIABLE TEST-DROP VARIABLE TEST-WIPES VARIABLE TEST-BREAK
: ONLINE? 1 TEST-ONLINE +! -1 ;
: PROOFS ; : TODAY ; : WITH-TLS EXECUTE ; : UPTIME TICKS HZ U/MOD NIP ;
: HTTP-DROP-SECURE 1 TEST-DROP +! ; : OFF-TLS 0 TLS ! ;
: HTTP-WIPE 1 TEST-WIPES +! ;
: HTTP[ CR ." URL:" TYPE CR ." METHOD:" TYPE CR ;
: +HEAD CR TYPE ." =" TYPE CR ;
VARIABLE HTTP-CODE 529 HTTP-CODE !
VARIABLE TEST-RETRY-DATE
: HTTP-FIELD S" date" AJ-EQUAL IF S" Wed, 21 Oct 2015 07:28:00 GMT" EXIT THEN
  TEST-RETRY-DATE @ IF S" Wed, 21 Oct 2015 07:28:04 GMT" ELSE S" 7" THEN ;
: MINUTES SWAP 60 * + >R 21 = SWAP 10 = AND SWAP 2015 = AND 0= IF -1 THROW THEN R> ;
: ]HTTP >R CR ." BODY:" TYPE CR TEST-BREAK @ IF R> DROP 0 ELSE S" {}" R> EXECUTE -1 THEN ;
: WHY S" test error" ;
`);
const checks = { good: 0, bad: 0 };
function check(name, body) { try { body(); checks.good++; console.log('ok  ', name); } catch (e) { checks.bad++; console.log('FAIL', name, e.message); } }
const args = process.argv.slice(2);
for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.once(signal, () => process.exit(1));
async function local() {
  execFileSync('node', ['../tools/cross.js', `../${dir}/local.img`, 'core.fth', 'boot.fth', 'arm64.fth', 'lang.fth', 'virt.fth', 'console.fth', 'trap.fth', 'stitch64.fth', 'stitch.fth', write('memory', 'HEX 0 VP ! 400000 DP !\n'), source('ajson'), source('astub'), sandbox, source('aloop'), setup, localTransport, mockHTTP, source('anet'), 'start.fth'], { cwd: 'forth' });
  const vm = Buffer.alloc(4096); fs.readFileSync('build/bootvm64').copy(vm); fs.writeFileSync(`${dir}/local.bin`, Buffer.concat([vm, fs.readFileSync(`${dir}/local.img`)]));
  const cpu = process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'];
  const q = spawn('qemu-system-aarch64', ['-M', 'virt', ...cpu, '-kernel', `${dir}/local.bin`, '-display', 'none', '-serial', 'stdio', '-monitor', 'none', '-no-reboot']);
  let got = ''; const decoder = new StringDecoder('utf8'); q.stdout.on('data', b => got += decoder.write(b)); q.stderr.pipe(process.stderr); process.on('exit', () => q.kill());
  const wait = async (fn, ms = 30000) => { const end = Date.now() + ms; while (!fn()) { if (Date.now() > end) throw Error('timeout: ' + got.slice(-1000)); await new Promise(r => setTimeout(r, 10)); } };
  const run = async line => { const at = got.length; q.stdin.write(line + '\r'); await wait(() => / (ok|\.\.)\r\n$/.test(got.slice(at))); return got.slice(at).replace(/\r/g, ''); };
  try {
    await wait(() => /forth-os arm64/.test(got)); await run('DECIMAL');
    const stub = await run('S" 5 ." REAL-STUB EXECUTE . TYPE CR S" 2 3 + ." REAL-STUB EXECUTE . 2DROP');
    check('stub output and rejection', () => assert.match(stub, /0 5 \n-1 /));
    for (const [i, [name, scenario]] of scenarios.entries()) {
      const question = scenario.question ? `${literal(asciiJSON(scenario.question))} AJ-DECODE` : 'S" Question"';
      const next = scenario.followup ? ` S" ${scenario.followup}" AS-DIALOGUE` : '';
      const h = await run(`RESET-AS ${i} AS-CASE ! 0 AS-STEP ! ${question} AS-DIALOGUE${next} CR ." TOOLS:" TEST-TOOLS @ . CR`);
      check(name, () => {
        const requests = [...h.matchAll(/^REQUEST:([^]*?)(?=\n(?:REQUEST:|ANSWER:|WAIT:|NOTICE:|TOOLS:| ok$))/gm)].map(m => m[1]);
        assert.equal(requests.length, scenario.steps.length, h.slice(-500)); requests.forEach((raw, j) => f.validate(name, j, raw, requests[0], requests[j - 1]));
        assert.ok(h.includes('ANSWER:' + scenario.final), h.slice(-300));
        const waits = [...h.matchAll(/^WAIT:(\d+) /gm)].map(m => +m[1]); assert.deepEqual(waits, scenario.waits || [], h);
        const calls = scenario.steps.slice(0, -1).flatMap(step => step.raw ? JSON.parse(step.raw).filter(b => b.type === 'tool_use') : []).length;
        assert.equal(+h.match(/^TOOLS:(\d+) /m)?.[1], calls, 'sandbox executed a tool twice or beyond the cap');
        if (scenario.steps.some(step => step.status === 0)) assert.ok(h.includes('NOTICE:No connection, trying again.'), h);
        if (['redacted', 'escapedKey', 'secretTool'].includes(name)) assert.ok(!h.includes(f.key), 'key leaked in output');
      });
    }
    const http = await run('RESET-AS 0 AS-R# ! S" {}" AS-HTTP . AS-DELAY @ .');
    check('HTTP request headers and retry-after seconds', () => { for (const expected of ['URL:https://api.anthropic.com/v1/messages', 'METHOD:POST', 'content-type=application/json', 'x-api-key=' + f.key, 'anthropic-version=2026-10-21', 'anthropic-beta=server-side-fallback-2026-07-01', 'BODY:{}', '529 7000 ']) assert.ok(http.includes(expected), http); });
    const date = await run('1 TEST-RETRY-DATE ! S" Wed, 21 Oct 2015 07:28:04 GMT" AS-RETRY-HEADER AS-DELAY @ .');
    check('HTTP retry-after date', () => assert.match(date, /4000 /));
    const reused = await run('0 TEST-ONLINE ! 0 TEST-DROP ! S" {}" AS-NET-POST . S" {}" AS-NET-POST . TEST-ONLINE @ . TEST-DROP @ . TLS @ .');
    check('online check on each request and one TLS table reused', () => assert.match(reused, /529 2 0 123 /));
    const expired = await run('S" UPTIME" AS-WEB 11 - AS-LAST-POST ! S" {}" AS-NET-POST . TEST-ONLINE @ . TEST-DROP @ . TLS @ .');
    check('stale secure link dropped before next request', () => assert.match(expired, /529 3 1 123 /));
    const broken = await run('1 TEST-BREAK ! S" {}" AS-NET-POST . TEST-ONLINE @ . TEST-DROP @ . AS-POSTED @ .');
    check('connection failure drops link and resets timestamp', () => assert.match(broken, /0 4 2 0 /));
    const rejoined = await run('0 TEST-BREAK ! S" {}" AS-NET-POST . TEST-ONLINE @ . TLS @ . AS-TLS-CLOSE TLS @ .');
    check('next attempt rechecks network and Leave releases TLS', () => assert.match(rejoined, /529 5 123 0 /));
    await run(': TEST-ROUND AJ-DECODE AS-BODY 786432 AJ-OPEN AJ-STRING CR ." JSON:" AS-BODY AJ-W @ OVER - TYPE CR ;');
    const controls = Array.from({ length: 32 }, (_, i) => String.fromCharCode(i)).join('') + '"\\ é😀';
    const roundtrip = await run(`${literal(asciiJSON(controls))} TEST-ROUND`);
    check('all JSON control escapes and supplementary Unicode round-trip', () => assert.equal(JSON.parse(roundtrip.match(/^JSON:(.*)$/m)[1]), controls));
    const surrogate = await run(`${literal('"\\ud800"')} ' AJ-DECODE CATCH . 2DROP`);
    check('unpaired surrogate rejected', () => assert.match(surrogate, /1778 /));
    const bounded = await run(`AS-BODY 2 ERASE 65 AS-BODY 1+ C! AS-BODY 1 AJ-OPEN S" xx" ' AJ-RAW CATCH . 2DROP AS-BODY 1+ C@ .`);
    check('bounded JSON writer rejects overflow without writing adjacent byte', () => assert.match(bounded, /1778 65 /));
    await run(`: TEST-SAFE-DIALOGUE ['] AS-DIALOGUE CATCH DUP IF >R 2DROP AS-ROLLBACK R> THEN ;`);
    await run(`: TEST-BAD-POST 2DROP AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"run_forth","id":"x","input":{"code":"2 3 + ."}},]}| AS-PIECE 200 ;`);
    const badReply = await run(`RESET-AS S" prior" AS-USER AS-H# @ ' TEST-BAD-POST AS-POST-XT ! S" new" TEST-SAFE-DIALOGUE . AS-H# @ = . TEST-TOOLS @ .`);
    check('malformed response rolls back question without executing tool', () => assert.match(badReply, /1778 -1 0 /));
    await run(`: TEST-UNKNOWN-POST 2DROP AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"other","id":"x","input":{"code":"2 3 + ."}}]}| AS-PIECE 200 ;`);
    const unknown = await run(`RESET-AS S" prior" AS-USER AS-H# @ ' TEST-UNKNOWN-POST AS-POST-XT ! S" new" TEST-SAFE-DIALOGUE . AS-H# @ = . TEST-TOOLS @ .`);
    check('undeclared tool rejected without sandbox execution', () => assert.match(unknown, /1778 -1 0 /));
    await run(`: TEST-BATCH-POST 2DROP AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"run_forth","id":"a","input":{"code":"2 3 + ."}},{"type":"tool_use","name":"other","id":"b","input":{"code":"2 3 + ."}}]}| AS-PIECE 200 ;`);
    const batch = await run(`RESET-AS S" prior" AS-USER AS-H# @ ' TEST-BATCH-POST AS-POST-XT ! S" new" TEST-SAFE-DIALOGUE . AS-H# @ = . TEST-TOOLS @ .`);
    check('validate entire tool batch before any sandbox call', () => assert.match(batch, /1778 -1 0 /));
    await run(`: TEST-CANCEL-POST 2DROP AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"run_forth","id":"c","input":{"code":"cancel tool"}}]}| AS-PIECE 200 ;`);
    const cancelledTool = await run(`RESET-AS S" prior" AS-USER AS-H# @ ' TEST-CANCEL-POST AS-POST-XT ! S" new" TEST-SAFE-DIALOGUE . AS-H# @ = . TEST-TOOLS @ .`);
    check('sandbox cancellation is propagated and rolls back question', () => assert.match(cancelledTool, /1777 -1 1 /));
    await run(': TEST-CANCEL-WAIT DROP 1777 THROW ;');
    const cancelled = await run(`RESET-AS S" prior" AS-USER AS-H# @ ' TEST-POST AS-POST-XT ! ' TEST-CANCEL-WAIT AS-WAIT-XT ! ${scenarios.findIndex(([name]) => name === 'overload')} AS-CASE ! 0 AS-STEP ! S" new" TEST-SAFE-DIALOGUE . AS-H# @ = . AS-STEP @ . ' AS-TEST-WAIT AS-WAIT-XT !`);
    check('cancel during retry rolls back and holds previous history', () => assert.match(cancelled, /1777 -1 1 /));
    const malformed = await run("AJ\" {\"n\":1e}| ' AJ-DOCUMENT CATCH . 2DROP");
    check('malformed JSON rejected', () => assert.match(malformed, /1778 /));
    const wiped = await run('AS-WIPE AS-KEY-CLEAR AS-H# @ . AS-R# @ . AS-A# @ . AS-KEY# @ .');
    check('RAM lengths reset', () => assert.match(wiped, /0 0 0 0 /));
    fs.writeFileSync(`${dir}/local.out`, got);
  } finally { q.kill(); }
}
async function httpsTest() {
  const cert = f.certificate(`${dir}/cert`), fake = f.server(cert);
  await new Promise((resolve, reject) => { fake.s.once('error', reject); fake.s.listen(0, '127.0.0.1', resolve); });
  const port = fake.s.address().port, { image, box } = require('./http.js');
  const dial = write('dial', 'HEX : TCP-DIAL >R 2DROP S" 10.0.2.2" R> TCP-DIAL ;\n');
  const dispatch = write('dispatch', `HEX
: AS-WEB-XT FIND DUP IF 4 + @ THEN ; : AS-WEB AS-WEB-XT EXECUTE ; VARIABLE AS-WEB-OK -1 AS-WEB-OK !
: ONLINE? OUR-IP @ 0= 0= ; : PROOFS ; : TODAY ;
: OFF-TLS #TCP FOR R@ 1- USE-LINK LINK 4 + @ IF HANG-UP 0 LINK 4 + ! THEN NEXT ITS-WIRE TLS-CLOSE 0 TLS ! ;
: WITH-TLS TLS @ IF EXECUTE EXIT THEN SECURE TLS ! CATCH OFF-TLS THROW ;
`);
  const transport = write('anet', fs.readFileSync('phone/sys/anet.fth', 'utf8').replace(': AS-URL S" https://api.anthropic.com/v1/messages" ;', `VARIABLE TEST-WRONG-HOST\n: AS-URL TEST-WRONG-HOST @ IF S" https://b.test:${port}/v1/messages" ELSE S" https://a.test:${port}/v1/messages" THEN ;`));
  const after = write('after', `DECIMAL 0 TLS ! ' AS-NET-POST AS-POST-XT !\n: AS-HTTPS-WAIT DUP AS-TEST-WAIT MS ; ' AS-HTTPS-WAIT AS-WAIT-XT !\n`);
  image('arm', [dial, ...['gzip', 'url', 'http', 'crypto', 'crypto64', 'x509', 'tls'].map(n => `../web/${n}.fth`), write('threaded', 'NATIVE-OFF\n'), source('ajson'), source('astub'), sandbox, source('aloop'), dispatch, transport, setup, after]);
  let b;
  try {
    b = await box('arm', 'assist', cert.roots); assert.equal(await b.do('TESTNET'), '-1 10.0.2.15');
    const now = new Date(); await b.do(`DECIMAL ${now.getUTCFullYear()} ${now.getUTCMonth() + 1} ${now.getUTCDate()} ${now.getUTCHours()} ${now.getUTCMinutes()} DATE!`);
    await b.do(`HEX BLOB ${cert.roots.length.toString(16)} ROOTS! VARIABLE RAND-STATE : RAND TICKS RAND-STATE @ + 41C64E6D * 3039 + DUP RAND-STATE ! -1 ; ' RAND 'RANDOM ! DECIMAL`);
    let previousSocket;
    for (const [name, scenario] of scenarios) {
      if (name === 'followup') await b.do('UPTIME 11 - AS-LAST-POST !');
      fake.select(name); const question = scenario.question ? `${literal(asciiJSON(scenario.question))} AJ-DECODE` : 'S" Question"';
      const next = scenario.followup ? ` S" ${scenario.followup}" AS-DIALOGUE` : '';
      const out = Buffer.from(await b.do(`RESET-AS ${question} AS-DIALOGUE${next} CR ." TOOLS:" TEST-TOOLS @ .`, 120000), 'latin1').toString('utf8');
      check('HTTPS ' + name, () => {
        assert.deepEqual(fake.errors, []); assert.equal(fake.requests.length, scenario.steps.length); assert.ok(out.includes('ANSWER:' + scenario.final), out);
        const waits = [...out.matchAll(/^WAIT:(\d+) /gm)].map(m => +m[1]); assert.deepEqual(waits, scenario.waits || [], out);
        const calls = scenario.steps.slice(0, -1).flatMap(step => step.raw ? JSON.parse(step.raw).filter(b => b.type === 'tool_use') : []).length;
        assert.equal(+out.match(/^TOOLS:(\d+)/m)?.[1], calls, 'sandbox executed a tool twice or beyond the cap');
        if (['single', 'followup', 'multiple'].includes(name)) assert.equal(new Set(fake.sockets).size, 1, 'TLS link reused inside conversation');
        if (name === 'followup') assert.notEqual(fake.sockets[0], previousSocket, 'idle secure link must be replaced');
        if (name === 'disconnected') assert.equal(new Set(fake.sockets).size, 2, 'connection retry dials again');
      });
      previousSocket = fake.sockets.at(-1);
    }
    const closed = await b.do('AS-TLS-CLOSE TLS @ .'); check('HTTPS Leave releases TLS', () => assert.equal(closed, '0'));
    fake.select('single'); const wrong = await b.do('1 TEST-WRONG-HOST ! RESET-AS S" Question" AS-DIALOGUE', 120000);
    check('HTTPS wrong hostname rejected before API key reaches server', () => { assert.equal(fake.requests.length, 0); assert.ok(wrong.includes('ANSWER:No connection.'), wrong); });
    await b.do('AS-TLS-CLOSE');
  } finally { if (b) b.kill(); fake.s.close(); }
}
async function phoneTest() {
  const { phone, computer, sleep, until } = require('./phone.js'), { adsp, FAKE, FAKE2, BASE, HEAP, BOX } = require('./voice.js');
  const p = phone('assist', 'build/nc-fake.bin', 'build/nc-fake.rd', [], 240000), c = computer(p); let d, fingers;
  const screen = () => p.read(BASE + 0x118000, 4000).filter((_, i) => !(i & 1)).toString('latin1');
  const shows = (re, ms = 30000) => until(() => re.test(screen()), ms);
  let serial = 0;
  const run = async (s, ms = 30000) => { const marker = 'reply' + ++serial; await c.type(`." ${marker}" CR ${s}\r`); if (!await until(() => c.heard().includes('\r\n' + marker + '\r\n') && / (ok|\.\.)\r\n$|\?[^\n]*\r\n$/.test(c.heard()), ms)) throw Error('no reply: ' + s + ' ' + c.heard()); return c.heard(); };
  const number = async s => { const h = await run(`DECIMAL ${s} .`), m = h.match(/\n(-?\d+) /); if (!m) throw Error(h); return +m[1]; };
  const load = async text => { p.write(BASE + 0x1C00000, Buffer.from(text, 'latin1')); const h = await run(`HEX 1C00000 ${text.length.toString(16)} EVALUATE`); if (!/ ok/.test(h)) throw Error(h); };
  const tap = async (col, row) => { await sleep(500); if (!await until(async () => await number('WAS-DOWN @') === 0, 10000)) throw Error('previous touch still down'); const b = Buffer.from([1, 0, 0, 0, 0, 0, 0]); b.writeUInt16LE(1079 - row * 43 - 20, 1); b.writeUInt16LE(col * 24 + 12, 3); p.write(fingers, b); await sleep(300); p.write(fingers, Buffer.from([0])); await sleep(300); };
  const show = async (name, re, ms) => { const ok = await shows(re, ms); check(name, () => assert.ok(ok, screen())); if (!ok) throw Error(name + ' ' + c.heard()); };
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await show('commander', /10Quit/); await sleep(500); p.put(BOX, 0); p.put(BOX + 4, 0);
    const src = n => fs.readFileSync(`forth/${n}.fth`, 'latin1');
    await load(src('adsp').replace('15000000 CONSTANT HEAP', HEAP.toString(16) + ' CONSTANT HEAP') + '\n' + FAKE);
    await run('HEAP2 DROP -1 HEAP-OPEN ! 0 HEAP 200000 + PHYS ! 0 HEAP 200004 + PHYS ! HEAP 240000 + PHYS 1000 ERASE');
    d = adsp(p); await load(src('sound64') + '\n' + FAKE2); await load(src('mic'));
    fingers = BASE + await number('FINGERS');
    await run(': YES -1 ; : CHIP S" LOOK-TAP" FIND @ LATEST @ >R LATEST ! S" LOOK" FIND R> LATEST ! 4 + @ [\'] YES OVER ! 0 SWAP 4 + ! ; CHIP');
    await run('0 STARTER !');
    const model = 'build/speech/eco.fwts', recording = 'build/speech/libri/LibriSpeech/dev-clean-2/1272/135031/1272-135031-0003.flac';
    if (fs.existsSync(model) && fs.existsSync(recording)) {
      let n = c.heard().length; await require('../tools/put.js').put('tiny-eco', fs.readFileSync(model), { send: b => c.feed(b), heard: () => { const h = c.heard().slice(n); n += h.length; return h; } });
    }
    if (args.includes('core')) {
      const touch = async (x,y) => {
        const b = Buffer.alloc(7); b[0] = 1;
        b.writeUInt16LE(x,1); b.writeUInt16LE(y,3);
        p.write(fingers,b); await sleep(400); p.write(fingers,Buffer.alloc(1)); await sleep(500);
      };
      await run('DECIMAL VARIABLE AX VARIABLE AY : ACCEL AX @ AY @ 0 ;');
      await c.type('TYPE-IN INCLUDE /core.fth\r');
      await sleep(3500);
      const expectWord = async (label,word,n) => {
        const got = await number(word);
        check(label, () => assert.equal(got,n));
      };
      await expectWord('orb starts','CORE-READY @',-1);
      const turn = async (x,y,t) => {
        await run(`DECIMAL ${x} AX ! ${y} AY !`); await sleep(900);
        await expectWord('orientation '+t,'TURN# @',t);
        await expectWord('native width','CW @',t%2?1920:1080);
        await expectWord('native height','CH @',t%2?1080:1920);
      };
      await turn(0,980,0);
      await touch(330,1810); await expectWord('portrait key editor','CORE-EDIT @',3);
      await turn(980,0,1);
      await touch(1079-520,100); await expectWord('landscape keyboard','AS-EDIT# @',1);
      await touch(1079-68,1780); await sleep(800);
      await expectWord('cancel erases key','AS-KEY# @',0);
      await turn(0,-980,2);
      await touch(1079-330,1919-1810); await expectWord('inverted key editor','CORE-EDIT @',3);
      await c.type('TYPE-IN '+f.key+'\r'); await sleep(1500);
      await load(`DECIMAL VARIABLE CORE-CALLS
: CORE-POST 2DROP 1 CORE-CALLS +! CORE-CALLS @ 1 = IF
  AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"run_forth","id":"orb","input":{"code":"2 3 + ."}}]}| AS-PIECE
  ELSE AJ" {"stop_reason":"end_turn","content":[{"type":"text","text":"Five."}]}| AS-PIECE THEN 200 ;
' CORE-POST AS-POST-XT !
`);
      await turn(-980,0,3);
      await turn(0,0,3);
      await turn(690,720,3);
      await touch(970,1919-160); await expectWord('reverse landscape type','CORE-EDIT @',2);
      await turn(0,980,0);
      await c.type('TYPE-IN What is two plus three?\r'); await sleep(3000);
      const calls = await number('CORE-CALLS @');
      check('orb tool round trip', () => assert.equal(calls,2));
      const history = p.read(BASE+await number('AS-HISTORY'),await number('AS-H# @')).toString();
      check('orb result', () => assert.ok(history.includes('"content":"5 "') && history.includes('Five.')));
      await touch(540,455);
      if (fs.existsSync(model) && fs.existsSync(recording)) check('orb microphone starts', () => assert.ok(d.on()));
      else check('orb keeps mic off without model', () => assert.ok(d.off()));
      await touch(740,1810);
      check('orb stop silences mic', () => assert.ok(d.off()));
      await touch(950,1810); await show('orb leaves', /Press any key/,10000);
      return;
    }
    await c.type('TYPE-IN INCLUDE /assist.fth\r'); await show('assist starts with no key', /ASSIST[^]*Key needed[^]*TALK/);
    const initialState = await number('AS-REC @'); check('microphone off before touch', () => assert.ok(d.off() && initialState === 0)); await sleep(500);
    const webHouse = await number('2 NOTE-OF @'), undated = await number('S" DATED" AS-WEB @');
    check('browser house loaded, x509 initially undated', () => assert.ok(webHouse && undated === 0));
    const absent = await number('S" AS-NO-SUCH-WORD" AS-WEB-XT'); check('missing house word returns zero', () => assert.equal(absent, 0));
    await run(`0 ${Math.floor(Date.now() / 1000)} 2 IT-IS`);
    await run(': AS-TEST-DATED S" DATED" AS-WEB @ 0= 0= S" TLS" AS-WEB @ 0= 0= AND ;');
    await run(`: AS-TEST-TLS S" 'RANDOM" AS-WEB DUP @ >R 1 OVER ! ['] AS-TEST-DATED AS-WITH-TLS SWAP R> SWAP ! ;`);
    const dated = await number('AS-TEST-TLS'), date = await number('S" DATED" AS-WEB @');
    check('browser TODAY dates x509 before TLS request callback', () => assert.ok(dated === -1 && date > 0));
    await run('-1 AS-POSTED ! S" UPTIME" AS-WEB AS-LAST-POST !'); const fresh = await number('AS-TLS-STALE?');
    await run('S" UPTIME" AS-WEB 11 - AS-LAST-POST !'); const stale = await number('AS-TLS-STALE?');
    check('idle link expires after ten seconds', () => assert.ok(fresh === 0 && stale === -1));
    await run('-1 AS-TLS-USED ! -1 AS-TLS-OWNED ! S" SECURE" AS-WEB S" TLS" AS-WEB ! AS-TLS-DROP');
    const keptTable = await number('S" TLS" AS-WEB @'), posted = await number('AS-POSTED @');
    await run('AS-TLS-CLOSE'); const closedTable = await number('S" TLS" AS-WEB @');
    check('stale drop resets idle state and close releases owned TLS table', () => assert.ok(keptTable !== 0 && posted === 0 && closedTable === 0));

    if (!fs.existsSync(model)) { await tap(12, 20); await show('Talk without model explains typed fallback', /No tiny-eco model/); check('missing model never enables microphone', () => assert.ok(d.off())); }
    await tap(30, 20); await show('typed question editor', /Question\. Enter sends/); await c.type('TYPE-IN Question\r'); await show('no key explained', /No API key/);
    await tap(48, 20); await show('masked key editor', /API key \(hidden\)/); await c.type(`TYPE-IN ${f.key}\r`); await show('key accepted', /API key set/);
    check('key absent from screen', () => assert.ok(!screen().includes(f.key)));
    await tap(30, 20); await show('typed question again', /Question\. Enter sends/); await c.type('TYPE-IN Question\r'); await show('no network explained', /No network/); await show('reconnect status visible', /No connection, trying again/);
    await show('bounded reconnect failure', /No connection\./);
    const mic = await number('VOICE-MIC @'); check('call mic selected', () => assert.equal(mic, 1));
    const networkQuiet = await until(async () => await number('SAY-ACTIVE?') === 0, 20000);
    check('network failure speech finished', () => assert.ok(networkQuiet));
    const { synth } = require('./say.js'); const phonemes = "h@l'7 w'Rld.";
    d.played = []; await run(`DECIMAL 100 SAY-PACE ! 118 SAY-PITCH ! S" ${phonemes}" SAY-SOUNDS`, 30000);
    const expectedPcm = synth(phonemes, 100, 118);
    check('SAY produces the existing bit-exact PCM through real driver', () => assert.ok(d.played.length === expectedPcm.length && d.played.every((n, i) => n === expectedPcm[i]), `${d.played.length} of ${expectedPcm.length} samples`));
    const longSpeech = 'This is a long spoken answer. The next sentence makes time to stop the speaker before recording.';
    const beginSpeech = async () => { d.played = []; await c.type(`S" ${longSpeech}" SAY\r`); return until(() => d.played.length > 1000, 15000); };
    const firstSpeech = await beginSpeech(), activeBeforeTalk = await number('SAY-ACTIVE?'); await run('AS-TALK');
    const talkQuiet = await until(async () => await number('SAY-ACTIVE?') === 0, 15000);
    check('Talk during speech hushes and does not start mic', () => assert.ok(firstSpeech && activeBeforeTalk && talkQuiet && d.off()));
    const secondSpeech = await beginSpeech(), activeBeforeEnter = await number('SAY-ACTIVE?'); await c.type('TYPE-IN \r');
    const enterQuiet = await until(async () => await number('SAY-ACTIVE?') === 0, 15000);
    check('TYPE-IN Enter hushes speech', () => assert.ok(secondSpeech && activeBeforeEnter && enterQuiet && d.off()));
    const response = '{"stop_reason":"end_turn","content":[{"type":"text","text":"Five."}]}', phoneCode = fs.existsSync('forth/sandbox.fth') ? f.code : '5 .';
    await load(`DECIMAL VARIABLE AS-TEST-CALL
: AS-TEST-POST 2DROP 1 AS-TEST-CALL +! AS-TEST-CALL @ 1 = IF
  AJ" {"stop_reason":"tool_use","content":[{"type":"tool_use","name":"run_forth","id":"phone1","input":{"code":"${phoneCode}"},"caller":{"type":"direct"}}]}| AS-PIECE
  ELSE AJ" ${response}| AS-PIECE THEN 200 ;
' AS-TEST-POST AS-POST-XT !
`);
    const keyAt = BASE + await number('AS-KEY'), histAt = BASE + await number('AS-HISTORY');
    d.played = []; await tap(30, 20); await show('typed editor for fake API', /Question\. Enter sends/); await c.type('TYPE-IN Question\r'); await show('answer on the screen', /Five\./);
    check('tool code and result visible', () => assert.ok(screen().includes('Forth code: ' + phoneCode) && /Output:[^]*5 /.test(screen()), screen()));
    const history = p.read(histAt, await number('AS-H# @')).toString('utf8');
    check('tool result in phone history', () => assert.ok(history.includes('"tool_use_id":"phone1","content":"5 "') && history.includes('"caller":{"type":"direct"}'), history));
    const spoken = await until(() => d.played.length > 1000, 15000); check('speaker samples', () => assert.ok(spoken)); await tap(20, 23); await tap(65, 20); await show('Again leaves the assistant ready', /ASSIST/); check('Again never records', () => assert.ok(d.off()));
    await tap(30, 20); await show('typed follow-up editor', /Question\. Enter sends/); await c.type('TYPE-IN What was the result?\r'); await show('follow-up answer displayed', /Five\./);
    const followupHistory = p.read(histAt, await number('AS-H# @')).toString('utf8');
    check('follow-up retains previous assistant and tool blocks', () => {
      assert.ok(followupHistory.startsWith(history + ','), followupHistory);
      const messages = JSON.parse('[' + followupHistory + ']');
      assert.deepEqual(messages.at(-2), { role: 'user', content: 'What was the result?' });
      assert.deepEqual(messages.at(-1), { role: 'assistant', content: [{ type: 'text', text: 'Five.' }] });
    });
    await tap(20, 23); const quiet = await until(async () => await number('SOUND-LIVE @') === 0, 15000);
    check('follow-up speech stopped before leaving', () => assert.ok(quiet));
    await load(`DECIMAL : AS-TEST-BAD-POST 2DROP AJ" {"stop_reason":"tool_use","content":[}| AS-PIECE 200 ;
' AS-TEST-BAD-POST AS-POST-XT !
`);
    await tap(30, 20); await show('malformed response question editor', /Question\. Enter sends/); await c.type('TYPE-IN Invalid response test\r');
    await show('malformed response explained and app stays open', /Invalid or oversized JSON/);
    const afterMalformed = p.read(histAt, await number('AS-H# @')).toString('utf8');
    check('malformed response preserves completed history and key', () => assert.ok(afterMalformed === followupHistory && p.read(keyAt, f.key.length).toString() === f.key));
    await run("' AS-TEST-POST AS-POST-XT !");
    if (fs.existsSync(model) && fs.existsSync(recording)) {
      // Decode directly to mono PCM. Some macOS versions reject FLAC resampling in afconvert.
      const pcm = execFileSync('ffmpeg', ['-v', 'error', '-i', recording, '-ar', '48000', '-ac', '1', '-f', 's16le', 'pipe:1']);
      const samples = new Int16Array(pcm.buffer.slice(pcm.byteOffset, pcm.byteOffset + pcm.length));
      d.hears = i => (samples[i] || 0) / 4; await tap(12, 20); await show('recording red line', /THE MICROPHONE IS ON/); check('mic on only after Talk', () => assert.ok(d.on()));
      await sleep(samples.length / 48 + 700); await tap(12, 20); await show('HEAR transcribed recorded WAV', /little girl[^]*asleep/i, 90000);
      check('microphone off after second tap', () => assert.ok(d.off()));
      check('recording erased after recognition', () => assert.ok(p.read(0x7FD00000, 960000).every(b => !b)));
    } else console.log('SKIP recorded WAV: tiny-eco or LibriSpeech fixture absent');
    const privateAreas = [];
    for (const [word, size] of [['AS-BODY', 786432], ['AS-REPLY', 131072], ['AS-ANSWER', 32768], ['AJ-TEXT', 131072], ['AS-ID', 512], ['AS-QUESTION', 1024], ['AS-LOG', 32768], ['V-IN', 0x1A00], ['V-RAW', 0x1000], ['V-OUT', 0x800], ['S-IN', 0x340], ['S-OUT', 0x800], ['TAKE', 960000]]) {
      const at = BASE + await number(word); privateAreas.push([word, at, size]);
      if (/^(V-|S-|TAKE)/.test(word)) p.write(at, Buffer.alloc(32, 0x55));
    }
    await tap(60, 23); await show('leave returns to commander', /Press any key/);
    check('key and conversation erased', () => assert.ok(p.read(keyAt, 512).every(b => !b) && p.read(histAt, 524288).every(b => !b) && d.off()));
    check('all private scratch and recorded audio buffers erased', () => {
      for (const [word, at, size] of privateAreas) assert.ok(p.read(at, size).every(b => !b), word + ' retained bytes');
      assert.ok(p.read(HEAP, 0x4000).every(b => !b), 'PCM ring retained samples');
    });
    await c.type('TYPE-IN \r'); await show('commander after leave', /10Quit/); await c.type('TYPE-IN INCLUDE /assist.fth\r'); await show('new session', /ASSIST[^]*Key needed[^]*TALK/);
    const nextHouse = await number('2 NOTE-OF @'), nextDate = await number('S" DATED" AS-WEB @');
    check('next session keeps the browser house and certificate date', () => assert.ok(nextHouse === webHouse && nextDate === date));
    await tap(48, 20); await show('key editor for BYE', /API key \(hidden\)/); await c.type('TYPE-IN ' + f.key + '\r'); await show('key set for BYE', /API key set/);
    const byeKey = BASE + await number('AS-KEY'), byeHist = BASE + await number('AS-HISTORY');
    await run('S" bye question" AS-USER'); await c.type('BYE\r');
    const died = await until(() => p.get(0xFC4AB000) === 0, 20000);
    check('BYE erases key and conversation', () => assert.ok(died && p.read(byeKey, 512).every(b => !b) && p.read(byeHist, 524288).every(b => !b) && d.off()));
  } finally { if (d) d.stop(); c.stop(); await sleep(50); p.stop(); }
}

(async () => { try { if (!args.length || args.includes('local')) await local(); if (!args.length || args.includes('https')) await httpsTest(); if (!args.length || args.includes('phone')) await phoneTest(); }
  catch (e) { checks.bad++; console.log('FAIL', e.stack); } console.log(`assist: ${checks.good} good, ${checks.bad} bad`); process.exit(checks.bad ? 1 : 0); })();
