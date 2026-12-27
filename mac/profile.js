// Collect a native page profile from a trusted offline Wine fixture. Run
// the symbol walks only after stopping the timer, while the page is alive.
'use strict';
const fs = require('node:fs');
const {report} = require('../tools/wasm-bench/page-sample');

module.exports = ({add, say, hex}) => {
  const phase = process.env.MAC_PROFILE;
  if (!phase) return () => {};
  if (!require('./build').enabled || !['app', 'play'].includes(phase))
    throw Error('MAC_PROFILE=app or play needs the Apple Silicon page runner');
  let started = false;
  return event => {
    if (event === phase) {
      say('0 P1 @ I# @ 6 MAC-OP DROP', '');
      started = true;
    }
    if (event !== 'stop') return;
    if (!started) throw Error('MAC_PROFILE=play needs --minesweeper or --quake2 --gameplay');
    const root = 'build/wasm-bench';
    fs.mkdirSync(root, {recursive: true});
    const dir = fs.mkdtempSync(root + '/mac-');
    const write = (name, data) => fs.writeFileSync(dir + '/' + name, data, 'latin1');
    const assembly = fs.readFileSync('tools/wasm-calls.s', 'latin1')
      .replace(/^\.ifdef MAC_HOST\n([\s\S]*?)(?:^\.else\n[\s\S]*?)?^\.endif$/gm, '$1');
    write('wasm-calls.s', assembly);
    say('0 P1 @ I# @ 7 MAC-OP DROP', {test(data) {
      write('sample.log', data + '\n');
      if (data.includes('Sample buffer full')) console.warn('Profile truncated after 131072 samples');
      return /^N64 [1-9A-F]/m.test(data);
    }});
    const symbols = add(fs.readFileSync('tools/wasm-bench/page-symbols.fth'));
    // Allow a single large symbol dump after the measured workload.
    say(`800000 0 P1 @ BUDGET-INSIDE ${hex(symbols)} FILE# P1 @ GIVE`, '');
    say('S" HEX WSP-RANGES WSP-TABLES 0 WF-FUNC# @ WSP-W 0 100000 WSP-J CODE-LATEST @ 100000 WSP-H LATEST @ 100000 WSP-N WSP-RANGES" P1 @ GIVE', {test(data) {
      write('symbols.log', data + '\n');
      const text = report(dir);
      write('report.txt', text);
      console.log(dir + '/report.txt\n' + text.split('\n').slice(0,6).join('\n'));
      return (data.match(/^R64 .* 0 *$/gm) || []).length === 2;
    }});
  };
};
