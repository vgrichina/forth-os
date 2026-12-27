// Exercise the generated phone loader in a freshly booted Forth emulator.
'use strict';

const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { readFileSync, statSync } = require('node:fs');
const path = require('node:path');
const { setTimeout: sleep } = require('node:timers/promises');
const { parseArgs } = require('node:util');
const { identity, parseCapture } = require('../report');

const root = path.resolve(__dirname, '../../..');
const hex = value => value.toString(16).toUpperCase();

async function main() {
  const { values } = parseArgs({ options: {
    out: { type: 'string', default: path.join(root, 'build/js-bench/phone-qjs') },
    image: { type: 'string', default: path.join(root, 'build/virt.img') },
    reference: { type: 'string' },
    tcg: { type: 'boolean' },
  } });
  const payload = path.resolve(values.out, 'payload.bin');
  const installer = path.resolve(values.out, 'load.fth');
  const payloadSize = statSync(payload).size;
  const installerSize = statSync(installer).size;
  const cpu = !values.tcg && process.platform === 'darwin' && process.arch === 'arm64'
    ? ['-cpu', 'host', '-accel', 'hvf'] : ['-cpu', 'cortex-a53'];
  const emulator = spawn(process.env.QEMU || 'qemu-system-aarch64', [
    '-M', 'virt', '-m', '512', ...cpu, '-kernel', values.image,
    '-device', 'loader,file=' + payload + ',addr=0x50000000,force-raw=on',
    '-device', 'loader,file=' + installer + ',addr=0x50100000,force-raw=on',
    '-display', 'none', '-no-reboot', '-monitor', 'none', '-serial', 'stdio',
  ]);
  let output = '', failure;
  emulator.stdout.on('data', data => { output += data; });
  emulator.stderr.on('data', data => { output += data; });
  emulator.on('error', error => { failure = error; });
  emulator.on('exit', (code, signal) => { failure = Error('QEMU stopped with ' + (signal || code)); });
  emulator.stdin.on('error', error => { failure ||= error; });
  process.once('exit', () => emulator.kill('SIGKILL'));
  for (const signal of ['SIGTERM', 'SIGINT', 'SIGHUP']) {
    process.once(signal, () => process.exit(1));
  }

  async function waitFor(pattern, timeout) {
    const deadline = Date.now() + timeout;
    while (!pattern.test(output)) {
      if (failure) throw failure;
      if (Date.now() >= deadline) throw Error('No reply from Forth');
      await sleep(10);
    }
  }

  async function command(line, timeout = 4000) {
    output = '';
    emulator.stdin.write(line + '\r');
    try {
      await waitFor(/ (?:ok|\? line \S+ )\r\n$/, timeout);
      assert.match(output, / ok\r\n$/);
      return output.replace(line, '').replace(/\r/g, '').replace(/ ok\n$/, '').trim();
    } catch (error) {
      throw Error(`${line} returned ${JSON.stringify(output.slice(-1200))}. ${error.message}`);
    }
  }

  try {
    await waitFor(/\n/, 30000);
    await sleep(300);
    assert.equal(await command('HEX S" BROWSER-INSIDE" FIND 0= 0= .'), '-1',
      'Use an ARM64 virt image with the isolated process vocabulary');
    assert.equal(await command('HEX 50000000 PHYS CONSTANT NQ-PAYLOAD'), '');
    // Present the payload staged in emulator RAM through the phone's fetch vocabulary.
    assert.equal(await command(': RESOLVE 2DROP ; : FETCH NQ-PAYLOAD ' + hex(payloadSize) + ' ;'), '');
    assert.equal(await command('50100000 PHYS ' + hex(installerSize) + ' EVALUATE'), '');
    const output = await command('NQ-ONE NQ-BOX @ .', 35000);
    assert.match(output, /\n0$/, 'QuickJS benchmark did not release the isolated box');
    const [sample] = parseCapture(output, 'Emulated Forth guest with native QuickJS');
    if (values.reference) {
      const host = JSON.parse(readFileSync(values.reference, 'utf8'));
      assert.deepEqual(identity(sample, 'guest'), identity(host.results[0], 'host reference'));
    }
    console.log(output);
  } finally {
    emulator.kill();
  }
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
