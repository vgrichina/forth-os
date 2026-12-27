'use strict';
function mul(a, b) { return a * b; }
function check(x, want) { if (!Object.is(x, want)) throw Error(String(x) + ' expected ' + String(want)); }
for (let i = -32; i <= 32; i++) {
  check(mul(i, 0), i < 0 ? -0 : 0);
  check(mul(0, i), i < 0 ? -0 : 0);
  check(mul(i, 2), i + i);
}
check(mul(-0, 1), -0);
check(mul(-0, -5), 0);
check(mul(-2147483648, -1), 2147483648);
check(mul(1.25, 4), 5);
check(mul(0, Infinity), NaN);
check(mul('11', 3), 33);
check(mul(13n, -2n), -26n);
check(mul(Object(2n), 3n), 6n);
const seen = [];
function obj(x) { return {valueOf() { seen.push(String(x)); if (typeof gc === 'function') gc(); return x; }}; }
check(mul(obj(12n), obj(2n)), 24n);
check(mul(obj(-1), obj(0)), -0);
try { mul(obj(7n), obj(9)); throw Error('mixed'); } catch (e) { check(e.name, 'TypeError'); }
print(seen.join(','));
