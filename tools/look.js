// look.js [-n NAME] [n]: the phone's text screen, n times, over the live prompt
const { take, open, sleep } = require('./port.js');
const m = { 0xb3: '│', 0xdb: '█', 0xfa: '·', 0xdc: '▄', 0xdf: '▀', 0xc4: '─', 0xf8: '°', 0xcd: '═', 0xba: '║', 0xc9: '╔', 0xbb: '╗', 0xc8: '╚', 0xbc: '╝' };
(async () => {
  await take(); const { heard, line } = open(); let h;
  const END = /\\ [A-P]{4}\r\n([^]*) ok\r\n$/;                // the line with its sum comes back, then what it printed
  const send = async s => { heard(); h = ''; await line(s); for (const t = Date.now(); !END.test(h) && Date.now() - t < 3000; await sleep(1)) h += heard(); };
  await send('( tool ) DECIMAL : ROWS. 25 FOR 13 EMIT 10 EMIT 80 FOR 25 R> R@ SWAP >R - 160 * 80 R@ - 2* + VGA + C@ 32 MAX EMIT NEXT NEXT ;');
  for (let i = 0; i < (+process.argv[2] || 1); i++) { await send('ROWS.');
    console.log((h.match(END) || [, h])[1].split('\r\n').slice(1, 26).map(l => [...l].map(x => m[x.charCodeAt(0)] || (x < '\x7f' ? x : '?')).join('').trimEnd()).join('\n')); }
  process.exit(0);
})();
