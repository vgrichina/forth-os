'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { holder } = require('../port');
const { repo } = require('./engines');

// Reuse the phone's existing page mould. Each measurement starts with an
// empty JS heap and ends by releasing the entire disposable page.
module.exports = function preparePhone(lock, out, script) {
  if (holder() !== lock) throw Error('Reserve the phone with tools/phone.js lock first');
  const tool = (name, ...args) => execFileSync(process.execPath, ['tools/' + name + '.js', ...args],
    { cwd: repo, timeout: 150000, encoding: 'latin1' });
  const run = (...lines) => tool('phone', 'run', lock, '-t', '120', ...lines);
  const blank = path.join(out, 'blank.htm');
  fs.writeFileSync(blank, '<!doctype html><title>JS benchmark</title>');
  if (/\n(?:-1|FFFFFFFF)  ok/.test(run('HEX S" PHONE-JS-PAGE" FIND 0= .')))
    run('tools/phone-js-test.fth');
  assert.match(run('HEX PHONE-JS-BOX @ .'), /\n0  ok/, 'An existing phone test page is in use');
  tool('send', '-n', lock, blank + '=/web/phone-js-test.htm', script + '=/web/js-bench-kernels.js');
  return function measure(...after) {
    assert.match(run('HEX PHONE-JS-BOX @ .'), /\n0  ok/, 'An existing phone test page is in use');
    try {
      return run('HEX S" https://example.invalid/bench/" PHONE-JS-PAGE',
        'S" HEX 1D4C0 SPENT !" PHONE-JS-BOX @ S" GIVE" PHONE-JS-WEB',
        'S" /web/js-bench-kernels.js" RESOLVE FETCH PHONE-JS-BOX @ S" SCRIPT>" PHONE-JS-WEB PHONE-JS-OK',
        ...after);
    } finally {
      run('HEX PHONE-JS-CLOSE');
    }
  };
};
