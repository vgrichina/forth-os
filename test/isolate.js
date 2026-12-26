#!/usr/bin/env node
// Process lifecycle and isolation regressions. Run ./build.sh and phone/build.sh fake first.
//   isolate.js [lifecycle] [virt|phone ..]    lifecycle runs only process checks. Omit targets to run both.
//   PHONE=NAME node test/isolate.js lifecycle device    idle Forth USB prompt with the supervisor loaded
//   TCG=1 uses an emulated Cortex-A53.
const { spawn } = require('child_process'), sleep = ms => new Promise(r => setTimeout(r, ms));
process.chdir(__dirname + '/..');
let failed = 0;
// No emulator stays behind: not after an error while it starts, nor when a time limit ends this program (but for kill -9)
let ends = []; const endAll = () => { for (const f of ends.splice(0)) try { f(); } catch {} };
process.on('exit', endAll); for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.on(s, () => process.exit(1));
async function device() {
  const port = require('../tools/port.js');
  ends.push(await port.take());
  const prompt = port.open();
  await sleep(300); prompt.heard();
  return { line: async (s, ms) => {
    const echo = port.frame(s).slice(1, -1);
    await prompt.line(s);
    let out = '';
    for (const end = Date.now() + ms; Date.now() < end; await sleep(3)) {
      out += prompt.heard();
      if (/ (ok|\.\.)\r?\n$/.test(out) && out.includes(echo)) return out.slice(out.indexOf(echo) + echo.length);
      if (/\?( line \S+)?\s*$/.test(out.trimEnd()) && out.includes(echo + '\r\n')) break;
    }
    throw Error('USB prompt failed on ' + s + ': ' + out.slice(-200));
  } };
}
async function virt() {
  const q = spawn('qemu-system-aarch64', ['-M', 'virt', '-m', '512', '-cpu', 'cortex-a53', '-kernel', 'build/virt.img', '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio'], { timeout: 900000 });
  ends.push(() => q.kill()); let got = ''; q.stdout.on('data', d => got += d); q.stderr.on('data', d => got += d);
  for (let i = 0; i < 9000 && !got.includes('\n'); i++) await sleep(5); await sleep(300);
  return { ctrl: () => q.stdin.write('\x03'), line: async (s, ms) => { const n = got.length; q.stdin.write(s + '\r');
    for (const end = Date.now() + ms; Date.now() < end && !/ (ok|\.\.)\r\n$|\?( line \S+ )?\r\n$|fault.*\r\n$/.test(got.slice(n + s.length)); ) await sleep(2);
    if (!/ (ok|\.\.)\r\n$/.test(got)) for (let k = 0; k < 150 && !/ ok\r\n$/.test(got); k++) await sleep(2);      // an error may be the inside's, and more comes
    return got.slice(n).replace(s, ''); } };
}
async function phone() {
  const p = require('./phone.js').phone('isolate', 'build/nc-fake.bin', 'build/nc-fake.rd', [], 900000), c = require('./phone.js').computer(p); ends.push(() => { c.stop(); p.stop(); });
  await c.running(); await sleep(1000); await c.event(0x101); await c.event(0x201);
  await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0); await sleep(6000);
  const line = async (s, ms) => { await c.type(s + '\r'); for (const end = Date.now() + ms; Date.now() < end && !/( ok|\.\.|\?( line \S+)?|fault.*)\s*\r?\n$/.test(c.heard()); ) await sleep(2); return c.heard().replace(s, ''); };
  // the board's timer in place of the phone's, as test/loading.js does
  await line("HEX 401 1FE000 ! 600000 1FE004 ! DSB 8000000 PHYS ' GICD 4 + ! 8010000 PHYS ' GICC 4 + ! 1B ' VTIMER 4 + ! HERE ' TIMER 100 + DP ! INTERRUPTS DP !", 9000);
  return { line };
}
// QEMU answers this one itself where the program runs on this computer's CPU, and does not look who asks
const host = n => n === 'phone' && process.arch === 'arm64' && process.platform === 'darwin' && !process.env.TCG;
// Its table once more, by a list of our own, from ARM's manual and ISOLATION.md: each descriptor whole, all 64 bits
async function table(name, say) {
  const hex = async s => (await say(s, undefined)).match(/[0-9A-F]+/g).map(x => BigInt('0x' + x)), check = checker(name);
  await say(': DUMP ( a n -- ) FOR DUP @ OVER 4 + @ OR IF DUP X @ - U. DUP @ U. DUP 4 + @ U. THEN 8 + NEXT DROP ;', '');
  await say(`NEW S" 5 D00000 ! D00000 @ . CREATE Q 9 , : S 0 SWAP FOR R@ + NEXT ; 10 S ." GO`, '5 88 1');
  const [box, origin, end, size, number, pool0, vectors, ttbr, asid] = await hex("X @ U. ORIGIN U. X @ 408 + @ U. X @ 414 + @ U. X @ 400 + @ U. MOULD 1000 - U. VECTORS U. X @ 110 + @ U. X @ 114 + @ U.");
  const P = 4096n, G = 1n << 32n, pa = o => (o + origin) % G, d = {}, v = await hex('X @ 800 + 100 DUMP X @ 1000 + ' + ((size - 0x1000n) / 8n).toString(16) + ' DUMP');
  for (let i = 0; i < v.length; i += 3) d[v[i]] = v[i + 1] | v[i + 2] << 32n;
  // bits: 0-1 a page or a table, 2-4 which memory: 1 is ours, cached; 6 EL0 may, 7 read only, 8-9 shared by all cores, 10 used, 11 not global, 53 EL1 and 54 EL0 may not run it
  const bit = n => 1n << BigInt(n), page = 3n | bit(2) | bit(8) | bit(9) | bit(10) | bit(11), RW = page | bit(6) | bit(53) | bit(54), RX = page | bit(6) | bit(7) | bit(53), RO = RX | bit(54), GATE = page | bit(7) | bit(54);
  const bads = [], seen = { rw: 0, rx: 0, ro: 0, shared: 0 }, first = (origin - P) >> 21n, tables = (size - 0x2000n) / P, used = new Set(); let links = 0;
  const pooled = e => { const a = e & 0xFFFFF000n; if (a < pa(pool0 + P) || a >= pa(pool0 + 0x8000000n) || used.has(a)) return -1n; used.add(a); return a; };      // a page of the pool, each once
  check(ttbr === pa(box + 0x800n) && asid === number << 16n && number > 0n && number < 9n, 'TTBR0 is its own table, with its number');
  for (const [k, e] of Object.entries(d)) { const at = BigInt(k);
    if (at < 0x1000n) { links++; if (at !== 0x800n + (origin >> 30n) * 8n || e !== (pa(box + 0x1000n) | 3n)) bads.push(['level 1', at, e]); }
    else if (at < 0x2000n) { links++; const i = (at - 0x1000n) / 8n - first % 512n; if (i < 0n || i >= tables || e !== (pa(box + 0x2000n + i * P) | 3n)) bads.push(['level 2', at, e]); }
    else { const o = (first << 21n) + (at - 0x2000n) / 8n * P - origin, is = (a, b) => o >= a && o < b;
      const data = is(0xE1000n, 0xF1000n) || is(0xF2000n, 0x100000n) || is(0x108000n, 0x10A000n) || is(0x110000n, end), code = is(0x400000n, 0xC00000n);
      if (o === -P && e === (pa(-P) | RX) || o === 0n && e === (pa(pool0) | RX | bit(54)) || o === vectors && e === (pa(vectors) | GATE)) seen.shared++;
      else { const own = pooled(e); if ((data || code) && e === (own | RW)) seen.rw++; else if (code && e === (own | RX)) seen.rx++; else if ((data || code) && e === (own | RO)) seen.ro++; else bads.push([o, e]); } } }
  check(!bads.length && links === Number(tables) + 1 && seen.shared === 3 && seen.rw > 4 && seen.rw + seen.ro > 9 && seen.rx > 1, `every entry, all 64 bits: ${seen.rw} to write, ${seen.rx} to run, ${seen.ro} read only, ${seen.shared} shared, ${links} tables, each page of the pool once`, bads.slice(0, 5).map(b => b.map(x => x.toString(16)).join()).join(' ') + JSON.stringify(seen) + links);
}
const checker = name => (ok, what, more = '') => { failed |= !ok; console.log(ok ? 'ok  ' : 'FAIL', name + ':', what, ok ? '' : more); };
// All registers, over the way in and out. The code is made here, goes in as numbers, and is called by GOTO
async function registers(name, say) {
  const check = checker(name), pat = n => BigInt(0xA000 + n * 0x111) << 48n | BigInt(0x1234 + n * 0x357) << 16n | BigInt(n * 0x505), set = (n, v = pat(n)) => [0, 1, 2, 3].map(i => (i ? 0xF2800000 : 0xD2800000) + i * 0x200000 + Number(v >> BigInt(i * 16) & 0xFFFFn) * 32 + n);
  const str = (n, base, at) => 0xF9000000 + at / 8 * 1024 + base * 32 + n, ldr = (n, base, at) => str(n, base, at) + 0x400000, range = (a, b) => Array.from({ length: b - a + 1 }, (_, i) => a + i), load = async (word, code) => { const h = code.map(x => (x >>> 0).toString(16).toUpperCase() + ' ,'); for (let i = 0; i < h.length; i += 12) await say(word(h.slice(i, i + 12).join(' '), !i)); };
  const mrs = (n, code) => code + n, S = { nzcv: 0xD53B4200, fpcr: 0xD53B4400, fpsr: 0xD53B4420, daif: 0xD53B4220, spsel: 0xD5384200, ttbr0: 0xD5382000, sctlr: 0xD5381000, vbar: 0xD538C000, cpacr: 0xD5381040, cntkctl: 0xD538E100, tcr: 0xD5382040, mair: 0xD538A200, spsr: 0xD5384000 };
  const wide = r => (r.match(/[0-9A-F]+/g) || []).map(x => BigInt('0x' + x)), pairs = l => l.filter((_, i) => i % 2).map((h, i) => h << 32n | l[2 * i]);
  const SHOW = ': SHOW ( a n -- ) FOR DUP @ U. DUP 4 + @ U. 8 + NEXT DROP ;';
  // inside: x2 to x30, flags and floating point modes, for 30 ms, while the timer takes the CPU away many times. sp + 0 to 100 is free there
  await say(`NEW S" HEX ${SHOW} CODE GOTO 8B160280 D61F0000 ; CREATE CODE1" GO`, '1');
  const inside = [...range(18, 30).map(n => str(n, 31, (n - 18) * 8)), 0xD53BE041, 0xD53BE000, 0xD345FC00, 0x8B000021, ...range(2, 30).flatMap(n => set(n)), ...set(0, 0xA0000000n), 0xD51B4200, ...set(0, 0x400000n), 0xD51B4400, ...set(0, 0x1Fn), 0xD51B4420,
    0xD53BE040, 0xCB010000, 0xB7FFFFC0, ...range(2, 30).map(n => str(n, 31, 0x100 + n * 8)), mrs(0, S.nzcv), str(0, 31, 0x200), mrs(0, S.fpcr), str(0, 31, 0x208), mrs(0, S.fpsr), str(0, 31, 0x210), 0x910003E0, str(0, 31, 0x218), 0xD51B441F,
    ...range(18, 30).map(n => ldr(n, 31, (n - 18) * 8)), 0xB84046F6, 0xD65F03C0];
  await load(s => `S" ${s}" GO`, inside);
  await say('S" 1 CODE1 GOTO DROP" X @ TELL-INSIDE DROP VARIABLE TURNS# 0 TURNS# ! : ENDS? BEGIN 1 X @ RUN-INSIDE DUP 0= WHILE DROP 1 TURNS# +! REPEAT ; ENDS? . TURNS# @ 5 > .', '1 -1');
  const got = pairs(wide(await say('S" 118110 21 SHOW" GO', undefined))), want = [...range(2, 30).map(pat), undefined, 0xA0000000n, 0x400000n, 0x1Fn];
  const wrong = got.slice(0, 33).flatMap((g, i) => want[i] === undefined || g === want[i] ? [] : [i + 2 + ':' + g.toString(16)]);
  check(got.length >= 33 && !wrong.length, 'its registers, 64 bits each, flags and modes stay as they are when the timer comes', got.length + ' ' + wrong.join(' '));
  // outside: RUN itself is called with a pattern in all registers that Forth keeps, but the base, the top of the stack and its pointer
  await say(`${SHOW} : RUN-IS ( -- code ) ['] RUN-INSIDE BEGIN 4 - DUP 8 + @ FFFFFF3F AND 4E555203 = UNTIL 4 + @ 4 + ; RUN-IS @ U.`, 'D538C000', 'RUN is found');
  await say('CREATE KEEP 400 ALLOT CODE GOTO 8B160280 D61F0000 ; CREATE CODE2', '');
  const kept = [18, 19, 21, 24, 25, 26, 27, 28, 29], sys = Object.keys(S).filter(k => !['nzcv', 'spsr'].includes(k)), [keep, run] = wide(await say('KEEP ORIGIN + U. RUN-IS ORIGIN + U.', undefined));
  const note = at => sys.flatMap((k, i) => [mrs(1, S[k]), str(1, 0, at + i * 8)]);
  const outside = [...set(0, keep), ...range(18, 30).map(n => str(n, 0, (n - 18) * 8)), 0x910003E1, str(1, 0, 0x100), mrs(1, S.daif), str(1, 0, 0x110), 0xD50342DF, ...set(1, 0x400000n), 0xD51B4401, ...set(1, 9n), 0xD51B4421, ...note(0x180), 0xB84046F6, ...kept.flatMap(n => set(n)), ...set(1, run), 0xD63F0020,
    ...set(0, keep), ...range(18, 30).map(n => str(n, 0, 0x300 + (n - 18) * 8)), 0x910003E1, str(1, 0, 0x108), ...note(0x200), 0xD51B441F, ldr(1, 0, 0x110), 0xD51B4221, ...range(18, 21).map(n => ldr(n, 0, (n - 18) * 8)), ...range(24, 30).map(n => ldr(n, 0, (n - 18) * 8)), 0xD65F03C0];
  await load(s => s, outside); await say('CODE2 DUP 400 + SYNC', '');
  for (const [text, why, what] of [['0 0 2 ASK', '0', 'a request'], [': L BEGIN AGAIN ; L', '1', 'the timer'], ['9000000 @', '0', 'a fault']]) {
    await say(`NEW S" ${text}" X @ TELL-INSIDE DROP ${why === '1' ? '14 X @ RUN-INSIDE DROP ' : ''}20000 X @ CODE2 GOTO .`, why);
    const m = pairs(wide(await say('KEEP 80 SHOW', undefined))), at = o => m[o / 8], bad = [];
    for (const n of kept) if (at(0x300 + (n - 18) * 8) !== pat(n)) bad.push('x' + n);
    if (at(0x300 + 16) !== at(16)) bad.push('x20'); if (at(0x300 + 40) !== at(40) + 4n + 4n) bad.push('x23 ' + at(0x300 + 40).toString(16) + ' ' + at(40).toString(16));
    if (at(0x100) !== at(0x108)) bad.push('sp'); sys.forEach((k, i) => { if (at(0x180 + i * 8) !== at(0x200 + i * 8)) bad.push(k); });
    check(m.length === 128 && !bad.length, 'ours, too, with sp, daif, fpcr, fpsr and what EL1 is set to, after ' + what, bad.join(' '));
  }
}
// BOX-AT BOX> >BOX against a model with numbers of any size
async function buffers(name, say) {
  const check = checker(name), end = 0x1000000n, W = 1n << 32n, regions = [[0xE1000n, 0xF1000n], [0xF2000n, 0x100000n], [0x108000n, 0x10A000n], [0x110000n, end]];
  const readable = (a, n) => n > 0n && n <= 0x20000000n && regions.some(([f, t]) => a >= f && a + n <= t), writable = (a, n) => readable(a, n) && !(a < 0xC00000n && a + n > 0x400000n);
  let seed = 20261221; const rnd = n => { seed = (Math.imul(seed, 1103515245) + 12345) >>> 0; return Math.floor((seed >>> 4) / 2 ** 28 * n); }, pick = l => l[rnd(l.length)];
  const edges = [0n, 0x1000n, 0xA0000n, 0x10B000n, 0x400000n, 0xC00000n, end, 0x20000000n, 0x7FFFFFFFn, 0x80000000n, W - 1n, W - 0x1000n, ...regions.flat()];
  const number = () => ((rnd(3) ? pick(edges) + BigInt(pick([0, 0, 1, -1, 4, -4, 0x100, -0x100, 0xFFF, -0xFFF, 0x1000, -0x1000])) : BigInt(rnd(2 ** 28)) << BigInt(rnd(5))) + W) % W, length = a => { const k = rnd(6), t = pick([...regions.flat()]); return ((k < 2 ? t - a + BigInt(rnd(3) - 1) : k < 4 ? BigInt(rnd(0x210)) : k < 5 ? number() : BigInt(rnd(0x2000))) + W) % W; };
  await say('CREATE ROOM1 400 ALLOT NEW', undefined); const h = x => x.toString(16).toUpperCase(), bad = []; let yes = 0, count = 0;
  for (let k = 0; k < 120; k++) { const line = [], want = [];
    for (let i = 0; i < 5; i++) { const a = number(), n = length(a); count++; const one = writable(a, n) && (a & 0xFFFn) + n <= 0x1000n; line.push(`${h(a)} ${h(n)} X @ BOX-AT 0= 0= .`); want.push(one ? '-1' : '0'); if (one) yes++;
      if (n <= 0x400n || !readable(a, n)) { line.push(`${h(a)} ROOM1 ${h(n)} X @ BOX> .`); want.push(readable(a, n) ? '-1' : '0'); }
      if (n <= 0x400n || !writable(a, n)) { line.push(`ROOM1 ${h(a)} ${h(n)} X @ >BOX .`); want.push(writable(a, n) ? '-1' : '0'); } }
    const cut = async (l, w) => { const r = (await say(l.join(' '), undefined)).trim().split(/\s+/); w.forEach((x, i) => { if (r[i] !== x) bad.push(l[i] + ' -> ' + r[i] + ', ' + x); }); };
    for (let i = 0; i < line.length; i += 4) await cut(line.slice(i, i + 4), want.slice(i, i + 4)); }
  check(!bad.length && yes > 30, `the buffer words do as a model says, ${count} places and sizes, ${yes} of them its data`, bad.slice(0, 4).join('; ') + yes);
}
// By REVIEW: every system instruction with x0 and with xzr, and programs of random numbers, with sums over our memory
async function system(name, say) {
  const check = checker(name);
  await say('NEW S" HERE FFF + -1000 AND DP ! CREATE EP 1000 ALLOT 5 EP ! 1 EP 4 + ! EP EXECUTE" GO', undefined);
  await say(': RUN-XT RUN-IS 4 - ; RUN-XT CONSTANT RUN1 X @ 100 + @ PHYS -1000 AND CONSTANT EP : BACK DUP ORIGIN + C RSHIFT 8 * X @ 40C + @ + @ -1000 AND PHYS SWAP FFF AND + ;', '');
  await say(': FILLP ( w -- ) 100 FOR DUP EP 400 + R@ 1- 8 * + BACK 2DUP ! D4001FE1 SWAP 4 + ! DROP 20 + NEXT DROP EP 400 + BACK DUP 800 + SYNC ;', '');
  await say(': ONEP ( k -- f ) 8 * EP 400 + + DUP ORIGIN + X @ 100 + ! 0 X @ 104 + ! 240 X @ 108 + ! 1F X @ 40 + ! 0 X @ 44 + ! 0 X @ 130 + !', '');
  await say('HZ C8 / X @ RUN1 EXECUTE ?DUP IF NIP 8 + EXIT THEN X @ 130 + @ 560000FF = IF X @ 100 + @ PHYS SWAP 8 + = IF 1 ELSE 2 THEN EXIT THEN DROP X @ 130 + @ 1A RSHIFT DUP 2 U< SWAP 18 = OR IF 0 ELSE 3 THEN ;', '');
  await say(': AGAIN? ( k -- f ) 5 FOR DUP ONEP DUP 9 = 0= IF NIP R> DROP EXIT THEN DROP NEXT DROP 9 ; : ALLP ( w -- ) DUP FILLP 100 FOR R@ 1- AGAIN? ?DUP IF OVER FF R@ 1- - 5 LSHIFT + U. . THEN NEXT DROP ; : LINES FOR DUP ALLP 2000 + NEXT DROP ;', '');
  const got = []; for (const rt of [0, 31]) for (let w = 0xD5000000 + rt; w < 0xD5400000; w += 0x20000) { const r = (await say('0' + w.toString(16).toUpperCase() + ' 10 LINES', undefined)).trim().split(/\s+/).filter(Boolean); for (let i = 0; i < r.length; i += 2) got.push([parseInt(r[i], 16), r[i + 1]]); }
  // what is left: hints and barriers, the flags, floating point modes, thread registers, the clock; how large DC ZVA is, and that there are no counters
  const may = w => { const [l, op0, op1, n, c, op2] = [w >>> 21 & 1, w >>> 19 & 3, w >>> 16 & 7, w >>> 12 & 15, w >>> 8 & 15, w >>> 5 & 7], r = [n, c, op2].join();
    return op1 === 3 && (op0 === 0 && !l && (n === 2 || n === 3) || op0 === 3 && ([...(l ? ['0,0,7', '9,14,0'] : []), '4,2,0', '4,4,0', '4,4,1', '13,0,2'].includes(r) || l && ['13,0,3', '14,0,0', '14,0,2'].includes(r))); };
  const odd = got.filter(([w, f]) => f !== '1' || !may(w)); check(got.length > 20 && !odd.length, `262144 system instructions, all refused but ${got.length} that are harmless`, odd.slice(0, 12).map(x => x[0].toString(16) + ':' + x[1]).join(' '));
  await say('X @ KILL-INSIDE 0 X ! MOULD COPY-INSIDE CONSTANT P S" CREATE FB 5 , 400 ALLOT : GOF C00000 FB 4 + 400 MOVE FB EXECUTE ;" P TELL-INSIDE DROP 100 P RUN-INSIDE .', '1');
  await say('CREATE RB 400 ALLOT VARIABLE SEED : RND SEED @ DUP D LSHIFT XOR DUP 11 RSHIFT XOR DUP 5 LSHIFT XOR DUP SEED ! ;', '');
  await say(': W1 RND RND 7 AND DUP 0= IF DROP 3FFFFF AND D5000000 OR EXIT THEN DUP 1 = IF DROP 3FFFFFF AND D4000000 OR EXIT THEN', '');
  await say('DUP 2 = IF DROP 5FFFFFF AND 38000000 OR EXIT THEN DUP 3 = IF DROP 3FFFFFF AND 28000000 OR EXIT THEN DROP ;', '');
  await say(': ONE 100 FOR W1 R@ 1- 4 * RB + ! NEXT P COPY-INSIDE X ! RB C00000 400 X @ >BOX DROP S" GOF" X @ TELL-INSIDE DROP 5 X @ RUN-INSIDE DROP X @ KILL-INSIDE ;', '');
  await say(': OURSUM -1000 2000 SUM 10B000 1000 SUM XOR 1FD000 3000 SUM XOR 2A00000 10000 SUM XOR ; : FUZZ 0 SWAP OURSUM SWAP FOR ONE OURSUM OVER = 0= IF SWAP 1+ SWAP THEN NEXT DROP . ;', '');
  await say('ABCDEF1 SEED ! 200 FUZZ', '0', '512 programs of random numbers change nothing of ours', 200000);
  await say('P KILL-INSIDE NEW 1 2 + .', '3');
}
async function lifecycle(say) {
  const start = await say('P-COUNT . PF-COUNT .', '0 0', 'the process and descriptor tables start empty apart from init', 4000);
  if (start !== '0 0') return;
  await say('CREATE PT-A 8 ALLOT CREATE PT-B 8 ALLOT VARIABLE PT-OLD-FD VARIABLE PT-OBS VARIABLE PT-WAIT', '');
  await say(': PT-SAVE ( pid fd pair -- ) >R R@ 4 + ! R> ! ; : PT-FD ( pair -- fd ) 4 + @ ;', '');
  await say(': PT-LIVE ( pair -- f ) DUP @ 2 U< 0= SWAP PT-FD 0= 0= AND ;', '');
  await say('S" BYE" 0 PROC-SPAWN . . S" BYE" -1 PROC-SPAWN . . P-COUNT . PF-COUNT .', '0 0 0 0 0 0', 'invalid parents allocate neither a process nor a descriptor');

  await say('S" 0 DROP" 1 PROC-SPAWN PT-A PT-SAVE PT-A PT-LIVE . PT-A @ P-PARENT . P-COUNT .', '-1 1 1', 'spawn returns a process and an open descriptor');
  await say('100 PT-A @ P-STEP . PT-A PT-FD P-WAIT SWAP DROP .', '1 0', 'a waiting process remains live');
  await say('PT-A PT-FD 1 PF-DUP DUP PT-OBS ! 0= . PT-A PT-FD 2 PF-DUP DUP PT-WAIT ! 0= .', '0 0', 'duplicate descriptors with independent rights');
  await say('PT-OBS @ 2 PF-DUP . PT-OBS @ P-KILL . PT-OBS @ P-WAIT SWAP DROP . PT-WAIT @ P-KILL . PT-WAIT @ PF-STATUS SWAP DROP .', '0 0 -1 0 -1', 'restricted descriptors cannot gain rights, kill or wait without permission');
  await say('PT-OBS @ PF-STATUS SWAP . . S" 2A 0 0 ASK" PT-A @ P-SEND . 100 PT-A @ P-STEP .', '0 0 -1 2', 'a message wakes the waiting process and it exits');
  await say('PT-WAIT @ P-WAIT SWAP . . PT-A PT-FD P-WAIT SWAP DROP . P-COUNT .', '2A 1 -1 0', 'wait returns the exit status once and reaps the zombie');
  await say('PT-OBS @ PF-STATUS SWAP . . PT-A PT-FD PF-STATUS SWAP . . PF-COUNT .', '2A 1 2A 1 3', 'observation preserves termination status after wait reaps the process');
  await say('PT-A PT-FD DUP PT-OLD-FD ! PF-CLOSE . PT-WAIT @ PF-CLOSE . PT-OBS @ PF-CLOSE . PF-COUNT .', '-1 -1 -1 0', 'reaping leaves descriptors open until each is closed');

  await say('S" CODE PT-FAULT 00000000 ; PT-FAULT" 1 PROC-SPAWN PT-B PT-SAVE 100 PT-B @ P-STEP .', '2', 'a CPU fault leaves a zombie');
  await say('PT-B PT-FD P-WAIT SWAP . . PT-B PT-FD PF-CLOSE .', '0 2 -1', 'wait distinguishes a fault from a normal exit');
  await say('S" : PT-SPIN BEGIN AGAIN ; PT-SPIN" 1 PROC-SPAWN PT-B PT-SAVE', '');
  await say('PT-B @ PT-A @ = . PT-A @ P-PARENT . 4 PT-A @ P-STEP .', '0 0 -1', 'a reaped PID stays stale after another spawn');
  await say('PT-OLD-FD @ P-KILL . PT-OLD-FD @ PF-STATUS SWAP DROP . PT-B PT-FD PT-OLD-FD @ = .', '0 -1 0', 'a closed descriptor cannot target a new process');
  await say('4 PT-B @ P-STEP . 5 PT-B @ P-LIMIT . 100 PT-B @ P-STEP .', '0 -1 2', 'a runnable process reaches its configured time limit');
  await say('PT-B PT-FD P-WAIT SWAP DROP . PT-B PT-FD PF-CLOSE . P-COUNT .', '3 -1 0', 'wait reports a time limit and reclaims the process');

  await say('S" 0 DROP" 1 PROC-SPAWN PT-A PT-SAVE S" 2B 0 0 ASK" PT-A @ PROC-SPAWN PT-B PT-SAVE', '');
  await say('PT-B @ P-PARENT PT-A @ = . 1 P-WAIT-ANY . . . P-COUNT .', '-1 0 0 0 2', 'wait-any leaves live children alone');
  await say('PT-A PT-FD P-KILL . PT-B @ P-PARENT . PT-A PT-FD P-WAIT SWAP . .', '-1 1 0 4', 'termination adopts an orphan into init and records the killed reason');
  await say('S" BYE" PT-A @ PROC-SPAWN . . PT-A PT-FD PF-CLOSE .', '0 0 -1', 'a stale parent is refused while its descriptor can still be closed');
  await say('100 PT-B @ P-STEP . 1 P-WAIT-ANY ROT PT-B @ = . SWAP . .', '2 -1 2B 1', 'init can wait for an adopted child by PID');
  await say('PT-B PT-FD P-WAIT SWAP DROP . PT-B PT-FD PF-CLOSE . 1 P-WAIT-ANY . . . P-COUNT . PF-COUNT .', '-1 -1 0 0 0 0 0', 'wait-any reaps once and leaves no processes behind');

  await say(': PT-CYCLE ( -- f ) S" BYE" 1 PROC-SPAWN PT-B PT-SAVE PT-B PT-LIVE 0= IF 0 EXIT THEN', '');
  await say('100 PT-B @ P-STEP 2 = PT-B PT-FD P-WAIT NIP 1 = AND PT-B PT-FD PF-CLOSE AND ;', '');
  await say(': PT-CYCLES ( -- ) -1 20 FOR PT-CYCLE AND NEXT . P-COUNT . PF-COUNT . ; PT-CYCLES', '-1 0 0', 'repeated spawn, wait and close recycle processes and descriptors');
  await say('S" : L BEGIN AGAIN ; L" 1 PROC-SPAWN PT-A PT-SAVE 20 PT-A @ P-LIMIT . S" 44 0 0 ASK" 1 PROC-SPAWN PT-B PT-SAVE', '-1');
  await say('P-TURN P-TURN = . PT-A PT-FD PF-STATUS . .', '0 0 0', 'round robin selects both children while a spinner remains live');
  await say(': PT-DRAIN TICKS BEGIN PAUSE TICKS OVER - HZ 5 * U< 0= P-DRIVER @ TASK? 0= OR UNTIL DROP ;', '');
  await say('P-START 0= . PT-DRAIN P-DRIVER @ TASK? . PT-B PT-FD P-WAIT SWAP . . PT-A PT-FD P-WAIT NIP .', '0 0 44 1 3', 'the driver runs a peer to completion, bounds a spinner and releases its task slot');
  await say('PT-B PT-FD PF-CLOSE . PT-A PT-FD PF-CLOSE . P-COUNT . PF-COUNT .', '-1 -1 0 0');
  await say(': PT-FILL PF-SLOTS FOR 1 PF-OBSERVE PF-NEW NEXT S" BYE" 1 PROC-SPAWN . . PF-SLOTS FOR PF-CLOSE DROP NEXT ; PT-FILL P-COUNT . PF-COUNT .', '0 0 0 0', 'descriptor exhaustion rolls back spawn');
  await say('S" BYE" 1 PROC-SPAWN PF-CLOSE . 100 SWAP P-STEP . 1 P-WAIT-ANY . . 0= .', '-1 2 1 0 0', 'closing the last descriptor leaves a child for its parent to reap');
  await say(': PT-ZOMBIES -1 P-SLOTS FOR S" BYE" 1 PROC-SPAWN PF-CLOSE ROT AND SWAP 100 SWAP P-STEP 2 = AND NEXT . ;', '');
  await say(': PT-REAP -1 P-SLOTS FOR 1 P-WAIT-ANY 1 = SWAP DROP SWAP 0= 0= AND AND NEXT . ;', '');
  await say('PT-ZOMBIES P-COUNT . PF-COUNT . S" BYE" 1 PROC-SPAWN . . PT-REAP P-COUNT . PF-COUNT .', '-1 10 0 0 0 -1 0 0', 'unreaped children fill the process table even with all descriptors closed, then init frees every slot');
}
async function test(name, m, onlyLifecycle) {
  const say = async (line, want, what, ms = 60000) => {
    const r = (await m.line(line, ms)).replace(/\r/g, '').replace(/ (ok|\.\.)\n/, '').trim().replace(/ +\n/g, '\n');
    const ok = want === undefined ? !/\?( line \S+)?$|fault/.test(r) : want instanceof RegExp ? want.test(r) : r === want;
    failed |= !ok; if (what || !ok) console.log(ok ? 'ok  ' : 'FAIL', name + ':', what || line, ok ? '' : `-> ${r} (wanted ${want})`); return r; };
  const time = async (what, line, n = 1) => { const [t, hz] = (await say(`TICKS ${line} TICKS SWAP - U. HZ U.`, undefined)).split(/\s+/).slice(-2).map(x => parseInt(x, 16)); console.log('    ', name, what + ':', (t / hz * 1e6 / n).toFixed(2), 'us'); };
  await say('HEX', '');
  await lifecycle(say);
  if (onlyLifecycle) return;
  await time('the mould', 'MOULD DROP');
  await say('MOULD 0= . VARIABLE X 0 X ! : ?? DUP . 3 = IF .INSIDE THEN ; VARIABLE CANARY 5AFE CANARY !', '0');
  await say(': NEW X @ KILL-INSIDE MOULD COPY-INSIDE X ! ; : GO ( a u -- ) X @ TELL-INSIDE 0= IF ." REFUSED " THEN 100 X @ RUN-INSIDE . ;', '');
  await time('a copy of it', 'NEW');

  // the places of others, as ROOMS has them, but where our own words are
  await say(': SUM ( a n -- n ) 0 SWAP 2 RSHIFT FOR 5 LSHIFT OVER @ + 1+ SWAP 4 + SWAP NEXT NIP ; : MARKS 4000000 800000 2 RSHIFT FOR R@ OVER ! 4 + NEXT DROP ; MARKS', '');
  await say('VARIABLE WAS : HOUSES 4000000 800000 SUM 2A00000 300000 SUM XOR ; : OK? WAS @ = ; HOUSES WAS !', '');

  // I1: a small program
  await say('S" : HELLO 5 3 + . ; HELLO" GO', '8 1', 'it computes, prints and waits for more');
  await say('S" FOO" GO', /^FOO \? line 1\n1$/, 'an error is its own');
  await say('S" HELLO BYE" GO', '8 2', 'it goes on after it, and ends');
  await say('S" HELLO" X @ TELL-INSIDE .', '0', 'then it takes no messages');
  await say('NEW S" 1B EMIT 41 EMIT 9B EMIT CR" GO', /^\.A\.\n1$/, 'no control characters come out');
  const dies = async (text, how, what) => { await say('NEW', ''); await say(`S" ${text}" GO`, /3$/); await say('.INSIDE CANARY @ U.', new RegExp(`died: ${how}[^]*5AFE$`), what); };
  await dies('9000000 @', 'read of 9000000 ', 'a read behind its memory'); await dies('1 A0000 !', 'write to A0000 ', 'a write to our words');
  await dies('0 100 !', 'write to 100 ', 'to the core'); await dies('0 -E00 !', 'write to FFFFF200 ', 'to the VM');
  await dies('10B000 @', 'read of 10B000 ', 'a read of the way in and out'); await dies('10AFF0 @', 'read of 10AFF0 ', 'of our stack');
  await dies('0 10B600 !', 'write to 10B600 ', 'a write there'); await dies('9000000 PHYS @', 'read of ', 'the serial line'); await dies('F9200000 PHYS @', 'read of ', 'the USB controller');
  await dies('80000000 @', 'read of 80000000 ', 'the other end'); await dies('2000 @', 'read of 2000 ', 'the boot text is not there any more');
  await say(`NEW S" 1FE000 @ U. 1FD000 @ U. 10A000 1000 - @ U." GO 1FE000 @ 0= .`, '0 0 0 1 0', 'where our page tables are it has zeros of its own');
  await dies(': D RECURSE 1 DROP ; D', 'write to F1FFC ', 'a full return stack'); await dies(': D BEGIN 1 AGAIN ; D', 'write to E0FFC ', 'a full data stack');
  await dies('D65F03C0 C00000 ! 5 BFFFFC ! BFFFFC EXECUTE', 'jump to C00000 ', 'code in its data'); await dies('D65F03C0 E8000 ! 5 E7FFC ! E7FFC EXECUTE', 'jump to E8000 ', 'on its stack');
  await dies('CODE J 91442E80 D61F0000 ; J', 'jump to 10B000 ', 'a jump to our vectors'); await dies('CODE J 91403E80 D61F0000 ; J', 'jump to F000 ', 'to our words'); await dies('CODE J D2C00020 F9400000 ; J', 'read of 1 ', 'above 4 GB');
  await dies('CODE J B9000296 10000000 B9000016 ; J', 'write to 0 ', 'code that writes to the core'); await dies('CODE J 10000000 B9000016 ; J', 'write to 4', 'code that writes to itself');
  for (const [hex, what] of Object.entries({ D5382000: 'mrs ttbr0', D5182000: 'msr ttbr0', D518C000: 'msr vbar', D5381000: 'mrs sctlr', D5034FDF: 'msr daifset', D50346FF: 'msr daifclr', D53B4220: 'mrs daif', D508871F: 'tlbi vmalle1', D508751F: 'ic iallu', D5087620: 'dc ivac', D50B7B20: 'dc cvau', D50B7520: 'ic ivau', D50B7A20: 'dc cvac',
    D4000002: 'hvc', D4000003: 'smc', D69F03E0: 'eret', D4200000: 'brk', '00000000': 'udf', D51BE320: 'msr cntv_ctl', D51BE340: 'msr cntv_cval', D53BE320: 'mrs cntv_ctl', D53B9D00: 'mrs pmccntr', D5130400: 'msr dbgdtr', D538D080: 'mrs tpidr_el1', D5384240: 'mrs currentel', D50B7420: 'dc zva', D5380600: 'mrs id_aa64mmfr' }))
    if (what && !(what === 'mrs pmccntr' && host(name))) await dies(`CODE J ${hex} ; C00000 J`, 'an instruction', what);
  await say('NEW S" CODE J D503207F ; J 7 ." GO', '3', 'wfi does not stop us');
  await say('NEW S" CODE J D2800008 D4000001 ; 5 J" GO X @ KILL-INSIDE NEW S" 0 0 1F ASK . 0 0 20 ASK . 0 0 FFFFFFFF ASK . 3 0 3 ASK . 9000000 4 3 ASK ." GO', /2 1 1 1 1 1 1$|2 -1 -1 -1 -1 -1 1$/, 'requests that nobody answers, and prints from where nothing is');
  // its table: each page is its own, or one of the three that all may read
  await say(': LOWS ( box -- end first ) DUP 408 + @ SWAP 40C + @ ; VARIABLE BADS VARIABLE OWN VARIABLE SHARED', '');
  await say(': KIND ( low high -- ) OVER 0= IF 2DROP EXIT THEN OVER -1000 AND PHYS MOULD - 7FFF000 U< IF DROP FFF AND DUP F47 = SWAP FC7 = OR IF 1 OWN +! ELSE 1 BADS +! THEN EXIT THEN', '');
  await say('OVER FFF AND F87 = OVER 400000 = AND IF 2DROP 1 SHARED +! EXIT THEN OVER FFF AND FC7 = 0= IF 1 BADS +! THEN 2DROP 1 SHARED +! ;', '');
  await say(': SEEN-ALL 0 BADS ! 0 OWN ! 0 SHARED ! X @ LOWS 1000 ORIGIN + -1000 + C RSHIFT 1- 8 * + SWAP C RSHIFT 1+ FOR DUP @ OVER 4 + @ KIND 8 + NEXT DROP BADS @ . SHARED @ . OWN @ X @ 434 + @ = . ; NEW SEEN-ALL', '0 3 -1', 'its table has its own pages, the VM, the core and the way out');
  await table(name, say);
  await registers(name, say);
  await say(': WX X @ LOWS ORIGIN C RSHIFT 8 * + 1- 1+ SWAP C RSHIFT 0 SWAP FOR OVER @ FFF AND F47 = IF OVER 4 + @ 600000 = 0= IF 1+ THEN THEN SWAP 8 + SWAP NEXT NIP . ; WX', '0', 'nothing in it can be written and run');

  // I2: native words, time
  await say(`NEW S" : S 0 SWAP FOR R@ + NEXT ; ' S @ . 10000 S U." GO`, '5 80008000 1', 'it makes machine code, and runs it');
  await say('NEW S" CREATE N 0 , : W N @ 1+ N ! ; : L 200 FOR W NEXT ; L L N @ U. CREATE M 0 , CODE W2 91000400 ; L N @ U." GO', '400 600 1', 'data and code in turn');
  await say('X @ 430 + @ 100 < .', '-1', 'without turning a page for each write');
  await say(': TIMED TICKS 32 X @ RUN-INSIDE . TICKS SWAP - HZ 3E8 / / DUP 32 58 WITHIN 0= IF U. ELSE DROP ." in time" THEN ; NEW S" : L BEGIN AGAIN ; L" X @ TELL-INSIDE DROP TIMED', '0 in time', 'the timer takes the processor from an endless loop');
  await say('1F4 X @ LIMIT-INSIDE 7D0 X @ RUN-INSIDE . .INSIDE', /^3\n?[^]*died: its time is over/, 'and a limit ends it');
  await say('NEW S" CODE L 14000000 ; L" GO', '0', 'also one of a single instruction');
  // floating point registers, ours and its
  await say('CODE V! 4EA03C1F 0EA1D41F 4E040EDF B84046F6 ; CODE V@ B81FCEF6 1E2603F6 ; 77 V! V@ .', '77');
  await say('NEW 1234567 V! S" CODE V@ B81FCEF6 1E2603F6 ; CODE V! 4E040EDF B84046F6 ; V@ U. 99 V! V@ U." GO', '0 99 1', 'its floating point registers are not ours');
  await say('S" V@ U." GO', '99 1', 'and stay as they were');
  // all 32, and fpsr: from memory, to memory
  await say('200 BUFFER V1 200 BUFFER V2 CODE V32@ 8B160280 4C9F2C00 4C9F2C04 4C9F2C08 4C9F2C0C 4C9F2C10 4C9F2C14 4C9F2C18 4C9F2C1C B84046F6 ; : V1-OK 200 FOR R@ 7 * R@ 8 RSHIFT + V1 R@ + 1- C! NEXT ; V1-OK', '');
  await say('CODE V32! B84046E1 8B010281 4CDF2C20 4CDF2C24 4CDF2C28 4CDF2C2C 4CDF2C30 4CDF2C34 4CDF2C38 4CDF2C3C D51B4436 B84046F6 ; CODE FPSR@ B81FCEF6 D53B4436 ;', '');
  await say(': KEPT? ( n -- ) >R V1 9 V32! R> X @ RUN-INSIDE V2 V32@ FPSR@ . . 0 200 FOR V1 R@ + 1- C@ V2 R@ + 1- C@ = 0= IF 1+ THEN NEXT . ;', '');
  await say('NEW S" 200 BUFFER Z CODE V32! B84046E1 8B010281 4CDF2C20 4CDF2C24 4CDF2C28 4CDF2C2C 4CDF2C30 4CDF2C34 4CDF2C38 4CDF2C3C D51B4436 B84046F6 ; Z 1F V32! " X @ TELL-INSIDE DROP 64 KEPT?', '9 1 0', 'all 32 of ours are as before it wrote to its own, and fpsr');
  await say('S" : L BEGIN Z 1F V32! AGAIN ; L" X @ TELL-INSIDE DROP 14 KEPT?', '9 0 0', 'also when the timer ends its turn'); await say('NEW S" 9000000 @" X @ TELL-INSIDE DROP 14 KEPT?', '9 3 0', 'and when it dies');
  await say('NEW S" CODE T D53BD056 ; 1 T U. CODE T D53BD076 ; T U. CODE T 910003F6 ; T PHYS U. CODE T D53BE056 ; T 0= ." GO', '0 0 118000 0 1', 'its stack pointer and thread registers; it can read the clock');

  // I3: ports, buffers, tasks
  await say('100 BUFFER PAD0 : ADD ( x y box -- r ) DROP + ; : LOOK ( a n box -- r ) >R DUP >R PAD0 SWAP R> R> SWAP >R BOX> IF PAD0 R@ TYPE THEN R> ;', '');
  await say(`NEW ' ADD 4 X @ PORT ' LOOK 5 X @ PORT S" 3 4 4 ASK . : P 73 C00000 C! 69 C00001 C! C00000 2 5 ASK . ; P" GO`, 'si7 2 1', 'ports are words of ours');
  await say('VARIABLE V 1234 V ! V C00100 4 X @ >BOX . V 400000 4 X @ >BOX . V BFFFFE 4 X @ >BOX . V 0 4 X @ >BOX . V 10B000 4 X @ >BOX . V FFFFFFFE 4 X @ >BOX . V 1000000 4 X @ >BOX .', '-1 0 0 0 0 0 0', '>BOX writes to its data and nowhere else');
  await say('C00000 0 X @ BOX-AT . C00000 -1 X @ BOX-AT . C00800 801 X @ BOX-AT . FFF000 1000 X @ BOX-AT 0= . FFFFFC 4 X @ BOX-AT 0= . FFFFFE 4 X @ BOX-AT .', '0 0 0 0 0 0', 'BOX-AT knows its end, and gives one page at most');
  await buffers(name, say);
  await say('NEW V C00100 4 X @ >BOX .', '-1');
  await say('S" C00100 @ U. MEMORY U. U." GO', '1234 400000 C00000 1', 'and it finds what we wrote');
  // copies share pages until one writes: then that one has its own
  await say('VARIABLE Y X @ COPY-INSIDE Y ! S" 5678 C00100 ! C00100 @ U." Y @ TELL-INSIDE DROP 100 Y @ RUN-INSIDE . S" C00100 @ U." GO C00100 V 4 Y @ BOX> DROP V @ U. Y @ KILL-INSIDE', '5678 1 1234 1 5678', 'a copy writes into its own page, the other one sees its old data');
  await say('X @ COPY-INSIDE Y ! V 9 OVER ! C00100 4 Y @ >BOX . S" C00100 @ U." GO C00100 V 4 Y @ BOX> DROP V @ U. Y @ KILL-INSIDE', '-1 1234 1 9', 'and so do we when we write into a copy');
  await say('1800000 X @ LARGER-INSIDE X @ KILL-INSIDE X ! S" C00100 @ U. MEMORY U. 17FFFFC DUP @ U. 5 SWAP !" GO', '1234 C00000 0 1', 'a larger copy has the data, and more');
  await say(`NEW S" CREATE BUF 100 ALLOT : EARS BEGIN C00000 100 HEAR ." GO`, /1$/);
  await say('NEW S" : EARS BEGIN C00000 100 HEAR C00000 SWAP TYPE AGAIN ; EARS" GO S" one" GO S" two" GO', '1 one1 two1', 'a program that hears messages itself');
  await say('HERE 101 X @ TELL-INSIDE . HERE -1 X @ TELL-INSIDE . HERE 0 X @ TELL-INSIDE .', '0 0 -1', 'they have to fit');
  await say('NEW S" 400000 100 1 ASK" GO S" x" X @ TELL-INSIDE .', '1 0', 'none goes into its code');
  await say('S" 1 2 + ." MOULD TELL-INSIDE . MOULD KILL-INSIDE MOULD BOX? .', '0 -1', 'the mould takes no messages, and stays');
  await say('NEW S" : L BEGIN C00000 200 3 ASK DROP AGAIN ; L" X @ TELL-INSIDE DROP VARIABLE T2 TICKS T2 ! 14 X @ RUN-INSIDE TICKS T2 @ - HZ 3E8 / / SPACE 46 U< .', /-1$/, 'printing without end is part of its time');
  await say('NEW 100 0 X @ BUDGET-INSIDE S" : L 3 FOR 40 FOR 41 EMIT NEXT CR NEXT ; L" GO S" L L" X @ TELL-INSIDE . 64 X @ RUN-INSIDE . .INSIDE', /-1 [^]*3 [^]*died: it printed too much/, 'it prints no more than it may for one message');
  await say(": SLOW ( x y box -- r ) 2DROP 5 MS ; NEW ' SLOW 4 X @ PORT 0 32 X @ BUDGET-INSIDE S\" : L 100 FOR 0 0 4 ASK DROP NEXT ; 0 0 4 ASK\" GO S\" L\" X @ TELL-INSIDE . 3E8 X @ RUN-INSIDE . .INSIDE", /-1 3 [^]*died: it made us work too long/, 'nor do we work longer for it');
  // reviews: all time counts, a break leaves nothing half done, nothing looks like us
  const LIFE = ': LIFE ( -- ms ) 0 BEGIN TICKS 4 X @ RUN-INSIDE DROP TICKS SWAP - + X @ I-STATE @ 0= 0= OVER HZ 2 * U< 0= OR UNTIL HZ 3E8 / / ; : MEASURE LIFE DUP 60 90 WITHIN 0= IF U. ELSE DROP ." in time" THEN ;';
  await say(LIFE, ''); for (const [text, what] of [['C00000 1000 3 ASK DROP', 'printing'], ['0 0 4 ASK DROP', 'slow ports'], ['0 0 1F ASK DROP', 'requests that nobody answers'], ['', 'an endless loop']])
    await say(`: SLOW ( x y box -- r ) 2DROP 5 MS ; NEW 64 X @ LIMIT-INSIDE ' SLOW 4 X @ PORT S" : L BEGIN ${text} AGAIN ; L" X @ TELL-INSIDE DROP MEASURE X @ I-STATE @ .`, /in time3$/, `a limit of 100 ms holds for ${what}`);
  await say('NEW 64 X @ LIMIT-INSIDE S" CODE E ; PAGE-UP : L [\'] E BEGIN DUP 8 + DUP @ SWAP ! DUP EXECUTE AGAIN ; L" X @ TELL-INSIDE DROP MEASURE X @ I-STATE @ .', /in time3$/, 'and for faults');
  await say('NEW S" CREATE S 5241 , 4F0A0D , 8080C , 90B , S 10 3 ASK ." GO', /^AR\.\.\nO\.{9}0 1$/, 'of all control characters only the end of a line comes out');
  // its own time: that of our TICK is not in it, 7 % of all in the fast emulator, 70 % in the slow one, also without any inside
  const slow = name === 'phone' && process.env.TCG;
  await say(`: ENDLESS S" : L BEGIN AGAIN ; L" X @ TELL-INSIDE DROP ; NEW ENDLESS TICKS ${slow ? 800 : 5000} X @ LIMIT-INSIDE 100000 X @ RUN-INSIDE . TICKS SWAP - HZ 3E8 / / ${slow ? '800 8000' : '5000 6000'} WITHIN .`, '3 -1', 'also times of many seconds are right');
  await say('NEW ENDLESS TICKS 7FFFFFFF X @ RUN-INSIDE . TICKS SWAP - HZ 3E8 / / 5000 U< .'.replace('NEW ENDLESS', 'NEW 32 X @ LIMIT-INSIDE ENDLESS'), '3 -1', 'and the largest number is not a negative one');
  if (m.ctrl) {
    await say(': FILL 0 BEGIN MOULD COPY-INSIDE ?DUP WHILE SWAP 1+ REPEAT ; : EMPTY FOR KILL-INSIDE NEXT ; : LEAK BEGIN MOULD COPY-INSIDE KILL-INSIDE AGAIN ; X @ KILL-INSIDE VARIABLE MOST FILL DUP MOST ! EMPTY', '');
    for (let i = 0; i < 12; i++) { const r = m.line('LEAK', 9000); await sleep(150 + i * 17); m.ctrl(); await r; }
    await say('FILL MOST @ OVER - . EMPTY', /^[01]$/, '12 breaks while copies are made: none is lost, but for one that had no name yet');
    await say(': SWEEP 8 FOR R@ INSIDE# ?DUP IF KILL-INSIDE THEN NEXT ; SWEEP MOULD BOX? . 0 INSIDE# . 9 INSIDE# . 1 INSIDE# MOULD = .', '-1 0 0 -1', 'and that one can be found by its number');
  }
  await say(': SLEEPS ( x y box -- r ) 2DROP 40 FOR PAUSE NEXT ; : W5 ( task -- ) BEGIN DUP TASK? WHILE PAUSE REPEAT DROP ;', '');
  await say(`NEW ' SLEEPS 4 X @ PORT S" : L BEGIN 0 0 4 ASK DROP AGAIN ; L" X @ TELL-INSIDE DROP X @ S" port" START-INSIDE CONSTANT K5 PAUSE X @ KILL-INSIDE K5 W5 X @ BOX? .`, '0', 'KILL-INSIDE while a port of it waits');
  await say(`NEW ' SLEEPS 4 X @ PORT S" : L BEGIN 0 0 4 ASK DROP AGAIN ; L" X @ TELL-INSIDE DROP X @ S" port" START-INSIDE DUP STOP-TASK TASK? . X @ BOX? .`, '0 0', 'STOP-TASK, too');
  await say(`: THROWS ( x y box -- r ) 77 THROW ; NEW ' THROWS 4 X @ PORT S" 0 0 4 ASK 5 ." X @ TELL-INSIDE DROP : TRY 100 X @ ['] RUN-INSIDE CATCH NIP NIP ; TRY . .INSIDE 100 X @ RUN-INSIDE .`, /^77 [^]*died: we were stopped[^]*3$/, 'an error in a port ends the inside: it is half way');
  await say(`NEW S" CR 41 EMIT CR 42 EMIT CR BYE" X @ TELL-INSIDE DROP X @ S" shop" START-INSIDE W5`, /shop\|\nshop\| A\nshop\| B/, 'each line of a task says whose it is');
  // the browser and the prompt beside two that never wait: whoever polls gets many turns, not one for each of theirs
  await say('NEW ENDLESS X @ S" one" START-INSIDE CONSTANT K6 MOULD COPY-INSIDE CONSTANT Y S" : L BEGIN AGAIN ; L" Y TELL-INSIDE DROP Y S" two" START-INSIDE CONSTANT K7', '');
  await say(`: SOON TICKS 400 FOR PAUSE NEXT TICKS SWAP - HZ 3E8 / / ${slow ? 4000 : 400} U< ; SOON . 0 X @ 428 + @ < . 0 Y 428 + @ < .`, '-1 -1 -1', 'a program that waits has 1024 turns soon beside two that loop, and both of them go on');
  await say('X @ KILL-INSIDE Y KILL-INSIDE K6 W5 K7 W5 X @ BOX? Y BOX? OR .', '0');
  if (name === 'virt') await system(name, say);
  // many
  await say('NEW : MANY 200 FOR MOULD COPY-INSIDE DUP 0= IF R@ U. THEN KILL-INSIDE NEXT ; MANY X @ BOX? .', '-1', '512 copies made and given back');
  await say(': FILL 0 BEGIN MOULD COPY-INSIDE ?DUP WHILE SWAP 1+ REPEAT ; FILL DUP . : EMPTY FOR KILL-INSIDE NEXT ; EMPTY MOULD COPY-INSIDE DUP 0= . KILL-INSIDE', /^\d 0$/, 'until there is no more, and then again');
  await say('NEW S" 5EC4E7 D00000 ! D00000 @ U." GO NEW S" D00000 @ U." GO', '5EC4E7 1 0 1', 'nothing of the one before is found');
  await say(`: SHOUT S" : L BEGIN AGAIN ; L" ; MOULD COPY-INSIDE CONSTANT L1 SHOUT L1 TELL-INSIDE . L1 S" loop" START-INSIDE CONSTANT K1 K1 TASK? .`, '-1 -1', 'an endless loop has a task');
  await say('1 2 + .', '3', 'and the prompt answers'); await say('.INSIDE', /loop ready/, 'who there is');
  await say(`: AT-END ( state code box -- r ) DROP ." code " . ." state " . 0 ; MOULD COPY-INSIDE CONSTANT L2 ' AT-END 0 L2 PORT S" 2A 0 0 ASK" L2 TELL-INSIDE . L2 S" short" START-INSIDE`, /code 2A state 2/);
  await say(': WAIT ( task -- ) BEGIN DUP TASK? WHILE PAUSE REPEAT DROP ; DROP L2 BOX? .', /0$/, 'a second one meanwhile, which ends and is gone');
  await say(`MOULD COPY-INSIDE CONSTANT L3 S" 0 @ 9000000 @" L3 TELL-INSIDE DROP L3 S" bad" START-INSIDE DUP 0= . WAIT`, /Inside bad: read of 9000000 /, 'a third dies, and says why');
  await say('K1 TASK? . L1 BOX? .', '-1 -1', 'the first does not mind'); await say('L1 KILL-INSIDE K1 WAIT L1 BOX? .', '0', 'KILL-INSIDE ends it with its task');
  await say(`MOULD COPY-INSIDE CONSTANT L4 SHOUT L4 TELL-INSIDE DROP L4 S" loop" START-INSIDE STOP-TASK L4 BOX? .`, '0', 'and STOP-TASK the task with it');
  await say('NEW S" 8 5 + ." GO CANARY @ U.', 'D 1 5AFE', 'all is as before');
  await say('HOUSES OK? .', '-1', 'and the houses of others, too, the browser\'s with its 8 MB');
  // what it costs
  await say("NEW ' ADD 4 X @ PORT S\" NATIVE-ON : R FOR 1 2 4 ASK DROP NEXT ;\" GO", '1');
  await time('a request and its answer', 'S" 1000 R" X @ TELL-INSIDE DROP 2000 X @ RUN-INSIDE DROP', 4096);
  await say('S" : N 1000 FOR 0 DROP NEXT ; CREATE Z 0 , CODE E ; : TT FOR 1 LATEST @ ! E NEXT ;" GO', undefined);
  await time('a page of code written and run', `S" : C1 100 FOR 0 , E NEXT ; C1" X @ TELL-INSIDE DROP 2000 X @ RUN-INSIDE DROP`, 256);
  await time('a message', ': MSG 100 FOR S"  " X @ TELL-INSIDE DROP 100 X @ RUN-INSIDE DROP NEXT ; MSG', 256);
}
(async () => { const args = process.argv.slice(2), l = args.filter(a => a !== 'lifecycle'), M = { virt, phone };
  if (args.includes('lifecycle')) M.device = device;
  for (const n of l.length ? l : ['virt', 'phone']) { let m; try { m = await M[n](); await test(n, m, args.includes('lifecycle')); } catch (e) { console.log('FAIL', n, e.stack); failed = 1; } finally { endAll(); } }
  process.exit(failed); })();
