#!/usr/bin/env node
// Boot in QEMU, type repl.in over serial, compare with repl.out, for each CPU.
// trap.in then does what only a machine with Ctrl-C and CPU faults survives.
// Run ./build.sh first.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const x86 = ['qemu-system-i386', '-kernel', 'build/bootvm', '-initrd', 'build/forth.img'];
const arm = ['qemu-system-aarch64', '-M', 'virt', '-cpu', 'cortex-a53', '-kernel', 'build/virt.img'];

function run(name, [qemu, ...args], test) {
  const want = fs.readFileSync(`test/${test}.out`, 'utf8').replace(/^forth-os .*/, 'forth-os ' + name);
  const q = spawn(qemu, ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', ...args],
    { timeout: 20000 });
  let got = '', err = '', typed;
  // once it listens, as a Ctrl-C that comes before that drops what was typed
  q.stdout.on('data', d => { got += d; if (!typed && got.includes('\n')) typed = q.stdin.end(fs.readFileSync(`test/${test}.in`)); });
  q.stderr.on('data', d => err += d);
  q.on('error', e => err += e);
  q.stdin.on('error', () => {});
  q.on('close', status => {
    got = got.replace(/\r/g, '').replace(/(in |from )(\S+) \+[0-9A-F]+/g, '$1$2');   // the place in a word may move
    const ok = status === 0 && got === want;
    if (!ok) process.stdout.write(got + err);
    console.log(ok ? 'PASS' : 'FAIL', name, test, ok ? '' : status === 0 ? 'output differs' : `exit ${status}`);
    process.exitCode |= !ok;
  });
}
run('x86', x86, 'repl');
run('arm64', arm, 'repl');
run('arm64', arm, 'trap');
