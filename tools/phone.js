#!/usr/bin/env node
// Talks to forth-os on the phone over USB; one user at a time.
//   phone.js lock NAME     wait for the phone and reserve it (at most 20 minutes)
//   phone.js unlock NAME
//   phone.js boot NAME image.img           restart into an image, in RAM only
//   phone.js run NAME [-t seconds] file.fth | 'forth text' ...
//       types each line, waits for its "ok", prints everything the phone says;
//       stops at the first error (exit 1) or silence of so many seconds (exit 2)
const fs = require('fs'), path = require('path');
const { execFileSync, spawnSync } = require('child_process');
const { PORT, LOCK, TEST, holder, take, frame } = require('./port.js');
const [cmd, name, ...args] = process.argv.slice(2);
const sleep = ms => new Promise(r => setTimeout(r, ms));
const die = (code, text) => { console.error(text); process.exit(code); };
const touch = () => fs.writeFileSync(LOCK, name + '\n' + Date.now());
const fastboot = (...a) => spawnSync('fastboot', a, { encoding: 'utf8', timeout: 60000 });
const waiting = () => fastboot('devices').stdout.includes('fastboot');

// Programs that hold the port, such as screen in tmux, would eat the answers
const users = () => TEST ? '' : spawnSync('lsof', ['-t', PORT], { encoding: 'utf8' }).stdout.trim();

async function talk(lines, limit) {
  if (users()) die(1, 'another program has the port open (tmux forth-phone?): ' + users());
  const open = () => fs.openSync(PORT, fs.constants.O_RDWR | fs.constants.O_NOCTTY | fs.constants.O_NONBLOCK);
  const held = open(), fd = open();              // a handle given to a child turns blocking
  execFileSync('stty', ['raw', '-echo'], { stdio: [held, 'ignore', 'inherit'], timeout: 5000 });
  const b = Buffer.alloc(4096);
  const read = () => { let s = ''; for (;;) { let n = 0;
    try { n = fs.readSync(fd, b, 0, 4096); } catch (e) { if (e.code !== 'EAGAIN') die(2, 'the phone is gone'); }
    if (!n) return s; s += b.latin1Slice(0, n); } };
  const write = s => { for (let i = 0, t = Date.now(); i < s.length;) {
    try { i += fs.writeSync(fd, s.slice(i, i + 64)); } catch (e) {
      if (e.code !== 'EAGAIN' || Date.now() - t > 5000) die(2, 'the phone takes no input'); } } };
  await sleep(300); process.stdout.write(read());
  for (const line of lines) {
    if (line.length > 250) die(1, 'line too long: ' + line);
    const framed = frame(line), echo = framed.replace(/^\x01/, '').slice(0, -1);
    write(framed);                                  // it runs only if it arrives whole, see port.js
    let got = '', last = Date.now();
    for (;;) {
      const s = read();
      if (s) { got += s; last = Date.now(); process.stdout.write(s); }
      // A page log or a launcher notification can follow the prompt
      // in the same USB read while a benchmark runs in another process.
      const prompt = /(?:^|\n)(?!\[(?:run|input)\] )[^\n]*( ok| \.\.|\? line \w+ ?)\r?\n(?:\[(?:run|input)\] |C:>[\w./-]+\.fth\r?\n)/.exec(got);
      // A running game can keep the port busy forever after a Forth error.
      if (prompt && prompt[1].startsWith('?')) die(1, '\nstopped after: ' + line);
      if (prompt || /( ok| \.\.)\r?\n$/.test(got)) break;
      // A slow predicate can leave the echoed command (e.g. ONLINE? .)
      // as the last line for seconds. Only a reply can report an error.
      if (Date.now() - last > 400 && /\?( .*)?\r?\n$/.test(got) &&
          !got.endsWith(echo + '\r\n') && !got.endsWith(echo + '\n'))
        die(1, '\nstopped after: ' + line);
      if (Date.now() - last > limit * 1000) die(2, `\nno answer for ${limit} s after: ` + line);
      if (!s) await sleep(2);
    }
  }
  fs.closeSync(fd);
}

(async () => {
  if (cmd === 'lock') {
    // First come, first served: a ticket file each, kept alive while its owner waits and
    // for a minute after. Who is named in build/phone.next goes before all.
    const dir = LOCK + '.queue', mine = path.join(dir, name), next = path.join(dir, '../phone.next');
    fs.mkdirSync(dir, { recursive: true });
    const first = () => { const now = Date.now();
      const all = fs.readdirSync(dir).flatMap(n => { const f = path.join(dir, n);
        try { if (now - fs.statSync(f).mtimeMs < 60e3) return [[+fs.readFileSync(f, 'utf8'), n]]; fs.unlinkSync(f); } catch {} return []; });
      let vip = ''; try { vip = fs.readFileSync(next, 'utf8').trim(); } catch {}
      return all.some(a => a[1] === vip) ? vip : all.sort((a, b) => a[0] - b[0])[0]?.[1]; };
    first();                                             // throws away old tickets, also an old one of ours
    if (!fs.existsSync(mine)) fs.writeFileSync(mine, String(Date.now()));
    for (let i = 0; holder() !== name && (holder() || first() !== name); i++) {
      if (i > 110) die(1, `still used by ${holder()}; next is ${first()}; ask again within a minute to keep your place`);
      fs.utimesSync(mine, new Date(), new Date()); await sleep(1000);
    }
    touch(); fs.rmSync(mine, { force: true }); return;
  }
  if (!name || holder() !== name) die(1, `reserve it first: phone.js lock ${name || 'NAME'} (now: ${holder() || 'free'})`);
  if (cmd === 'unlock') return fs.unlinkSync(LOCK);
  touch(); await take(name);
  if (cmd === 'run') {
    let limit = 10; if (args[0] === '-t') { limit = +args[1]; args.splice(0, 2); }
    const lines = args.flatMap(a => fs.existsSync(a) ? fs.readFileSync(a, 'latin1').split(/\r?\n/).filter(l => l.trim()) : [a]);
    return talk(lines, limit);
  }
  if (cmd === 'boot') {
    if (!waiting() && fs.existsSync(PORT)) {
      if (users()) die(1, 'another program has the port open: ' + users());
      const fd = fs.openSync(PORT, fs.constants.O_RDWR | fs.constants.O_NOCTTY | fs.constants.O_NONBLOCK);
      fs.writeSync(fd, '\x03'); await sleep(300); fs.writeSync(fd, '\rBYE\r'); await sleep(300); try { fs.closeSync(fd); } catch {}
    }
    for (let i = 0; !waiting(); i++) { if (i > 60) die(2, 'no bootloader: hold volume down + power'); await sleep(1000); }
    const r = fastboot('boot', args[0]);                 // into RAM; never flash or erase
    if (r.status) die(2, 'it did not boot: ' + r.stderr.replace(/\(.*?\)/g, ''));
    for (let i = 0; !fs.existsSync(PORT); i++) { if (i > 60) die(2, 'it does not show up on USB'); await sleep(500); }
    return sleep(1500);
  }
  die(1, 'lock, unlock, boot or run');
})();
