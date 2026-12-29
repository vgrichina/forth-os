'use strict';
// Apple Silicon target of the Forth cross builder. Only transform the CPU
// parts of named system sources. Page data and users' input are opaque.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');

function assemble(dir) {
  const obj = dir + '/words.o';
  execFileSync('clang', ['-arch', 'arm64', '-c', 'mac/words.s', '-o', obj]);
  const read = (tool, option) => execFileSync(tool, [option, obj], { encoding: 'utf8' });
  const text = read('otool', '-t').trim().split('\n').slice(2)
    .flatMap(row => row.trim().toUpperCase().split(/\s+/).slice(1));
  assert(text.length && text.every(op => /^[0-9A-F]{8}$/.test(op)));
  const symbols = Object.fromEntries([...read('nm', '-n').matchAll(/^([0-9a-f]+) t (\w+)$/gm)]
    .map(([, at, label]) => [label, parseInt(at, 16) / 4]));
  const entries = ['js_guard_core', 'js_guard_resume', 'native_call', 'mac_thread', 'mac_fly', 'mac_ind', 'mac_ind_tail'];
  return Object.fromEntries(entries.map((name, i) => {
    assert(Number.isInteger(symbols[name]), 'Missing mac/words.s symbol ' + name);
    const ops = text.slice(symbols[name], symbols[entries[i + 1]]);
    assert(ops.length && (name !== 'mac_thread' || ops.length === 15 && ops[14] === '00000000'));
    return [name, ops.join(' ').replace(/((?:\w+ ){9})/g, '$1\n  ')];
  }));
}

function change(source, pattern, replacement) {
  const result = source.replace(pattern, replacement);
  assert(result !== source, 'ARM64 source changed. Check the Mac translation of ' + pattern);
  return result;
}

function arm64() {
  // Keep the ordinary RAM primitives, counters and compiler. The VM
  // provides SYNC even before it publishes the very first CODE word.
  const arm = fs.readFileSync('forth/arm64.fth', 'latin1');
  const core = change(arm, /\\ The VM has turned[^]*?(?=: CODE     CODE LATEST)/,
    ": MAC-ERR 1C EXECUTE ; ' MAC-ERR 'ERR !\n: SYNC 18 EXECUTE ;\n");
  return change(change(core, /\\ --- exceptions[^]*/, ''), /^CODE ORIGIN .*$/m, '40081000 CONSTANT ORIGIN');
}

function links(s, words) {
  // Keep one cell per saved return address. Signed offsets from X25
  // include the negative one for EXIT in the VM below the image.
  s = change(s, /B81FCF1E( ,)?/g, '4B1903DE$1 B81FCF1E$1');
  s = change(s, /B840471E( ,)?/g, 'B840471E$1 8B3EC33E$1');
  s = change(s, /^CODE THREAD\b[^;]*;/m, 'CODE THREAD ' + words.mac_thread + ' ;');
  return change(s, "' BACK ' THREAD 38 + !", "' BACK ' THREAD 3C + !");
}

function stitch(words) {
  let s = links(fs.readFileSync('forth/stitch64.fth', 'latin1'), words);
  s = change(s, "' BACK ' LET-TICK 18 + !", "' BACK ' LET-TICK 1C + !");
  s = change(s, 'D13C029E', 'D13C033E'); // EXIT relative to the executable view
  // The VM's @ and ! form a full host address from a signed offset.
  s = change(s, /0B160296/g, '8B36C296');
  s = change(s, /0B160281/g, '8B36C281');
  // Constant addresses are relative to RAM. Use ADD (page immediate)
  // where it fits, otherwise the ordinary literal plus load or store.
  s = change(s, /: PAGES .*?\n.*\n/, ': PAGES DUP C RSHIFT A LSHIFT SWAP 1000000 U< ;\n');
  s = change(s, /90000016/g, '91400296');
  return change(s, /90000001/g, '91400281');
}

function javascript(name, s, words) {
  if (name === 'jsarm') {
    s = links(s, words);
    s = change(s, /^CODE NATIVE-CALL-ARM\b[^;]*;/m, 'CODE NATIVE-CALL-ARM ' + words.native_call + ' ;');
    s = change(s, /^: ADRP, .*$/m, ': ADRP, -1000 AND OVER SWAP MOVW, DUP ADDR, ;');
    s = change(s, /8B090289(?=\s+D61F0120)/g, '8B090329');
  } else {
    s = change(s, /^CODE JS-GUARD-CORE\b[^;]*;/m, 'CODE JS-GUARD-CORE ' + words.js_guard_core + ' ;');
    s = change(s, /^CODE JS-GUARD-RESUME\b[^;]*;/m, 'CODE JS-GUARD-RESUME ' + words.js_guard_resume + ' ;');
  }
  // Only the indirect branches to JS slow paths use the executable
  // base. Ordinary data addresses in the same register stay on X20.
  s = change(s, /8B110291(?=\s+(?:91001231\s+)?D6[13]F0220)/g, '8B110331');
  return change(s, /8B314291(?=\s+(?:(?:91001231|B84046F6)\s+)?D61F0220)/g, '8B314331');
}

function wasm(s) {
  // X18 belongs to Darwin. The atomic emitter already saves/restores a
  // scratch register. Use X19 there, X21 for the chain memory base.
  return s.replace(/\b(F81F8F|F901E8|F84087|F941E8)12\b/g, (_, prefix) => prefix + '13')
    .replace(/\b([024][BA]00023)2\b/g, (_, prefix) => prefix + '3')
    .replace('12 WF-RMW-STORE', '13 WF-RMW-STORE')
    .replace('8B204250', '8B2042B0').replace('204A40 ELSE 2048C0', '204AA0 ELSE 2048C0')
    .replace('AA1203F0 WF-EMIT', 'AA1503F0 WF-EMIT');
}

function adapt(name, s, words) {
  if (name === 'native64') s = change(s, '0B160280 79C00016', '8B36C280 79C00016');
  if (name === 'js64' || name === 'jsarm') s = javascript(name, s, words);
  if (name === 'wasm') s = wasm(s);
  if (name === 'wabridge') {
    s = change(s, /^CODE WB-FLY\b[^;]*;/m, 'CODE WB-FLY ' + words.mac_fly + ' ;');
    s = change(s, /^CODE WB-IND\b[^;]*;/m, 'CODE WB-IND ' + words.mac_ind + ' ;');
    s = change(s, /^CODE WB-IND-TAIL\b[^;]*;/m, 'CODE WB-IND-TAIL ' + words.mac_ind_tail + ' ;');
  }
  if (name === 'test') {
    // Two low-level Wasm fixtures supply their own chain entry.
    s = s.replace(/^CODE [LW]C-CALL\b[^;]*;/gm, body => body.replace('A9BF4F12', 'A9BF4F1F')
      .replace('A8C14F12', 'A8C14F1F').replace('29405E72 8B120292', '29405E75 8B150295')
      .replace('8B100290', '8B100330'));
  }
  // macOS already enables FP/NEON in user processes.
  return s.replace(/^CODE (V-ON|FP-ON|FLOATS-ON|WA-ENABLE-FP|ENABLE-FP|ENABLE-SIMD) (?:D2A00600|D5381040 B26C0400) D5181040 D5033FDF ;/gm, ': $1 ;')
    .replace(/^(CODE V-WIPE\s+)D2A00600 D5181040 D5033FDF/m, '$1');
}

module.exports = { assemble, arm64, stitch, adapt };
