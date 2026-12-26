#!/usr/bin/env node
// Read the Nexus 5X display buffer from the live Forth prompt.
// node tools/panel.js -n WEB > build/panel.ppm
const { take, open, sleep } = require('./port.js');
(async () => {
  const release = await take();
  try {
    const { heard, line } = open();
    async function send(s) {
      heard();
      await line(s);
      let out = '';
      for (const end = Date.now()+30000; Date.now()<end;) {
        out += heard();
        if (/ ok\r?\n/.test(out)) return out;
        if (/CPU fault|\? line /.test(out)) throw Error('phone command failed');
        await sleep(1);
      }
      throw Error('phone did not reply');
    }
    // Six pixels per sample. BGR -> RGB, 6 bits/channel in printable ASCII.
    const src = 'HEX : PANEL6 FB @ 140 FOR CR DUP B4 FOR 3 FOR DUP R@ 1- + C@ 2 RSHIFT 30 + EMIT NEXT 12 + NEXT DROP STRIDE @ 6 * + NEXT DROP CR ;';
    await send(src);
    const data = (await send('HEX PANEL6')).split(/\r?\n/).filter(s=>/^[0-o]{540}$/.test(s));
    if(data.length!==320)throw Error('incomplete display read, got '+data.length+' rows');
    const rgb=Buffer.from(data.join(''),'ascii');
    for(let i=0;i<rgb.length;i++)rgb[i]=Math.round((rgb[i]-48)*255/63);
    process.stdout.write('P6\n180 320\n255\n');
    process.stdout.write(rgb);
  } finally { release(); }
})().catch(e=>{console.error(e.message);process.exitCode=1;});
