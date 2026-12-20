// send.js [-n NAME] local=/path/on/phone ...: puts files on the phone's disk over USB, whatever runs there.
// USB-TAKE of forth/remote.fth takes them straight from the USB buffer and says # when it is ready, and after every
// 64 bytes, counted from the end. Nothing is sent before that, so no piece of a file is ever taken for a line.
const fs = require('fs'), { take, sum, open, sleep } = require('./port.js');
// for images without it. fat.fth has a BUF of its own: we look behind that. ( tool ): see forth/source.fth
const HELPER = [': USB-BUF LATEST @ >R S" DEVICE" FIND LATEST ! S" BUF" FIND R> LATEST ! 2 SWAP 4 + @ EXECUTE ; USB-BUF CONSTANT USB-IN',
  ': BYTE TICKS BEGIN POLL 1 STAY ! TAKEN @ GOT @ < 0= WHILE TICKS OVER - HZ 3 * U< 0= IF 0 ASKING ! S" nothing came" ERROR THEN REPEAT DROP USB-IN TAKEN @ + C@ 1 TAKEN +! ;',
  ': USB-TAKE >R 1 ASKING ! 35 EMIT 0 SWAP FOR OVER BYTE DUP ROT C! SWAP DUP 5 LSHIFT + + SWAP 1+ SWAP R@ 1- 63 AND 0= IF 35 EMIT THEN NEXT NIP 0 ASKING ! R> = 0= IF S" BAD" ERROR THEN ;'];
(async () => {
  await take(); const { fd, heard, line } = open(); let h = '';
  const until = async (re, ms) => { for (const t = Date.now(); !re.test(h += heard()); await sleep(1)) if (Date.now() - t > ms) return false; return true; };
  const ask = async s => { heard(); h = ''; await line(s); };
  const stop = async why => { console.log('BAD ', why, JSON.stringify(h.slice(-200))); await sleep(3500); /* USB-TAKE gives up by itself */ process.exit(1); };
  await ask('( tool ) S" USB-TAKE" FIND 0= 1+ .'); if (!await until(/\n[01]  ok/, 3000)) await stop('no answer');
  if (/\n0  ok/.test(h)) for (const l of HELPER) { await ask('( tool ) DECIMAL ' + l); if (!await until(/ ok\r?\n/, 3000)) await stop(l); }
  for (const a of process.argv.slice(2)) {
    const [l, p] = a.split('='), d = fs.readFileSync(l);
    await ask(`DECIMAL 16777216 ${d.length} 2DUP ${sum(d)} USB-TAKE S" ${p}" WRITE-FILE ." written"`);
    if (!await until(/\n#/, 3000)) await stop(p);
    for (let i = 0; i < d.length;) { const n = (d.length - i) % 64 || 64; h = ''; fs.writeSync(fd, d, i, n); i += n;
      if (!await until(/^#|\?/, 1500) || !/^#(\r?\n)?( ?written.*\s*)?$/.test(h)) await stop(`${p} at ${i} of ${d.length}`); }
    if (!await until(/written/, 5000)) await stop(p);
    console.log('ok  ', p, d.length);
  }
  process.exit(0);
})();
