// Keep each operation at the same compiled site while its inputs and result
// switch between integers, doubles, objects, strings and BigInts.
'use strict';
function add(a, b) { return a + b; }
function bits(a, b) { return [a & b, a | b, a ^ b, a << b, a >> b].join(','); }
function mix(a, b, c, d) { return ((a + b + this.bias) ^ c) + d; }
const target = { bias: 41, mix };
for (let i = 0; i < 40; i++) {
  if (target.mix(1, 2, 5, 6) !== 47) throw Error('integer');
}
print(bits(11, 2));
print(bits(11.99, 2.75));
print(bits(0x10000000b, 34));
print(bits(-1, 32));
print(bits(NaN, Infinity));
print(bits(11n, 2n));
print(bits(-11n, 1n));
print(bits(Object(11n), Object(2n)));
print(bits(11, 2));
print([add(2, 3), add(3, 1.75), add(2147483647, 1), add('x', 2), add(7n, 9n), add(9n, 'x')].join(','));
target.bias = 41n;
const big = target.mix(1n, 2n, 5n, 6n);
if (typeof gc === 'function') gc();
print(typeof big + ' ' + (big + 1n));
const seen = [];
const value = (id, x) => ({ valueOf() {
  seen.push(id);
  if (typeof gc === 'function') gc();
  return x;
} });
print(add(value('a', 3n), value('b', 5n)));
print(String(add({ [Symbol.toPrimitive]() { return 12n; } }, 3n)));
try { add({ [Symbol.toPrimitive]() { return {}; } }, 3n); } catch (e) { print(e.name); }
print(bits(value('c', 11), value('d', 2)));
const sentinel = {};
const bad = { valueOf() { seen.push('stop'); throw sentinel; } };
try { bits(bad, value('never', 3)); } catch (e) { print(e === sentinel); }
print(seen.join(''));
for (const f of [add, bits]) {
  for (const [x, y] of [[1, 2n], [3n, 4], [Symbol('s'), 5]]) {
    try { f(x, y); print('missed throw'); } catch (e) { print(e.name); }
  }
}
target.bias = 41;
print(target.mix(1, 2, 5, 6));
print(target.mix(1, 2, 0x87654321, 6) | 0);
