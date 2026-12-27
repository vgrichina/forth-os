'use strict';

function relay(fn, receiver, args) { return fn.apply(receiver, args); }
function forward(fn, receiver, ...args) { return fn.apply(receiver, args); }
function target(a, b, c, d) { return this.id + ':' + [a, b, c, d].join(','); }

const receiver = {id: 'r'};
const values = [
  relay(target, receiver, null),
  relay(target, receiver, undefined),
  relay(target, receiver, []),
  relay(target, receiver, [4, 7]),
  relay(target, receiver, [4, 7, 2, 1]),
  relay(target, receiver, [4, 7, 2, 1, 8]),
  forward(target, receiver, 5, undefined, 8),
  relay(Math.max, null, [4, 2, 9]),
];

const sparse = [2,,6];
Object.setPrototypeOf(sparse, {1: 'inherited'});
values.push(relay(target, receiver, sparse));

let effects = '';
const proxy = new Proxy(target, {
  apply(fn, object, args) {
    effects += 'p';
    return Reflect.apply(fn, object, args);
  },
});
values.push(relay(proxy, receiver, [3, 1]));

const arrayLike = {
  get length() { effects += 'l'; return 2; },
  get 0() { effects += '0'; return 16; },
  get 1() { effects += '1'; return 17; },
};
values.push(relay(target, receiver, arrayLike));

const token = {};
try { forward(() => { throw token; }, receiver, 1); }
catch (error) { effects += error === token ? 't' : '?'; }

Object.defineProperty(target, 'apply', {
  get() {
    effects += 'g';
    return function(object, args) {
      effects += this === target ? 'm' : '?';
      return object.id + ':' + args.length;
    };
  },
});
values.push(forward(target, receiver, 2, 3));
print(values.join('|') + '|' + effects);
