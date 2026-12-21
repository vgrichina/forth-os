// What a test has started ends with it: on errors, and when a time limit or Ctrl-C ends the test. Required before child_process
const child = require('child_process'), spawn = child.spawn, alive = new Set();
child.spawn = (...a) => { const q = spawn(...a); alive.add(q); q.on('exit', () => alive.delete(q)); return q; };
process.on('exit', () => { for (const q of alive) q.kill('SIGKILL'); });
for (const [s, n] of [['SIGTERM', 143], ['SIGINT', 130], ['SIGHUP', 129]]) process.on(s, () => process.exit(n));
