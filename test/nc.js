#!/usr/bin/env node
// Drive the commander with QEMU key events and check the text on screen.
// Run ./build.sh first. Each group is its own QEMU, all run at once.
// nc.js keys...  types those keys instead and prints the screen; wait5 waits 5 s.
require('./ends');
const { execFileSync, spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const disk = process.env.DISK || 'fat:disk';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const CP = ' ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼';
const HI = 'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒáíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■ ';

const typed = s => [...s].map(c => ({ ' ': 'spc', '.': 'dot', '/': 'slash', '+': 'shift-equal', '-': 'minus' })[c] || c).join(' ');
let failed = 0;

async function session(id, body, drive = `file=${disk},format=raw,snapshot=on`, recover) {
  const sock = `build/test-${id}.sock`, shot = `build/test-${id}.bin`;
  const q = spawn('qemu-system-i386', ['-display', 'none', '-no-reboot',
    '-serial', 'null', '-serial', `unix:${sock},server=on,wait=off`, '-monitor', 'stdio',
    '-kernel', 'build/bootvm', '-initrd', 'build/forth.img',
    '-drive', drive], { stdio: ['pipe', 'ignore', 'inherit'] });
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
  // Type keys, then wait up to 8 s (booting: 30) for every wanted text to be on screen
  async function step(keys, ...want) {
    for (const k of keys.split(' ').filter(Boolean)) {
      const wait = k.match(/^wait(\d+)$/);
      await (wait ? sleep(wait[1] * 1000) : mon('sendkey ' + k + ' 30', 70));
    }
    await sleep(250);
    let s, missing;
    for (const end = Date.now() + (keys ? 8000 : 30000); ;) {
      s = await screen();
      missing = want.filter(w => !s.includes(w));
      if (!missing.length || Date.now() > end) break;
      await sleep(100);
    }
    if (missing.length || !want.length) console.log(s);
    if (want.length) console.log(missing.length ? 'FAIL' : 'ok  ', id, keys || '(boot)', missing.length ? missing : '');
    failed |= missing.length > 0;
  }
  try {
    if (recover) for (let i = 0; i < 150 && !(await screen()).includes('loads the rest'); i++) await mon('sendkey esc 30', 70);
    else await step('', '10Quit', 'SUB-DIR');
    await body(step);
  }
  finally { q.kill(); bridge.kill(); fs.rmSync(shot, { force: true }); }
}

const only = process.env.ONLY;   // run just this group
const groups = {
  async browse(step) {
    await step('', '╔', ' C:\\ ', 'docs', 'rom', 'sys', 'hello.fth', 'C:\\>');
    await step('ret', 'A long file ', 'UP--DIR', ' C:\\docs ');
    await step('down f3', 'VFAT long name entries');
    await step('esc up ret down down ret', ' C:\\rom ', 'boot.fth', 'console.fth', 'fat.fth', 'core.fth');
    await step('down f3', 'the rest of the language');
    await step('esc tab end up up up ret', 'forth-os commander');
  },
  async run(step) {
    await step('down down down down down down ret', 'C:\\>hello.fth', 'Hello from a file!', 'Press any key');
    await step('spc ' + typed('2 3 + .') + ' ret', 'Hello from a file!', '5 ', 'Press any key');
    await step('spc ' + typed('foo') + ' ret', 'foo ?', 'Press any key');
    await step('spc ctrl-o ' + typed('see spaces') + ' ret', '0 MAX >R R@ 0BRANCH >7 SPACE R> 1- >R BRANCH >-8 R> DROP EXIT');
    await step(typed('include /rom/no') + ' ret', 'no ?');
    await step('ctrl-o', '10Quit');
  },
  async games(step) {
    await step('down ret end ret', '▓▓▓▓▓▓▓▓▓▓');
    await step('esc', 'GAME OVER', 'Press any key');
    await step('spc ctrl-o ' + typed('7 .') + ' ret', 'GAME OVER', '7  ok');
    await step(typed('include ../hello.fth') + ' ret', 'Hello from a file!');
    await step(typed('3 stars') + ' ret', '***');
    await step('ctrl-o', ' C:\\games ');
  },
  async cogward(step) {
    await step('down ret down down down ret', 'C O G W A R D', 'Graphics 320x200');
    await step('wait1 tab spc', 'HEALTH 100', 'GEARS 0/3', 'FLOOR 1', '▀▀▀▀▀▀');
    await step('wait1 esc', 'Press any key');
  },
  async claude(step) {
    await step('f10 ' + typed('claude hi there') + ' ret', 'You said: hi there (first)', '\n ok');
    await step(typed('claude draw') + ' ret', '6 drawn', 'Got [6 drawn] ok');
    await step(typed('six') + ' ret', '6  ok');
    // One live VM: the person's variable, changed by Claude across questions
    await step(typed('variable hits 40 hits ') + ' shift-1 ret', ' ok');
    await step(typed('claude count') + ' ret', 'Got [41] ok');
    await step(typed('claude count') + ' ret', 'Got [42] ok');
    await step(typed('hits ') + ' shift-2 spc dot ret', '42  ok');
    await step(typed('claude oops') + ' ret', 'Got [FROB ? line 2] ok');
    await step(typed('claude look') + ' ret', 'I see it ok');
  },
  async files(step) {
    await step('f10 ' + typed('write x.fth 42 . ') + ' ret ' + typed('include x.fth') + ' ret', '42  ok');
    await step(typed('write x.fth 5 . ') + ' ret ' + typed('include x.fth') + ' ret', '5  ok');
    await step(typed('write docs/a much longer name') + ' ret ' + typed('rm hello.fth') + ' ret ' + typed('include hello.fth') + ' ret', 'hello.fth ?');
    await step(typed('write rom/boot.fth no') + ' ret', 'READ ONLY ?');
    await step(typed('rm nothing') + ' ret', 'nothing ?');
    await step('ctrl-o', '║x.fth', 'readme.txt');
  },
  async copying(step) {
    await step('f10 ' + typed('cp hello.fth docs') + ' ret ' + typed('include docs/hello.fth') + ' ret', 'Hello from a file!');
    await step(typed('mv docs/hello.fth hi.fth') + ' ret ' + typed('include docs/hello.fth') + ' ret', 'hello.fth ?');
    await step(typed('cp hello.fth hi.fth') + ' ret', 'hi.fth EXISTS ?');
    await step('ctrl-o tab down down ret tab end up up up f5', 'Copy readme.txt to');
    await step('ret', 'READ ONLY ?', 'Press any key');
    await step('spc f6', 'Move ');
    await step('esc f10 ' + typed('include hi.fth') + ' ret', 'Hello from a file!');
  },
  async changing(step) {             // files written while the commander shows their folder; F1 runs a word of ours there
    const text = s => [...s].map(c => ({ '"': 'shift-apostrophe', "'": 'apostrophe', ':': 'shift-semicolon', ';': 'semicolon', '!': 'shift-1' })[c] || typed(c)).join(' ');
    await step('down down down down down down ' + text('write aaa.fth 1 .') + ' ret', 'Press any key');
    await step('spc ret', 'C:\\>hello.fth', 'Hello from a file!', 'Press any key');       // not the file now in its place
    await step('spc ' + text(': w s" 41 1 + ." s" hello.fth" write-file s" 8 ." s" abc.fth" write-file ;') + ' ret spc ' + text("' w point !") + ' ret', 'Press any key');
    await step('spc f1', '║abc.fth', '10Quit');
    await step('ret', '42 ', 'Press any key');
    await step('spc ' + text(': v s" 51 1 + ." s" hello.fth" write-file 0 dirty ! ;') + ' ret spc ' + text("' v point !") + ' ret', 'Press any key');
    await step('spc f1 ret', '52 ', 'Press any key');                                    // also before the panel knows
  },
  async breaking(step) {
    await step('f10 shift-semicolon ' + typed(' spin begin again ') + ' semicolon ret', ' ok');
    await step(typed('spin') + ' ret wait1 ctrl-c', '^C');
    await step(typed('7 .') + ' ret', '7  ok');
    await step(typed('hex code boom 0f0b ') + ' semicolon ret ' + typed('boom') + ' ret', 'CPU fault');
    await step(typed('decimal 3 .') + ' ret', '3  ok');
    await step(typed('claude spin') + ' ret wait1 ctrl-c', 'Got [^C] ok');
    await step(typed('claude slow') + ' ret wait1 ctrl-c', 'slow (again)', '^C');
    await step(typed('claude bye') + ' ret', 'You said: bye (again)');
    await step(typed('spin') + ' ret ' + typed('8 .') + ' ret wait1 ctrl-c ' + typed('9 .') + ' ret', '9  ok');
    await step('ctrl-o', '10Quit');
    await step('ctrl-c ' + typed('6 .') + ' ret', '6  ok');
    await step(typed('include games/cogward.fth') + ' ret', 'Graphics 320x200');
    await step('wait1 tab spc', 'HEALTH 100');
    await step('wait1 ctrl-c wait1 ' + typed('5 .') + ' ret', '5  ok');
  },
  async guarding(step) {             // stray writes and runaway stacks
    await step('f10 ' + typed('decimal 24000 417 417 move') + ' ret', 'CPU fault: write to 417');
    await step(typed('2 3 + .') + ' ret', '5  ok');
    await step(typed('7 36 ') + ' shift-1 ret', 'write to 36');
    await step(typed('hex 1 100100 phys ') + ' shift-1 ret', 'write to FFF00100');
    await step(typed('decimal') + ' ret shift-semicolon ' + typed(' deep 1 drop recurse ') + ' semicolon ret ' + typed('deep') + ' ret', 'Stack overflow');
    await step('shift-semicolon ' + typed(' pile begin 1 again ') + ' semicolon ret ' + typed('pile') + ' ret', 'Stack overflow'.padEnd(80) + '\n');
    await step(typed('variable v 8 v ') + ' shift-1 ' + typed(' v ') + ' shift-2 ' + typed(' .') + ' ret', '8  ok');
    await step('shift-semicolon ' + typed(' spin begin again ') + ' semicolon ret ' + typed('spin') + ' ret wait1 ctrl-c ' + typed('9 .') + ' ret', '^C', '9  ok');
    await step(typed('include hello.fth') + ' ret', 'Hello from a file!');
    await step('ctrl-o', '10Quit');
  },
  async tracker(step) {
    await step('f10 ' + typed('include tracker.fth') + ' ret', 'forth-os demo', 'EDIT');
    await step('spc', 'SONG');
    await step('wait1 ctrl-c wait1 ' + typed('5 .') + ' ret', '5  ok');
    await step(typed('tracker') + ' ret', 'forth-os demo', 'EDIT');
    await step('f4 ' + typed('t.mod') + ' ret wait1 right', 't.mod', 'Order', 'EDIT');
    await step('f3 ' + typed('nope.mod') + ' ret', 'Press any key');
    await step('spc f3 ' + typed('/t.mod') + ' ret wait1 right', 'forth-os demo', '/t.mod', 'EDIT');
    await step('esc ' + typed('6 .') + ' ret', '6  ok');
  },
  async rays(step) {
    await step('f10 ' + typed('hex code x 5 ') + ' semicolon ret', '5 ?');
    await step(typed('include orbs.fth') + ' ret wait4 esc wait1 ' + typed('decimal 5 .') + ' ret', '5  ok');
  },
  async stopping(step) {
    await step('f10 ' + typed('claude think') + ' ret', 'Thinking 1s');
    await step('', 'You said: think (first)'.padEnd(80) + '\n ok');
    await step(typed('claude slow') + ' ret', 'You said: slow (again)');
    await step('esc', 'Stopped');
    await step(typed('claude bye') + ' ret', 'You said: bye (again)');
  },
};
// Write in one boot, power off, read in the next, then the same for a saved system
async function persistence() {
  const img = 'build/test-disk.img', drive = `file=${img},format=raw`;
  fs.rmSync(img, { force: true });
  execFileSync('qemu-img', ['convert', '-O', 'raw', disk, img]);
  await session('write', async step => {
    await step('f10 ' + typed('write games/kept.fth 42 . ') + ' ret', ' ok');
    await step(typed('rm mandel.fth') + ' ret', 'mandel.fth', ' ok');
  }, drive);
  await session('reboot', async step => {
    await step('f10 ' + typed('include games/kept.fth') + ' ret', '42  ok');
    await step(typed('include mandel.fth') + ' ret', 'mandel.fth ?');
    await step(typed('native-on') + ' ret shift-semicolon ' + typed(' sq dup + 1 + ') + ' semicolon ret shift-semicolon ' + typed(' two sq sq ') + ' semicolon ret', ' ok');
    await step(typed('variable gold 77 gold ') + ' shift-1 ' + typed(' save') + ' ret', 'save'.padEnd(5), ' ok');
    await step(typed('99 gold ') + ' shift-1 ' + typed(' gold ') + ' shift-2 ' + typed(' .') + ' ret', '99  ok');
  }, drive);
  await session('resume', async step => {       // the saved value, not the later one
    await step('f10 ' + typed('gold ') + ' shift-2 ' + typed(' .') + ' ret', '77  ok');
    await step('shift-semicolon ' + typed(' three two sq ') + ' semicolon ret ' + typed('5 three .') + ' ret', '47  ok');   // machine code is saved too
    await step(typed('claude draw') + ' ret', 'Got [6 drawn] ok');
    await step(typed('11 gold ') + ' shift-1 ' + typed(' save gold ') + ' shift-2 ' + typed(' .') + ' ret', '11  ok');
  }, drive);
  await session('again', async step => {        // a save of a resumed system
    await step('f10 ' + typed('gold ') + ' shift-2 ' + typed(' .') + ' ret', '11  ok');
    await step(typed('5 three .') + ' ret', '47  ok');
    await step('shift-semicolon ' + typed(' spin begin again ') + ' semicolon ret ' + typed('spin') + ' ret wait1 ctrl-c', '^C');
    await step(typed('24000 417 417 move') + ' ret', 'CPU fault: write to 417');
    await step(typed('4 .') + ' ret', '4  ok');
  }, drive);
  await session('recover', async step => {
    await step(typed('gold') + ' ret', 'gold ?');
    await step(typed('include sys/init.fth') + ' ret', '10Quit');
    await step('f10 ' + typed('rm sys/system.img') + ' ret', 'system.img');
  }, drive, true);
  await session('fresh', async step => {
    await step('f10 ' + typed('gold') + ' ret', 'gold ?');
  }, drive);
  if (!process.env.KEEP) fs.rmSync(img);
}
(async () => {
  const keys = process.argv.slice(2).join(' ');
  if (keys) await session('keys' + process.pid, step => step(keys));
  else if (only) await session(only, groups[only]);
  else await Promise.all([persistence(), ...Object.entries(groups).map(([id, body]) => session(id, body))]);
  process.exit(failed);
})();
