#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const { createHash } = require('node:crypto');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { parseArgs } = require('node:util');
const { identity, parseCapture, addPhone, format } = require('./report.js');

const repo = path.resolve(__dirname, '../..');
const jsvu = path.join(os.homedir(), '.jsvu');
const fixture = fs.readFileSync(path.join(__dirname, 'kernels.js'), 'utf8');

function firstAvailable(...candidates) {
  return candidates.find(file => {
    if (!file) return false;
    if (file.includes(path.sep)) return fs.existsSync(file);
    return (process.env.PATH || '').split(path.delimiter).some(dir => fs.existsSync(path.join(dir, file)));
  });
}

function engineInfo(selected, revision) {
  let revisions = {};
  try { revisions = JSON.parse(fs.readFileSync(path.join(jsvu, 'status.json'), 'utf8')); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  const bin = name => path.join(jsvu, 'bin', name);
  const systemJsc = '/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc';
  const engines = {
    mac: { label: 'Forth JS', mode: 'native ARM64 browser page', file: process.execPath, version: revision },
    arm: { label: 'Forth JS', mode: 'ARM64 QEMU guest, Apple HVF',
      file: firstAvailable('qemu-system-aarch64'), flags: ['--version'] },
    qjs: { label: 'QuickJS', mode: 'native shell',
      file: firstAvailable(process.env.QJS, 'qjs', bin('quickjs')), flags: ['--help'] },
    v8: { label: 'V8', mode: 'native shell',
      file: firstAvailable(process.env.D8, 'd8', bin('v8')), flags: ['--version'] },
    sm: { label: 'SpiderMonkey', mode: 'native shell',
      file: firstAvailable(process.env.SM, 'sm', bin('sm')), flags: ['--version'] },
    jsc: { label: 'JavaScriptCore', mode: 'native shell',
      file: firstAvailable(process.env.JSC, 'jsc', bin('jsc'), systemJsc) },
  };
  for (const name of selected) {
    const entry = engines[name];
    assert(entry.file, `No executable for ${entry.label}. See tools/js-bench/README.md.`);
    if (name === 'mac') assert(require('../../mac/build').enabled,
      'The native Forth browser needs Apple Silicon with TCG unset.');
    if (name === 'arm') assert(process.platform === 'darwin' && process.arch === 'arm64',
      'The existing ARM Forth test boot uses QEMU HVF on Apple ARM64. Select shell engines on other hosts.');
    if (entry.flags) {
      const probe = spawnSync(entry.file, entry.flags, { encoding: 'utf8', timeout: 10000 });
      entry.version = (probe.stdout || probe.stderr || '').trim().split('\n')[0] || 'version unavailable';
      delete entry.flags;
    }
    if (name === 'jsc') entry.version = entry.file.startsWith(jsvu + path.sep) && revisions.javascriptcore
      ? `jsvu WebKit revision ${revisions.javascriptcore}` : 'shell does not expose a version';
    if (name === 'sm' && entry.file.startsWith(jsvu + path.sep) && revisions.spidermonkey) {
      entry.version += ` (jsvu ${revisions.spidermonkey})`;
    }
  }
  return Object.fromEntries(selected.map(name => [name, engines[name]]));
}

function makeArmMirror(dir) {
  const mirror = path.join(dir, 'arm');
  const boot = path.join(repo, 'build/bootvm64');
  assert(fs.existsSync(boot), 'Missing build/bootvm64. Run ./build.sh in the project first.');
  fs.mkdirSync(path.join(mirror, 'build'), { recursive: true });
  fs.mkdirSync(path.join(mirror, 'test'));
  fs.mkdirSync(path.join(mirror, 'tools'));
  for (const name of ['forth', 'web']) fs.cpSync(path.join(repo, name), path.join(mirror, name), { recursive: true });
  fs.copyFileSync(path.join(repo, 'tools/cross.js'), path.join(mirror, 'tools/cross.js'));
  for (const name of fs.readdirSync(path.join(repo, 'test')).filter(name => name === 'ends.js' || /^js262(?:-[\w-]+)?\.(?:js|txt)$/.test(name))) {
    fs.copyFileSync(path.join(repo, 'test', name), path.join(mirror, 'test', name));
  }
  fs.copyFileSync(boot, path.join(mirror, 'build/bootvm64'));
  return mirror;
}

async function runArm(mirror, script) {
  const startedIn = process.cwd();
  try {
    process.chdir(mirror);
    const { boot } = require(path.join(mirror, 'test/js262.js'));
    const words = `VARIABLE JSBENCH-START
: JSBENCH-NOW TICKS JSBENCH-START @ - U>F HZ U>F F/ 0 408F4000 F* F>V ;
: JSBENCH
  DATA 1000000 + 2000000 JS-OPEN 1D4C0 JS-LIMIT
  TICKS JSBENCH-START ! S" jsBenchNow" 0 ['] JSBENCH-NOW JS-GLOBAL METHOD
  DATA ${Buffer.byteLength(script).toString(16).toUpperCase()} JS-RUN
  0= IF ." JSBENCH-ERROR " THEN JS> JS-SAY CR ;
JSBENCH`;
    return await boot('arm', words, Buffer.from(script), () => {}, 90000);
  } finally { process.chdir(startedIn); }
}

function integer(value, name, lo, hi) {
  const n = Number(value);
  assert(Number.isInteger(n) && n >= lo && n <= hi, `--${name} must be an integer from ${lo} to ${hi}`);
  return n;
}

async function main() {
  const { values } = parseArgs({ options: {
    engines: { type: 'string', default: 'mac,qjs,v8,sm,jsc' },
    rounds: { type: 'string', default: '3' },
    samples: { type: 'string', default: '7' },
    'min-ms': { type: 'string', default: '40' },
  } });
  const selected = values.engines.split(',');
  assert(selected.length === new Set(selected).size && selected.every(id => ['mac', 'arm', 'qjs', 'v8', 'sm', 'jsc'].includes(id)),
    '--engines expects a comma-separated selection from mac,arm,qjs,v8,sm,jsc');
  const rounds = integer(values.rounds, 'rounds', 1, 9);
  const options = { samples: integer(values.samples, 'samples', 3, 31), minMs: integer(values['min-ms'], 'min-ms', 5, 200) };
  const revision = execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: repo, encoding: 'utf8' }).trim();
  const engines = engineInfo(selected, revision);
  const runsRoot = path.join(repo, 'build/js-bench');
  fs.mkdirSync(runsRoot, { recursive: true });
  const outDir = fs.mkdtempSync(path.join(runsRoot, 'run-'));
  const mirror = selected.includes('arm') ? makeArmMirror(outDir) : null;
  const script = `globalThis.JS_BENCH_OPTIONS = ${JSON.stringify(options)};\n${fixture}`;
  const scriptFile = path.join(outDir, 'shell.js');
  fs.writeFileSync(scriptFile, script + '\nif (typeof quit === "function") quit(0);\n');

  const host = { platform: process.platform, release: os.release(), arch: process.arch, cpu: os.cpus()[0]?.model };
  const source = {
    revision,
    trackedChanges: execFileSync('git', ['diff', '--name-only', 'HEAD', '--', 'forth', 'web', 'mac',
      'test/js262.js', 'test/pageinside.js', 'tools/js-bench'],
      { cwd: repo, encoding: 'utf8' }).trim().split('\n').filter(Boolean),
    fixtureSha256: createHash('sha256').update(fixture).digest('hex'),
  };
  const results = [];
  const report = { host, source, options, engines, results };
  const save = (name, data) => fs.writeFileSync(path.join(outDir, name), JSON.stringify(data, null, 2) + '\n');
  let reference;
  console.log(`${host.cpu} — ${host.platform} ${host.release}, ${host.arch}`);
  for (const [name, engine] of Object.entries(engines)) console.log(`${name}: ${engine.label}, ${engine.version}, ${engine.mode}`);
  console.log(`Results: ${path.relative(repo, outDir)}`);
  for (let round = 0; round < rounds; round++) {
    const offset = round % selected.length;
    const order = selected.slice(offset).concat(selected.slice(0, offset));
    for (const name of order) {
      let output;
      if (name === 'arm') output = await runArm(mirror, script);
      else {
        const args = name === 'mac'
          ? [require.resolve('../../test/pageinside'), '--mac', '--js-bench', String(options.samples), String(options.minMs)]
          : [scriptFile];
        const proc = spawnSync(engines[name].file, args, { encoding: 'utf8', cwd: repo, timeout: 150000 });
        output = (proc.stdout || '') + (proc.stderr || '');
        fs.writeFileSync(path.join(outDir, `${round + 1}-${name}.log`), output);
        if (proc.error) throw proc.error;
        assert.equal(proc.status, 0, `${name} failed.\n${output.slice(-1500)}`);
      }
      if (name === 'arm') fs.writeFileSync(path.join(outDir, `${round + 1}-${name}.log`), output);
      const captures = parseCapture(output, name);
      assert.equal(captures.length, 1, `${name} did not return exactly one result`);
      const result = captures[0], work = identity(result, name);
      if (reference) assert.deepEqual(work, reference, `${name} mismatched work or checksums`);
      else reference = work;
      assert.equal(result.samples, options.samples);
      assert.equal(result.minMs, options.minMs);
      results.push({ round: round + 1, engine: name, ...result });
      save('results.json', report);
      console.log(`round ${round + 1} ${name} checked (${result.clock})`);
    }
  }

  const capture = process.env.JS_PHONE_CAPTURE;
  if (capture) {
    const combined = addPhone(report, [capture], process.env.JS_PHONE_DEVICE, process.env.JS_PHONE_BUILD);
    save('combined.json', combined);
    console.log('\n' + format(combined));
  } else {
    console.log('\n' + format(report));
  }
}

main().catch(error => { console.error(error.message); process.exitCode = 1; });
