#!/usr/bin/env node
// get.js [-n NAME] /path/on/phone=local ...: fetches files from the phone's disk over USB, the way back from
// send.js, whatever runs there. Reads only. The phone says the size and sum of all bytes, then the bytes as hex.
const fs = require('fs'), { take, open, sleep } = require('./port.js');
// ( tool ) keeps the line out of what CHANGES shows. The file goes to 16 MB, away from a running program
const HELPER = [': GIVE-HEX DUP 9 > 7 AND + 48 + SERIAL ;', ': GIVE-SUM 2DUP 0 SWAP FOR OVER C@ + SWAP 1+ SWAP NEXT NIP ;',
  ': GIVE-FILE BUF> @ >R 16777216 BUF> ! RESOLVE [\'] FETCH CATCH R> BUF> ! THROW ;',
  ': GIVE-ALL GIVE-FILE CR ." size " DUP . GIVE-SUM ." sum " . CR FOR COUNT DUP 16 / 15 AND GIVE-HEX 15 AND GIVE-HEX NEXT DROP ."  end" ;'];
// line sends one, heard gives what came since the last time. Only the end of that is looked at, for each piece
async function get(path, line, heard) {
  const ask = async (s, done, ms) => { heard(); await line(s); let all = [], end = '';
    for (let t = Date.now(); !done.test(end);) { const h = heard(); if (h) { all.push(h); end = (end + h).slice(-99); t = Date.now(); continue; }
      if (Date.now() - t > ms) throw Error(`${path}: no answer, ${JSON.stringify(end)}`); await sleep(1); }
    return all.join(''); };
  for (const l of HELPER) await ask('( tool ) DECIMAL ' + l, /(ok|\?.*)\r\n$/, 3000);
  const h = await ask(`( tool ) DECIMAL S" ${path}" GIVE-ALL`, / end +ok\r\n$|\?( line \w+ ?)?\r\n$/, 5000);
  const [, size, sum, hex] = h.match(/size (\d+) sum (\d+) \r\n([0-9A-F]*) end/) || [];
  if (!size) throw Error(path + ': the phone has no such file');
  const b = Buffer.from(hex, 'hex');
  if (b.length !== +size || b.reduce((a, x) => a + x, 0) !== +sum) throw Error(path + ': damaged on the way');
  return b;
}
exports.get = get;
if (require.main === module) (async () => {
  await take(); const { line, heard } = open();
  for (const a of process.argv.slice(2)) {
    const [path, local] = a.split('='), t = Date.now(), d = await get(path, line, heard);
    fs.writeFileSync(local || path.replace(/.*\//, ''), d); console.log('ok  ', path, d.length, (Date.now() - t) / 1000 + ' s');
  }
  process.exit(0);
})().catch(e => { console.log('BAD ', e.message); process.exit(1); });
