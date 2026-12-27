'use strict';

const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const objdump = '/opt/homebrew/opt/binutils/bin/gobjdump';

function disassemble(buffer) {
  assert.ok(Buffer.isBuffer(buffer) && buffer.length % 4 === 0, 'Expected whole ARM64 instruction words');
  if (!buffer.length) return [];
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wasm-bench-code-'));
  try {
    const file = path.join(dir, 'code.bin');
    fs.writeFileSync(file, buffer);
    const output = execFileSync(process.env.OBJDUMP || objdump, ['-D', '-z', '-b', 'binary', '-m', 'aarch64', '-EL', file], {
      encoding: 'utf8', timeout: 30000, maxBuffer: 16 * 1024 * 1024,
    });
    const code = [...output.matchAll(/^[ \t]*([\da-f]+):[ \t]+([\da-f]{8})[ \t]+([^\r\n]+)$/gim)]
      .map(([, address, hex, instruction], index) => {
        const offset = Number.parseInt(address, 16);
        assert.equal(offset, index * 4, 'Disassembly offsets must cover the function from entry');
        assert.equal(Number.parseInt(hex, 16), buffer.readUInt32LE(offset), 'Disassembled word differs from captured bytes');
        const [mnemonic, ...operands] = instruction.trim().split(/\s+/);
        const text = operands.length ? mnemonic.padEnd(7) + ' ' + operands.join(' ') : mnemonic;
        return { offset, text, hex: hex.toLowerCase() };
      });
    assert.equal(code.length * 4, buffer.length, 'Disassembly did not cover the captured function');
    return code;
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

function instruction(row) {
  const [op, ...parts] = row.text.split(/\s*\/\/|\s*;\s*/, 1)[0].trim().split(/\s+/);
  const args = parts.join(' ');
  const immediate = args.match(/(?:^|,\s*)0x([\da-f]+)$/i);
  return { row, op, args, target: immediate ? Number.parseInt(immediate[1], 16) : null };
}

function pointer(rows, offset) {
  const lo = rows.get(offset)?.row.hex;
  const hi = rows.get(offset + 4)?.row.hex;
  return lo && hi ? BigInt(`0x${hi}${lo}`) : null;
}

// The SpiderMonkey captures retain absolute jump-table literals. Confirm
// each entry before recovering indirect edges from the relocated listing.
function dispatchTable(rows, branch, engine) {
  const at = offset => rows.get(offset);
  const pc = branch.row.offset;
  if (engine === 'phone' && branch.args === 'x16') {
    // Forth emits three B instructions adjacent to BR plus a default.
    const compare = at(pc - 16), skip = at(pc - 12), adr = at(pc - 8), add = at(pc - 4);
    const selector = compare?.args.match(/^(w\d+), #0x3$/)?.[1];
    const entries = [4, 8, 12].map(delta => pc + delta);
    if (!selector || compare.op !== 'cmp' || skip?.op !== 'b.cs' || skip.target !== pc + 16 ||
        adr?.op !== 'adr' || adr.target !== pc + 4 || !adr.args.startsWith('x16, ') ||
        add?.op !== 'add' || add.args !== `x16, x16, ${selector}, uxtw #2` ||
        !entries.every(x => at(x)?.op === 'b' && rows.has(at(x).target))) return null;
    return { entries };
  }
  if (engine === 'ion' && branch.args === 'x16' && at(pc - 12)?.op === 'b.cs') {
    const limit = at(pc - 16);
    const load = at(pc - 8);
    const selector = limit?.args.match(/^w(\d+), #0x3$/)?.[1];
    const baseRegister = load?.args.match(/^x(\d+), 0x[\da-f]+$/i)?.[1];
    const indexed = at(pc - 4);
    if (limit?.op !== 'cmp' || load?.op !== 'ldr' || !selector || !baseRegister || indexed?.op !== 'ldr' ||
        indexed.args !== `x16, [x${baseRegister}, x${selector}, lsl #3]`) return null;
    const literal = pointer(rows, load.target);
    if (literal === null) return null;
    const exits = [...rows.values()].filter(info => info.row.offset > pc && info.op === 'b' && info.target < pc).slice(0, 3);
    if (exits.length !== 3 || !exits.every(exit => exit.target === exits[0].target)) return null;
    const entries = [pc + 4, exits[0].row.offset + 4, exits[1].row.offset + 4];
    for (const offset of rows.keys()) {
      if (offset <= exits[2].row.offset) continue;
      const base = literal - BigInt(offset);
      if (entries.every((entry, index) => pointer(rows, offset + 8 * index) === base + BigInt(entry))) {
        return { entries, data: offset };
      }
    }
  }
  if (engine === 'baseline' && branch.args === 'x15') {
    const adr = at(pc - 12);
    const range = [...rows.values()].find(info => info.op === 'b.cc' && info.target === pc - 12);
    if (adr?.op !== 'adr' || !adr.args.startsWith('x15, ') || !range) return null;
    const limit = at(range.row.offset - 4);
    const selector = limit?.args.match(/^w(\d+), #0x3$/)?.[1];
    if (limit?.op !== 'cmp' || !selector || at(pc - 8)?.op !== 'add' ||
        at(pc - 8).args !== `x15, x15, x${selector}, lsl #3` || at(pc - 4)?.op !== 'ldr' ||
        at(pc - 4).args !== 'x15, [x15]') return null;
    const entries = [8, 12, 16].map(delta => range.row.offset + delta);
    const data = adr.target;
    const first = pointer(rows, data);
    if (first !== null && entries.every((entry, index) => at(entry)?.op === 'b' && at(entry).target > pc &&
        pointer(rows, data + 8 * index) === first + BigInt(entry - entries[0]))) {
      return { entries, data };
    }
  }
  return null;
}

function collect(seed, edges, blocked = null) {
  const seen = new Set();
  const pending = [seed];
  while (pending.length) {
    const offset = pending.pop();
    if (seen.has(offset) || offset === blocked) continue;
    seen.add(offset);
    for (const next of edges.get(offset) ?? []) pending.push(next);
  }
  return seen;
}

const conditional = /^(?:b\.[a-z]+|cbn?z|tbn?z)$/;
const stops = /^(?:ret|retaa|retab|eret|br|braa|brab|brk|hlt|udf|\.inst|\.word)$/;

function v8Poll(rows, info) {
  const pc = info.row.offset;
  const previous = rows.get(pc - 4);
  const register = previous?.args.match(/^(w\d+), \[x26, #-207\]$/)?.[1];
  if (info.op !== 'cbnz' || previous?.op !== 'ldurb' || !register || !info.args.startsWith(register + ', ')) return false;
  let called = false;
  for (let offset = info.target; rows.has(offset); offset += 4) {
    const slow = rows.get(offset);
    if (slow.op === 'b') return called && slow.target === pc + 4;
    if (stops.test(slow.op) || conditional.test(slow.op)) break;
    if (slow.op === 'bl') called = true;
  }
  return false;
}

function checkedNaNPath(rows, info) {
  const compare = rows.get(info.row.offset - 4);
  const target = info.target;
  const quiet = rows.get(target + 4);
  return info.op === 'b.vs' && compare?.op === 'fcmp' && /^(\w+), \1$/.test(compare.args) &&
    rows.get(target)?.op === 'fmov' && quiet?.op === 'orr' && /#0x7f(?:c00000|f8000000000000)$/.test(quiet.args) &&
    rows.get(target + 8)?.op === 'fmov' && rows.get(target + 12)?.op === 'b';
}

function wabtTrapCall(rows, info) {
  const parameter = rows.get(info.row.offset - 4);
  return info.op === 'bl' && info.target !== null && !rows.has(info.target) &&
    parameter?.op === 'mov' && /^w0, #0x[158]$/.test(parameter.args);
}

function markLoops(code, engineId, kernelIndex) {
  const rows = new Map(code.map(row => [row.offset, instruction(row)]));
  const edges = new Map();
  const reverse = new Map(code.map(row => [row.offset, []]));
  const direct = [];
  const polls = [];
  const notes = [];
  let foundTable = false;
  let foundNaNPath = false;
  const wabt = engineId === 'checked' || engineId === 'wasm2c';
  const last = [...rows.values()].findLast(info => info.op !== 'nop');
  const trapTarget = wabt && last && wabtTrapCall(rows, last) ? last.target : null;
  for (const [offset, info] of rows) {
    const { op, target, row } = info;
    const next = [];
    // WABT's trap helper cannot return to the next instruction. gobjdump
    // has only the sliced caller bytes, so the linked symbol is absent.
    const wabtTrap = trapTarget !== null && target === trapTarget && wabtTrapCall(rows, info);
    if (wabtTrap) row.note = 'WABT trap call';
    if (op !== 'b' && !stops.test(op) && !wabtTrap && rows.has(offset + 4)) next.push(offset + 4);
    if (op === 'b' || conditional.test(op)) {
      const nanPath = engineId === 'checked' && kernelIndex === 6 && checkedNaNPath(rows, info);
      const poll = engineId === 'v8' && v8Poll(rows, info);
      if (nanPath || poll) {
        rows.get(target).row.note = nanPath ? 'Out-of-line NaN handling for this float comparison' : 'Out-of-line runtime poll handler';
        if (poll) polls.push(rows.get(offset - 4).row);
        foundNaNPath ||= nanPath;
      } else if (rows.has(target)) {
        next.push(target);
        if (target < offset) direct.push([offset, target]);
      }
    }
    if (op === 'br' && kernelIndex < 3) {
      const table = dispatchTable(rows, info, engineId);
      if (table) {
        next.push(...table.entries);
        row.note = 'Indirect dispatch through the three-entry jump table';
        if (table.data !== undefined) rows.get(table.data).row.note = 'Start of the jump-table literal data';
        foundTable = true;
      }
    }
    if ((engineId === 'ion' || engineId === 'baseline') && op === 'ldr' && info.args === 'w16, [x23, #56]') {
      const test = rows.get(offset + 4);
      const trap = test?.op === 'cbz' ? offset + 8 : test?.target;
      if (test && /^cbn?z$/.test(test.op) && test.args.startsWith('w16, ') && rows.get(trap)?.row.hex === 'd4a00000') {
        polls.push(row);
        rows.get(trap).row.note = 'Interrupt slow path';
      }
    }
    edges.set(offset, next);
    for (const successor of next) reverse.get(successor).push(offset);
  }

  const reachable = collect(0, edges);
  for (const [source, target] of direct) {
    if (!reachable.has(source)) continue;
    // Require a path back from the earlier target. This excludes returns,
    // backward jumps into epilogues, and unreachable literal words.
    const forward = collect(target, edges);
    if (!forward.has(source)) continue;
    const backward = collect(source, reverse);
    for (const offset of forward) if (backward.has(offset)) rows.get(offset).row.hot = true;
    if (!collect(0, edges, target).has(source)) rows.get(source).row.note ||= `Loop backedge to +0x${target.toString(16).padStart(4, '0')}`;
  }

  if (!code.some(row => row.hot)) return ['The captured listing has no statically verified loop backedge.'];
  if (kernelIndex < 3) notes.push('Shading covers all three dispatch cases. The dispatch sequence executes once per selected operation.');
  if (foundTable && engineId !== 'phone') notes.push('The jump-table entries resolve to the add, XOR, and guest jump paths. The full listing also contains literal data.');
  if (polls.some(row => row.hot)) {
    for (const row of polls) if (row.hot) row.note ||= 'Loop interrupt poll';
    notes.push('Loop highlighting includes the interrupt poll on the ordinary path. Runtime handlers are shown outside the hot loop.');
  }
  if (engineId === 'checked') {
    // The branch itself stays in the loop even when its trap target is cold.
    const bounds = [...rows.values()].find(({ row, op, target }) => row.hot && conditional.test(op) &&
      rows.get(target)?.op === 'mov' && rows.get(target)?.args === 'w0, #0x1' && rows.get(target + 4)?.target === trapTarget);
    if (bounds) {
      bounds.row.note ||= 'Branch on the linear-memory bounds check';
      notes.push('The loop includes explicit linear-memory bounds checks. WABT trap calls remain in the whole-word listing.');
    }
  }
  if (kernelIndex === 3) notes.push('The loop checks segment wrap and the device aperture. The early-exit path records the failing index and sum.');
  if (foundNaNPath) notes.push('The finite input uses the ordinary floating-point path. Out-of-line NaN handling remains in the whole-word listing.');
  if (engineId === 'wasm2c' && kernelIndex === 6 && code.some(row => row.hot && /^fcsel\s/.test(row.text))) {
    notes.push('Clang emits inline NaN handling alongside the two float loads. These instructions execute on the finite-input path.');
  }
  if (kernelIndex === 5) {
    const call = code.find(row => row.hot && /^blr?\s/.test(row.text));
    if (call) {
      call.note ||= 'Call to the separate Wasm step function';
      notes.push('The loop calls a separate step function. Its body falls outside the captured caller extent.');
    } else if (code.some(row => row.hot && /^eor\s/.test(row.text))) {
      notes.push('The step function is inlined into the loop.');
    }
  }
  const repeated = [/^cmp\s.*#0x2/, /^cmp\s.*#0x2/, /^cmp\s.*#0x2/, /^ldrh\s/, /^eor\s/, /^eor\s/, /^fmul\s/, /^lsl\s/][kernelIndex];
  if ((engineId === 'ion' || engineId === 'v8') && repeated) {
    const copies = code.filter(row => row.hot && repeated.test(row.text)).length;
    if (copies > 1) notes.push(`The steady-state loop has ${copies} unrolled copies of the Wasm loop body.`);
  }
  return notes;
}

module.exports = { disassemble, markLoops };
