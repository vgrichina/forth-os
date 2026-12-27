#!/usr/bin/env node
'use strict';
// Build the Mac platform once, and a normal cross.js image per test.
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { execFileSync, spawn } = require('node:child_process');
const target = require('./target');

const root = path.resolve(__dirname, '..');
const available = process.platform === 'darwin' && process.arch === 'arm64';
const enabled = available && !process.env.TCG;
const out = 'build/mac';
const host = out + '/forth';
const origin = 0x40081000;
const sources = [
  'mac/build.js', 'mac/target.js', 'mac/vm.S', 'mac/vm.h', 'mac/host.c', 'mac/pages.c', 'mac/sample.c', 'mac/words.s',
  'tools/js-guard.s', 'tools/js-native-call.s', 'tools/wasm-calls.s',
  'tools/hex.sh', 'vm/arm64.hex', 'forth/arm64.fth', 'forth/stitch64.fth', 'forth/load.fth',
];
const run = (cmd, ...args) => execFileSync(cmd, args, {stdio: 'inherit'});
let words;

function build() {
  if (words) return;
  if (!available) throw Error('The macOS runner needs native Apple Silicon');
  if (process.cwd() !== root) throw Error('Run the Mac builder from the repository root');
  fs.mkdirSync(out, { recursive: true });
  const hash = createHash('sha256');
  for (const src of sources) hash.update(fs.readFileSync(src));
  const key = hash.digest('hex');
  const manifest = out + '/target.json';
  if ([host, manifest, out + '/arm64.fth', out + '/stitch64.fth', out + '/fastfind.fth'].every(f => fs.existsSync(f))) {
    const cached = JSON.parse(fs.readFileSync(manifest));
    if (cached.key === key) { words = cached.words; return; }
  }
  // Two test processes may start at once. Publish complete files only.
  const tmp = fs.mkdtempSync(out + '/compile-');
  try {
    const assembled = target.assemble(tmp);
    run('sh', 'tools/hex.sh', 'vm/arm64.hex', tmp + '/arm64.bin');
    run('clang', '-arch', 'arm64', '-Wall', '-Wextra', '-Werror', '-O2',
      '-DARM_IMAGE="' + tmp + '/arm64.bin"', 'mac/host.c', 'mac/pages.c', 'mac/sample.c', 'mac/vm.S', '-o', tmp + '/forth');
    fs.writeFileSync(tmp + '/arm64.fth', target.arm64(), 'latin1');
    fs.writeFileSync(tmp + '/stitch64.fth', target.stitch(assembled), 'latin1');
    // Use the same dictionary index as phone/build.sh.
    const find = fs.readFileSync('forth/load.fth', 'latin1').match(/^.*--- a faster FIND[^]*?^NATIVE-OFF\n/m);
    if (!find) throw Error('Missing fast FIND in forth/load.fth');
    fs.writeFileSync(tmp + '/fastfind.fth', find[0], 'latin1');
    fs.writeFileSync(tmp + '/target.json', JSON.stringify({key, words: assembled}));
    for (const file of ['forth', 'arm64.fth', 'stitch64.fth', 'fastfind.fth', 'target.json'])
      fs.renameSync(tmp + '/' + file, out + '/' + file);
    words = assembled;
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

// Explicitly selected system files, including those loaded with EVALUATE.
function adapt(name, source) {
  build();
  return target.adapt(name, source, words);
}
function image(dest, extra = [], { room = false, system = false, page = false } = {}) {
  build();
  const boot = ['forth/core.fth', 'forth/boot.fth', out + '/arm64.fth', 'forth/lang.fth',
    ...page ? ['mac/page.fth', 'forth/console.fth'] :
      ['mac/board.fth', 'forth/text.fth', 'forth/font.fth', 'forth/console.fth', 'forth/tasks.fth'],
    ...room ? ['forth/room.fth'] : [], out + '/stitch64.fth', 'forth/stitch.fth', out + '/fastfind.fth'];
  const files = !system ? extra : extra.map((file, i) => {
    const name = path.basename(file).split('.')[0];
    const src = fs.readFileSync(file, 'latin1');
    const code = adapt(name, src);
    if (code === src) return file;
    const temp = path.join(path.dirname(dest), 'mac' + i + '.fth');
    fs.writeFileSync(temp, code, 'latin1');
    return temp;
  });
  run(process.execPath, 'tools/cross.js', dest, ...boot, ...files, page ? 'mac/listen.fth' : 'forth/start.fth');
}
function test(dir, addr, options) {
  return spawn(host, [dir + '/forth.img', dir + '/data', String(addr - origin)], options);
}

function pages(dir, data, addr, options) {
  fs.mkdirSync(dir, {recursive: true});
  const inside = fs.readFileSync('forth/inside.fth', 'latin1');
  const part = (from, to) => {
    const i = inside.indexOf('\n: ' + from + ' ');
    const j = inside.indexOf('\n' + to, i + 1);
    if (i < 0 || j < 0) throw Error('Missing inside.fth section ' + from);
    return inside.slice(i, j);
  };
  // Keep the port interface, state machine and accounting from the phone.
  const shared = {
    records: part('I#', '\\ --- the pool'),
    ports: part('ITS-NAME', ': ONCE '),
    turns: part('GOES', ': RUN-INSIDE '),
    messages: part('LIMIT-INSIDE', ': KILL-INSIDE '),
    wait: part('AWAIT-INSIDE', ': KEEPS '),
  };
  const transport = fs.readFileSync('mac/inside.fth', 'latin1')
    .replace(/^\\ @(\w+)$/gm, (_, name) => shared[name]);
  fs.writeFileSync(dir + '/inside.fth', transport, 'latin1');
  image(dir + '/forth.img', [dir + '/inside.fth'], {room: true});
  image(dir + '/page.img', [], {room: true, page: true});
  return spawn(host, [dir + '/forth.img', data, String(addr - origin), dir + '/page.img'], options);
}

module.exports = { available, enabled, build, image, test, pages, adapt, host };
if (require.main === module) {
  const extras = process.argv.slice(2).map(f => path.resolve(f));
  process.chdir(root);
  image(out + '/forth.img', extras);
}
