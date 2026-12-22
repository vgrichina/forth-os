#!/usr/bin/env node
// The system keeps the source of its words, see forth/source.fth: on the PC, on the phone, and on the
// phone in safe mode. After: ./build.sh; phone/build.sh fake; phone/build.sh safe fake
require('./ends');
const { execFileSync, spawn } = require('child_process');
const fs = require('fs'), { phone, computer, sleep, until } = require('./phone.js'), { get } = require('../tools/get.js'), { frame } = require('../tools/port.js');
let failed = 0;
const clean = s => s.replace(/\r/g, '').replace(/\x1b\[[0-9;]*[A-Za-z]/g, '');
const done = /( ok| \.\.|\?( line \w+ ?)?|CPU fault[^\n]*)\n$/;

// Two machines that take a line and give what it printed
async function pc(name, disk) {
  const q = spawn('qemu-system-i386', ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
    '-kernel', 'build/bootvm', '-initrd', 'build/forth.img', '-drive', `file=${disk},format=raw`], { stdio: ['pipe', 'pipe', 'inherit'] });
  let h = ''; q.stdout.on('data', d => h += d.toString('latin1'));
  const say = async s => { h = ''; for (const c of s) { q.stdin.write(c, 'latin1'); await sleep(2); } };
  const line = async (s, ms = 8000) => { await say(s + '\r'); await until(() => done.test(clean(h).slice(s.length + 1)), ms); return clean(h).slice(s.length + 1); };
  await until(() => /10.*Quit/.test(h), 30000); await sleep(500); await say('\x0f'); await sleep(500);
  return { line, stop: () => q.kill() };
}
async function nexus(name, kind) {
  const p = phone(name, `build/${kind}.bin`, `build/${kind}.rd`), c = computer(p);
  await c.running(); await c.event(0x101); await c.event(0x201);
  await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
  await sleep(6000);
  const line = async (s, ms = 8000) => { await c.type(s + '\r'); await until(() => done.test(clean(c.heard()).slice(s.length + 1)), ms); return clean(c.heard()).slice(s.length + 1); };
  return { line, p, c, stop: async () => { c.stop(); await sleep(50); p.stop(); } };
}
// what get.js wants: a way to send a line, and what came since the last time
const port = ({ c }) => { let n = 0; return [s => { n = 0; return c.type(frame(s)); }, () => { const h = c.heard().slice(n); n += h.length; return h; }]; };
const checker = name => (ok, what, got) => { console.log(ok ? 'ok  ' : 'FAIL', 'source', name, what); if (!ok) { failed = 1; if (got !== undefined) console.log(JSON.stringify(got)); } };
const all = async (line, text) => { let s; for (const l of text.split('\n')) s = await line(l); return s; };

// What works without a disk
async function typed({ line }, check) {
  let s;
  const has = (...w) => w.every(x => s.includes(x));
  await line('DECIMAL');
  s = await line(': T-ONE ( n -- n ) 1+ ;   \\ one more'); s = await line('SOURCE-OF T-ONE');
  check(has('typed', ': T-ONE ( n -- n ) 1+ ;   \\ one more'), 'a typed word with its comment', s);
  const many = '\\ counts down; with ; in a comment\n: T-DOWN ( n -- )\n  FOR R@ 3 = IF ." three; "   \\ and here\n    ELSE R@ . THEN\n  NEXT ;';
  await all(line, many); s = await line('SOURCE-OF T-DOWN'); check(has(many), 'one typed over several lines', s);
  s = await line('4 T-DOWN'); check(has('4 three; 2 1'), 'FOR, IF and NEXT on different lines', s);
  s = await all(line, ': T-W\n0 BEGIN\n  DUP 5 <\nWHILE\n  1+ DUP .\nREPEAT DROP ;\nT-W'); check(has('1 2 3 4 5'), 'BEGIN, WHILE and REPEAT too', s);
  await all(line, 'CREATE T-TAB 1 , 2 ,\n3 , 4 ,\nVARIABLE T-V 5 T-V !  6 7 * CONSTANT T-C  : T-D T-C . ;');
  s = await line('SOURCE-OF T-TAB'); check(has('CREATE T-TAB 1 , 2 ,\n3 , 4 ,\n ok'), 'a table over two lines', s);
  s = await line('SOURCE-OF T-C'); check(has('\n6 7 * CONSTANT T-C\n'), 'one of several on a line', s);
  s = await line('SOURCE-OF SAME?'); check(has('CORE line', 'BEGIN DUP WHILE', 'REPEAT'), 'a word of core.fth', s);
  s = await line('SOURCE-OF SPACES'); check(has('CONSOLE line', ': SPACES'), 'one of the boot text', s);
  s = await line('SOURCE-OF EXIT'); check(has('no source text'), 'says so if there is none', s);
  await line('( tool ) : T-TOOL 1 ;'); await line(': T-ERR 1 NOT-THERE'); await line('0 STATE !');
  s = await line('CHANGES'); check(has('T-ONE', 'T-DOWN', 'T-TAB') && !has('T-TOOL') && !has('T-ERR') && !has('SPACES'), 'CHANGES', s);

  await all(line, ": T-A 1 5 FOR R@ DROP NEXT . ;\n: T-B T-A 2 . ;\n: T-A 9 . ;"); s = await line('T-B'); check(has('1 2'), 'an old word is still called', s);
  await line('RENEW T-A'); s = await line('T-B'); check(has('9 2'), 'until RENEW', s);
  await all(line, ": T-X T-B ;\n: T-B T-X 3 . ;\n: T-S2 DROP ;\n' T-S2 ' SPACES REPLACE");
  s = await line('.CHANGES'); const text = s;
  check(has(many) && !has(': T-A 1') && s.indexOf(': T-A 9') < s.indexOf(': T-B T-A') && s.indexOf(': T-B T-A') < s.indexOf(': T-X') && s.indexOf(': T-X') < s.indexOf(': T-B T-X') &&
    has("' T-S2 ' SPACES REPLACE"), '.CHANGES: the newest, in an order that loads', s);

  // the same after a word of that place is forgotten and another one is there
  await line('HERE LATEST @ S" : T-GONE 1 ;" EVALUATE LATEST ! DP !'); await line(': T-NEW! 2 ;');
  s = await line('SOURCE-OF T-NEW!'); check(has(': T-NEW! 2 ;'), 'words after a forgotten one', s);
  s = await line('CHANGES'); check(has('T-NEW!') && !has('T-GONE'), 'which is in no list', s);
  return text;
}
// The log and the notes run full
async function full({ line }, check, old = 'T-ONE') {
  let s;
  for (let i = 0; i < 3; i++) s = await line(`: T-MANY 1000 FOR S" : T-L${i} 1 2 3 4 5 DROP DROP DROP ;" EVALUATE NEXT ; HERE LATEST @ T-MANY LATEST ! DP !`, 20000);
  check(/ ok/.test(s), 'full: the prompt goes on', s);
  await line(': T-G 1 DROP ;'); s = await line('SOURCE-OF T-G'); check(s.includes(': T-G 1 DROP'), 'the newest is there', s);
  s = await line('SOURCE-OF ' + old); check(s.includes('no source') || s.includes('cannot'), 'the oldest has gone, and it says so', s);
  s = await line('SOURCE-OF SPACES'); check(s.includes('CONSOLE line'), 'what was not typed stays', s);
}
// Files
async function files({ line }, check, file, fetch) {
  let s; const has = (...w) => w.every(x => s.includes(x));
  s = await line('SOURCE-OF SAVE-CHANGES'); check(has('/sys/keep.fth line', ': SAVE-CHANGES'), 'a word from a file', s);
  const before = fs.readFileSync(file, 'latin1'), on = '/sys/see.fth';
  const name = before.match(/^: (\S+)/m)[1], old = before.match(/^: [^]*? ;(?=\s)/m)[0];
  s = await line('SOURCE-OF ' + name); check(has(old), name + ' of ' + on, s);
  const next = `: ${name}   ( mine )\n  1 DROP   \\ not the old one\n  ;`;
  await line('HEX'); await all(line, next); s = await line('CHANGES'); check(has(`${name} for ${name} in ${on}`), 'CHANGES says from where', s);
  await line('SAVE-CHANGES /t-mine.fth'); const saved = await fetch('/t-mine.fth');
  check(saved.includes(next), 'SAVE-CHANGES', saved);
  s = await line('PUT-BACK ' + name); const now = await fetch(on);
  check(now === before.replace(old, () => next), 'PUT-BACK changes one word and no other byte', s + now.slice(0, 600));
  s = await line('CHANGES'); check(!has(`${name} for`), 'and CHANGES knows', s);
  s = await line('SOURCE-OF SEE'); check(has(before.match(/^: SEE\s[^]*? ;(?=\s)/m)[0]), 'words behind it are still found', s);
  await line(`: ${name} 2 DROP ;`); await line('PUT-BACK ' + name);
  check((await fetch(on)) === before.replace(old, () => `: ${name} 2 DROP ;`), 'twice', await fetch(on));
  s = await line('INCLUDE /t-mine.fth'); check(has(' ok'), 'what was saved loads', s);
  s = await line('T-X'); check(has('9 2'), 'and works', s);
  s = await line('SOURCE-OF T-DOWN'); check(has('/t-mine.fth line', 'and here'), 'and has its source there', s);
  await line('WRITE /t-a.fth : T-F 1 . ;'); await line('INCLUDE /t-a.fth'); await line('WRITE /t-a.fth VARIABLE T-Q : T-F 2 . ;');
  s = await line('SOURCE-OF T-F'); check(has('changed since', ': T-F 2 . ;'), 'a file changed since', s);
  await line(': T-F 3 . ;'); s = await line('PUT-BACK T-F'); check(has('CHANGED'), 'is not written to', s);
  await line('RM /t-a.fth'); s = await line('SOURCE-OF T-ONE'); check(has(': T-ONE'), 'and the rest goes on', s);
}

const machines = {
  async pc(check) {
    const disk = 'build/test-source.img'; fs.rmSync(disk, { force: true });
    execFileSync('qemu-img', ['convert', '-O', 'raw', 'fat:disk', disk]);
    let m = await pc('a', disk);
    const fetch = async f => { const s = await m.line(`S" ${f}" RESOLVE FETCH TYPE`); return s.slice(0, s.lastIndexOf(' ok\n')); };
    try { await typed(m, check); await files(m, check, 'disk/sys/see.fth', fetch); await m.line(': T-KEPT 77 ;  \\ kept'); await m.line('SAVE'); await sleep(500); } finally { m.stop(); }
    m = await pc('b', disk);
    try {
      let s = await m.line('SOURCE-OF T-KEPT'); check(s.includes(': T-KEPT 77 ;  \\ kept'), 'SAVE keeps it', s);
      s = await m.line('SOURCE-OF NC'); check(s.includes('/sys/nc.fth line'), 'also where files were', s);
      await m.line(': T-AFTER 1 ;'); s = await m.line('CHANGES'); check(/T-KEPT[^]*T-AFTER/.test(s), 'and it goes on', s);
      await full(m, check, 'T-KEPT');
    } finally { m.stop(); fs.rmSync(disk, { force: true }); }
  },
  async phone(check) {
    const m = await nexus('source', 'nc-fake');
    const tool = async f => (await get(f, ...port(m))).toString('latin1');
    try {
      await typed(m, check); await files(m, check, 'disk/sys/see.fth', tool);
      const b = await get('/demo.mod', ...port(m)); check(b.equals(fs.readFileSync('disk/demo.mod')), `get.js: ${b.length} bytes that are no text`);
      check(await tool('/none').then(() => 0, e => /no such file/.test(e.message)), 'and no file');
      const s = await m.line('CHANGES'); check(!s.includes('GIVE'), 'its words are not in CHANGES', s);
    } finally { await m.stop(); }
  },
  async safe(check) {
    const m = await nexus('source-safe', 'safe-fake');
    try { await typed(m, check); await full(m, check); } finally { await m.stop(); }
  },
};
Promise.all(Object.entries(machines).filter(([n]) => !process.argv[2] || process.argv[2] === n)
  .map(([n, f]) => f(checker(n)).catch(e => { console.log('FAIL', 'source', n, e.stack); failed = 1; }))).then(() => process.exit(failed));
