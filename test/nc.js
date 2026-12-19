#!/usr/bin/env node
// Drive the commander with QEMU key events and check the text on screen.
// Run ./build.sh first. Each group is its own QEMU, all run at once.
// nc.js keys...  types those keys instead and prints the screen; wait5 waits 5 s.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const disk = process.env.DISK || 'fat:disk';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CP = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼';
const HI = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';

const typed = s => [...s].map(c => ({ ' ': 'spc', '.': 'dot', '/': 'slash', '+': 'shift-equal' })[c] || c).join(' ');
let failed = 0;

async function session(id, body) {
  const sock = `build/test-${id}.sock`, shot = `build/test-${id}.bin`;
  const q = spawn('qemu-system-i386', ['-display', 'none', '-no-reboot',
    '-serial', 'null', '-serial', `unix:${sock},server=on,wait=off`, '-monitor', 'stdio',
    '-kernel', 'build/bootvm', '-initrd', 'build/forth.img',
    '-drive', `file=${disk},format=raw,snapshot=on`], { stdio: ['pipe', 'ignore', 'inherit'] });
  const bridge = spawn('node', ['tools/claude.js', sock],
    { stdio: 'inherit', env: { FORTH_CLAUDE: __dirname + '/fake-claude.js', ...process.env } });
  const mon = async (cmd, ms) => { q.stdin.write(cmd + '\n'); await sleep(ms); };
  async function screen() {
    fs.rmSync(shot, { force: true });
    q.stdin.write(`pmemsave 0xb8000 4000 ${shot}\n`);
    for (let i = 0; i < 50; i++) {
      await sleep(20);
      if (fs.existsSync(shot) && fs.statSync(shot).size === 4000) break;
    }
    const b = fs.readFileSync(shot);
    let s = '';
    for (let i = 0; i < 2000; i++) {
      const c = b[i * 2];
      s += (c < 32 ? CP[c] : c < 127 ? String.fromCharCode(c) : c > 127 ? HI[c - 128] : ' ') + (i % 80 === 79 ? '\n' : '');
    }
    return s;
  }
  // Type keys, then wait up to 8 s for every wanted text to be on screen
  async function step(keys, ...want) {
    for (const k of keys.split(' ').filter(Boolean)) {
      const wait = k.match(/^wait(\d+)$/);
      await (wait ? sleep(wait[1] * 1000) : mon('sendkey ' + k + ' 30', 70));
    }
    await sleep(250);
    let s, missing;
    for (const end = Date.now() + 8000; ;) {
      s = await screen();
      missing = want.filter(w => !s.includes(w));
      if (!missing.length || Date.now() > end) break;
      await sleep(100);
    }
    if (missing.length || !want.length) console.log(s);
    if (want.length) console.log(missing.length ? 'FAIL' : 'ok  ', id, keys || '(boot)', missing.length ? missing : '');
    failed |= missing.length > 0;
  }
  try { await step('', '10Quit', 'SUB-DIR'); await body(step); }
  finally { q.kill(); bridge.kill(); fs.rmSync(shot, { force: true }); }
}

const groups = {
  async browse(step) {
    await step('', '╔', ' C:\\ ', 'docs', 'rom', 'sys', 'hello.fth', 'C:\\>');
    await step('ret', 'A long file ', 'UP--DIR', ' C:\\docs ');
    await step('down f3', 'VFAT long name entries');
    await step('esc up ret down down ret', ' C:\\rom ', 'boot.fth', 'console.fth', 'fat.fth', 'core.fth');
    await step('down f3', 'the rest of the language');
    await step('esc tab end ret', 'forth-os commander');
  },
  async run(step) {
    await step('down down down down ret', 'C:\\>hello.fth', 'Hello from a file!', 'Press any key');
    await step('spc ' + typed('2 3 + .') + ' ret', 'Hello from a file!', '5 ', 'Press any key');
    await step('spc ' + typed('foo') + ' ret', 'foo ?', 'Press any key');
    await step('spc ctrl-o ' + typed('see spaces') + ' ret', '0 MAX >R R@ 0BRANCH >7 SPACE R> 1- >R BRANCH >-8 R> DROP EXIT');
    await step(typed('include /rom/no') + ' ret', 'no ?');
    await step('ctrl-o', '10Quit');
  },
  async games(step) {
    await step('down ret down ret', '▓▓▓▓▓▓▓▓▓▓');
    await step('esc', 'GAME OVER', 'Press any key');
    await step('spc ctrl-o ' + typed('7 .') + ' ret', 'GAME OVER', '7  ok');
    await step(typed('include ../hello.fth') + ' ret', 'Hello from a file!');
    await step(typed('3 stars') + ' ret', '***');
    await step('ctrl-o', ' C:\\games ');
  },
  async claude(step) {
    await step('f10 ' + typed('claude hi there') + ' ret', 'You said: hi there (first)', 'Try DOIT', ' ok');
    await step(typed('doit') + ' ret', '6  ok');
    await step(typed('claude slow') + ' ret', 'You said: slow (again)');
    await step('esc', 'Stopped');
    await step(typed('claude bye') + ' ret', 'You said: bye (again)');
  },
};
(async () => {
  const keys = process.argv.slice(2).join(' ');
  if (keys) await session('keys', step => step(keys));
  else await Promise.all(Object.entries(groups).map(([id, body]) => session(id, body)));
  process.exit(failed);
})();
