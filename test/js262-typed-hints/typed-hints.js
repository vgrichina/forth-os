function factory(view) {
  function bridge(label) {
    return {
      read(i) { return [view[i], label]; },
      write(i, v) { return view[i] = v; },
      replace(other) { view = other; },
    };
  }
  return bridge('outer');
}

const a = factory(new Uint8Array([5, 6]));
const b = factory(new Int32Array([-1, -2]));
print(a.read(0).join(':'), b.read(0).join(':'));
const arr = [];
const events = [];
Object.defineProperty(arr, 0, { get() { events.push('get'); return 17; },
  set(value) { events.push('set=' + value.id); } });
a.replace(arr);
const value = { id: 'ordinary' };
print(a.read(0).join(':'), a.write(0, value) === value, events.join(','));
a.replace(new Proxy(arr, {
  get(target, key) { events.push('proxy=' + key); return target[key]; },
}));
print(a.read(0).join(':'), events.join(','));
a.replace(null);
try { a.read(0); } catch (e) { print(e.name); }
