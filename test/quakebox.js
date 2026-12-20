// Quake on the phone's kernel in QEMU, drawn by test/quakesoft.fth instead of the GPU.
//   build([extra files])   the kernel with the PAK at offset 800000, and the sources as a ramdisk
//   node test/quakebox.js phone [extra files]   build/quake/quake.img for the phone, with forth/gpu.fth
//   boot()                 -> { type(line), picture(), png(file), stop(), .. }
// Also checks that no word of Quake hides one of the system or of another Quake file by accident.
const fs = require('fs'), zlib = require('zlib'), { execFileSync } = require('child_process');
process.chdir(__dirname + '/..');
const T = require('./phone.js');
const DIR = 'build/quake/';
const SYSTEM = 'core boot arm64 lang phone text font glass touch usb console trap keys stitch64 stitch load show'.split(' ').map(f => `forth/${f}.fth`);
const QUAKE = ['math', 'memory', 'pak', 'bsp', 'world', 'model', 'vm', 'space', 'rules', 'physics', 'sound', 'client', 'hud', 'main', 'fly', 'menu'].map(f => `quake/${f}.fth`);
const SPEAKER = ['rpm', 'emmc', 'ext4', 'files', 'adsp', 'sound64', 'mix64'].map(f => `forth/${f}.fth`);
const ADSP = DIR + 'adsp.fth';                    // CODE wants nothing but hex after the name
const OFF = DIR + 'cells.fth', ON = DIR + 'native.fth', VARS = DIR + 'vars.fth';  // the drivers of the speaker stay as they were proven: not stitched
const DRIVERS = ['forth/watchdog.fth', OFF, ...SPEAKER, ON, 'forth/gpu.fth'];
const SOFT = [VARS, OFF, ...SPEAKER, 'test/quakesound.fth', ON, 'test/quakesoft.fth'];

// --- names ---
const words = f => fs.readFileSync(f, 'latin1').replace(/(^|\s)\\\s.*$/gm, ' ').replace(/(^|\s)\(\s[^)]*\)/g, ' ')
  .replace(/S"\s[^"]*"|\."\s[^"]*"/g, ' ').split(/\s+/).filter(Boolean).map(w => w.toUpperCase());
const defines = f => { const w = words(f); return w.filter((_, i) => [':', 'CODE', 'CONSTANT', 'VARIABLE', 'CREATE', 'BUFFER', 'FIELD', 'FIELDS', 'TABLE', 'VECTOR', 'LUMP', 'CELL:', 'CELLS:', 'GLOBAL:', 'GLOBALS:', 'SECTION'].includes(w[i - 1]) && ![':', '['].includes(w[i - 2]) && !['HERE', ';', '"'].includes(w[i])); };
// Meant: the same thing, only faster, or of use before that only
const FINE = new Set('* W@ F* HOLES PLACE CLEAR'.split(' '));
function names(files) {
  const from = new Map(), bad = [];
  for (const f of files) for (const w of defines(f)) {
    if (from.has(w) && !FINE.has(w) && (f.startsWith('quake') || f.startsWith('test'))) bad.push(`${f}: ${w} (${from.get(w)})`);
    from.set(w, f);
  }
  return bad;
}

function build(extra = [], gpu = false) {
  const draw = gpu ? DRIVERS : SOFT;
  fs.writeFileSync(ADSP, fs.readFileSync('forth/adsp.fth', 'latin1').replace(/^(CODE \S+) \(.*?\)/gm, '$1'), 'latin1');
  fs.writeFileSync(OFF, 'NATIVE-OFF\n'); fs.writeFileSync(ON, 'NATIVE-ON\n'); fs.writeFileSync(VARS, '0 VP !\n');
  const bad = [...names([...SYSTEM, ...DRIVERS, ...QUAKE]), ...names([...SYSTEM, ...QUAKE.slice(0, 1), ...SOFT, ...QUAKE.slice(1)])];
  T.check(!bad.length, 'quake: every name is new ' + bad.join(', '));
  execFileSync('node', ['../tools/cross.js', `../${DIR}forth.img`, ...SYSTEM.map(f => f.slice(6))], { cwd: 'forth' });
  const BASE = 4096, pak = fs.readFileSync(DIR + 'pak0.pak'), image = Buffer.alloc(BASE + 0x800000 + pak.length + 3 & ~3);
  fs.readFileSync('build/bootvm64').copy(image); fs.readFileSync(DIR + 'forth.img').copy(image, BASE); pak.copy(image, BASE + 0x800000);
  fs.writeFileSync(DIR + 'quake.bin', image);
  fs.writeFileSync(DIR + 'none.wad', Buffer.from('IWAD\0\0\0\0\x0c\0\0\0', 'latin1'));      // load.fth looks for a WAD
  execFileSync('node', ['tools/ramdisk.js', DIR + 'quake.rd', DIR + 'none.wad', ...[...gpu ? draw : [], QUAKE[0], ...gpu ? [] : draw, ...QUAKE.slice(1), ...extra].map(f => f === 'forth/adsp.fth' ? ADSP : f)]);
}

// --- pictures ---
const crc = b => { let c = ~0; for (const x of b) { c ^= x; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ c >>> 1 : c >>> 1; } return ~c >>> 0; };
const chunk = (t, d) => { const b = Buffer.alloc(d.length + 12); b.writeUInt32BE(d.length); b.write(t, 4, 'latin1'); d.copy(b, 8); b.writeUInt32BE(crc(b.subarray(4, d.length + 8)), d.length + 8); return b; };
function png(file, w, h, rgb) {
  const raw = Buffer.alloc((w * 3 + 1) * h); for (let y = 0; y < h; y++) rgb.copy(raw, y * (w * 3 + 1) + 1, y * w * 3, (y + 1) * w * 3);
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 2;
  fs.writeFileSync(file, Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

// Is this, read from memory, still the PAK? What has been heard is now signed, see quake/sound.fth:
// compared with what it should be. wavs: the samples of all sounds
const PAK_SIZE = fs.statSync(DIR + 'pak0.pak').size;
function pakCheck(there) {
  const pak = fs.readFileSync(DIR + 'pak0.pak'), wavs = {}; let signed = 0, good = true;
  for (let e = pak.readUInt32LE(4), n = pak.readUInt32LE(8) / 64; n--; e += 64) {
    const name = pak.toString('latin1', e, e + 56).split('\0')[0], at = pak.readUInt32LE(e + 56), size = pak.readUInt32LE(e + 60); if (!/wav$/.test(name)) continue;
    let p = at + 12, from, data; while (p < at + size - 8 && p >= at) { const u = pak.readUInt32LE(p + 4); if (pak.toString('latin1', p, p + 4) === 'data') { from = p + 8; data = pak.subarray(from, from + u); break; } p += 8 + (u + 1 & ~1); }
    const all = wavs[name.slice(6)] = pak.readUInt16LE(at + 34) === 16 ? Array.from({ length: data.length >> 2 }, (_, i) => data.readInt8(i * 4 + 1)) : Array.from(data, x => x - 128);
    if (there[at] === 0x72) { signed++; good &&= all.every((x, i) => there.readInt8(from + i) === x); pak.copy(there, at, at, at + size); } }
  return { same: good && there.equals(pak), signed, wavs };
}

async function boot() {
  const p = T.phone('quake', DIR + 'quake.bin', DIR + 'quake.rd'), c = T.computer(p);
  const box = { p, c,
    console: () => T.read(p.read(T.FB, T.STRIDE * 1920)).replace(/\s+\n/g, '\n'),
    // as the phone is held: 480 x 270 pixels of 3 bytes
    picture: () => { const b = p.read(0x51400000, 270 * 480 * 4), o = Buffer.alloc(480 * 270 * 3);
      for (let y = 0; y < 270; y++) for (let x = 0; x < 480; x++) b.copy(o, (y * 480 + x) * 3, (x * 270 + 269 - y) * 4, (x * 270 + 269 - y) * 4 + 3); return o; },
    png: file => png(file, 480, 270, box.picture()),
    // a line for the Forth prompt; what it answered
    line: async (s, ms = 20000) => { const rest = () => c.heard().slice(s.length);
      await c.type(s + '\r'); const done = await T.until(() => /( ok| \?.*|fault|\^C.*)\r?\n$/.test(rest()), ms);
      return rest().trim() + (done ? '' : ' TIMEOUT'); },
    stop: async () => { c.stop(); await T.sleep(20); p.stop(); } };
  try {
    if (!await c.running()) throw Error('no USB');
    await c.event(0x101); await c.event(0x201); await c.control(0, 5, 7, 0, 0); await c.control(0, 9, 1, 0, 0); await c.control(0x21, 0x22, 3, 0, 0);
  } catch (e) { console.log(box.console()); await box.stop(); throw e; }
  return box;
}
module.exports = { ...T, build, boot, pakCheck, PAK_SIZE, names, png, SYSTEM, QUAKE, DRIVERS };

// What PAK-SUM has to say
const sum = () => { const b = fs.readFileSync(DIR + 'pak0.pak'); let n = 0; for (let i = 0; i + 4 <= b.length; i += 4) n = n + b.readUInt32LE(i) >>> 0; return n; };
module.exports.sum = sum;
if (require.main === module && process.argv[2] === 'phone') {
  build(process.argv.slice(3), true);
  execFileSync('node', ['tools/bootimg.js', DIR + 'quake.bin', DIR + 'quake.img', DIR + 'quake.rd'], { stdio: 'inherit' });
  console.log(DIR + 'quake.img; HEX PAK-SUM U. must say ' + sum().toString(16).toUpperCase());
}
