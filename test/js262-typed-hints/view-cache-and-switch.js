'use strict';

// 1. Local TypedArray view cache + reassignment + index-side-effect reassignment
function sumLocal(a, i) {
  return a[i] + a[i + 1] + a[i + 2] + a[i + 3];
}
function mutateLocal(a, b) {
  const x = a[0];
  a = b;
  const y = a[0];
  const z = a[a = new Uint8Array([99, 88]), 0];
  const w = a[1];
  return [x, y, z, w].join(',');
}
function coldThenHot(a, i, j) {
  const x = a[i];
  const y = a[j];
  return String(x) + ':' + String(y);
}

const u8a = new Uint8Array([10, 20, 30, 40, 50]);
const u8b = new Uint8Array([7, 8, 9, 10]);
print('sumLocal', sumLocal(u8a, 0), sumLocal(u8a, 1));
print('sumLocal-arr', sumLocal([1, 2, 3, 4], 0));
print('mutateLocal', mutateLocal(u8a, u8b));
print('coldThenHot-ok', coldThenHot(u8a, 0, 2));
print('coldThenHot-oob', coldThenHot(u8a, 99, 1), coldThenHot(u8a, -1, 0), coldThenHot(u8a, 1.5, 2));
print('coldThenHot-arr', coldThenHot([11, 22, 33], 0, 2));
print('coldThenHot-proxy', coldThenHot(new Proxy([3, 4], { get(t, k) { return Number(t[k]) * 10; } }), 0, 1));

// 2. All numeric typed array kinds (reads + writes in one basic block)
function rwAll() {
  const i8 = new Int8Array([-128, -1, 0, 127]);
  const u8c = new Uint8ClampedArray([0, 128, 255, 10]);
  const i16 = new Int16Array([-32768, -5, 1234, 32767]);
  const u16 = new Uint16Array([0, 1, 65534, 65535]);
  const i32 = new Int32Array([-2147483648, -1, 0, 2147483647]);
  const u32 = new Uint32Array([0, 1, 2147483648, 4294967295]);
  const f32 = new Float32Array([1.5, -2.25, 3.0, 0.5]);
  const f64 = new Float64Array([1.25, -3.5, 4.75, 0.125]);
  i8[1] = i8[0] + i8[3];
  u8c[0] = 300; u8c[1] = -5; u8c[2] = u8c[3] + 5;
  i16[1] = i16[2] - 34;
  u16[0] = u16[3] - 5;
  i32[2] = i32[1] + 10;
  u32[0] = u32[2] + 1;
  f32[0] = f32[1] + f32[2] + f32[3];
  f64[0] = f64[1] + f64[2] + f64[3];
  return [i8[1], u8c[0], u8c[1], u8c[2], i16[1], u16[0], i32[2], u32[0], f32[0], f64[0]].join(',');
}
print('rwAll', rwAll());

// 3. Const outer free variable (.length + repeated [i] + OOB)
function makeConstFree() {
  const buf = new Uint8Array([0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xde, 0xf0]);
  const regs = new Int32Array([-1, 0x7fffffff, -0x80000000, 42]);
  return {
    scan(oobIdx) {
      let s = 0;
      for (let i = 0; i < buf.length; i += 2) {
        const lo = buf[i];
        const hi = buf[i + 1] << 8;
        const nib = (buf[i] >> 4) + (buf[i + 1] >>> 4);
        const m = (buf[i] | 1) ^ (buf[i + 1] ^ 0x55);
        s = (s + lo + hi + nib + m) | 0;
      }
      const r0 = (regs[0] >>> 1) + 1; // 2147483647 + 1 = 2147483648 (must NOT overflow i32!)
      const r1 = regs[1] >> 1;
      const r2 = regs[2] >>> 2;
      const r3 = regs[oobIdx];
      return [s, r0, r1, r2, String(r3), buf[oobIdx] << 8, buf[oobIdx] & 7].join(',');
    }
  };
}
const cf = makeConstFree();
print('constFree', cf.scan(99), cf.scan(3));

// 4. Const global TypedArray
const GBUF = new Uint8Array([5, 10, 15, 20, 25, 30]);
function useGlobal(i) {
  GBUF[i] = (GBUF[i] + GBUF[i + 1]) & 255;
  return GBUF[i] + (GBUF[i + 1] << 4) + (GBUF[i + 2] >> 1) + (GBUF[i + 3] ^ 3);
}
print('constGlobal', useGlobal(0), useGlobal(1));

// 5. T@-WRAP cold paths (string coercion, BigInt TypeError)
function wrapOps(a, i) {
  return [(a[i] & 7), (a[i] | 2), (a[i] ^ 3), (a[i] << 1), (a[i] >> 1), (a[i] >>> 1)].join(',');
}
print('wrapOps-u8', wrapOps(new Uint8Array([25]), 0));
print('wrapOps-oob', wrapOps(new Uint8Array([25]), 9));
print('wrapOps-str', wrapOps(['15'], 0));
try { wrapOps([1n], 0); print('wrapOps-big-miss'); } catch (e) { print('wrapOps-big', e.name); }

// 6. GET-SLOT on primitives (must never corrupt or crash)
function readTwo(x) {
  const a = x.foo;
  const b = x.bar;
  return String(a) + '|' + String(b) + '|' + (x ? 1 : 0);
}
print('readTwo-obj', readTwo({ foo: 1, bar: 2 }));
print('readTwo-prim', readTwo(42), readTwo(0), readTwo('hi'), readTwo(''), readTwo(true), readTwo(false));
try { readTwo(null); print('readTwo-null-miss'); } catch (e) { print('readTwo-null', e.name); }

// 7. 0-arg strict TRY-RET getters
class State {
  constructor(a, p) { this.a = a; this.p = p; }
  getA() { return this.a; }
  getFlag() { return this.p & 1; }
}
const st = new State(123, 0x45);
print('getters-int', st.getA(), st.getFlag());
st.a = 'non-int';
print('getters-str', st.getA(), st.getFlag());

// 8. Large 256-case switch function (> 16 KB JS source, > 32 KB Forth cells, > 300 labels)
function step256(ram, regs, n) {
  let a = regs[0], x = regs[1], y = regs[2], p = regs[3], pc = regs[4], cycles = 0;
  for (let i = 0; i < n; i++) {
    const op = ram[pc & 0x3ff];
    pc = (pc + 1) & 0x3ff;
    switch (op) {
      case 0: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 1: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 2: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 3: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 4: { const ea = (a + x + 4) & 0x3ff; ram[ea] = (a ^ y ^ 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 5: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 6: { const t = a + x + 0; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 7: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 8: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 9: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 10: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 11: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 12: { const ea = (a + x + 12) & 0x3ff; ram[ea] = (a ^ y ^ 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 13: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 14: { const t = a + x + 1; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 15: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 15) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 16: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 17: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 18: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 19: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 20: { const ea = (a + x + 20) & 0x3ff; ram[ea] = (a ^ y ^ 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 21: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 22: { const t = a + x + 2; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 23: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 23) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 24: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 25: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 26: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 27: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 28: { const ea = (a + x + 28) & 0x3ff; ram[ea] = (a ^ y ^ 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 29: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 30: { const t = a + x + 3; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 31: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 31) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 32: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 33: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 34: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 35: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 36: { const ea = (a + x + 36) & 0x3ff; ram[ea] = (a ^ y ^ 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 37: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 38: { const t = a + x + 4; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 39: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 39) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 40: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 41: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 42: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 43: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 44: { const ea = (a + x + 44) & 0x3ff; ram[ea] = (a ^ y ^ 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 45: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 46: { const t = a + x + 5; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 47: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 47) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 48: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 49: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 50: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 51: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 52: { const ea = (a + x + 52) & 0x3ff; ram[ea] = (a ^ y ^ 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 53: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 54: { const t = a + x + 6; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 55: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 55) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 56: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 57: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 58: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 59: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 60: { const ea = (a + x + 60) & 0x3ff; ram[ea] = (a ^ y ^ 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 61: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 62: { const t = a + x + 7; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 63: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 63) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 64: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 65: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 66: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 67: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 68: { const ea = (a + x + 68) & 0x3ff; ram[ea] = (a ^ y ^ 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 69: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 70: { const t = a + x + 0; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 71: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 71) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 72: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 73: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 74: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 75: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 76: { const ea = (a + x + 76) & 0x3ff; ram[ea] = (a ^ y ^ 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 77: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 78: { const t = a + x + 1; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 79: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 79) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 80: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 81: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 82: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 83: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 84: { const ea = (a + x + 84) & 0x3ff; ram[ea] = (a ^ y ^ 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 85: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 86: { const t = a + x + 2; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 87: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 87) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 88: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 89: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 90: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 91: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 92: { const ea = (a + x + 92) & 0x3ff; ram[ea] = (a ^ y ^ 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 93: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 94: { const t = a + x + 3; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 95: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 95) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 96: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 97: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 98: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 99: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 100: { const ea = (a + x + 100) & 0x3ff; ram[ea] = (a ^ y ^ 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 101: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 102: { const t = a + x + 4; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 103: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 103) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 104: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 105: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 106: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 107: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 108: { const ea = (a + x + 108) & 0x3ff; ram[ea] = (a ^ y ^ 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 109: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 110: { const t = a + x + 5; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 111: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 111) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 112: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 113: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 114: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 115: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 116: { const ea = (a + x + 116) & 0x3ff; ram[ea] = (a ^ y ^ 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 117: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 118: { const t = a + x + 6; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 119: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 119) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 120: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 121: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 122: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 123: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 124: { const ea = (a + x + 124) & 0x3ff; ram[ea] = (a ^ y ^ 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 125: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 126: { const t = a + x + 7; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 127: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 127) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 128: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 129: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 130: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 131: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 132: { const ea = (a + x + 132) & 0x3ff; ram[ea] = (a ^ y ^ 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 133: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 134: { const t = a + x + 0; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 135: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 135) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 136: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 137: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 138: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 139: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 140: { const ea = (a + x + 140) & 0x3ff; ram[ea] = (a ^ y ^ 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 141: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 142: { const t = a + x + 1; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 143: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 143) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 144: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 145: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 146: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 147: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 148: { const ea = (a + x + 148) & 0x3ff; ram[ea] = (a ^ y ^ 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 149: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 150: { const t = a + x + 2; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 151: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 151) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 152: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 153: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 154: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 155: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 156: { const ea = (a + x + 156) & 0x3ff; ram[ea] = (a ^ y ^ 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 157: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 158: { const t = a + x + 3; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 159: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 159) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 160: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 161: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 162: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 163: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 164: { const ea = (a + x + 164) & 0x3ff; ram[ea] = (a ^ y ^ 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 165: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 166: { const t = a + x + 4; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 167: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 167) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 168: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 169: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 170: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 171: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 172: { const ea = (a + x + 172) & 0x3ff; ram[ea] = (a ^ y ^ 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 173: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 174: { const t = a + x + 5; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 175: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 175) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 176: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 177: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 178: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 179: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 180: { const ea = (a + x + 180) & 0x3ff; ram[ea] = (a ^ y ^ 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 181: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 182: { const t = a + x + 6; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 183: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 183) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 184: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 185: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 186: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 187: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 188: { const ea = (a + x + 188) & 0x3ff; ram[ea] = (a ^ y ^ 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 189: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 190: { const t = a + x + 7; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 191: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 191) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 192: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 193: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 194: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 195: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 196: { const ea = (a + x + 196) & 0x3ff; ram[ea] = (a ^ y ^ 0) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 197: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 198: { const t = a + x + 0; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 199: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 199) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 200: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 201: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 202: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 203: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 204: { const ea = (a + x + 204) & 0x3ff; ram[ea] = (a ^ y ^ 1) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 205: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 206: { const t = a + x + 1; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 207: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 207) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 208: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 209: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 210: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 211: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 212: { const ea = (a + x + 212) & 0x3ff; ram[ea] = (a ^ y ^ 2) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 213: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 214: { const t = a + x + 2; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 215: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 215) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 216: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 217: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 218: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 219: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 220: { const ea = (a + x + 220) & 0x3ff; ram[ea] = (a ^ y ^ 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 221: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 222: { const t = a + x + 3; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 223: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 223) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 224: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 225: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 226: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 227: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 228: { const ea = (a + x + 228) & 0x3ff; ram[ea] = (a ^ y ^ 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 229: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 230: { const t = a + x + 4; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 231: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 231) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 232: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 233: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 234: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 235: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 236: { const ea = (a + x + 236) & 0x3ff; ram[ea] = (a ^ y ^ 5) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 237: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 238: { const t = a + x + 5; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 239: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 239) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 240: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 241: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 242: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 243: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 244: { const ea = (a + x + 244) & 0x3ff; ram[ea] = (a ^ y ^ 6) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 245: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 246: { const t = a + x + 6; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 247: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 247) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 248: { const v = ram[pc & 0x3ff]; pc = (pc + 1) & 0x3ff; a = (a + v + 3) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 249: { const lo = ram[pc & 0x3ff], hi = ram[(pc + 1) & 0x3ff]; pc = (pc + 2) & 0x3ff; const ea = (lo | (hi << 8)) & 0x3ff; a = (a ^ ram[ea]) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 250: { const ea = (ram[pc & 0x3ff] + x) & 0x3ff; pc = (pc + 1) & 0x3ff; x = (x + ram[ea] + 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 251: { const ea = (ram[pc & 0x3ff] + y) & 0x3ff; pc = (pc + 1) & 0x3ff; y = (y + ram[ea] + 4) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      case 252: { const ea = (a + x + 252) & 0x3ff; ram[ea] = (a ^ y ^ 7) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 2; break; }
      case 253: { if ((a & 32) !== 0) { x = (x + 1) & 0xff; cycles += 1; } else { y = (y + 1) & 0xff; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 3; break; }
      case 254: { const t = a + x + 7; a = t & 0xff; if (t > 255) { p |= 1; } else { p &= 0xfe; } if (a === 0) p |= 2; else p &= 0xfd; cycles += 4; break; }
      case 255: { const ea = ((x << 2) | (y & 3)) & 0x3ff; const m = ram[ea]; a = ((a >> 1) | ((m & 1) << 7)) & 0xff; ram[ea] = (m ^ 255) & 0xff; if (a === 0) p |= 2; else p &= 0xfd; cycles += 5; break; }
      default: cycles += 1; break;
    }
  }
  regs[0] = a; regs[1] = x; regs[2] = y; regs[3] = p; regs[4] = pc;
  return cycles;
}
const ram = new Uint8Array(1024);
let seed = 0x12345678;
for (let i = 0; i < ram.length; i++) {
  seed = (Math.imul(seed, 1664525) + 1013904223) | 0;
  ram[i] = seed >>> 24;
}
const regs = new Int32Array([1, 2, 3, 0, 0]);
const cyc = step256(ram, regs, 5000);
let rhash = 2166136261;
for (let i = 0; i < ram.length; i++) rhash = Math.imul(rhash ^ ram[i], 16777619);
print('cpu256', cyc, regs[0], regs[1], regs[2], regs[3], regs[4], rhash >>> 0);
