const trace = [];
const thrown = {};
const fail = () => { throw thrown; };
const collect = () => { if (typeof gc === 'function') gc(); };

const receiver = {
  value: 31,
  run(action, ...args) {
    try {
      const result = action.apply(this, args);
      if (result && typeof result.then === 'function') trace.push('thenable');
      return result;
    } catch (error) {
      collect();
      trace.push(error === thrown ? 'capture' : 'other');
      throw error;
    } finally {
      trace.push(this.value);
    }
  }
};
const badThen = { get then() { collect(); return () => { throw thrown; }; } };
const earlier = receiver.run(function(a, b) { return this.value + a - b; }, 9, 4);
receiver.run(() => badThen);
try { receiver.run(() => receiver.run(fail)); }
catch (error) { trace.push(error === thrown ? 'outer' : 'lost'); }

let closed = 0;
const iterable = {
  [Symbol.iterator]() {
    return {
      next() { return {value: 7, done: false}; },
      return() { collect(); closed++; return {done: true}; }
    };
  }
};
try {
  receiver.run(function() {
    for (const value of iterable) {
      if (value === 7) fail();
    }
  });
} catch (error) { trace.push(error === thrown ? 'closed' : 'lost'); }

function* task() {
  try {
    yield 99;
    return 1;
  } finally { trace.push('generator'); }
}
const gen = task(), paused = gen.next();
const resumed = gen.return('end');
const later = receiver.run(function() { return this.value; });
print([earlier, paused.value, resumed.value, resumed.done, later, closed, trace.join(',')].join('|'));
