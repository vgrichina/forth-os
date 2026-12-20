#!/usr/bin/env node
// Boot in QEMU, type repl.in over serial, compare with repl.out, on A32.
// trap.in then does what only a machine with Ctrl-C and CPU faults survives.
// Run ./build.sh first.
const { spawn } = require('child_process');
const fs = require('fs');
process.chdir(__dirname + '/..');
const arm = ["qemu-system-arm", "-M", "virt", "-cpu", "cortex-a7", "-kernel", "build/virt32.img"];

// UDF, push and mov r4,#7, and the fault address relative to 40011000.
function adapt(s) {
  return s.replace("00000000", "E7F000F0").replace("B81FCEF6 528000F6", "E5254004 E3A04007").replaceAll("FF7F000", "FFEF000");
}
function run(name, [qemu, ...args], test) {
  const want = adapt(fs.readFileSync(`test/${test}.out`, 'utf8').replace(/^forth-os .*/, 'forth-os ' + name));
  const q = spawn(qemu, ['-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio', ...args],
    { timeout: 20000 });
  let got = '', err = '', typed;
  // once it listens, as a Ctrl-C that comes before that drops what was typed
  q.stdout.on('data', d => { got += d; if (!typed && got.includes('\n')) typed = q.stdin.end(adapt(fs.readFileSync(`test/${test}.in`, "utf8"))); });
  q.stderr.on('data', d => err += d);
  q.on('error', e => err += e);
  q.stdin.on('error', () => {});
  q.on('close', status => {
    got = got.replace(/\r/g, '');
    const ok = status === 0 && got === want;
    if (!ok) process.stdout.write(got + err);
    console.log(ok ? 'PASS' : 'FAIL', name, test, ok ? '' : status === 0 ? 'output differs' : `exit ${status}`);
    process.exitCode |= !ok;
    if (ok && test === "repl") run(name, arm, "trap");
  });
}
run('arm32', arm, 'repl');
