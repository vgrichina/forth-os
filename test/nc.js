#!/usr/bin/env node
// Drive the commander with QEMU key events and check the text on screen.
// nc.js keys...  types those keys instead and prints the screen.
const { execFileSync, spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
execFileSync('./build.sh', { stdio: 'inherit' });
const disk = process.env.DISK || 'fat:disk';
const q = spawn('qemu-system-i386', ['-display', 'none', '-no-reboot',
  '-serial', 'null', '-monitor', 'stdio',
  '-kernel', 'build/bootvm', '-initrd', 'build/forth.img',
  '-drive', `file=${disk},format=raw,snapshot=on`], { stdio: ['pipe', 'ignore', 'inherit'] });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const mon = async (cmd, ms = 120) => { q.stdin.write(cmd + '\n'); await sleep(ms); };
const CP = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼';
const HI = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';
async function screen() {
  fs.rmSync('build/screen.bin', { force: true });
  await mon('pmemsave 0xb8000 4000 build/screen.bin', 200);
  const b = fs.readFileSync('build/screen.bin');
  let s = '';
  for (let i = 0; i < 2000; i++) {
    const c = b[i * 2];
    s += (c < 32 ? CP[c] : c < 127 ? String.fromCharCode(c) : c > 127 ? HI[c - 128] : ' ') + (i % 80 === 79 ? '\n' : '');
  }
  return s;
}
let failed = 0;
async function step(keys, ...want) {
  for (const k of keys.split(' ').filter(Boolean)) {
    const m = k.match(/^wait(\d+)$/);
    m ? await sleep(+m[1]) : await mon('sendkey ' + k);
  }
  await sleep(400);
  const s = await screen();
  const missing = want.filter(w => !s.includes(w));
  if (missing.length || !want.length) console.log(s);
  if (want.length) console.log(missing.length ? 'FAIL' : 'ok  ', keys || '(boot)', missing);
  failed |= missing.length > 0;
}
(async () => {
  await sleep(3000);
  if (process.argv[2] !== undefined) await step(process.argv.slice(2).join(' '));
  else {
    await step('', '╔', ' C:\\ ', 'docs', 'games', 'hello.fth', 'SUB-DIR', '10Quit', 'C:\\>');
    await step('ret', 'A long file ', 'UP--DIR', ' C:\\docs ');
    await step('down f3', 'VFAT long name entries');
    await step('esc up ret down down ret', 'Hello from a file!', 'Press any key');
    await step('spc 2 spc 3 spc shift-equal spc dot ret', '5 ', 'Press any key');
    await step('spc f o o ret', 'foo ?', 'Press any key');
    await step('spc tab end ret', 'forth-os commander');
    await step('esc home down ret down ret esc', 'GAME OVER');
    await step('spc tab f10 7 spc dot ret', '7  ok');
  }
  await mon('quit');
  process.exit(failed);
})();
