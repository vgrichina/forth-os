#!/usr/bin/env node
// Run selected inline DOM fixtures in isolated pages on the booted phone.
// Start at the Forth prompt with /web.fth loaded and reserve the USB line:
//   node tools/phone.js lock WEB
//   node tools/phone-js-test.js WEB encoding tree validity
//   node tools/phone.js unlock WEB
//   node tools/phone-js-test.js --list
// Compares the console with test/dom/chrome.json. The temporary RAM-disk
// file /web/phone-js-test.htm is reused for each fixture. Each test page
// is closed by the harness, and its queued network requests stay inside.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawnSync } = require('child_process');
const pages = require('../test/dom/pages.js');
const chrome = require('../test/dom/chrome.json');
const root = path.join(__dirname, '..');
const supported = ['encoding', 'tree', 'html', 'find', 'events', 'walk', 'forms', 'forawait', 'validity', 'canvas'];

function compare(name, transcript) {
  const lines = transcript.replace(/\r/g, '').split('\n');
  const start = lines.indexOf('PHONE-JS-TEST-BEGIN ' + name);
  const end = lines.indexOf('PHONE-JS-TEST-END', start + 1);
  if (start < 0 || end < 0) return 'the page did not complete';
  const got = lines.slice(start + 1, end);
  const want = chrome[name].log;
  const count = Math.max(got.length, want.length);
  for (let i = 0; i < count; i++) {
    if (got[i] !== want[i]) {
      return `line ${i + 1} expected ${JSON.stringify(want[i])}, got ${JSON.stringify(got[i])}`;
    }
  }
}

function phone(tool, args) {
  const result = spawnSync(process.execPath, ['tools/' + tool + '.js', ...args], {
    cwd: root,
    encoding: 'utf8',
  });
  if (result.error) throw result.error;
  if (result.status !== 0) throw Error((result.stderr + result.stdout).trim() || tool + ' did not finish');
  return result.stdout;
}

function test(lock, names) {
  const run = ['run', lock, '-t', '24'];
  const probe = phone('phone', [...run, 'HEX S" IN-WEB" FIND 0= .']);
  if (!/\n0  ok\r?\n/.test(probe)) throw Error('Load /web.fth at the phone’s Forth prompt first');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'forth-phone-js-'));
  const file = path.join(dir, 'page.htm');
  try {
    phone('phone', [...run, 'tools/phone-js-test.fth']);
    let failed = 0;
    for (const name of names) {
      fs.writeFileSync(file, pages.find(page => page.name === name).html);
      phone('send', ['-n', lock, file + '=/web/phone-js-test.htm']);
      const command = `HEX ." PHONE-JS-TEST-BEGIN ${name}" CR S" http://127.0.0.1:1234/${name}/" PHONE-JS-TEST ." PHONE-JS-TEST-END" CR`;
      const problem = compare(name, phone('phone', [...run, command]));
      if (problem) {
        failed++;
        console.log('FAIL', name, problem);
      } else {
        console.log('ok  ', name, chrome[name].log.length, 'console lines');
      }
    }
    return failed ? 1 : 0;
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

if (require.main === module) {
  const [lock, ...names] = process.argv.slice(2);
  try {
    if (lock === '--list' && !names.length) console.log(supported.join('\n'));
    else if (!lock || !names.length || lock.startsWith('-') || names.some(name => !supported.includes(name))) {
      console.error('Usage: node tools/phone-js-test.js LOCK PAGE [PAGE ...]');
      console.error('Use --list for the available pages.');
      process.exitCode = 2;
    } else {
      process.exitCode = test(lock, names);
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}

module.exports = { compare };
