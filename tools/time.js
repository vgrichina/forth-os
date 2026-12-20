#!/usr/bin/env node
// time.js [-n NAME]: gives the phone this computer's time and time zone over USB, whatever runs there. -n: see port.js
// A second way for forth/clock.fth, without a net; some ms exact.
const fs = require('fs'), { take, open, frame, sleep } = require('./port.js');
(async () => {
  await take(); const { fd, heard } = open(), hex = n => (n < 0 ? '-' : '') + Math.abs(n).toString(16).toUpperCase(); await sleep(300); heard();
  const at = Math.ceil((Date.now() + 800) / 1000), line = frame(`( tool ) BASE @ HEX ${hex(at)} ${hex(-new Date().getTimezoneOffset())} USB-TIME .DATE BASE !`);
  for (const x of line.slice(0, -1)) { fs.writeSync(fd, x, null, 'latin1'); await sleep(4); } await sleep(50); heard();
  while (Date.now() < at * 1000 - 3) await sleep(1); while (Date.now() < at * 1000);                // the line ends with the second
  fs.writeSync(fd, '\r'); let r = ''; for (let i = 0; i < 300 && !/( ok|\?.*)\r?\n/.test(r); i++) { await sleep(10); r += heard(); }
  r = r.replace(/\r/g, '').trim(); const ok = / ok$/.test(r);
  console.log(ok ? 'the phone says ' + r.replace(/ ok$/, '') : 'the phone did not take it: ' + r); process.exit(ok ? 0 : 1);
})();
