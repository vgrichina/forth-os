#!/usr/bin/env node
// Boot in QEMU, type repl.in over serial, compare with repl.out.
const { execFileSync, spawnSync } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
execFileSync('./build.sh', { stdio: 'inherit' });
const r = spawnSync('qemu-system-i386', ['-display', 'none', '-no-reboot',
  '-monitor', 'none', '-serial', 'stdio',
  '-kernel', 'build/bootvm', '-initrd', 'build/forth.img'],
  { input: fs.readFileSync('test/repl.in'), timeout: 20000 });
const got = String(r.stdout).replace(/\r/g, '');
const ok = !r.error && r.status === 0 && got === fs.readFileSync('test/repl.out', 'utf8');
if (!ok) process.stdout.write(got + String(r.stderr));
console.log(ok ? 'PASS' : `FAIL ${r.error ? r.error.code : 'output differs'}`);
process.exit(ok ? 0 : 1);
