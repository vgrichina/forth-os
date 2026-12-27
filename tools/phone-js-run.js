// A phone backend for the regular JS tests. The caller already holds
// the USB lock. Every boot uses a new isolated process on the device.
'use strict';
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { holder } = require('./port');
const uploaded = new Set();

function decode(text) {
  const bytes = [];
  for (const s of text.replace(/\r/g, '').split('\n')) {
    if (!s.startsWith('JST+')) continue;
    if (!/^JST\+(?:[A-F0-9]{2})*$/.test(s)) throw Error('Incomplete USB test output');
    bytes.push(Buffer.from(s.slice(4), 'hex'));
  }
  return Buffer.concat(bytes).toString('utf8').replace(/\r/g, '');
}

function boot(lock, files, words, data, line) {
  if (!lock || holder() !== lock) throw Error('Reserve the USB line with node tools/phone.js lock NAME first');
  if (data.length > 0x800000 || Buffer.byteLength(words) > 0x100000) throw Error('Phone test batch too large');
  function invoke(tool, ...args) {
    const r = spawnSync(process.execPath, ['tools/' + tool + '.js', ...args], { encoding: 'utf8', maxBuffer: 8 << 20 });
    if (r.error) throw r.error;
    if (r.status !== 0) throw Error((decode(r.stdout).slice(-600) + '\n' + r.stdout.slice(-300) + r.stderr).trim());
    return r.stdout;
  }
  const run = (...args) => invoke('phone', 'run', lock, '-t', '120', ...args);
  const selected = new Set((process.env.PHONE_JS_LOCAL || '').split(',').filter(Boolean));
  const engine = files.map(file => {
    const name = path.basename(file, '.fth'), local = selected.delete(name);
    return { file, target: '/web/' + (local ? 'jt-' : '') + name + '.fth', local };
  });
  if (selected.size) throw Error('Unknown JS source ' + [...selected].join(', '));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-js-run-'));
  try {
    const write = (name, bytes) => {
      const file = path.join(dir, name);
      fs.writeFileSync(file, bytes);
      return file;
    };
    const probe = run('HEX S" JST-TEST" FIND 0= .');
    if (/\n(?:-1|FFFFFFFF)  ok\r?\n/.test(probe)) run('tools/phone-js-run.fth');
    else if (!/\n0  ok\r?\n/.test(probe)) throw Error('Expected a Forth REPL on the phone');
    const local = engine.filter(e => e.local && !uploaded.has(e.target));
    invoke('send', '-n', lock, ...local.map(e => e.file + '=' + e.target),
      write('jstest.dat', data) + '=/web/jstest.dat', write('jstest.fth', 'HEX\n' + words + '\n') + '=/web/jstest.fth');
    for (const e of local) uploaded.add(e.target);
    const loader = ['HEX JST-OPEN', ...engine.map(e => 'S" ' + e.target + '" JST-FILE'), 'JST-TEST'];
    let output, failure;
    try {
      output = decode(run(write('load.fth', loader.join('\n') + '\n')));
    } catch (e) {
      failure = e;
      throw e;
    } finally {
      try { run('HEX JST-CLOSE'); } catch (e) {
        if (!failure) throw e;
        failure.message += '\nCleanup also failed: ' + e.message;
      }
    }
    const lines = output.split('\n');
    if (!lines.at(-1)) lines.pop();
    for (const s of lines) line(s);
    return output;
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}
module.exports = { boot, decode };
