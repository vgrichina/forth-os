'use strict';
function read(o) { return o.p; }
function method(o, arg) { return o.f(arg); }
const proto = {};
const first = Object.create(proto), second = Object.create(proto);
function verify(x, y) {
  if (!Object.is(x,y)) throw Error('mismatch ' + String(x) + ' ' + String(y));
}
for (let i = 0; i < 20; i++) verify(read(first), undefined);
proto.p = 17;
verify(read(first), 17);
verify(read(second), 17);
proto.p = 18;
verify(read(first), 18);
second.p = 21;
verify(read(second), 21);
verify(read(first), 18);
delete proto.p;
verify(read(first), undefined);
verify(read(second), 21);
first.bias = 42;
proto.f = function(x) { return this.bias - x; };
for (let i = 0; i < 30; i++) verify(method(first, i), 42 - i);
first.f = function(x) { return this.bias + x; };
for (let i = 0; i < 30; i++) verify(method(first, i), 42 + i);
delete first.f;
verify(method(first, 3), 39);
let calls = 0;
Object.defineProperty(proto, 'p', { get() { return this.bias + (++calls); }, configurable: true });
for (let i = 1; i <= 20; i++) verify(read(first), 42 + i);
const many = {};
for (let i = 0; i < 80; i++) many['x' + i] = i;
many.p = 'wide';
verify(read(many), 'wide');
verify(read(many), 'wide');
if (typeof gc === 'function') gc();
verify(read(first), 63);
verify(read(second), 21);
verify(read('hello'), undefined);
try { read(null); throw Error('null'); } catch (e) { verify(e.name, 'TypeError'); }
print(calls);
