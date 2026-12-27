#!/usr/bin/env node
// node test/usb.js [bin rd]: the tools that use the phone's USB line, on the emulated phone, as they are: each one alone, then at
// once, then past the lock, and a damaged file. After: phone/build.sh fake. script(1) makes the Mac's end of the line.
require('./ends');
const { spawn } = require('child_process'), fs = require('fs');
const { phone, computer, until, sleep } = require('./phone.js');
const [bin = 'build/nc-fake.bin', rd = 'build/nc-fake.rd'] = process.argv.slice(2);
let failed = 0;
const check = (ok, what, got) => { console.log(ok ? 'ok  ' : 'FAIL', 'usb', what); if (!ok) { failed = 1; if (got !== undefined) console.log(JSON.stringify(got)); } };
// A line: what programs write to the end called name goes to the phone, and the other way
async function wire(c) {
  const s = spawn('sh', ['-c', "cat | script -q /dev/null sh -c 'tty; stty raw -echo; exec sleep 600'"], { stdio: ['pipe', 'pipe', 'inherit'], detached: true }); // script wants no socket
  let name = '', out = Promise.resolve(), n = c.heard().length;
  s.stdout.on('data', d => { if (!name) name = (d.toString().match(/\/dev\/ttys\d+/) || [''])[0];
    else out = out.then(() => c.feed(d)).catch(() => {}); });
  await until(() => name); if (!name) { process.kill(-s.pid); throw Error('script(1) gives no line'); } await sleep(300);
  const t = setInterval(() => { const h = c.heard(); if (h.length > n) { s.stdin.write(h.slice(n), 'latin1'); n = h.length; } }, 1);
  return { name, stop: () => { clearInterval(t); process.kill(-s.pid); for (const e of ['lock', 'name', 'name.queue']) fs.rmSync(`/tmp/forth-os-${name.slice(5)}.${e}`, { force: true, recursive: true }); } };
}
async function part(n) {                    // phone.js gives an emulator 90 seconds
  const p = phone('usb-tools' + n, bin, rd), c = computer(p); let w, w2;
  const dir = fs.mkdtempSync('build/usb-'), file = n => `${dir}/${n}`;
  try {
    for (let i = 0; i < 5 && !await c.running(); i++); await c.event(0x101); await c.event(0x201);
    await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(6000); w = await wire(c);
    const run = (port, name, ...a) => new Promise(r => { const t = Date.now(), q = spawn('node', a, { env: { ...process.env, PHONE_PORT: port, PHONE: name } }); let s = '';
      q.stdout.on('data', d => s += d); q.stderr.on('data', d => s += d); q.on('close', code => r({ code, s, ms: Date.now() - t })); });
    const tool = (t, ...a) => run(w.name, '', `tools/${t}.js`, ...a);
    const say = async s => { const n = c.heard().length; await c.send(Buffer.from(s, 'latin1')); await until(() => /(ok|\?( line \w+ ?)?)\r\n$/.test(c.heard().slice(n)), 5000); return c.heard().slice(n).replace(/\r/g, ''); };
    // a file full of lines that would do harm, each alone in a piece of 64
    const bad = Buffer.from('1 HARM +!\r'.padEnd(64).repeat(60)), mod = fs.readFileSync('disk/demo.mod');
    fs.writeFileSync(file('bad'), bad); await say('VARIABLE HARM 0 HARM !\r'); let r, all;
    const harm = async () => +((await say('DECIMAL HARM @ .\r')).match(/\n(-?\d+) /) || [])[1];
    if (n === 1) {
    r = await tool('send', 'disk/demo.mod=/a.mod', file('bad') + '=/bad.txt'); check(!r.code && /ok.*a\.mod[^]*ok.*bad/.test(r.s), 'send.js', r);
    r = await tool('get', '/a.mod=' + file('a')); check(!r.code && mod.equals(fs.readFileSync(file('a'))), 'get.js has it back', r);
    r = await tool('look'); check(/10Quit/.test(r.s), 'look.js', r);

    // with the lock
    all = await Promise.all([tool('send', 'disk/demo.mod=/b.mod'), tool('send', file('bad') + '=/c.txt'), tool('look'), tool('get', '/a.mod=' + file('b'))]);
    check(all.every(r => !r.code) && /10Quit/.test(all[2].s), 'two send.js, look.js and get.js at once wait for each other', all);
    r = await tool('get', '/b.mod=' + file('b'), '/c.txt=' + file('c')); check(mod.equals(fs.readFileSync(file('b'))) && bad.equals(fs.readFileSync(file('c'))) && await harm() === 0, 'and both files are whole', r);
    r = await run(w.name, '', 'tools/phone.js', 'lock', 'ANN'); all = await Promise.all([tool('look'), run(w.name, 'ANN', 'tools/look.js'), run(w.name, '', 'tools/look.js', '-n', 'ANN'),
      run(w.name, '', 'tools/phone.js', 'run', 'ANN', '6 7 * .')]);
    check(all[0].code === 1 && /used by ANN/.test(all[0].s), 'reserved: others hear by whom', all[0]); check(/10Quit/.test(all[1].s) && /10Quit/.test(all[2].s), 'her own look.js passes', all);
    check(!all[3].code && /\n42  ok/.test(all[3].s), 'and phone.js run', all[3]);
    await run(w.name, '', 'tools/phone.js', 'unlock', 'ANN');
    // Return prompt and asynchronous output together in a single write.
    let sent = '', replies = '';
    w2 = await wire({
      heard: () => replies,
      feed(data) {
        sent += data.toString('latin1');
        for (const c of data) if (c === 13) {
          if (sent.includes('READY?') && !sent.includes('FIRST')) {
            replies += sent.slice(1, -1) + '\r\n';
            setTimeout(() => { replies += '-1  ok\r\n'; }, 650);
          } else if (sent.includes('BROKEN')) replies += '\r\nunknown browser word ? line 1 \r\n[run] slice=3\r\n';
          else if (sent.includes('FOURTH')) replies += '\r\n ..\r\n[run] slice=2\r\n';
          else if (sent.includes('THIRD')) replies += '\r\n ok\r\nC:>paint.fth\r\n';
          else if (sent.includes('SECOND')) replies += '\r\n-7FFFFA50 1 1 -7FFFFEA0  ok\r\n[input] tap\r\n';
          else replies += '\r\n ok\r\n[run] slice=1\r\n';
        }
      },
    });
    await run(w2.name, '', 'tools/phone.js', 'lock', 'ANN');
    r = await run(w2.name, '', 'tools/phone.js', 'run', 'ANN', '-t', '3', 'READY? .');
    check(!r.code && r.s.includes('-1  ok'), 'a slow predicate echo is not an error response', r);
    r = await run(w2.name, '', 'tools/phone.js', 'run', 'ANN', '-t', '2', 'FIRST', 'SECOND', 'THIRD');
    check(!r.code && /FIRST.*SECOND.*THIRD/s.test(sent) && /-7FFFFEA0  ok/.test(r.s) && r.s.includes('C:>paint.fth'),
      'page and launcher logs can follow empty prompts and same-line results', r);
    r = await run(w2.name, '', 'tools/phone.js', 'run', 'ANN', '-t', '2', 'FOURTH', 'BROKEN', 'NEVER');
    check(r.code === 1 && /stopped after: BROKEN/.test(r.s) && !sent.includes('NEVER'),
      'game logs after a continuation or an error preserve the REPL result', r);
    await run(w2.name, '', 'tools/phone.js', 'unlock', 'ANN');
    }
    if (n === 2) {
    const q = spawn('node', ['-e', "require('./tools/port.js').take().then(() => console.log('has it')); setInterval(() => 0, 9)"], { env: { ...process.env, PHONE_PORT: w.name } });
    await Promise.race([new Promise(r => q.stdout.once('data', r)), sleep(9000)]); const waits = tool('look'); await sleep(1500); q.kill('SIGKILL'); r = await waits;
    check(!r.code && /10Quit/.test(r.s), 'a killed program leaves no lock', r);

    }
    if (n === 3 && !/\n0 /.test(await say('S" USB-TAKE" FIND 0= 1+ .\r'))) {
      // past it: a second line to the same phone, with a lock of its own
      w2 = await wire(c); let seen = 0;
      for (let i = 0; i < 4; i++) { all = [run(w.name, '', 'tools/send.js', file('bad') + '=/d.txt'), sleep(400 + i * 250).then(() => run(w2.name, '', 'tools/send.js', file('bad') + '=/e.txt'))];
        all = await Promise.all(all); seen += all.filter(r => r.code).length; await sleep(2500); }
      check(await harm() === 0 && seen > 0, `two send.js without the lock: ${seen} of 8 fail, and nothing of a file runs`, all);
      w2.stop(); w2 = 0;
      // by hand: damaged lines, a sender that stops, bytes too many
      const { frame, sum } = require('../tools/port.js'), l = frame('1 HARM +!');
      check(/ ok/.test(await say(l)) && await harm() === 1, 'a whole line runs');
      check(/BAD/.test(await say(l.replace('1 H', '2 H') + '5 HARM +!\r')) && await harm() === 1, 'a damaged one does not, nor what follows');
      check(/ ok/.test(await say('garbage' + l)) && await harm() === 2, 'what was there before it is dropped');
      const take = (n, sum) => frame(`16777216 ${n} ${sum} USB-TAKE`), b = bad.subarray(0, 128);
      const start = async (n, s) => { await c.send(Buffer.from(take(n, s), 'latin1')); await sleep(200); };
      await start(128, sum(b)); check(/ ok/.test(await say(b.toString('latin1'))) && await harm() === 2, 'a whole file');
      await start(128, sum(b)); check(/BAD/.test(await say(b.subarray(0, 64).toString('latin1'))) && await harm() === 2, 'a sender that stops');
      const DOG = 0xF9017004, slow = Buffer.alloc(1024, 65); let pets = 0; await start(1024, sum(slow));
      for (let i = 0; i < 1024; i += 64) { await sleep(60); p.put(DOG, 0); await c.send(slow.subarray(i, i + 64)); await sleep(60); pets += p.get(DOG) === 1; }
      check(pets === 16, `a slow file keeps the watchdog quiet: ${pets} of 16 pieces`); await sleep(300);
      await start(128, sum(b)); check(/BAD/.test(await say('x' + b.toString('latin1') + '1 HARM +!\r')) && await harm() === 2, 'bytes of somebody else in it');
    }
    if (n === 2) {
    fs.writeFileSync(file('big'), require('crypto').randomBytes(640000)); r = await tool('send', file('big') + '=/big'); const t = r.ms;
    r = await tool('get', '/big=' + file('big2')); check(!r.code && fs.readFileSync(file('big')).equals(fs.readFileSync(file('big2'))), `640 KB: there in ${t} ms, back in ${r.ms} ms`, r.s); }
  } catch (e) { console.log(e.stack); failed = 1; } finally { for (const x of [w, w2]) if (x) x.stop();
    c.stop(); await sleep(50); p.stop(); fs.rmSync(dir, { recursive: true }); }
}
module.exports = { wire };
if (require.main === module) (async () => { for (const n of process.env.PART ? [+process.env.PART] : [1, 2, 3]) await part(n); process.exit(failed); })();
