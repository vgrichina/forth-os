\ domapi.fth: more of the Web's interfaces for scripts, those real sites ask for after domjs.fth's: the classes of what observers
\ give, Range and Selection, streams, a BroadcastChannel inside the page, and names that sites test for. All of it is JavaScript
\ that runs when a page with scripts begins, over domjs.fth. Nothing here reaches outside the page: WebSocket, EventSource and
\ Worker are there, but each fails at once as if the network said no. Load it after dom.fth. See ../BROWSER.md, "Scripts".
HEX  NATIVE-OFF
TEXT{ API-JS
(function () { "use strict";
const G = globalThis, O = Object, doc = document, def = (o, k, v) => O.defineProperty(o, k, { value: v, writable: true, configurable: true }), put = (k, v) => def(G, k, v);
const getter = (o, k, get, set) => O.defineProperty(o, k, { get, set, configurable: true, enumerable: true }), soon = f => G.setTimeout(f, 0), fail = (m, n) => { throw new G.DOMException(m, n); };
const later = (t, e) => soon(() => t.dispatchEvent(e)), defaults = (C, o) => { for (const k in o) def(C.prototype, k, o[k]); };
const reflect = (C, k, a, d = "") => getter(C.prototype, k, function () { return this.getAttribute(a) ?? d; }, function (v) { this.setAttribute(a, v); });
const tokens = (C, k, a) => getter(C.prototype, k, function () { return new G.DOMTokenList(this, a); }, function (v) { this.setAttribute(a, v); });

// --- what observers give are of their classes ---
class IntersectionObserverEntry { constructor(o = {}) { O.assign(this, o); } }
defaults(IntersectionObserverEntry, { boundingClientRect: null, intersectionRect: null, rootBounds: null, intersectionRatio: 0, isIntersecting: false, isVisible: false, target: null, time: 0 });
class ResizeObserverSize { constructor(i, b) { this.inlineSize = i; this.blockSize = b; } }
class ResizeObserverEntry { constructor(o = {}) { O.assign(this, o); const r = this.contentRect; if (r && !this.contentBoxSize) { const s = [new ResizeObserverSize(r.width, r.height)]; this.contentBoxSize = this.borderBoxSize = this.devicePixelContentBoxSize = s; } } }
defaults(ResizeObserverEntry, { target: null, contentRect: null, contentBoxSize: null, borderBoxSize: null, devicePixelContentBoxSize: null });
class MutationRecord { constructor(o = {}) { O.assign(this, o); } }
defaults(MutationRecord, { type: "", target: null, addedNodes: null, removedNodes: null, previousSibling: null, nextSibling: null, attributeName: null, attributeNamespace: null, oldValue: null });
const classed = (Was, Entry) => { const as = l => l.map(e => e instanceof Entry ? e : O.setPrototypeOf(e, Entry.prototype));
  const C = { [Was.name]: class extends Was { constructor(f, o) { if (typeof f !== "function") throw new TypeError("Failed to construct '" + Was.name + "': parameter 1 is not of type 'Function'.");
    super(function (l, me) { return f.call(this, as(l), me); }, o); } takeRecords() { return as(super.takeRecords?.() || []); } } }[Was.name];
  put(Was.name, C); put(Entry.name, Entry); };
classed(G.IntersectionObserver, IntersectionObserverEntry); classed(G.ResizeObserver, ResizeObserverEntry); classed(G.MutationObserver, MutationRecord); put("ResizeObserverSize", ResizeObserverSize);

// --- Range and Selection: boundary points are (node, offset) ---
const len = n => n.nodeType === 1 || n.nodeType === 9 || n.nodeType === 11 ? n.childNodes.length : (n.data ?? "").length;
const index = n => { let i = 0; for (let m = n.previousSibling; m; m = m.previousSibling) i++; return i; };
const rootOf = n => { while (n.parentNode) n = n.parentNode; return n; };
const order = (a, i, b, j) => { // -1 before, 0 same, 1 after
  if (a === b) return i === j ? 0 : i < j ? -1 : 1;
  const p = a.compareDocumentPosition(b);
  if (p & 2) return -order(b, j, a, i);                                       // b before a
  if (p & 16) { let c = b; while (c.parentNode !== a) c = c.parentNode; return index(c) < i ? 1 : -1; }      // a holds b
  return -1; };
const check = (n, i) => { if (!n || !n.nodeType) throw new TypeError("parameter 1 is not of type 'Node'."); if (n.nodeType === 10) fail("The node provided is of type 'DocumentType'.", "InvalidNodeTypeError");
  i = i >>> 0; if (i > len(n)) fail("The offset " + i + " is larger than the node's length (" + len(n) + ").", "IndexSizeError"); return i; };
const parentOf = n => { const p = n.parentNode; if (!p) fail("the given Node has no parent.", "InvalidNodeTypeError"); return p; };
const S = new WeakMap(), st = r => S.get(r);
const updateRange = (r, sc, so, ec, eo) => {
  const s = st(r); if (s.sc === sc && s.so === so && s.ec === ec && s.eo === eo) return;
  O.assign(s, { sc, so, ec, eo }); if (r === only) changed();
};
const inside = (n, r) => { const s = st(r); return rootOf(n) === rootOf(s.sc) && order(n, 0, s.sc, s.so) > 0 && order(n, len(n), s.ec, s.eo) < 0; };
const textOf = r => { const s = st(r); if (s.sc === s.ec && s.sc.nodeType === 3) return s.sc.data.slice(s.so, s.eo); let t = "";
  if (s.sc.nodeType === 3) t += s.sc.data.slice(s.so);
  const w = doc.createTreeWalker(rootOf(s.sc), 4); for (let n = w.nextNode(); n; n = w.nextNode()) if (n !== s.sc && n !== s.ec && inside(n, r)) t += n.data;
  if (s.ec.nodeType === 3 && s.ec !== s.sc) t += s.ec.data.slice(0, s.eo); return t; };
const carry = (r, cut) => { // the spec's "clone the contents" and "extract", in one
  const s = st(r), f = doc.createDocumentFragment(); if (s.sc === s.ec && s.so === s.eo) return f;
  const { sc, so, ec, eo } = s, chars = n => n.nodeType === 3 || n.nodeType === 4 || n.nodeType === 7 || n.nodeType === 8;
  if (sc === ec && chars(sc)) { const c = sc.cloneNode(); c.data = sc.data.slice(so, eo); f.append(c); if (cut) { sc.deleteData(so, eo - so); updateRange(r, sc, so, sc, so); } return f; }
  let common = sc; while (!(common === ec || common.contains(ec))) common = common.parentNode;
  const kids = [...common.childNodes], first = sc.contains(ec) ? null : kids.find(k => k.contains(sc)), last = ec.contains(sc) ? null : kids.find(k => k.contains(ec));
  const whole = kids.filter(k => inside(k, r)); let nn = sc, no = so;
  if (cut && !sc.contains(ec)) { let n = sc; while (n.parentNode !== common) n = n.parentNode; nn = common; no = index(n) + 1; }
  const part = (k, a, ao, b, bo) => { if (chars(k)) { const c = k.cloneNode(); c.data = k.data.slice(ao, bo); f.append(c); if (cut) k.data = k.data.slice(0, ao) + k.data.slice(bo); return; }
    const c = k.cloneNode(), sub = new Range(); sub.setStart(a, ao); sub.setEnd(b, bo); c.append(carry(sub, cut)); f.append(c); };
  if (first) part(first, sc, so, first, len(first)); for (const k of whole) f.append(cut ? k : k.cloneNode(true)); if (last) part(last, last, 0, ec, eo);
  if (cut) updateRange(r, nn, no, nn, no); return f; };
class AbstractRange {}
class Range extends AbstractRange {
  constructor() { super(); S.set(this, { sc: doc, so: 0, ec: doc, eo: 0 }); }
  get startContainer() { return st(this).sc; } get startOffset() { return st(this).so; } get endContainer() { return st(this).ec; } get endOffset() { return st(this).eo; }
  get collapsed() { const s = st(this); return s.sc === s.ec && s.so === s.eo; }
  get commonAncestorContainer() { let n = st(this).sc; const e = st(this).ec; while (!(n === e || n.contains(e))) n = n.parentNode; return n; }
  setStart(n, i) { i = check(n, i); const s = st(this); if (rootOf(n) !== rootOf(s.ec) || order(n, i, s.ec, s.eo) > 0) updateRange(this, n, i, n, i); else updateRange(this, n, i, s.ec, s.eo); }
  setEnd(n, i) { i = check(n, i); const s = st(this); if (rootOf(n) !== rootOf(s.sc) || order(n, i, s.sc, s.so) < 0) updateRange(this, n, i, n, i); else updateRange(this, s.sc, s.so, n, i); }
  setStartBefore(n) { this.setStart(parentOf(n), index(n)); } setStartAfter(n) { this.setStart(parentOf(n), index(n) + 1); }
  setEndBefore(n) { this.setEnd(parentOf(n), index(n)); } setEndAfter(n) { this.setEnd(parentOf(n), index(n) + 1); }
  selectNode(n) { const p = parentOf(n), i = index(n); this.setStart(p, i); this.setEnd(p, i + 1); }
  selectNodeContents(n) { check(n, 0); updateRange(this, n, 0, n, len(n)); }
  collapse(start = false) { const s = st(this), n = start ? s.sc : s.ec, i = start ? s.so : s.eo; updateRange(this, n, i, n, i); }
  cloneRange() { const r = new Range(); S.set(r, { ...st(this) }); return r; } detach() {}
  compareBoundaryPoints(how, r) { if (how >>> 0 > 3) fail("The comparison method provided must be one of 'START_TO_START', 'START_TO_END', 'END_TO_END', or 'END_TO_START'.", "NotSupportedError");
    const a = st(this), b = st(r); if (rootOf(a.sc) !== rootOf(b.sc)) fail("The two Ranges are not in the same tree.", "WrongDocumentError");
    return [() => order(a.sc, a.so, b.sc, b.so), () => order(a.ec, a.eo, b.sc, b.so), () => order(a.ec, a.eo, b.ec, b.eo), () => order(a.sc, a.so, b.ec, b.eo)][how](); }
  comparePoint(n, i) { i = check(n, i); const s = st(this); if (rootOf(n) !== rootOf(s.sc)) fail("The node provided and the Range are not in the same tree.", "WrongDocumentError");
    return order(n, i, s.sc, s.so) < 0 ? -1 : order(n, i, s.ec, s.eo) > 0 ? 1 : 0; }
  isPointInRange(n, i) { const s = st(this); if (rootOf(n) !== rootOf(s.sc)) return false; return this.comparePoint(n, i) === 0; }
  intersectsNode(n) { const s = st(this); if (rootOf(n) !== rootOf(s.sc)) return false; const p = n.parentNode; if (!p) return true; const i = index(n);
    return order(p, i, s.ec, s.eo) < 0 && order(p, i + 1, s.sc, s.so) > 0; }
  toString() { return textOf(this); }
  cloneContents() { return carry(this, false); } extractContents() { return carry(this, true); } deleteContents() { carry(this, true); }
  insertNode(n) { const s = st(this), was = this.collapsed; let p = s.sc, at; if (p.nodeType === 3) { at = p.splitText(s.so); p = at.parentNode; } else at = p.childNodes[s.so] || null;
    const to = (at ? index(at) : p.childNodes.length) + (n.nodeType === 11 ? n.childNodes.length : 1); p.insertBefore(n, at); if (was) updateRange(this, s.sc, s.so, p, to); }
  surroundContents(n) { const f = this.extractContents(); while (n.firstChild) n.firstChild.remove(); this.insertNode(n); n.append(f); this.selectNode(n); }
  createContextualFragment(t) { const n = st(this).sc, e = n.nodeType === 1 ? n : n.parentElement || doc.body, b = doc.createElement(e.localName === "html" ? "body" : e.localName); b.innerHTML = t; const f = doc.createDocumentFragment(); f.append(...b.childNodes); return f; }
  getBoundingClientRect() { const n = st(this).sc, e = n.nodeType === 1 ? n : n.parentElement; return e ? e.getBoundingClientRect() : new G.DOMRect(); }
  getClientRects() { return [this.getBoundingClientRect()]; } }
O.entries({ START_TO_START: 0, START_TO_END: 1, END_TO_END: 2, END_TO_START: 3 }).forEach(([k, v]) => { def(Range, k, v); def(Range.prototype, k, v); });
class StaticRange extends AbstractRange { constructor(o) { super(); if (!o) throw new TypeError("Failed to construct 'StaticRange': 1 argument required, but only 0 present."); for (const k of ["startContainer", "startOffset", "endContainer", "endOffset"]) this[k] = o[k]; }
  get collapsed() { return this.startContainer === this.endContainer && this.startOffset === this.endOffset; } }
let only = null, direction = "none", pendingChange = false;    // one range, with an optional direction
const fireSelectionChange = G["\x01selectionchange"];
const changed = () => { if (!pendingChange) { pendingChange = true; soon(() => { pendingChange = false; fireSelectionChange(); }); } };
const select = (r, dir = "none") => { only = r; direction = dir; changed(); };
const connected = n => { if (!(n instanceof G.Node)) throw new TypeError("parameter is not a Node"); return rootOf(n) === doc; };
const makeSelection = (a, ao, f, fo) => {
  const r = new Range(), back = order(a, ao, f, fo) > 0;
  if (back) updateRange(r, f, fo, a, ao); else updateRange(r, a, ao, f, fo);
  select(r, back ? "backward" : "forward");
};
class Selection {
  constructor() { throw new TypeError("Illegal constructor"); }
  get rangeCount() { return only ? 1 : 0; } get isCollapsed() { return !only || only.collapsed; } get type() { return !only ? "None" : only.collapsed ? "Caret" : "Range"; }
  get anchorNode() { return only ? direction === "backward" ? only.endContainer : only.startContainer : null; } get anchorOffset() { return only ? direction === "backward" ? only.endOffset : only.startOffset : 0; }
  get focusNode() { return only ? direction === "backward" ? only.startContainer : only.endContainer : null; } get focusOffset() { return only ? direction === "backward" ? only.startOffset : only.endOffset : 0; }
  get direction() { return this.isCollapsed ? "none" : direction; }
  getRangeAt(i) { if (i >>> 0 !== 0 || !only) fail("The index provided (" + i + ") is greater than or equal to the maximum bound (" + this.rangeCount + ").", "IndexSizeError"); return only; }
  addRange(r) { if (!(r instanceof Range)) throw new TypeError("parameter is not a Range"); if (!only && rootOf(r.startContainer) === doc) select(r); }
  removeRange(r) { if (!(r instanceof Range)) throw new TypeError("parameter is not a Range"); if (r !== only) fail("The given range isn't in document.", "NotFoundError"); select(null); }
  removeAllRanges() { if (only) select(null); } empty() { this.removeAllRanges(); }
  collapse(n, i = 0) { if (n === null) return this.removeAllRanges(); if (!connected(n)) return; const r = new Range(); r.setStart(n, i); select(r); } setPosition(n, i) { this.collapse(n, i); }
  collapseToStart() { if (!only) fail("there is no selection.", "InvalidStateError"); this.collapse(only.startContainer, only.startOffset); }
  collapseToEnd() { if (!only) fail("there is no selection.", "InvalidStateError"); this.collapse(only.endContainer, only.endOffset); }
  extend(n, i = 0) { if (!connected(n)) return; if (!only) fail("This Selection object doesn't have any Ranges.", "InvalidStateError"); makeSelection(this.anchorNode, this.anchorOffset, n, check(n, i)); }
  setBaseAndExtent(a, ao, f, fo) { if (!connected(a) || !connected(f)) return; ao = check(a, ao); fo = check(f, fo); makeSelection(a, ao, f, fo); }
  selectAllChildren(n) { if (!connected(n)) return; check(n, 0); const r = new Range(); updateRange(r, n, 0, n, n.childNodes.length); select(r, "forward"); }
  containsNode(n, part = false) { if (!(n instanceof G.Node)) throw new TypeError("parameter is not a Node"); if (!only || rootOf(n) !== doc || !n.parentNode) return false;
    const s = st(only), p = n.parentNode, i = index(n);
    return part ? only.intersectsNode(n) : (s.sc === n || order(s.sc, s.so, p, i) <= 0) && (s.ec === n || order(s.ec, s.eo, p, i + 1) >= 0); }
  deleteFromDocument() { if (only) only.deleteContents(); } modify() {} toString() { return only ? only.toString() : ""; } }
const selection = O.create(Selection.prototype), give = () => selection;
put("Range", Range); put("StaticRange", StaticRange); put("Selection", Selection); put("AbstractRange", AbstractRange);
O.defineProperty(Selection.prototype, Symbol.toStringTag, { value: "Selection", configurable: true });
put("getSelection", give); def(G.Document.prototype, "getSelection", give); def(G.Document.prototype, "createRange", () => new Range());

// --- streams, small: what is written comes out in order; no sizes, no backpressure but the queue ---
const each = (r, f) => r.read().then(x => x.done ? undefined : Promise.resolve(f(x.value)).then(() => each(r, f)));   // all a reader gives, in order
const settle = () => { let ok, no; const p = new Promise((a, b) => { ok = a; no = b; }); return { p, ok, no }; };
class ReadableStream {
  constructor(src = {}) { const q = [], s = { q, state: "readable", wait: [], reason: undefined, locked: false, src, closed: settle() };
    S.set(this, s); s.closed.p.catch(() => {});
    const c = s.c = { enqueue: v => { if (s.state !== "readable" || s.closing) throw new TypeError("Cannot enqueue a chunk into a closed stream"); const w = s.wait.shift(); if (w) w.ok({ value: v, done: false }); else q.push(v); },
      close: () => { s.closing = true; if (!q.length) this["\x01end"](); }, error: e => this["\x01err"](e), get desiredSize() { return s.state === "readable" ? 1 - q.length : null; } };
    def(this, "\x01end", () => { if (s.state !== "readable") return; s.state = "closed"; for (const w of s.wait.splice(0)) w.ok({ value: undefined, done: true }); s.closed.ok(); });
    def(this, "\x01err", e => { if (s.state !== "readable") return; s.state = "errored"; s.reason = e; q.length = 0; for (const w of s.wait.splice(0)) w.no(e); s.closed.no(e); });
    Promise.resolve(src.start?.(c)).then(() => { s.started = true; this["\x01pull"](); }, e => this["\x01err"](e)); }
  get locked() { return st(this).locked; }
  getReader() { const s = st(this); if (s.locked) throw new TypeError("ReadableStreamDefaultReader constructor can only accept readable streams that are not yet locked to a reader"); s.locked = true; const me = this;
    return { get closed() { return s.closed.p; }, releaseLock() { s.locked = false; }, cancel: r => me.cancel(r, true),
      read() { if (s.q.length) { const v = s.q.shift(); if (s.closing && !s.q.length) me["\x01end"](); else me["\x01pull"](); return Promise.resolve({ value: v, done: false }); }
        if (s.state === "closed") return Promise.resolve({ value: undefined, done: true }); if (s.state === "errored") return Promise.reject(s.reason);
        const w = settle(); s.wait.push(w); me["\x01pull"](); return w.p; } }; }
  cancel(r, mine) { const s = st(this); if (s.locked && !mine) return Promise.reject(new TypeError("Cannot cancel a stream that already has a reader")); s.q.length = 0; this["\x01end"](); return Promise.resolve(s.src.cancel?.(r)).then(() => undefined); }
  pipeTo(w, o = {}) { const r = this.getReader(), out = w.getWriter(), free = () => { r.releaseLock(); out.releaseLock(); };
    return each(r, v => out.write(v)).then(() => o.preventClose ? undefined : out.close()).then(free, e => { free(); throw e; }); }
  pipeThrough(t, o) { this.pipeTo(t.writable, o).catch(() => {}); return t.readable; }
  tee() { const r = this.getReader(), a = [], two = [0, 1].map(i => new ReadableStream({ start(c) { a[i] = c; } }));
    each(r, v => { for (const c of a) c.enqueue(v); }).then(() => { for (const c of a) c.close(); }, e => { for (const c of a) c.error(e); }); return two; }
  [Symbol.asyncIterator]() { const r = this.getReader(), end = v => { r.releaseLock(); return { value: v, done: true }; };
    return { next: () => r.read().then(x => x.done ? end() : x), return: v => Promise.resolve(end(v)), [Symbol.asyncIterator]() { return this; } }; }
  values() { return this[Symbol.asyncIterator](); }
  static from(l) { const it = (l[Symbol.asyncIterator] || l[Symbol.iterator]).call(l); return new ReadableStream({ pull: c => Promise.resolve(it.next()).then(x => x.done ? c.close() : Promise.resolve(x.value).then(v => c.enqueue(v))) }); } }
def(ReadableStream.prototype, "\x01pull", function () { const s = st(this); if (s.pulling || !s.started || s.state !== "readable" || !s.src.pull || s.q.length && !s.wait.length) return; s.pulling = true;
  Promise.resolve().then(() => s.src.pull(s.c)).then(() => { s.pulling = false; if (s.wait.length) this["\x01pull"](); }, e => this["\x01err"](e)); });
class WritableStream {
  constructor(sink = {}) { const s = { sink, chain: Promise.resolve(sink.start?.({ error: e => { s.bad = e; } })), locked: false, state: "writable" }; S.set(this, s); }
  get locked() { return st(this).locked; }
  getWriter() { const s = st(this); if (s.locked) throw new TypeError("Cannot create writer when WritableStream is locked"); s.locked = true; const go = f => (s.chain = s.chain.then(() => { if (s.bad) throw s.bad; return f(); }));
    const w = { get ready() { return Promise.resolve(); }, get desiredSize() { return 1; }, get closed() { return s.chain.then(() => undefined); }, releaseLock() { s.locked = false; },
      write: v => s.state !== "writable" ? Promise.reject(new TypeError("This writable stream is closed")) : go(() => s.sink.write?.(v, {})),
      close: () => { s.state = "closed"; return go(() => s.sink.close?.()); }, abort: r => { s.state = "errored"; return Promise.resolve(s.sink.abort?.(r)); } }; return w; }
  close() { const w = this.getWriter(), p = w.close(); w.releaseLock(); return p; } abort(r) { return Promise.resolve(st(this).sink.abort?.(r)); } }
class TransformStream {
  constructor(t = {}) { let out; this.readable = new ReadableStream({ start(c) { out = c; } }); const c = { enqueue: v => out.enqueue(v), error: e => out.error(e), terminate: () => out.close(), get desiredSize() { return 1; } };
    this.writable = new WritableStream({ start: () => t.start?.(c), write: v => t.transform ? t.transform(v, c) : out.enqueue(v), close: () => Promise.resolve(t.flush?.(c)).then(() => out.close()), abort: e => out.error(e) }); } }
put("ReadableStream", ReadableStream); put("WritableStream", WritableStream); put("TransformStream", TransformStream);
put("ByteLengthQueuingStrategy", class ByteLengthQueuingStrategy { constructor(o) { this.highWaterMark = o?.highWaterMark; } size(c) { return c.byteLength; } });
put("CountQueuingStrategy", class CountQueuingStrategy { constructor(o) { this.highWaterMark = o?.highWaterMark; } size() { return 1; } });

// --- in the page only ---
const channels = new Set();
class BroadcastChannel extends G.EventTarget {
  constructor(name) { if (!arguments.length) throw new TypeError("Failed to construct 'BroadcastChannel': 1 argument required, but only 0 present."); super(); this.name = String(name); this.onmessage = this.onmessageerror = null; channels.add(this); }
  postMessage(m) { if (!channels.has(this)) fail("Channel is closed", "InvalidStateError"); const d = G.structuredClone(m);
    for (const c of channels) if (c !== this && c.name === this.name) soon(() => { if (!channels.has(c)) return; const e = new G.MessageEvent("message", { data: G.structuredClone(d), origin: location.origin }); c.onmessage?.call(c, e); c.dispatchEvent(e); }); }
  close() { channels.delete(this); } }
put("BroadcastChannel", BroadcastChannel);
const refused = (me, also) => soon(() => { me.readyState = me.CLOSED; const e = new G.Event("error"); me.onerror?.call(me, e); me.dispatchEvent(e); also?.(); });
const states = (C, o) => { for (const k in o) { def(C, k, o[k]); def(C.prototype, k, o[k]); } };
class WebSocket extends G.EventTarget {
  constructor(url, protocols) { super(); let u; try { u = new URL(url, location.href); } catch (e) { fail("The URL '" + url + "' is invalid.", "SyntaxError"); }
    if (u.protocol === "http:") u.protocol = "ws:"; else if (u.protocol === "https:") u.protocol = "wss:"; if (u.protocol !== "ws:" && u.protocol !== "wss:" || u.hash) fail("The URL's scheme must be either 'http', 'https', 'ws', or 'wss'. '" + u.protocol.slice(0, -1) + "' is not allowed.", "SyntaxError");
    O.assign(this, { url: u.href, readyState: 0, protocol: "", extensions: "", bufferedAmount: 0, binaryType: "blob", onopen: null, onerror: null, onclose: null, onmessage: null });
    refused(this, () => { const e = new G.CloseEvent("close", { code: 1006, reason: "", wasClean: false }); this.onclose?.call(this, e); this.dispatchEvent(e); }); }
  send() { if (this.readyState === 0) fail("Still in CONNECTING state.", "InvalidStateError"); } close() { this.readyState = 3; } }
class CloseEvent extends G.Event { constructor(t, o = {}) { super(t, o); this.code = o.code ?? 0; this.reason = o.reason ?? ""; this.wasClean = !!o.wasClean; } }
put("CloseEvent", CloseEvent); put("WebSocket", WebSocket);
class EventSource extends G.EventTarget { constructor(url, o = {}) { super(); this.url = new URL(url, location.href).href; this.withCredentials = !!o.withCredentials; this.readyState = 0; this.onopen = this.onmessage = this.onerror = null; refused(this); } close() { this.readyState = 2; } }
put("EventSource", EventSource); states(WebSocket, { CONNECTING: 0, OPEN: 1, CLOSING: 2, CLOSED: 3 }); states(EventSource, { CONNECTING: 0, OPEN: 1, CLOSED: 2 });
class Worker extends G.EventTarget { constructor(url) { if (!arguments.length) throw new TypeError("Failed to construct 'Worker': 1 argument required, but only 0 present."); super(); new URL(url, location.href); this.onmessage = this.onerror = this.onmessageerror = null; refused(this); } postMessage() {} terminate() {} }
put("Worker", Worker); put("SharedWorker", class SharedWorker extends Worker { constructor(url) { super(url); this.port = new G.MessageChannel().port1; } });

// --- events, points, fonts, animations ---
const event = (name, Base, fields) => put(name, { [name]: class extends Base { constructor(t, o = {}) { super(t, o); for (const k in fields) this[k] = o[k] === undefined ? fields[k] : o[k]; } } }[name]);
event("ClipboardEvent", G.Event, { clipboardData: null }); event("CompositionEvent", G.UIEvent, { data: "" }); event("DragEvent", G.MouseEvent, { dataTransfer: null });
event("ToggleEvent", G.Event, { oldState: "", newState: "" }); event("PageTransitionEvent", G.Event, { persisted: false });
defaults(G.Event, { type: "", target: null, currentTarget: null, eventPhase: 0, bubbles: false, cancelable: false, composed: false, defaultPrevented: false, timeStamp: 0 });
class DOMPointReadOnly { constructor(x = 0, y = 0, z = 0, w = 1) { this.x = +x; this.y = +y; this.z = +z; this.w = +w; } static fromPoint(p = {}) { return new this(p.x, p.y, p.z, p.w); }
  matrixTransform(m = {}) { const { a = 1, b = 0, c = 0, d = 1, e = 0, f = 0 } = m; return new DOMPoint(a * this.x + c * this.y + e, b * this.x + d * this.y + f, this.z, this.w); } toJSON() { const { x, y, z, w } = this; return { x, y, z, w }; } }
class DOMPoint extends DOMPointReadOnly {}
put("DOMPointReadOnly", DOMPointReadOnly); put("DOMPoint", DOMPoint);
class FontFace { constructor(family, source, d = {}) { O.assign(this, { family: String(family), style: d.style || "normal", weight: String(d.weight || "normal"), stretch: d.stretch || "normal", unicodeRange: d.unicodeRange || "U+0-10FFFF", variant: "normal", featureSettings: "normal", display: d.display || "auto", status: "unloaded" });
  const s = settle(); def(this, "\x01s", s); this.loaded = s.p; } load() { this.status = "loaded"; this["\x01s"].ok(this); return this.loaded; } }   // we draw with our own letters: nothing is fetched
put("FontFace", FontFace);
class AnimationEffect {}
class KeyframeEffect extends AnimationEffect { constructor(target, frames, o) { super(); this.target = target; this.composite = "replace"; def(this, "\x01f", frames); def(this, "\x01o", o); } getKeyframes() { const f = this["\x01f"]; return Array.isArray(f) ? f : []; } getTiming() { const o = this["\x01o"]; return typeof o === "number" ? { duration: o } : { ...(o || {}) }; } }
class Animation extends G.EventTarget {}
put("KeyframeEffect", KeyframeEffect); put("AnimationEffect", AnimationEffect); put("Animation", Animation);
const animate = G.Element.prototype.animate; def(G.Element.prototype, "animate", function (frames, o) { const a = animate.call(this, frames, o); O.setPrototypeOf(a, Animation.prototype); a.effect = new KeyframeEffect(this, frames, o); a.id = o?.id || ""; return a; });
const internals = G.HTMLElement.prototype.attachInternals; class ElementInternals {} put("ElementInternals", ElementInternals);
if (internals) def(G.HTMLElement.prototype, "attachInternals", function () { const i = internals.call(this); return O.getPrototypeOf(i) === O.prototype ? O.setPrototypeOf(i, ElementInternals.prototype) : i; });

// --- what sites look for by name ---
class NamedNodeMap extends Array { item(i) { return this[i >>> 0] ?? null; } getNamedItem(n) { n = String(n).toLowerCase(); return this.find(a => a.name === n) ?? null; } getNamedItemNS(s, n) { return this.find(a => a.localName === n && a.namespaceURI === s) ?? null; } }
const attrs = O.getOwnPropertyDescriptor(G.Element.prototype, "attributes"); if (attrs?.get) getter(G.Element.prototype, "attributes", function () { const a = attrs.get.call(this); try { O.setPrototypeOf(a, NamedNodeMap.prototype); } catch (e) {} return a; });
put("NamedNodeMap", NamedNodeMap);
const typed = (name, o, Base = O) => { const C = { [name]: class {} }[name]; if (Base !== O) O.setPrototypeOf(C.prototype, Base.prototype); try { if (o && O.getPrototypeOf(o) === Base.prototype) O.setPrototypeOf(o, C.prototype); } catch (e) {} put(name, C); return C; };
typed("Navigator", navigator); typed("Screen", screen); typed("Performance", performance, G.EventTarget);
class PerformanceEntry { toJSON() { const { name, entryType, startTime, duration } = this; return { name, entryType, startTime, duration }; } }
defaults(PerformanceEntry, { name: "", entryType: "", startTime: 0, duration: 0 }); put("PerformanceEntry", PerformanceEntry);
for (const [n, k] of [["PerformanceMark", "mark"], ["PerformanceMeasure", "measure"]]) { const C = { [n]: class extends PerformanceEntry {} }[n]; put(n, C); const was = performance[k];
  if (typeof was === "function") def(performance, k, function (...a) { const e = was.apply(this, a); if (e && typeof e === "object" && O.getPrototypeOf(e) === O.prototype) O.setPrototypeOf(e, C.prototype); return e; }); }
for (const k of ["getEntries", "getEntriesByType", "getEntriesByName"]) { const was = performance[k]; if (typeof was === "function") def(performance, k, function (...a) { const l = was.apply(this, a) || []; for (const e of l) if (e && O.getPrototypeOf(e) === O.prototype) O.setPrototypeOf(e, PerformanceEntry.prototype); return l; }); }
getter(G, "origin", () => location.origin); put("external", { AddSearchProvider() {}, IsSearchProviderInstalled() { return 0; } });
if (!("prerendering" in doc)) getter(O.getPrototypeOf(doc), "prerendering", () => false);
const trusted = n => { const C = { [n]: class { toString() { return this["\x01v"]; } toJSON() { return this["\x01v"]; } } }[n]; put(n, C); return v => { const t = new C(); def(t, "\x01v", String(v)); return t; }; };
const html = trusted("TrustedHTML"), script = trusted("TrustedScript"), url = trusted("TrustedScriptURL"), policies = new Map();
class TrustedTypePolicy { constructor(name, r) { this.name = name; def(this, "\x01r", r || {}); }
  createHTML(s, ...a) { const f = this["\x01r"].createHTML; if (!f) throw new TypeError("Policy " + this.name + "'s TrustedTypePolicyOptions did not specify a 'createHTML' member."); return html(f(String(s), ...a) ?? "null"); }
  createScript(s, ...a) { const f = this["\x01r"].createScript; if (!f) throw new TypeError("Policy " + this.name + "'s TrustedTypePolicyOptions did not specify a 'createScript' member."); return script(f(String(s), ...a) ?? "null"); }
  createScriptURL(s, ...a) { const f = this["\x01r"].createScriptURL; if (!f) throw new TypeError("Policy " + this.name + "'s TrustedTypePolicyOptions did not specify a 'createScriptURL' member."); return url(f(String(s), ...a) ?? "null"); } }
class TrustedTypePolicyFactory { createPolicy(n, r) { const p = new TrustedTypePolicy(String(n), r); if (n === "default") policies.set(n, p); return p; } isHTML(v) { return v instanceof G.TrustedHTML; } isScript(v) { return v instanceof G.TrustedScript; } isScriptURL(v) { return v instanceof G.TrustedScriptURL; }
  get emptyHTML() { return html(""); } get emptyScript() { return script(""); } get defaultPolicy() { return policies.get("default") || null; } getAttributeType() { return null; } getPropertyType() { return null; } }
put("TrustedTypePolicy", TrustedTypePolicy); put("TrustedTypePolicyFactory", TrustedTypePolicyFactory); put("trustedTypes", new TrustedTypePolicyFactory());
const N = navigator, more = (k, v) => { try { if (!(k in N)) def(N, k, v); } catch (e) {} }, brands = O.freeze([O.freeze({ brand: "Not.A/Brand", version: "99" })]);
more("canShare", () => false); more("share", () => Promise.reject(new G.DOMException("Share is not allowed here.", "NotAllowedError")));
more("connection", O.assign(new G.EventTarget(), { effectiveType: "4g", downlink: 10, rtt: 50, saveData: false, type: "wifi", onchange: null }));
more("locks", { request(name, o, f) { if (typeof o === "function") f = o; return Promise.resolve().then(() => f({ name: String(name), mode: o?.mode || "exclusive" })); }, query: () => Promise.resolve({ held: [], pending: [] }) });
more("mediaDevices", O.assign(new G.EventTarget(), { enumerateDevices: () => Promise.resolve([]), getUserMedia: () => Promise.reject(new G.DOMException("Permission denied", "NotAllowedError")), getSupportedConstraints: () => ({}), ondevicechange: null }));
more("storage", { estimate: () => Promise.resolve({ quota: 0, usage: 0 }), persist: () => Promise.resolve(false), persisted: () => Promise.resolve(false), getDirectory: () => Promise.reject(new G.DOMException("not here", "SecurityError")) });
const ua = { brands, mobile: true, platform: "Android", toJSON() { return { brands, mobile: true, platform: "Android" }; },
  getHighEntropyValues: h => Promise.resolve({ brands, mobile: true, platform: "Android", architecture: "arm", bitness: "64", model: "", platformVersion: "10.0.0", uaFullVersion: "1.0", fullVersionList: brands, wow64: false }) };
more("userAgentData", ua);
defaults(G.MediaQueryList, { media: "", onchange: null });
getter(G.Element.prototype, "assignedSlot", () => null); tokens(G.Element, "part", "part");
tokens(G.HTMLScriptElement, "blocking", "blocking"); reflect(G.HTMLScriptElement, "event", "event"); reflect(G.HTMLScriptElement, "htmlFor", "for");
getter(G.HTMLScriptElement.prototype, "fetchPriority", function () { const v = (this.getAttribute("fetchpriority") || "").toLowerCase(); return v === "high" || v === "low" ? v : "auto"; }, function (v) { this.setAttribute("fetchpriority", v); });
const P = G.HTMLElement.prototype, open = new WeakSet();                 // popovers: shown or not; a hidden one is out of sight by display
getter(P, "popover", function () { const v = this.getAttribute("popover"); return v === null ? null : v === "manual" ? "manual" : "auto"; }, function (v) { v === null ? this.removeAttribute("popover") : this.setAttribute("popover", v); });
const toggle = (e, show) => { if (!e.hasAttribute("popover")) fail("Not supported on elements that do not have a valid value for the 'popover' attribute.", "NotSupportedError"); if (open.has(e) === show) return;
  if (show) open.add(e); else open.delete(e); e.style.display = show ? "block" : ""; const o = { oldState: show ? "closed" : "open", newState: show ? "open" : "closed" }; e.dispatchEvent(new G.ToggleEvent("beforetoggle", o)); later(e, new G.ToggleEvent("toggle", o)); };
def(P, "showPopover", function () { toggle(this, true); }); def(P, "hidePopover", function () { toggle(this, false); });
def(P, "togglePopover", function (f) { const show = f === undefined ? !open.has(this) : !!f; toggle(this, show); return show; });
})();
(() => { "use strict"; const get = fetch, U = URL, d = document;   // modules (import(), es-module-shims): their text comes as a script would fetch it
  const load = (url, n, $) => { get(url).then(r => r.ok ? r.text() : Promise.reject(new TypeError("HTTP " + r.status))).then(t => $.loaded(n, t), e => $.failed(n, String(e && e.message || e))); };
  const imports = { __proto__: null }, scopes = { __proto__: null };
  const url = (s, base) => { try { return new U(s, base).href; } catch (e) { return undefined; } };
  const urlLike = (s, base) => /^(\.{0,2}\/|[a-z][a-z0-9+.-]*:)/i.test(s) ? url(s, base) : undefined;
  const object = x => x !== null && typeof x === "object" && !Array.isArray(x);
  const add = (to, from, base) => { if (!object(from)) return;
    for (const k of Object.keys(from)) { if (!k) continue; const key = urlLike(k, base) ?? k; if (key in to) continue;
      const v = typeof from[k] === "string" ? urlLike(from[k], base) : undefined;
      to[key] = v === undefined || key.endsWith("/") && !v.endsWith("/") ? null : v; } };
  const register = text => { const m = JSON.parse(text), base = d.baseURI; if (!object(m)) throw new TypeError("Import map must be an object");
    if ("imports" in m && !object(m.imports) || "scopes" in m && !object(m.scopes)) throw new TypeError("Import map imports and scopes must be objects");
    if (object(m.scopes)) for (const k of Object.keys(m.scopes)) if (!object(m.scopes[k])) throw new TypeError("Import map scope must be an object");
    add(imports, m.imports, base);
    if (object(m.scopes)) for (const k of Object.keys(m.scopes)) { const key = url(k, base); if (key !== undefined) { if (!(key in scopes)) scopes[key] = { __proto__: null }; add(scopes[key], m.scopes[k], base); } } };
  const match = (map, spec) => { if (spec in map) return map[spec]; let best = "";
    for (const k in map) if (k.endsWith("/") && spec.startsWith(k) && k.length > best.length) best = k;
    if (!best) return undefined; const v = map[best]; if (v === null) return null;
    const r = url(spec.slice(best.length), v); return r !== undefined && r.startsWith(v) ? r : null; };
  const resolve = (spec, base) => { if (base === undefined) base = d.baseURI; const normalized = urlLike(spec, base), key = normalized ?? spec;
    const list = Object.keys(scopes).filter(k => k === base || k.endsWith("/") && base.startsWith(k)).sort((a, b) => b.length - a.length);
    for (const k of list) { const r = match(scopes[k], key); if (r !== undefined) return r; }
    const r = match(imports, key); return r === undefined ? normalized : r; };
  return $ => (k, a, b) => k === 2 ? register(a) : k === 1 ? resolve(String(a), b) : load(a, b, $); })()
}TEXT
: API-LOADED ( -- v ) 1 ARG V>TEXT 0 ARG V>INT JS-LOADED UNDEF ;
: API-FAILED ( -- v ) 1 ARG V>TEXT 0 ARG V>INT JS-NOT-LOADED UNDEF ;
VARIABLE API-FN   0 API-FN !           \ kept: this page's module fetcher, (url, n)
: API-FETCH ( url n -- ) \ for 'JS-FETCH; the answer comes later, JS-LOADED or JS-NOT-LOADED
  API-FN @ 0= IF >R 2DROP S" no page" R> JS-NOT-LOADED EXIT THEN
  DUP >R >R >R >R  API-FN @ KEPT >JS JUNDEF 0 INT>V >JS R> R> >JS R> INT>V >JS 3 JS-CALL IF JDROP R> DROP ELSE JS> 2DROP S" the fetch threw" R> JS-NOT-LOADED THEN ;
: API-RESOLVE ( spec base -- url ) \ for 'JS-RESOLVE: against the page's address; undefined: as jsmods does
  API-FN @ 0= IF 2DROP 2DROP UNDEF EXIT THEN
  >R >R >R >R  API-FN @ KEPT >JS JUNDEF 1 INT>V >JS R> R> >JS R> R> >JS 3 JS-CALL IF JS> ELSE JS> 2DROP UNDEF THEN ;
VARIABLE API-WAS
\ (node, 1 invalid | 0 valid | -1 neither): the =i that :invalid and :valid of rules.fth see
S" ATTR-SET" MAYBE CONSTANT 'ATTR-SET   S" D-ATTR-" MAYBE CONSTANT 'ATTR-
DOM-LIB LIB !
: X-MARK  'ATTR- IF 0 N-ARG 1 I-ARG DUP 0< IF DROP S" =i" 'ATTR- EXECUTE ELSE IF S" 1" ELSE S" 0" THEN ROT S" =i" 'ATTR-SET EXECUTE DROP THEN TOUCHED THEN UNDEF ;   2 M: mark
: X-MODULE \ (text or undefined, url) -> a promise: a <script type=module> of domjs.fth, by jsmods.fth
  MODS-READY MOD-START @ O>V >JS JUNDEF 0 ARG >JS 1 ARG >JS 2 JS-CALL IF JS> ELSE JTHROW THEN ;   2 M: module
: X-IMPORTMAP \ (text): register in the page's resolver
  API-FN @ 0= IF S" no import map resolver" JS-TYPEERROR THEN API-FN @ KEPT >JS JUNDEF 2 INT>V >JS 0 ARG >JS 2 JS-CALL IF JS> ELSE JTHROW THEN ;   1 M: importMap
\ --- a picture that a script loads and does not put in the page (new Image()): its pixels as a canvas of canvas2d.fth, which
\ texImage2D and drawImage find by the element. Only if they are here ---
S" K-MAKE" MAYBE CONSTANT 'K-MAKE   S" K-GONE" MAYBE CONSTANT 'K-GONE   S" CANVAS-OF" MAYBE CONSTANT 'CANVAS-OF   S" NO-CANVAS-ANY" MAYBE CONSTANT 'NO-CANVAS
S" CANVASES" MAYBE CONSTANT 'CANVASES   S" #CANVASES" MAYBE CONSTANT '#CANVASES   S" MOST-CANVASES" MAYBE CONSTANT 'MOST-CANVASES   S" CANVAS-ROOM" MAYBE CONSTANT 'CANVAS-ROOM
VARIABLE REQ-K   0 REQ-K !         \ those of the last picture, until keepPicture takes them or the next comes
: REQ-K-GONE ( -- ) REQ-K @ ?DUP IF 0 REQ-K ! 'K-GONE EXECUTE THEN ;
: DRAWN-IN ( k -- ok? ) @ DUP IF PICTURE-DRAW THEN ;
: REQ-PIXELS ( -- ) \ for 'REQ-PIXELS of domout.fth: after PICTURE-OPEN, of REQ-W x REQ-H
  REQ-K-GONE  REQ-W @ REQ-H @ * 0=  'CANVAS-ROOM EXECUTE @ 0= OR IF EXIT THEN
  REQ-W @ REQ-H @ PNG-FOR 'K-MAKE EXECUTE ?DUP 0= IF EXIT THEN  DUP REQ-K !  ['] DRAWN-IN CATCH IF DROP 0 THEN 0= IF REQ-K-GONE THEN ;
: X-KEEP \ (picture): the pixels of the last one are its own
  0 N-ARG REQ-K @ DUP 0= IF 2DROP UNDEF EXIT THEN  0 REQ-K !                                         ( node k )
  OVER 'CANVAS-OF EXECUTE ?DUP IF 'NO-CANVAS EXECUTE THEN
  '#CANVASES EXECUTE @ 'MOST-CANVASES EXECUTE = IF 'K-GONE EXECUTE DROP UNDEF EXIT THEN
  '#CANVASES EXECUTE @ 8 * 'CANVASES EXECUTE + DUP >R 4 + ! R> !  1 '#CANVASES EXECUTE +! UNDEF ;   1 M: keepPicture
: ?PIXELS  'K-MAKE 0= 'K-GONE 0= OR 'CANVAS-OF 0= OR 'NO-CANVAS 0= OR 'CANVASES 0= OR '#CANVASES 0= OR 'MOST-CANVASES 0= OR 'CANVAS-ROOM 0= OR 0= IF ['] REQ-PIXELS 'REQ-PIXELS ! THEN ;   ?PIXELS
: API-BEGINS ( -- ) \ with a page that has scripts
  API-WAS @ EXECUTE  0 API-FN !  ['] API-FETCH 'JS-FETCH !  ['] API-RESOLVE 'JS-RESOLVE !
  API-JS DUP 4 + SWAP @ ['] JS-RUN WITH-SCRIPT 0= IF COMPLAINED EXIT THEN
  JUNDEF NEW-OBJECT >R  S" loaded" 2 ['] API-LOADED R@ O>V METHOD  S" failed" 2 ['] API-FAILED R@ O>V METHOD  R> O>V >JS
  1 ['] JS-CALL WITH-SCRIPT IF JS> KEEP API-FN ! ELSE COMPLAINED THEN ;
'DRAWERS @ API-WAS !   ' API-BEGINS 'DRAWERS !
DECIMAL
