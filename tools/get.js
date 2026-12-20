#!/usr/bin/env node
// get.js /path/on/phone=local ...: fetches files from the phone's disk over USB, the way back from
// send.js, whatever runs there. Reads only. The phone says the size and sum of all bytes, then the bytes as hex.
const fs = require('fs');
const sleep = ms => new Promise(r => setTimeout(r, ms));
// ( tool ) keeps the line out of what CHANGES shows. The file goes to 16 MB, away from a running program
const HELPER = [': GIVE-HEX DUP 9 > 7 AND + 48 + SERIAL ;', ': GIVE-SUM 2DUP 0 SWAP FOR OVER C@ + SWAP 1+ SWAP NEXT NIP ;',
  ': GIVE-FILE BUF> @ >R 16777216 BUF> ! RESOLVE [\'] FETCH CATCH R> BUF> ! THROW ;',
  ': GIVE-ALL GIVE-FILE CR ." size " DUP . GIVE-SUM ." sum " . CR FOR COUNT DUP 16 / 15 AND GIVE-HEX 15 AND GIVE-HEX NEXT DROP ."  end" ;'];
// say sends text, heard gives all that came since
async function get(path, say, heard) {
  const until = async (re, ms) => { for (let t = Date.now(), n = 0; ;) { const h = heard(), m = h.match(re); if (m) return m;
    if (h.length !== n) { n = h.length; t = Date.now(); }        // as long as something comes
    if (Date.now() - t > ms) throw Error(`${path}: no answer, ${JSON.stringify(h.slice(-200))}`); await sleep(1); } };
  for (const l of HELPER) { await say(`( tool ) DECIMAL ${l}\r`); await until(/(ok|\?.*)\r\n$/, 3000); }
  await say(`( tool ) DECIMAL S" ${path}" GIVE-ALL\r`);
  const [, size, sum, hex] = await until(/size (\d+) sum (\d+) \r\n([0-9A-F]*) end|\?( line \w+ ?)?\r\n$/, 5000);
  if (!size) throw Error(path + ': the phone has no such file');
  const b = Buffer.from(hex, 'hex');
  if (b.length !== +size || b.reduce((a, x) => a + x, 0) !== +sum) throw Error(path + ': damaged on the way');
  return b;
}
exports.get = get;
if (require.main === module) (async () => {
  const c = fs.constants, open = () => fs.openSync('/dev/cu.usbmodemFORTH1', c.O_RDWR | c.O_NOCTTY | c.O_NONBLOCK);
  const held = open(), fd = open(), b = Buffer.alloc(1 << 17); let h = '';          // as in pull.js
  require('child_process').execFileSync('stty', ['raw', '-echo'], { stdio: [held, 'ignore', 'inherit'], timeout: 5000 });
  const heard = () => { for (;;) { try { const n = fs.readSync(fd, b); if (!n) return h; h += b.toString('latin1', 0, n); } catch { return h; } } };
  const say = async s => { heard(); h = ''; for (const x of s) { fs.writeSync(fd, x); await sleep(4); } };
  for (const a of process.argv.slice(2)) {
    const [path, local] = a.split('='), d = await get(path, say, heard);
    fs.writeFileSync(local || path.replace(/.*\//, ''), d); console.log('ok  ', path, d.length);
  }
  process.exit(0);
})().catch(e => { console.log('BAD ', e.message); process.exit(1); });
