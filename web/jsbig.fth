\ jsbig.fth: BigInt. A value is an object of kind %BIGINT with its value as hex text; jsval.fth asks big(code, a, b) here. See JS.md
HEX
TEXT{ BIGS
(function ($) { "use strict";
// inside: { s: 1 if below 0, m: digits of 16 bits, the lowest first, none on top that are 0 }
const trim = m => { let n = m.length; while (n && m[n - 1] === 0) n--; m.length = n; return m; };
const N = (s, m) => { trim(m); return { s: m.length ? s : 0, m }; }, ZERO = N(0, []), ONE = N(0, [1]);
const ofHex = h => { let s = 0, i = 0; if (h[0] === "-") { s = 1; i = 1; } const m = [];
  for (let e = h.length; e > i; e -= 4) m.push(parseInt(h.slice(Math.max(i, e - 4), e), 16)); return N(s, m); };
const hex = ({ s, m }) => { if (!m.length) return "0"; let t = m[m.length - 1].toString(16);
  for (let i = m.length - 2; i >= 0; i--) t += (m[i] + 65536).toString(16).slice(1); return (s ? "-" : "") + t; };
const mk = x => $.make(hex(x)), big = v => { const h = $.hex(v); return h === undefined ? undefined : ofHex(h); };
const mix = () => { throw new TypeError("Cannot mix BigInt and other types, use explicit conversions"); };
const two = v => { const x = big(v); return x === undefined ? mix() : x; };
// magnitudes
const cmpM = (a, b) => { if (a.length !== b.length) return a.length < b.length ? -1 : 1;
  for (let i = a.length - 1; i >= 0; i--) if (a[i] !== b[i]) return a[i] < b[i] ? -1 : 1; return 0; };
const addM = (a, b) => { const r = [], n = Math.max(a.length, b.length); let c = 0;
  for (let i = 0; i < n; i++) { const t = (a[i] || 0) + (b[i] || 0) + c; r.push(t & 65535); c = t >>> 16; } if (c) r.push(c); return r; };
const subM = (a, b) => { const r = []; let c = 0;                        // a >= b
  for (let i = 0; i < a.length; i++) { const t = a[i] - (b[i] || 0) - c; c = t < 0 ? 1 : 0; r.push(t & 65535); } return trim(r); };
const mulM = (a, b) => { const r = []; for (let i = 0; i < a.length + b.length; i++) r.push(0);
  for (let i = 0; i < a.length; i++) { let c = 0, k = i; const x = a[i];
    for (let j = 0; j < b.length; j++, k++) { const t = r[k] + x * b[j] + c; r[k] = t % 65536; c = Math.floor(t / 65536); }
    while (c) { const t = r[k] + c; r[k++] = t % 65536; c = Math.floor(t / 65536); } } return trim(r); };
const divSmall = (a, d) => { const q = []; let r = 0; for (let i = 0; i < a.length; i++) q.push(0);
  for (let i = a.length - 1; i >= 0; i--) { const t = r * 65536 + a[i]; q[i] = Math.floor(t / d); r = t % d; } return [trim(q), r]; };
const shlM = (m, k) => { if (!m.length) return []; const w = Math.floor(k / 16), b = k % 16, r = []; for (let i = 0; i < w; i++) r.push(0);
  let c = 0; for (let i = 0; i < m.length; i++) { const t = m[i] * (1 << b) + c; r.push(t % 65536); c = Math.floor(t / 65536); } if (c) r.push(c); return r; };
const shrM = (m, k) => { const w = Math.floor(k / 16), b = k % 16, r = [];
  for (let i = w; i < m.length; i++) r.push((m[i] >> b | (i + 1 < m.length ? m[i + 1] << (16 - b) : 0)) & 65535); return trim(r); };
const lost = (m, k) => { const w = Math.floor(k / 16); for (let i = 0; i < w && i < m.length; i++) if (m[i]) return true;
  return w < m.length && (m[w] & ((1 << k % 16) - 1)) !== 0; };
const divM = (a, b) => { if (b.length === 1) { const [q, r] = divSmall(a, b[0]); return [q, r ? [r] : []]; }
  if (cmpM(a, b) < 0) return [[], a.slice()];
  const q = []; let r = []; for (let i = 0; i < a.length; i++) q.push(0);
  for (let i = a.length * 16 - 1; i >= 0; i--) { r = trim(shlM(r, 1)); if (a[i >> 4] >> (i & 15) & 1) { if (r.length) r[0] |= 1; else r.push(1); }
    if (cmpM(r, b) >= 0) { r = subM(r, b); q[i >> 4] |= 1 << (i & 15); } } return [trim(q), r]; };
// signed
const neg = x => N(1 - x.s, x.m.slice());
const add = (x, y) => x.s === y.s ? N(x.s, addM(x.m, y.m)) : cmpM(x.m, y.m) >= 0 ? N(x.s, subM(x.m, y.m)) : N(y.s, subM(y.m, x.m));
const cmp = (x, y) => x.s !== y.s ? (x.s ? -1 : 1) : x.s ? cmpM(y.m, x.m) : cmpM(x.m, y.m);
const nonzero = y => { if (!y.m.length) throw new RangeError("Division by zero"); };
const div = (x, y) => { nonzero(y); return N(x.s ^ y.s, divM(x.m, y.m)[0]); };
const mod = (x, y) => { nonzero(y); return N(x.s, divM(x.m, y.m)[1]); };
const small = (y, most) => { if (y.m.length > 2 || cmp(y, N(0, [most & 65535, most >>> 16])) > 0) throw new RangeError("Maximum BigInt size exceeded");
  return (y.m[0] || 0) + (y.m[1] || 0) * 65536; };
const shl = (x, y) => { if (y.s) return shr(x, neg(y)); return N(x.s, shlM(x.m, small(y, 1 << 24))); };
const shr = (x, y) => { if (y.s) return shl(x, neg(y)); if (y.m.length > 2) return x.s ? N(1, [1]) : ZERO;
  const k = y.m[0] + (y.m[1] || 0) * 65536, q = N(x.s, shrM(x.m, k)); return x.s && lost(x.m, k) ? add(q, N(1, [1])) : q; };
const pow = (x, y) => { if (y.s) throw new RangeError("Exponent must be non-negative");
  if (!y.m.length) return ONE; if (x.m.length === 1 && x.m[0] === 1) return N(x.s && y.m[0] & 1, [1]); if (!x.m.length) return ZERO;
  let k = small(y, 1 << 24), r = ONE, b = x; while (k) { if (k & 1) r = N(r.s ^ b.s, mulM(r.m, b.m)); k = Math.floor(k / 2); if (k) b = N(0, mulM(b.m, b.m)); } return r; };
const tc = (x, n) => { const m = x.s ? subM(x.m, [1]) : x.m, r = []; for (let i = 0; i < n; i++) r.push(x.s ? (m[i] || 0) ^ 65535 : m[i] || 0); return r; };
const untc = r => r[r.length - 1] & 32768 ? N(1, addM(trim(r.map(v => v ^ 65535)), [1])) : N(0, r);
const bits = (x, y, f) => { const n = Math.max(x.m.length, y.m.length) + 1, a = tc(x, n), b = tc(y, n); return untc(a.map((v, i) => f(v, b[i]))); };
const mask = (m, k) => { const w = Math.ceil(k / 16), r = m.slice(0, w); if (r.length === w && k % 16) r[w - 1] &= (1 << k % 16) - 1; return trim(r); };
// text
const digit = c => c >= 48 && c <= 57 ? c - 48 : c >= 97 && c <= 122 ? c - 87 : c >= 65 && c <= 90 ? c - 55 : 99;
const mulAdd = (m, f, a) => { const r = []; let c = a; for (let i = 0; i < m.length; i++) { const t = m[i] * f + c; r.push(t % 65536); c = Math.floor(t / 65536); }
  while (c) { r.push(c % 65536); c = Math.floor(c / 65536); } return r; };
const parse = (t, lit) => { let s = 0, radix = 10, i = 0; if (!lit) t = t.trim(); const p = t.length > 1 && t[0] === "0" ? "xXoObB".indexOf(t[1]) : -1;
  if (p >= 0) { radix = [16, 16, 8, 8, 2, 2][p]; i = 2; } else if (!lit && (t[0] === "+" || t[0] === "-")) { s = t[0] === "-" ? 1 : 0; i = 1; }
  if (i === t.length && i) return undefined; if (lit && radix === 10 && t.length > 1 && t[0] === "0") return undefined;
  let m = []; for (; i < t.length; i++) { const d = digit(t.charCodeAt(i)); if (d >= radix) return undefined; m = mulAdd(m, radix, d); } return N(s, m); };
const text = (x, radix) => { if (!x.m.length) return "0"; let d = radix, k = 1; while (d * radix <= 1048576) { d *= radix; k++; }
  let m = x.m.slice(), t = ""; while (m.length) { const qr = divSmall(m, d); m = qr[0]; let p = qr[1].toString(radix); if (m.length) while (p.length < k) p = "0" + p; t = p + t; }
  return (x.s ? "-" : "") + t; };
const num = x => { let n = 0; for (let i = x.m.length - 1; i >= 0; i--) n = n * 65536 + x.m[i]; return x.s ? -n : n; };
const ofNum = n => { if (!Number.isInteger(n)) throw new RangeError("The number " + n + " cannot be converted to a BigInt because it is not an integer");
  const m = []; let a = Math.abs(n); while (a > 0) { m.push(a % 65536); a = Math.floor(a / 65536); } return N(n < 0 ? 1 : 0, m); };
const prim = v => { if (v !== null && (typeof v === "object" || typeof v === "function")) { const f = v[Symbol.toPrimitive];
    if (f != null) v = f.call(v, "number"); else { v = v.valueOf(); if (v !== null && typeof v === "object") v = v.toString(); } } return v; };
const toBig = v => { v = prim(v); const x = big(v); if (x !== undefined) return x; if (typeof v === "boolean") return v ? ONE : ZERO;
  if (typeof v === "string") { const r = parse(v, false); if (r === undefined) throw new SyntaxError("Cannot convert " + v + " to a BigInt"); return r; }
  if (typeof v === "number") return ofNum(v); throw new TypeError("Cannot convert " + (typeof v === "symbol" ? "a Symbol" : String(v)) + " to a BigInt"); };
// with others: -1 0 1, or NaN
const vs = (x, v) => { v = prim(v); const y = big(v); if (y !== undefined) return cmp(x, y);
  if (typeof v === "string") { const r = parse(v, false); return r === undefined ? NaN : cmp(x, r); }
  if (typeof v === "symbol" || v === undefined) return NaN; const n = +v;
  if (n !== n) return NaN; if (n === Infinity) return -1; if (n === -Infinity) return 1;
  const f = Math.floor(n), c = cmp(x, ofNum(f)); return c || (f < n ? -1 : 0); };
const loose = (x, v) => { if (v === null || v === undefined || typeof v === "symbol") return false; return vs(x, v) === 0; };
const ops = [
  (a) => text(two(a), 10),                                                 // 0 text
  (a, b) => mk(add(two(a), neg(two(b)))), (a, b) => { const x = two(a), y = two(b); return mk(N(x.s ^ y.s, mulM(x.m, y.m))); },
  (a, b) => mk(div(two(a), two(b))), (a, b) => mk(mod(two(a), two(b))),
  (a, b) => mk(bits(two(a), two(b), (u, v) => u & v)), (a, b) => mk(bits(two(a), two(b), (u, v) => u | v)), (a, b) => mk(bits(two(a), two(b), (u, v) => u ^ v)),
  (a, b) => mk(shl(two(a), two(b))), (a, b) => mk(shr(two(a), two(b))),
  (a, b) => { two(a); two(b); throw new TypeError("BigInts have no unsigned right shift, use >> instead"); },
  (a, b) => mk(add(two(a), two(b))),                                       // 0B +
  (a) => mk(neg(two(a))), (a) => mk(add(neg(two(a)), N(1, [1]))),          // 0C - 0D ~
  (a) => mk(add(two(a), ONE)), (a) => mk(add(two(a), N(1, [1]))),         // 0E ++ 0F --
  (a, b) => { const x = big(a); return x !== undefined ? vs(x, b) : -vs(big(b), a); },        // 10 compare
  (a, b) => { const x = big(a); return x !== undefined ? loose(x, b) : loose(big(b), a); },   // 11 ==
  (a, b) => mk(pow(two(a), two(b))), (a) => num(two(a)),                  // 12 ** 13 Number()
  (a) => { const x = parse(a, true); if (x === undefined) throw new SyntaxError("Invalid BigInt literal " + a); return mk(x); }];   // 14
const ownHex = v => { const h = $.hex(v); if (h === undefined) throw new TypeError("BigInt.prototype.valueOf requires that 'this' be a BigInt"); return h; };
const own = v => ofHex(ownHex(v));
const index = n => { n = Math.trunc(+n) || 0; if (n < 0 || n > 9007199254740991) throw new RangeError("Invalid value: not (convertible to) a safe integer"); return n; };
const BigInt = { BigInt(v) { if (new.target) throw new TypeError("BigInt is not a constructor"); return mk(toBig(v)); } }.BigInt;
$.methods(BigInt, {
  asUintN(n, v) { n = index(n); const x = toBig(v), m = mask(x.s ? tc(x, Math.ceil(n / 16) + 1) : x.m, n); return mk(N(0, m)); },
  asIntN(n, v) { n = index(n); const x = toBig(v); if (!n) return mk(ZERO); const m = mask(x.s ? tc(x, Math.ceil(n / 16) + 1) : x.m, n);
    return mk(m.length * 16 >= n && m[(n - 1) >> 4] >> ((n - 1) & 15) & 1 ? add(N(0, m), N(1, shlM([1], n))) : N(0, m)); } });
const P = {}; Object.defineProperty(BigInt, "prototype", { value: P }); Object.defineProperty(P, "constructor", { value: BigInt, writable: true, configurable: true });
$.methods(P, { toString(radix) { const h = ownHex(this); radix = radix === undefined ? 10 : Math.trunc(+radix);
    if (!(radix >= 2 && radix <= 36)) throw new RangeError("toString() radix must be between 2 and 36"); return radix === 16 ? h : text(ofHex(h), radix); },
  toLocaleString() { return text(own(this), 10).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }, valueOf() { own(this); return this; } });
Object.defineProperty(P, Symbol.toStringTag, { value: "BigInt", configurable: true });

$.setup((code, a, b) => ops[code](a, b), P); $.setGlobal("BigInt", BigInt);
})
}TEXT
LIB: BIG-HELP
: G-MAKE  0 ARG DUP %STR = 0= IF S" BigInt: text expected" JS-TYPEERROR THEN
  BIG-PROTO @ 1 1 ROOT-SHAPE 1 %BIGINT MADE >R R@ 10 + V! R> O>V ;   1 M: make
: G-HEX   0 ARG 2DUP BIG? IF DROP 10 + V@ ELSE 2DROP UNDEF THEN ;   1 M: hex
: G-SETUP 0 ARG DROP BIG-OP !  1 ARG DROP BIG-PROTO !  UNDEF ;   2 M: setup
: LOAD-BIGS ( -- ) ASYNC-GLOBAL HELPER BIG-HELP HELPER BIGS OURS ;   ' LOAD-BIGS 'BIGS !
' LOAD-BIGS GLOBAL LAZY: BigInt ;
