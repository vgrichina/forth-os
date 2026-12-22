\ jsiter.fth: Iterator, Iterator.from, Iterator.concat and the helpers of Iterator.prototype (map, filter, take, drop, flatMap,
\ reduce, toArray, forEach, some, every, find). A helper is a generator inside, so it is lazy as it has to be. See JS.md
HEX
TEXT{ ITERS
(function ($) { "use strict";
const IP = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
const isObj = x => x !== null && (typeof x === "object" || typeof x === "function");
const fn = f => { if (typeof f !== "function") throw new TypeError($.say(f) + " is not a function"); return f; };
const direct = (o, what) => { if (!isObj(o)) throw new TypeError("Iterator.prototype." + what + " called on non-object"); return { o, next: o.next }; };
const step = r => { const x = $call(r.next, r.o); if (!isObj(x)) throw new TypeError("Iterator result " + $.say(x) + " is not an object"); return x; };
const close = o => { const f = o.return; if (f != null) { const x = $call(f, o); if (!isObj(x)) throw new TypeError("iterator.return() did not give an object"); } };
const closeThrow = (o, e) => { try { const f = o.return; if (f != null) $call(f, o); } catch (_) { } throw e; };
const count = (n, o) => { n = +n; if (n !== n) closeThrow(o, new RangeError(n + " must be positive")); n = Math.trunc(n); if (n < 0) closeThrow(o, new RangeError(n + " must be positive")); return n; };
// helpers: a generator does the work; live says that it waits at a yield, so return() has to close what it reads
const slots = new WeakMap(), HP = Object.create(IP);
const helper = (closing, body) => { const s = { live: [], g: undefined, started: false, running: false, closing }; s.g = body(s); const h = Object.create(HP); slots.set(h, s); return h; };
const slot = h => { const s = slots.get(h); if (!s) throw new TypeError("Iterator Helper method called on incompatible receiver " + $.say(h)); if (s.running) throw new TypeError("Generator is already running"); return s; };
$.methods(HP, {
  next() { const s = slot(this); s.started = true; s.running = true; try { return s.g.next(); } finally { s.running = false; } },
  return() { const s = slot(this); if (!s.started) { s.started = true; s.g.return(); for (const o of s.closing) close(o); return { value: undefined, done: true }; }
    s.running = true; try { return s.g.return(undefined); } finally { s.running = false; } } });
Object.defineProperty(HP, Symbol.toStringTag, { value: "Iterator Helper", configurable: true });
const shut = s => { const l = s.live; s.live = []; for (let i = l.length - 1; i >= 0; i--) close(l[i]); };
function* each(s, r, f) { try { for (let i = 0; ; i++) { const x = step(r); if (x.done) return; yield* f(x.value, i); } } finally { shut(s); } }
const lazy = (o, what, f, make) => { const r = direct(o, what); fn(f); return helper([o], s => each(s, r, make(s, r))); };
const call = (r, f, v, i) => { try { return $call(f, undefined, v, i); } catch (e) { closeThrow(r.o, e); } };
function* one(s, r, v) { s.live = [r.o]; yield v; s.live = []; }
const flat = (v, strings) => { if (!isObj(v) && !(strings && typeof v === "string")) throw new TypeError($.say(v) + " is not an object");
  const m = v[Symbol.iterator]; const it = m == null ? v : $call(m, v); if (!isObj(it)) throw new TypeError("not an iterator"); return { o: it, next: it.next }; };
$.methods(IP, {
  map(f) { return lazy(this, "map", f, (s, r) => function* (v, i) { yield* one(s, r, call(r, f, v, i)); }); },
  filter(f) { return lazy(this, "filter", f, (s, r) => function* (v, i) { if (call(r, f, v, i)) yield* one(s, r, v); }); },
  flatMap(f) { return lazy(this, "flatMap", f, (s, r) => function* (v, i) { let inner; try { inner = flat(call(r, f, v, i), false); } catch (e) { closeThrow(r.o, e); }
    for (;;) { let x; try { x = step(inner); } catch (e) { closeThrow(r.o, e); } if (x.done) return; s.live = [r.o, inner.o]; yield x.value; s.live = []; } }); },
  take(n) { const r = direct(this, "take"); n = count(n, this); return helper([this], s => (function* () { try { for (let left = n; ; left--) {
    if (!left) { close(r.o); return; } const x = step(r); if (x.done) return; s.live = [r.o]; yield x.value; s.live = []; } } finally { shut(s); } })()); },
  drop(n) { const r = direct(this, "drop"); n = count(n, this); return helper([this], s => (function* () { try { for (let left = n; left > 0; left--) { const x = step(r); if (x.done) return; }
    for (;;) { const x = step(r); if (x.done) return; s.live = [r.o]; yield x.value; s.live = []; } } finally { shut(s); } })()); },
  reduce(f, a) { const r = direct(this, "reduce"); fn(f); let i = 0; if (arguments.length < 2) { const x = step(r); if (x.done) throw new TypeError("Reduce of empty iterator with no initial value"); a = x.value; i = 1; }
    for (; ; i++) { const x = step(r); if (x.done) return a; try { a = $call(f, undefined, a, x.value, i); } catch (e) { closeThrow(r.o, e); } } },
  toArray() { const r = direct(this, "toArray"), l = []; for (;;) { const x = step(r); if (x.done) return l; l.push(x.value); } },
  forEach(f) { const r = direct(this, "forEach"); fn(f); for (let i = 0; ; i++) { const x = step(r); if (x.done) return; call(r, f, x.value, i); } },
  some(f) { const r = direct(this, "some"); fn(f); for (let i = 0; ; i++) { const x = step(r); if (x.done) return false; if (call(r, f, x.value, i)) { close(r.o); return true; } } },
  every(f) { const r = direct(this, "every"); fn(f); for (let i = 0; ; i++) { const x = step(r); if (x.done) return true; if (!call(r, f, x.value, i)) { close(r.o); return false; } } },
  find(f) { const r = direct(this, "find"); fn(f); for (let i = 0; ; i++) { const x = step(r); if (x.done) return undefined; if (call(r, f, x.value, i)) { close(r.o); return x.value; } } } });
// Iterator itself; constructor and @@toStringTag of the prototype are odd accessors, as the spec has them
const Iterator = function Iterator() { if (new.target === undefined || new.target === Iterator) throw new TypeError("Abstract class Iterator not directly constructable"); };
Object.defineProperty(Iterator, "prototype", { value: IP, writable: false });
const odd = (k, v) => ({ get() { return v; }, set(x) { if (!isObj(this)) throw new TypeError("Iterator.prototype setter called on non-object");
  if (this === IP) throw new TypeError("Cannot assign to read only property of Iterator.prototype"); if (Object.getOwnPropertyDescriptor(this, k)) this[k] = x;
  else Object.defineProperty(this, k, { value: x, writable: true, enumerable: true, configurable: true }); }, configurable: true });
Object.defineProperty(IP, "constructor", odd("constructor", Iterator)); Object.defineProperty(IP, Symbol.toStringTag, odd(Symbol.toStringTag, "Iterator"));
const WP = Object.create(IP), wraps = new WeakMap();
$.methods(WP, { next() { const r = wraps.get(this); if (!r) throw new TypeError("incompatible receiver"); return $call(r.next, r.o); },
  return() { const r = wraps.get(this); if (!r) throw new TypeError("incompatible receiver"); const f = r.o.return; if (f == null) return { value: undefined, done: true }; return $call(f, r.o); } });
$.methods(Iterator, {
  from(o) { const r = flat(o, true); let p = r.o; while ((p = Object.getPrototypeOf(p)) !== null) if (p === IP) return r.o; const w = Object.create(WP); wraps.set(w, r); return w; },
  concat(...items) { const l = items.map(o => { if (!isObj(o)) throw new TypeError($.say(o) + " is not an object"); const m = fn(o[Symbol.iterator]); return [o, m]; });
    return helper([], s => (function* () { try { for (const [o, m] of l) { const it = $call(m, o); if (!isObj(it)) throw new TypeError("not an iterator"); const r = { o: it, next: it.next };
      for (;;) { const x = step(r); if (x.done) break; s.live = [it]; yield x.value; s.live = []; } } } finally { shut(s); } })()); } });
// Iterator.zip and zipKeyed: modes shortest, longest (padding) and strict
const zipMode = o => { if (o === undefined) return "shortest"; if (!isObj(o)) throw new TypeError("options must be an object"); const m = o.mode === undefined ? "shortest" : o.mode;
  if (m !== "shortest" && m !== "longest" && m !== "strict") throw new TypeError("mode must be shortest, longest or strict"); return m; };
function* zipping(s, rs, mode, pad, make) { const done = rs.map(() => false); try { for (;;) { const vs = []; let ended = 0;
    for (let i = 0; i < rs.length; i++) { if (done[i]) { vs.push(pad[i]); continue; } const x = step(rs[i]);
      if (x.done) { done[i] = true; ended++; vs.push(pad[i]); if (mode === "shortest") return; } else vs.push(x.value); }
    if (!rs.length || done.every(d => d)) return; if (mode === "strict" && ended) throw new TypeError("iterators of Iterator.zip are not of the same length");
    s.live = rs.filter((r, i) => !done[i]).map(r => r.o); yield make(vs); s.live = []; } } finally { s.live = rs.filter((r, i) => !done[i]).map(r => r.o); shut(s); } }

$.methods(Iterator, {
  zip(l, opts) { if (!isObj(l)) throw new TypeError($.say(l) + " is not an object"); const mode = zipMode(opts), rs = [];
    for (const v of l) rs.push(flat(v, false)); let pad = [];
    if (mode === "longest" && opts.padding !== undefined) { if (!isObj(opts.padding)) throw new TypeError("padding must be an object"); const it = opts.padding[Symbol.iterator]();
      for (let i = 0; i < rs.length; i++) { const x = it.next(); if (x.done) break; pad.push(x.value); } }
    return helper(rs.map(r => r.o), s => zipping(s, rs, mode, pad, vs => vs)); },
  zipKeyed(o, opts) { if (!isObj(o)) throw new TypeError($.say(o) + " is not an object"); const mode = zipMode(opts), ks = [], rs = [];
    for (const k of Reflect.ownKeys(o)) { const d = Object.getOwnPropertyDescriptor(o, k); if (d && d.enumerable && o[k] !== undefined) { ks.push(k); rs.push(flat(o[k], false)); } }
    const p = mode === "longest" && opts.padding !== undefined ? opts.padding : undefined; if (p !== undefined && !isObj(p)) throw new TypeError("padding must be an object");
    const pad = ks.map(k => p === undefined ? undefined : p[k]);
    return helper(rs.map(r => r.o), s => zipping(s, rs, mode, pad, vs => { const r = {}; ks.forEach((k, i) => r[k] = vs[i]); return r; })); } });
$.setGlobal("Iterator", Iterator);
})
}TEXT
: LOAD-ITERS ( -- ) ASYNC-GLOBAL HELPER ITERS OURS ;   ' LOAD-ITERS GLOBAL LAZY: Iterator ;
' LOAD-ITERS ITER-PROTO LAZY: map filter flatMap take drop reduce toArray forEach some every find ;
