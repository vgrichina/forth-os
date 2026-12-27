'use strict';

const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');

const BODY_SHA256 = '2594f6f245cf8abfdd63df21fbdd3dc6bec6d1039d050d628081645437e7d0f5';
const ITEMS = 4096;
const PAGES = 8;
const PC = 0x20000;
const BUDGET = 9999;
const MEMORY_BYTES = PAGES * 65536;
const NAMES = ['Integer', 'Mixed x87 and integer'];
const digest = bytes => createHash('sha256').update(bytes).digest('hex');

function reader(bytes) {
  let at = 0;
  const byte = () => {
    assert(at < bytes.length, 'Truncated Wasm section');
    return bytes[at++];
  };
  const leb = (width, signed = false) => {
    let value = 0n;
    for (let shift = 0; shift < width; shift += 7) {
      const next = byte();
      value |= BigInt(next & 127) << BigInt(shift);
      if (!(next & 128)) {
        if (signed && (next & 64)) value -= 1n << BigInt(shift + 7);
        assert.equal(value, (signed ? BigInt.asIntN : BigInt.asUintN)(width, value), 'Out-of-range Wasm integer');
        return value;
      }
    }
    throw new Error('Oversized Wasm integer');
  };
  return {
    byte, leb,
    u32: () => Number(leb(32)),
    take(length) {
      assert(length <= bytes.length - at, 'Truncated Wasm section');
      const part = bytes.subarray(at, at + length);
      at += length;
      return part;
    },
    get done() { return at === bytes.length; },
  };
}

function encode(value, signed = false) {
  let n = BigInt(value);
  const bytes = [];
  for (;;) {
    const low = Number(n & 127n);
    n >>= 7n;
    const atZero = n === 0n && (!signed || !(low & 64));
    const atMinusOne = signed && n === -1n && (low & 64);
    if (atZero || atMinusOne) {
      bytes.push(low);
      return Buffer.from(bytes);
    }
    bytes.push(low | 128);
  }
}

const section = (id, ...parts) => {
  const data = Buffer.concat(parts.map(part => Buffer.from(part)));
  return Buffer.concat([Buffer.from([id]), encode(data.length), data]);
};

function extract(source, requestedIndex) {
  const module = new WebAssembly.Module(source);
  const imports = WebAssembly.Module.imports(module).filter(item => item.kind === 'function').length;
  const sections = reader(source.subarray(8));
  let body, globals, index;
  while (!sections.done) {
    const id = sections.byte();
    const data = sections.take(sections.u32());
    if (id === 6) globals = data;
    if (id !== 10) continue;
    const code = reader(data);
    const count = code.u32();
    for (let i = 0; i < count; i++) {
      const candidate = code.take(code.u32());
      if (requestedIndex !== undefined ? imports + i !== requestedIndex : digest(candidate) !== BODY_SHA256) continue;
      assert.equal(digest(candidate), BODY_SHA256, 'Selected function differs from the recorded Wine $uop_fast body');
      assert.equal(body, undefined, 'Found duplicate replay bodies. Select --function-index explicitly.');
      body = candidate;
      index = imports + i;
    }
    assert(code.done, 'Trailing bytes in Wasm code section');
  }
  assert(globals && body, 'Could not find the recorded Wine $uop_fast function and global section');
  return { body, globals, index };
}

function replayGlobals(raw) {
  // x87 register file, control and tag words, and auxiliary storage.
  const x87 = new Map([[505, 0x8000], [1316, 0x3f], [1318, 5], [1323, 0x8100], [1379, 0x8200]]);
  const input = reader(raw);
  const count = input.u32();
  assert(count <= 0x10000 && count > Math.max(...x87.keys()), 'Unexpected Wine global layout');
  const flags = Buffer.alloc((count + 3) & -4);
  const globals = Buffer.alloc(count * 4);
  const wide = Buffer.alloc(count * 16);
  const encoded = [encode(count)];
  for (let i = 0; i < count; i++) {
    const type = input.byte(), mutable = input.byte(), op = input.byte();
    assert(type >= 0x7c && type <= 0x7f && mutable <= 1 && op === 0xc0 - type, `Unsupported initializer for global ${i}`);
    flags[i] = type | (mutable << 7);
    let value;
    if (op === 0x41 || op === 0x42) {
      let integer = input.leb(op === 0x41 ? 32 : 64, true);
      if (x87.has(i)) {
        assert.equal(op, 0x41, `Unexpected x87 global type at ${i}`);
        integer = BigInt(x87.get(i));
      }
      if (op === 0x41) globals.writeInt32LE(Number(integer), i * 4);
      wide.writeBigInt64LE(integer, i * 16);
      value = encode(integer, true);
    } else {
      value = input.take(op === 0x43 ? 4 : 8);
      value.copy(wide, i * 16);
    }
    assert.equal(input.byte(), 0x0b, `Global ${i} is missing end`);
    encoded.push(Buffer.from([type, mutable, op]), value, Buffer.from([0x0b]));
  }
  assert(input.done, 'Trailing bytes in Wasm globals');
  return { section: Buffer.concat(encoded), count, flags, globals, wide };
}

function replayModule(body, globals) {
  // Keep the reference container used by the original benchmark. The
  // indirect entry is used by Node. Its other 256 functions are inert.
  const count = 258;
  const wrapper = [0, 32, 0, 32, 1, 65, 0, 17, 0, 0, 11];
  const stub = Buffer.from([4, 0, 65, 0, 11]);
  return Buffer.concat([
    Buffer.from([0, 97, 115, 109, 1, 0, 0, 0]),
    section(1, [1, 96, 2, 127, 127, 1, 127]),
    section(3, encode(count), Buffer.alloc(count)),
    section(4, [1, 112, 0, 1]),
    section(5, [1, 1, PAGES, PAGES]),
    section(6, globals),
    section(7, [6, 1, 97, 0, 1, 1, 109, 2, 0],
      [2, 102, 98, 3], encode(505), [2, 99, 119, 3], encode(1316),
      [2, 116, 119, 3], encode(1318), [2, 101, 120, 3], encode(1319)),
    section(9, [1, 0, 65, 0, 11, 1, 0]),
    section(10, encode(count), encode(body.length), body, [wrapper.length], wrapper, ...Array(count - 2).fill(stub)),
  ]);
}

function replayInput(module, reps, x87) {
  const memory = Buffer.alloc(MEMORY_BYTES);
  const shapes = x87 ? [33, 98, 2, 8, 38, 103, 9, 98, 2, 7, 8, 9] : [33, 33, 2, 8, 38, 33, 9, 60, 2, 7, 8, 9];
  let at = PC;
  for (let i = 0; i < ITEMS; i++) {
    const op = shapes[i % shapes.length];
    const dest = 0x120 + 4 * (i % 8);
    const left = 0x120 + 4 * ((i + 1) % 8);
    const right = 0x120 + 4 * ((i + 3) % 8);
    const displacement = (i % 64) * 4;
    let operands;
    if (op === 98) operands = [0x14010, 0x108, 0x104, 2, displacement, 0x1a0, 0];
    else if (op === 103) operands = [0x112];
    else if (op === 33 || op === 38) operands = [dest, 0x100, 0x104, 2, displacement, 0x180, 0];
    else if (op === 8 || op === 9) operands = [dest, left, i];
    else if (op === 7) operands = [dest, left, right];
    else operands = [dest, left];
    for (const word of [op, ...operands]) at = memory.writeUInt32LE(word, at);
  }
  memory.writeUInt32LE(0, at);
  memory.writeUInt32LE(42, at + 4);
  for (const [offset, value] of [[0x100, 0x2000], [0x104, 32], [0x108, 0x3000],
    [0x180, 0x2000], [0x184, 0x800], [0x188, 0x2000], [0x1a0, 0x3000], [0x1a4, 0x800], [0x1a8, 0x6000]]) {
    memory.writeUInt32LE(value, offset);
  }
  for (let i = 0; i < 8; i++) memory.writeUInt32LE(i * 3 + 17, 0x120 + i * 4);
  for (let i = 0; i < 256; i++) memory.writeInt32LE(Math.imul(i, 0x9e3779b1), 0x4000 + i * 4);
  if (x87) {
    memory.writeDoubleLE(1.25, 0x8000);
    memory.writeDoubleLE(2.5, 0x8010);
    for (let i = 0; i < 256; i++) memory.writeFloatLE(1 + (i % 7 - 3) / 65536, 0x9000 + i * 4);
  }
  const reference = new WebAssembly.Instance(module).exports;
  const oracle = Buffer.from(reference.m.buffer);
  memory.copy(oracle);
  for (let i = 0; i < reps; i++) assert.equal(reference.a(PC, BUDGET), at, 'Node missed the µop EXIT record');
  let checksum = 0;
  for (let offset = 0; offset < oracle.length; offset += 4) checksum = Math.imul(checksum, 31) ^ oracle.readInt32LE(offset);
  return { memory, exit: at, checksum: checksum >>> 0 };
}

function fixture(source, requestedIndex, reps) {
  const { body, globals, index } = extract(source, requestedIndex);
  const state = replayGlobals(globals);
  const wasm = replayModule(body, state.section);
  const module = new WebAssembly.Module(wasm);
  const cases = [replayInput(module, reps, false), replayInput(module, reps, true)];
  return { ...state, body, index, wasm, cases };
}

module.exports = { fixture, digest, ITEMS, PC, BUDGET, MEMORY_BYTES, NAMES };
