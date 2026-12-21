// Run after phone/build.sh fake. Only the emulated phone gets the fake drive.
const { phone, computer, sleep, until } = require('./phone.js');
const { execFileSync } = require('child_process');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const file = require('./udext.js')();
const raw = process.argv.includes('--raw');
const name = raw ? 'essblock' : 'essdisk';
let encrypted;
if (raw) {
  const secret = file + '.key';
  require('../tools/essblock.js').create(file, file + '.raw', secret);
  fs.renameSync(file + '.raw', file);
  encrypted = { key: fs.readFileSync(secret) };
  fs.unlinkSync(secret);
} else {
  encrypted = require('../tools/essdisk.js')(fs.readFileSync(file));
  fs.writeFileSync(file, encrypted.image);
}
const rd = 'build/' + name + '.rd';
execFileSync('node', ['tools/ramfat.js', rd, 'build/nc/forth.bin', 'phone/readme.txt',
  file, 'test/udext.fth', 'web/crypto.fth', 'web/crypto64.fth', `forth/${name}.fth`, `sys/=test/${name}.fth`]);
async function run() {
  const p = phone(name, rd + '.kernel', rd), c = computer(p);
  try {
    assert.ok(await c.running(), "USB startup");
    await sleep(1000);
    await c.event(0x101);
    await c.event(0x201);
    await c.control(0, 5, 7, 0, 0);
    await c.control(0, 9, 1, 0, 0);
    await c.control(0x21, 0x22, 3, 0, 0);
    await sleep(4000);
    const lines = ['NATIVE-ON INCLUDE crypto.fth INCLUDE crypto64.fth NATIVE-OFF DECIMAL',
      `INCLUDE udext.fth INCLUDE ${name}.fth INCLUDE sys/${name}.fth`, 'ET-TEST'];
    for (const line of lines) {
      if (line === 'ET-TEST') {
        // Inject only into the emulator. No key in the disk or test output.
        await c.type('DECIMAL ET-KEY ORIGIN + U.\r');
        assert.ok(await until(() => / ok\r?\n/.test(c.heard())));
        const addr = Number(c.heard().match(/(\d+) +ok/)[1]);
        assert.ok(addr >= 0x40000000 && addr < 0x80000000);
        p.write(addr, encrypted.key);
        encrypted.key.fill(0);
      }
      await c.type(line + '\r');
      let out = '';
      await until(() => /( ok|\?( line \S+)?) *\r?\n/.test(out = c.heard()), 45000);
      console.log(out);
      assert.match(out, / ok\r?\n/);
      if (line === 'ET-TEST') {
        assert.match(out, raw ? /dm-crypt match/ : /volume checks passed/);
        assert.match(out, /ext4 verified 9001 bytes/);
      }
    }
  } finally { c.stop(); await sleep(50); p.stop(); }
}
run().catch(e => { console.error(e); process.exitCode = 1; });
