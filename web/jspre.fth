\ jspre.fth: those of JavaScript's built-in functions that are JavaScript themselves. See JS.md
\ Each is compiled when it is first called. $ has the ones in Forth that they need; $call(f, this, ..) is a call without more.
TEXT{ PRELUDE
(function ($) { "use strict";
const { own, put, acc, isObj, isArray, keys, objectWith, proto, fix, fixed, toInt, toLen, toKey, methods, same, iterator, isProxy, add: quickAdd } = $;
const A = Array.prototype, O = Object, big = 9007199254740991;
const fn = f => { if (typeof f !== "function") throw new TypeError($.say(f) + " is not a function"); return f; };
const obj = o => { if (o == null) throw new TypeError("Cannot convert undefined or null to object"); return Object(o); };
const must = (o, what) => { if (!isObj(o)) throw new TypeError(what + " called on non-object"); return o; };
const from = (i, n) => { i = toInt(i); return i < 0 ? i + n < 0 ? 0 : i + n : i > n ? n : i; };
const make = (o, n) => { // a new array, or what the class of o says
  if (!isArray(o)) return new Array(n);
  let c = o.constructor;
  if (isObj(c)) { c = c[Symbol.species]; if (c === null) c = undefined; }
  return c === undefined || c === Array ? new Array(n) : new c(n); };
const add = (o, i, v) => { if (i >= big) throw new TypeError("too long"); if (!quickAdd(o, i, v)) define(o, i, { value: v, writable: true, enumerable: true, configurable: true }); };
const drop = (o, i) => { if (!delete o[i]) throw new TypeError("Cannot delete property '" + String(i) + "'"); };

// objects. Attributes: 1 writable, 2 enumerable, 4 configurable
const descOf = d => {
  must(d, "Property description");
  const r = {};
  if ("enumerable" in d) r.e = d.enumerable ? 2 : 0;
  if ("configurable" in d) r.c = d.configurable ? 4 : 0;
  if ("value" in d) { r.data = true; r.has = true; r.v = d.value; }
  if ("writable" in d) { r.data = true; r.w = d.writable ? 1 : 0; }
  if ("get" in d) { r.acc = true; r.g = d.get; if (r.g !== undefined) fn(r.g); r.hasg = true; }
  if ("set" in d) { r.acc = true; r.s = d.set; if (r.s !== undefined) fn(r.s); r.hass = true; }
  if (r.data && r.acc) throw new TypeError("Invalid property descriptor. Cannot both specify accessors and a value or writable attribute");
  return r; };
const descFrom = d => { const r = {}; if (d.has) r.value = d.v; if (d.w !== undefined) r.writable = d.w === 1; if (d.hasg) r.get = d.g; if (d.hass) r.set = d.s; if (d.e !== undefined) r.enumerable = d.e === 2; if (d.c !== undefined) r.configurable = d.c === 4; return r; };
const fits = (old, d) => { const at = old[0]; if (at & 4) return true; // may this property become so?
  if (d.c || d.e !== undefined && d.e !== (at & 2)) return false;
  if (at & 8) return !d.data && !(d.hasg && d.g !== old[1] || d.hass && d.s !== old[2]);
  return !d.acc && ((at & 1) !== 0 || !(d.w || d.has && !same(d.v, old[1]))); };
const apply = (o, k, d) => {
  if (isProxy(o)) return $.proxyDefine(o, k, descFrom(d));
  if (k === "length" && d.has && isArray(o)) { const n = +d.v; if (n >>> 0 !== n) throw new RangeError("Invalid array length"); }   // before any TypeError
  const old = own(o, k);
  if (!old) {
    if (fixed(o) || isArray(o) && !(own(o, "length")[0] & 1) && typeof k === "string" && String(+k) === k && +k >= o.length) return false;
    const at = (d.e || 0) + (d.c || 0);
    if (d.acc) acc(o, k, at, d.g, d.s); else put(o, k, at + (d.w || 0), d.v);
    return true; }
  const at = old[0], wasAcc = (at & 8) !== 0; if (!fits(old, d)) return false;
  const e = d.e === undefined ? at & 2 : d.e, c = d.c === undefined ? at & 4 : d.c;
  if (d.acc) acc(o, k, e + c, d.hasg ? d.g : wasAcc ? old[1] : undefined, d.hass ? d.s : wasAcc ? old[2] : undefined);
  else if (wasAcc && !d.data) acc(o, k, e + c, old[1], old[2]);
  else put(o, k, e + c + (d.w === undefined ? wasAcc ? 0 : at & 1 : d.w), d.has ? d.v : wasAcc ? undefined : old[1]);
  return true; };
const define = (o, k, d) => { k = toKey(k); if (!apply(o, k, descOf(d))) throw new TypeError("Cannot redefine property: " + String(k)); return o; };
const describe = d => d && (d[0] & 8 ? { get: d[1], set: d[2], enumerable: !!(d[0] & 2), configurable: !!(d[0] & 4) }
  : { value: d[1], writable: !!(d[0] & 1), enumerable: !!(d[0] & 2), configurable: !!(d[0] & 4) });
const defineAll = (o, ps) => { ps = obj(ps); const list = [];
  for (const k of keys(ps, 7)) list.push([k, descOf(ps[k])]);
  for (const [k, d] of list) if (!apply(o, k, d)) throw new TypeError("Cannot redefine property: " + String(k)); return o; };
const freeze = (o, all) => { fix(o); if (isProxy(o)) { for (const k of keys(o, 6)) { const d = all ? own(o, k) : 0; // the traps see what the standard gives them
    if (d !== undefined && !$.proxyDefine(o, k, all && !(d[0] & 8) ? { writable: false, configurable: false } : { configurable: false })) throw new TypeError("Cannot redefine property: " + String(k)); } return o; }
  for (const k of keys(o, 6)) { const d = own(o, k); d[0] & 8 ? acc(o, k, d[0] & 2, d[1], d[2]) : put(o, k, d[0] & (all ? 2 : 3), d[1]); } return o; };
const isFrozen = (o, all) => { if (!isObj(o)) return true; if (!fixed(o)) return false;
  for (const k of keys(o, 6)) { const at = own(o, k)[0]; if (at & 4 || all && !(at & 8) && at & 1) return false; } return true; };
methods(O, {
  keys(o) { return keys(obj(o), 3); },
  values(o) { o = obj(o); const r = []; for (const k of keys(o, 3)) { const d = own(o, k); if (d && d[0] & 2) r.push(o[k]); } return r; },
  entries(o) { o = obj(o); const r = []; for (const k of keys(o, 3)) { const d = own(o, k); if (d && d[0] & 2) r.push([k, o[k]]); } return r; },
  assign(to, from) { to = obj(to); for (let i = 1; i < arguments.length; i++) { const s = arguments[i]; if (s != null) { const o = Object(s);
    for (const k of keys(o, 7)) { const d = own(o, k); if (d && d[0] & 2) to[k] = o[k]; } } } return to; },
  create(p, props) { if (p !== null && !isObj(p)) throw new TypeError("Object prototype may only be an Object or null: " + $.say(p));
    const o = objectWith(p); return props === undefined ? o : defineAll(o, props); },
  getPrototypeOf(o) { return proto(obj(o)); },
  setPrototypeOf(o, p) { if (o == null) obj(o); if (p !== null && !isObj(p)) throw new TypeError("Object prototype may only be an Object or null: " + $.say(p));
    if (isObj(o)) proto(o, p); return o; },
  defineProperty(o, k, d) { return define(must(o, "Object.defineProperty"), k, d); },
  defineProperties(o, ps) { return defineAll(must(o, "Object.defineProperties"), ps); },
  getOwnPropertyNames(o) { return keys(obj(o), 2); },
  getOwnPropertySymbols(o) { return keys(obj(o), 4); },
  getOwnPropertyDescriptor(o, k) { return describe(own(obj(o), toKey(k))); },
  getOwnPropertyDescriptors(o) { o = obj(o); const r = {}; for (const k of keys(o, 6)) r[k] = describe(own(o, k)); return r; },
  hasOwn(o, k) { o = obj(o); return own(o, toKey(k)) !== undefined; },
  preventExtensions(o) { return isObj(o) ? fix(o) : o; },
  isExtensible(o) { return isObj(o) && !fixed(o); },
  freeze(o) { return isObj(o) ? freeze(o, true) : o; },
  seal(o) { return isObj(o) ? freeze(o, false) : o; },
  isFrozen(o) { return isFrozen(o, true); },
  isSealed(o) { return isFrozen(o, false); },
  fromEntries(list) { const o = {}; for (const e of list) { must(e, "Iterator value"); put(o, toKey(e[0]), 7, e[1]); } return o; },
  groupBy(list, f) { fn(f); const o = O.create(null); let i = 0; for (const x of list) { const k = toKey(f(x, i++)); (o[k] || (o[k] = [])).push(x); } return o; }
});
const lookup = (o, k, w) => { o = obj(o); for (; o !== null; o = proto(o)) { const d = O.getOwnPropertyDescriptor(o, k); if (d) return d[w]; } };
methods(O.prototype, {
  hasOwnProperty(k) { k = toKey(k); return own(obj(this), k) !== undefined; },
  isPrototypeOf(o) { if (!isObj(o)) return false; const me = obj(this); while ((o = proto(o)) !== null) if (o === me) return true; return false; },
  propertyIsEnumerable(k) { k = toKey(k); const d = own(obj(this), k); return !!d && (d[0] & 2) !== 0; },
  toLocaleString() { return this.toString(); },
  valueOf() { return obj(this); },
  __defineGetter__(k, f) { fn(f); O.defineProperty(obj(this), k, { get: f, enumerable: true, configurable: true }); },
  __defineSetter__(k, f) { fn(f); O.defineProperty(obj(this), k, { set: f, enumerable: true, configurable: true }); },
  __lookupGetter__(k) { return lookup(this, k, "get"); },
  __lookupSetter__(k) { return lookup(this, k, "set"); }
});

// where an error was made: line and column of the functions that ran, or of a SyntaxError itself
const lines = { __proto__: null }, lineOf = (id, text, pos) => { let l = lines[id];
  if (!l) { l = lines[id] = [0]; for (let i = text.indexOf("\n"); i >= 0; i = text.indexOf("\n", i + 1)) l.push(i + 1); }
  let a = 0, b = l.length - 1; while (a < b) { const m = (a + b + 1) >> 1; if (l[m] <= pos) a = m; else b = m - 1; } return `${$.urlOf && $.urlOf(id) || "<anonymous>"}:${a + 1}:${pos - l[a] + 1}`; };
const frames = e => { const w = $.whereOf(e); if (!w) return [];
  if (typeof w[0] === "number") return [[undefined, lineOf(w[0], $.scriptText(w[0]), w[1])]];
  return w.map(f => { const s = $.fnSource(f); return s ? [s[3], lineOf(s[2], s[0], s[1])] : [undefined, undefined]; }); };
$.setWhere(e => { for (const x of frames(e)) if (x[1]) return x[1]; });
define(Error.prototype, "stack", { configurable: true,
  get() { if (!isObj(this)) return; let s; try { s = Error.prototype.toString.call(this); } catch (e) { s = "Error"; }
    for (const [n, p] of frames(this)) s += "\n    at " + (p ? n ? `${n} (${p})` : p : `${n || "<anonymous>"} (native)`); return s; },
  set(v) { if (isObj(this)) put(this, "stack", 5, v); } });

// arrays. All of them work on anything that has a length
const each = (o, f, t, n) => { for (let i = 0; i < n; i++) if (i in o) $call(f, t, o[i], i, o); };
methods(A, {
  forEach(f, t = undefined) { const o = obj(this), n = toLen(o.length); each(o, fn(f), t, n); },
  map(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); const r = make(o, n);
    for (let i = $.denseMap(o, n, f, t, r, add); i < n; i++) if (i in o) add(r, i, $call(f, t, o[i], i, o)); return r; },
  filter(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); const r = make(o, 0); let k = 0;
    for (let i = 0; i < n; i++) if (i in o) { const x = o[i]; if ($call(f, t, x, i, o)) add(r, k++, x); } return r; },
  some(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); for (let i = 0; i < n; i++) if (i in o && $call(f, t, o[i], i, o)) return true; return false; },
  every(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); for (let i = 0; i < n; i++) if (i in o && !$call(f, t, o[i], i, o)) return false; return true; },
  reduce(f, x = undefined) { const o = obj(this), n = toLen(o.length); fn(f); let i = 0;
    if (arguments.length < 2) { while (i < n && !(i in o)) i++; if (i >= n) throw new TypeError("Reduce of empty array with no initial value"); x = o[i++]; }
    for (; i < n; i++) if (i in o) x = f(x, o[i], i, o); return x; },
  reduceRight(f, x = undefined) { const o = obj(this); let i = toLen(o.length) - 1; fn(f);
    if (arguments.length < 2) { while (i >= 0 && !(i in o)) i--; if (i < 0) throw new TypeError("Reduce of empty array with no initial value"); x = o[i--]; }
    for (; i >= 0; i--) if (i in o) x = f(x, o[i], i, o); return x; },
  find(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); for (let i = 0; i < n; i++) { const x = o[i]; if ($call(f, t, x, i, o)) return x; } },
  findIndex(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); for (let i = 0; i < n; i++) if ($call(f, t, o[i], i, o)) return i; return -1; },
  findLast(f, t = undefined) { const o = obj(this); fn(f); for (let i = toLen(o.length) - 1; i >= 0; i--) { const x = o[i]; if ($call(f, t, x, i, o)) return x; } },
  findLastIndex(f, t = undefined) { const o = obj(this); fn(f); for (let i = toLen(o.length) - 1; i >= 0; i--) if ($call(f, t, o[i], i, o)) return i; return -1; },
  indexOf(x, i = undefined) { const o = obj(this), n = toLen(o.length); for (i = n && from(i, n); i < n; i++) if (o[i] === x && i in o) return i; return -1; },
  lastIndexOf(x, i = undefined) { const o = obj(this), n = toLen(o.length); if (!n) return -1; i = arguments.length < 2 ? n - 1 : toInt(i); i = i < 0 ? i + n : i >= n ? n - 1 : i;
    for (; i >= 0; i--) if (o[i] === x && i in o) return i; return -1; },
  includes(x, i = undefined) { if (this == null) throw new TypeError("Cannot convert undefined or null to object"); const o = O(this), n = toLen(o.length); for (i = n && from(i, n); i < n; i++) { const y = o[i]; if (y === x || x !== x && y !== y) return true; } return false; },
  slice(a, b) { const o = obj(this), n = toLen(o.length); a = from(a, n); b = b === undefined ? n : from(b, n);
    const r = make(o, b > a ? b - a : 0); let k = 0; for (; a < b; a++, k++) if (a in o) add(r, k, o[a]); r.length = k; return r; },
  splice(at, count) { const o = obj(this), n = toLen(o.length), more = arguments.length > 2 ? arguments.length - 2 : 0;
    at = from(at, n); count = arguments.length === 0 ? 0 : arguments.length === 1 ? n - at : Math.max(0, Math.min(toInt(count), n - at));
    if (n + more - count > big) throw new TypeError("too long");
    const r = make(o, count); for (let i = 0; i < count; i++) if (at + i in o) add(r, i, o[at + i]); r.length = count;
    if (more < count) { for (let i = at; i < n - count; i++) if (i + count in o) o[i + more] = o[i + count]; else drop(o, i + more);
      for (let i = n; i > n - count + more; i--) drop(o, i - 1); }
    else if (more > count) for (let i = n - count; i > at; i--) if (i + count - 1 in o) o[i + more - 1] = o[i + count - 1]; else drop(o, i + more - 1);
    for (let i = 0; i < more; i++) o[at + i] = arguments[i + 2];
    o.length = n - count + more; return r; },
  concat(x) { const o = obj(this), r = make(o, 0); let k = 0;
    for (let j = -1; j < arguments.length; j++) { const x = j < 0 ? o : arguments[j]; let flat = isObj(x);
      if (flat) { const s = x[Symbol.isConcatSpreadable]; flat = s === undefined ? isArray(x) : !!s; }
      if (flat) { const n = toLen(x.length); if (k + n > big) throw new TypeError("too long"); for (let i = 0; i < n; i++, k++) if (i in x) add(r, k, x[i]); }
      else add(r, k++, x); }
    r.length = k; return r; },
  join(s) { const o = obj(this), n = toLen(o.length); s = s === undefined ? "," : String(s); if (!$.enter(o)) return ""; let r = "";
    try { for (let i = 0; i < n; i++) { if (i) r += s; const x = o[i]; if (x != null) r += String(x); } } finally { $.leave(); } return r; },
  toString() { const o = obj(this), f = o.join; return typeof f === "function" ? f.call(o) : O.prototype.toString.call(o); },
  toLocaleString() { const o = obj(this), n = toLen(o.length); let r = ""; for (let i = 0; i < n; i++) { if (i) r += ","; const x = o[i]; if (x != null) r += x.toLocaleString(); } return r; },
  reverse() { const o = obj(this), n = toLen(o.length); for (let a = 0, b = n - 1; a < b; a++, b--) { const has = a in o, x = o[a];
    if (b in o) { const y = o[b]; o[a] = y; if (has) o[b] = x; else drop(o, b); } else if (has) { drop(o, a); o[b] = x; } } return o; },
  shift() { const o = obj(this), n = toLen(o.length); if (!n) { o.length = 0; return undefined; } if ($.quick(o)) return $.shift(o);
    const x = o[0]; for (let i = 1; i < n; i++) if (i in o) o[i - 1] = o[i]; else drop(o, i - 1); drop(o, n - 1); o.length = n - 1; return x; },
  unshift(x) { const o = obj(this), n = toLen(o.length), k = arguments.length; if (n + k > big) throw new TypeError("too long");
    if (k) { for (let i = n; i > 0; i--) if (i - 1 in o) o[i + k - 1] = o[i - 1]; else drop(o, i + k - 1); for (let i = 0; i < k; i++) o[i] = arguments[i]; }
    return o.length = n + k; },
  fill(x, a = undefined, b = undefined) { const o = obj(this), n = toLen(o.length); a = from(a, n); b = b === undefined ? n : from(b, n); for (; a < b; a++) o[a] = x; return o; },
  copyWithin(to, a, b = undefined) { const o = obj(this), n = toLen(o.length); to = from(to, n); a = from(a, n); b = b === undefined ? n : from(b, n); let k = Math.min(b - a, n - to), d = 1;
    if (a < to && to < a + k) { d = -1; a += k - 1; to += k - 1; }
    for (; k > 0; k--, a += d, to += d) if (a in o) o[to] = o[a]; else drop(o, to); return o; },
  sort(f) { if (f !== undefined) fn(f); const o = obj(this), n = toLen(o.length), list = []; let holes = 0, none = 0;
    for (let i = 0; i < n; i++) if (i in o) { const x = o[i]; if (x === undefined) none++; else list.push(x); } else holes++;
    const r = sorted(list, f || less); let k = 0; for (; k < r.length; k++) o[k] = r[k]; while (none--) o[k++] = undefined; for (; k < n; k++) drop(o, k); return o; },
  flat(d = undefined) { const o = obj(this); d = d === undefined ? 1 : toInt(d); const r = make(o, 0); flatten(o, d, r); return r; },
  flatMap(f, t = undefined) { const o = obj(this), n = toLen(o.length); fn(f); const r = make(o, 0); let k = 0;
    for (let i = 0; i < n; i++) if (i in o) { const x = $call(f, t, o[i], i, o); if (isArray(x)) { const m = toLen(x.length); for (let j = 0; j < m; j++) if (j in x) add(r, k++, x[j]); } else add(r, k++, x); } return r; },
  at(i) { const o = obj(this), n = toLen(o.length); i = toInt(i); return o[i < 0 ? i + n : i]; },
  entries() { return iterator(obj(this), 2); }, keys() { return iterator(obj(this), 1); },
  toReversed() { return copy(this).reverse(); }, toSorted(f) { if (f !== undefined) fn(f); return copy(this).sort(f); },
  toSpliced(at, count) { const r = copy(this); r.splice(...arguments); return r; },
  with(i, x) { const r = copy(this), n = r.length; i = toInt(i); if (i < 0) i += n; if (i < 0 || i >= n) throw new RangeError("Invalid index"); r[i] = x; return r; }
});
const copy = o => { o = obj(o); const n = toLen(o.length), r = []; for (let i = 0; i < n; i++) r.push(o[i]); return r; };
const flatten = (o, d, r) => { const n = toLen(o.length); for (let i = 0; i < n; i++) if (i in o) { const x = o[i]; if (d > 0 && isArray(x)) flatten(x, d - 1, r); else add(r, r.length, x); } };
const less = (a, b) => { a = String(a); b = String(b); return a < b ? -1 : a > b ? 1 : 0; };
const sorted = (a, f) => { // merge sort, from runs of 1
  let n = a.length, b = new Array(n);
  for (let w = 1; w < n; w *= 2) { for (let i = 0; i < n; i += 2 * w) { let l = i, m = Math.min(i + w, n), r = m, e = Math.min(i + 2 * w, n), k = i;
      while (l < m && r < e) b[k++] = f(a[l], a[r]) > 0 ? a[r++] : a[l++];
      while (l < m) b[k++] = a[l++]; while (r < e) b[k++] = a[r++]; }
    const t = a; a = b; b = t; }
  return a; };
methods(Array, {
  isArray(x) { return isArray(x); },
  of() { const n = arguments.length, r = typeof this === "function" && $.maker(this) ? new this(n) : new Array(n); for (let i = 0; i < n; i++) add(r, i, arguments[i]); r.length = n; return r; },
  from(x, f = undefined, t = undefined) { if (f !== undefined) fn(f); const c = typeof this === "function" && $.maker(this) ? this : Array, it = x[Symbol.iterator]; let i = 0;
    if (it != null) { const r = new c(); for (const v of { [Symbol.iterator]() { return $call(it, x); } }) { add(r, i, f ? $call(f, t, v, i) : v); i++; } r.length = i; return r; }
    const o = obj(x), n = toLen(o.length), r = new c(n); for (; i < n; i++) add(r, i, f ? $call(f, t, o[i], i) : o[i]); r.length = n; return r; }
});
$.fn = fn; $.obj = obj; $.must = must; $.from = from; $.adds = add; $.define = define; $.apply = apply; $.fits = fits; $.descOf = descOf; $.describe = describe; $.sorted = sorted;
$.getter(Array, Symbol.species, { get [Symbol.species]() { return this; } });
})
}TEXT
