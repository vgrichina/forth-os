#!/usr/bin/env node
// node mac/run.js [files.fth ...] [-e 'Forth source']
// A clean image for each invocation. The interactive console owns its echo.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const mac = require('./build');
const args = process.argv.slice(2);
const evalAt = args.indexOf('-e');
if (args.includes('--help') || evalAt !== -1 && evalAt !== args.length - 2) {
  console.log("node mac/run.js [files.fth ...] [-e 'Forth source']");
  process.exit(args.includes('--help') ? 0 : 2);
}
const files = args.slice(0, evalAt < 0 ? args.length : evalAt).map(f => path.resolve(f));
process.chdir(path.resolve(__dirname, '..'));
mac.build();
const dir = fs.mkdtempSync('build/mac/run-');
const tty = process.stdin.isTTY && evalAt < 0;
try {
  const source = (name, text) => {
    const p = dir + '/' + name + '.fth';
    fs.writeFileSync(p, text + '\n', 'latin1');
    return p;
  };
  // A mistake while loading a file must fail the command instead of
  // going silently into the REPL. Restore normal errors for interactive use.
  const before = source('begin', "DECIMAL ' MAC-ERR 'ERR !");
  const last = source('end', evalAt < 0 ? "' ERROR 'ERR !" : args.at(-1) + '\nCR BYE');
  // The ROM directory uses 8.3 names. CLI files may have long paths and
  // need a final newline to keep adjacent sources from joining tokens.
  const inputs = files.map((file, i) => source('src' + i, fs.readFileSync(file, 'latin1')));
  mac.image(dir + '/forth.img', [before, ...inputs, last]);
  if (tty) process.stdin.setRawMode(true);
  const run = spawnSync(mac.host, [dir + '/forth.img'], {stdio: 'inherit'});
  if (run.error) throw run.error;
  if (run.signal) console.error('Forth stopped with ' + run.signal);
  process.exitCode = run.status ?? 1;
} finally {
  if (tty) process.stdin.setRawMode(false);
  fs.rmSync(dir, { recursive: true, force: true });
}
