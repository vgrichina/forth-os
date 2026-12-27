'use strict';

const assert = require('node:assert/strict');
const { execFileSync, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const repo = path.resolve(__dirname, '../..');
const jsvu = path.join(os.homedir(), '.jsvu');

function firstAvailable(...candidates) {
  return candidates.find(file => {
    if (!file) return false;
    if (file.includes(path.sep)) return fs.existsSync(file);
    return (process.env.PATH || '').split(path.delimiter).some(dir => fs.existsSync(path.join(dir, file)));
  });
}

function engineInfo(selected, revision, language = 'JS') {
  let revisions = {};
  try { revisions = JSON.parse(fs.readFileSync(path.join(jsvu, 'status.json'), 'utf8')); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  const bin = name => path.join(jsvu, 'bin', name);
  const systemJsc = '/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc';
  const engines = {
    mac: { label: 'Forth ' + language, mode: 'native ARM64 browser page', file: process.execPath, version: revision },
    arm: { label: 'Forth ' + language, mode: 'ARM64 QEMU guest, Apple HVF',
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

function integer(value, name, lo, hi) {
  const n = Number(value);
  assert(Number.isInteger(n) && n >= lo && n <= hi, `--${name} must be an integer from ${lo} to ${hi}`);
  return n;
}

function hostInfo() {
  return { platform: process.platform, release: os.release(), arch: process.arch, cpu: os.cpus()[0]?.model };
}

function git(...args) {
  return execFileSync('git', args, { cwd: repo, encoding: 'utf8' }).trim();
}

function runNative(engine, args, logFile) {
  const proc = spawnSync(engine.file, args, { encoding: 'utf8', cwd: repo, timeout: 150000 });
  const output = (proc.stdout || '') + (proc.stderr || '');
  fs.writeFileSync(logFile, output);
  if (proc.error) throw proc.error;
  assert.equal(proc.status, 0, `${engine.label} failed.\n${output.slice(-1500)}`);
  return output;
}

module.exports = { repo, engineInfo, hostInfo, git, integer, runNative };
