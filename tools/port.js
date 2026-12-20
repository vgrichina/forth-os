// port.js: the phone's USB line, for one program at a time. send.js, look.js, get.js, pull.js and phone.js
// take it here. The kernel holds the lock on a file in /tmp, for all copies of this folder, and drops it when
// the program ends, however it ends. While somebody has reserved the phone with phone.js lock NAME, only
// programs with that name get it: -n NAME, or NAME in the variable PHONE.
const fs = require('fs'), path = require('path'), c = fs.constants;
const TEST = process.env.PHONE_PORT;                // a test has its own line and locks; a test without a line must not get the phone
if (TEST !== undefined && !/^\/dev\/tty/.test(TEST)) throw Error('PHONE_PORT is no line: ' + TEST);
const PORT = TEST || '/dev/cu.usbmodemFORTH1', mine = '/tmp/forth-os-' + path.basename(PORT);
const LOCK = TEST ? mine + '.name' : path.join(path.dirname(__dirname).split('/build/')[0], 'build/phone.lock');
const sleep = ms => new Promise(r => setTimeout(r, ms));
const holder = () => { try { const [n, t] = fs.readFileSync(LOCK, 'utf8').split('\n'); return Date.now() - t < 20 * 60e3 ? n : null; } catch { return null; } };
const me = () => { const i = process.argv.indexOf('-n'); return (i > 0 ? process.argv.splice(i, 2)[1] : process.env.PHONE) || ''; };
async function take(name = me(), seconds = 10) {
  for (const t = Date.now(); ; await sleep(50)) {
    const h = holder(); let who = h && h !== name ? `${h}, by phone.js lock` : '';
    if (!who) try {
      const fd = fs.openSync(mine + '.lock', c.O_RDWR | c.O_CREAT | c.O_NONBLOCK | 0x20 /* O_EXLOCK */, 0o666);
      fs.ftruncateSync(fd); fs.writeSync(fd, `${name || 'somebody'}, ${path.basename(process.argv[1] || 'node')}, process ${process.pid}`, 0);
      if (h) fs.writeFileSync(LOCK, h + '\n' + Date.now());
      return () => fs.closeSync(fd);
    } catch (e) { if (e.code !== 'EAGAIN') throw e; who = fs.readFileSync(mine + '.lock', 'utf8'); }
    if (Date.now() - t > seconds * 1000) { console.error(`the phone is used by ${who}${h ? '; if that is you: -n ' + h : ''}`); process.exit(1); }
  }
}
// The same sum as in forth/remote.fth, and a line that the phone runs only if it arrives whole. The sum is a
// comment for an image that does not know this; text for the running program has none
const sum = b => { let s = 0; for (const x of b) s = Math.imul(s, 33) + x | 0; return s; };
const frame = s => s.length > 247 || /TYPE-IN/i.test(s) ? s + '\r' :
  `\x01${s} \\ ${[12, 8, 4, 0].map(i => String.fromCharCode(65 + (sum(Buffer.from(s, 'latin1')) >> i & 15))).join('')}\r`;
// Open the line. heard() gives what came since the last time; a loop must ask often, as the Mac loses bytes
function open() {
  const one = () => fs.openSync(PORT, c.O_RDWR | c.O_NOCTTY | c.O_NONBLOCK);
  const held = one(), fd = one(), b = Buffer.alloc(1 << 17);             // a handle given to a child turns blocking
  require('child_process').execFileSync('stty', ['raw', '-echo'], { stdio: [held, 'ignore', 'inherit'], timeout: 5000 });
  const heard = () => { let s = ''; for (;;) { try { const n = fs.readSync(fd, b); if (!n) return s; s += b.latin1Slice(0, n); } catch { return s; } } };
  const type = async s => { for (const x of s) { fs.writeSync(fd, x, null, 'latin1'); await sleep(4); } };
  return { fd, heard, type, line: s => type(frame(s)) };
}
module.exports = { PORT, LOCK, TEST, holder, take, sum, frame, open, sleep };
