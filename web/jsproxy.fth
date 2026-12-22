\ jsproxy.fth: Reflect and Proxy. See JS.md
HEX
\ A Proxy has flag 20 in its shape, no prototype there, its target at 20 and its handler at 28 (null: revoked). One of a function is a
\ function, too. Whoever meets one in jsval.fth, jsrun.fth or jslib.fth calls a function of PROXY-OPS
VARIABLE PROXY-INFO   VARIABLE PROXY-MAKER                 \ all functions among them share these two
: PROXY-CALL ( -- v )
  JNEWT  A PROXY-FN  FP@ V@ >JS  THIS >JS  0 NEW-ARRAY O>V >JS  0 BEGIN DUP ARGC < WHILE DUP ARG TOP @ APPEND 1+ REPEAT DROP
  5 PICKV  4 CALL JS> JDROP ;
LIB: PROXY-HELP
: P-PROXY \ (target, handler): a new one
  0 ARG FUNC? IF 0 ARG DROP INFO MAKER? IF PROXY-MAKER ELSE PROXY-INFO THEN @ 0 NEW-FUNC 2000000 OVER FLAG!
  ELSE 0 4 4 ROOT-SHAPE 4 %PLAIN MADE THEN  DUP MAKE-PROTO  0 OVER SHAPE PROTO !  20 OVER SHAPE SFLAGS FLAG!
  0 ARG 2PICK 20 + V!  1 ARG 2PICK 28 + V!  O>V ;   2 M: proxy
: P-TARGET 0 ARG DROP 20 + V@ ;   1 M: target
: P-HANDLER 0 ARG DROP 28 + V@ ;   1 M: handler
: P-REVOKE 0 ARG DROP NULL 2PICK 20 + V! NULL ROT 28 + V! UNDEF ;   1 M: revoke
: P-GETFROM 2 ARG>JS 1 KEY-ARG 0 ARG DROP GET-FROM JS> ;   3 M: getFrom    \ (o, key, this)
: P-DROP  1 KEY-ARG 0 ARG DROP REMOVE BOOL>V ;   2 M: drop
: P-HOST  0 ARG DROP ASKS? BOOL>V ;   1 M: isHost
: P-BUILD \ (function, new.target, arguments)
  0 ARG>JS HOLE >JS  2 ARG DROP DUP LENGTH DUP JROOM  0 BEGIN 2DUP > WHILE DUP 3PICK LISTED >JS 1+ REPEAT DROP NIP  1 ARG DROP CONSTRUCT JS> ;   3 M: build
: P-OPS   0 ARG DROP PROXY-OPS ! UNDEF ;   1 M: setOps
TEXT{ PROXIES
(function ($) { "use strict";
const { isObj, own, put, acc, keys, proto, fix, fixed, isArray, apply, fits, descOf, describe, same, say, toKey, isProxy, target, handler, getFrom, drop, isHost, build, methods } = $;
const call = Function.prototype.apply, bad = (name, why) => { throw new TypeError("'" + name + "' on proxy: " + why); };
const trap = (p, name) => { const h = handler(p); if (h === null) throw new TypeError("Cannot perform '" + name + "' on a proxy that has been revoked");
  const f = h[name]; if (f == null) return; if (typeof f !== "function") throw new TypeError(say(f) + " returned for property '" + name + "' of object '#<Object>' is not a function"); return f; };
const nameOf = k => "'" + String(k) + "'";
const get = (o, k, r) => isHost(o) ? o[k] : getFrom(o, k, r);
const set = (o, k, v, r) => { // whether it could
  for (;;) { if (isProxy(o)) return pSet(o, k, v, r); if (isHost(o)) { o[k] = v; return true; }
    const d = own(o, k); if (!d) { const p = proto(o); if (p === null) break; o = p; continue; }
    if (d[0] & 8) { if (d[2] === undefined) return false; $call(d[2], r, v); return true; }
    if (!(d[0] & 1)) return false; break; }
  if (!isObj(r)) return false;
  const e = own(r, k); if (e) return !(e[0] & 8) && (e[0] & 1) !== 0 && apply(r, k, { data: true, has: true, v });
  return apply(r, k, { data: true, has: true, v, w: 1, e: 2, c: 4 }); };
const del = (o, k) => isProxy(o) ? pDelete(o, k) : drop(o, k);
const setProto = (o, v) => { if (isProxy(o)) return pSetProto(o, v); try { proto(o, v); return true; } catch { return false; } };
const fixIt = o => { if (isProxy(o)) return pFix(o); fix(o); return true; };

const pGet = (p, k, r) => { const f = trap(p, "get"), t = target(p); if (!f) return get(t, k, r);
  const v = $call(f, handler(p), t, k, r), d = own(t, k);
  if (d && !(d[0] & 4)) if (d[0] & 8 ? d[1] === undefined && v !== undefined : !(d[0] & 1) && !same(v, d[1])) bad("get", "property " + nameOf(k) + " is fixed on the proxy target, but the proxy did not return its value"); return v; };
const pOwn = (p, k) => { const f = trap(p, "getOwnPropertyDescriptor"), t = target(p), n = "getOwnPropertyDescriptor"; if (!f) return own(t, k);
  const r = $call(f, handler(p), t, k), old = own(t, k);
  if (r === undefined) { if (old && (!(old[0] & 4) || fixed(t))) bad(n, "trap returned undefined for property " + nameOf(k) + " that must be there"); return; }
  if (!isObj(r)) bad(n, "trap returned neither object nor undefined for property " + nameOf(k));
  const d = descOf(r); d.e = d.e || 0; d.c = d.c || 0; if (d.acc) d.hasg = d.hass = true; else { d.data = d.has = true; d.w = d.w || 0; }
  if (old ? !fits(old, d) : fixed(t)) bad(n, "trap returned descriptor for property " + nameOf(k) + " that is incompatible with the existing property in the proxy target");
  if (!d.c && (!old || old[0] & 4 || d.data && !d.w && old[0] & 1)) bad(n, "trap reported non-configurability for property " + nameOf(k) + " which is either non-existent or configurable in the proxy target");
  return d.acc ? [d.e + d.c + 8, d.g, d.s] : [d.e + d.c + d.w, d.v]; };
const pSet = (p, k, v, r) => { const f = trap(p, "set"), t = target(p); if (!f) return set(t, k, v, r);
  if (!$call(f, handler(p), t, k, v, r)) return false; const d = own(t, k);
  if (d && !(d[0] & 4)) if (d[0] & 8 ? d[2] === undefined : !(d[0] & 1) && !same(v, d[1])) bad("set", "trap returned truish for property " + nameOf(k) + " which exists in the proxy target as a fixed property with a different value"); return true; };
const pHas = (p, k) => { const f = trap(p, "has"), t = target(p); if (!f) return k in t;
  const r = !!$call(f, handler(p), t, k); if (!r) { const d = own(t, k); if (d && (!(d[0] & 4) || fixed(t))) bad("has", "trap returned falsish for property " + nameOf(k) + " which exists in the proxy target and must not be hidden"); } return r; };
const pDelete = (p, k) => { const f = trap(p, "deleteProperty"), t = target(p); if (!f) return del(t, k);
  if (!$call(f, handler(p), t, k)) return false; const d = own(t, k); if (d && (!(d[0] & 4) || fixed(t))) bad("deleteProperty", "trap returned truish for property " + nameOf(k) + " which must stay in the proxy target"); return true; };
const all = p => { const f = trap(p, "ownKeys"), t = target(p); if (!f) return keys(t, 6);
  const l = $call(f, handler(p), t), r = [], seen = new Set; if (!isObj(l)) throw new TypeError("CreateListFromArrayLike called on non-object");
  for (let i = 0, n = $.toLen(l.length); i < n; i++) { const k = l[i]; if (typeof k !== "string" && typeof k !== "symbol") throw new TypeError(say(k) + " is not a valid property name"); if (seen.has(k)) bad("ownKeys", "trap returned duplicate entries"); seen.add(k); r.push(k); }
  const f2 = fixed(t); let n = 0; for (const k of keys(t, 6)) if (seen.has(k)) n++; else if (f2 || !(own(t, k)[0] & 4)) bad("ownKeys", "trap result did not include " + nameOf(k));
  if (f2 && n !== r.length) bad("ownKeys", "trap returned extra keys but proxy target is non-extensible"); return r; };
const pKeys = (p, how) => { const r = []; for (const k of all(p)) if (how & (typeof k === "symbol" ? 4 : 2)) { if (how & 1) { const d = own(p, k); if (!d || !(d[0] & 2)) continue; } r.push(k); } return r; };
const pGetProto = p => { const f = trap(p, "getPrototypeOf"), t = target(p); if (!f) return proto(t); const r = $call(f, handler(p), t);
  if (r !== null && !isObj(r)) bad("getPrototypeOf", "trap returned neither object nor null"); if (fixed(t) && r !== proto(t)) bad("getPrototypeOf", "proxy target is non-extensible but the trap did not return its actual prototype"); return r; };
const pSetProto = (p, v) => { const f = trap(p, "setPrototypeOf"), t = target(p); if (!f) return setProto(t, v); if (!$call(f, handler(p), t, v)) return false;
  if (fixed(t) && v !== proto(t)) bad("setPrototypeOf", "trap returned truish for setting a new prototype on the non-extensible proxy target"); return true; };
const pFix = p => { const f = trap(p, "preventExtensions"), t = target(p); if (!f) return fixIt(t); const r = !!$call(f, handler(p), t); if (r && !fixed(t)) bad("preventExtensions", "trap returned truish but the proxy target is extensible"); return r; };
const pFixed = p => { const f = trap(p, "isExtensible"), t = target(p); if (!f) return fixed(t); const r = !$call(f, handler(p), t); if (r !== fixed(t)) bad("isExtensible", "trap result does not reflect extensibility of proxy target (which is '" + !fixed(t) + "')"); return r; };
const pDefine = (p, k, desc) => { const f = trap(p, "defineProperty"), t = target(p); if (!f) return apply(t, k, descOf(desc)); if (!$call(f, handler(p), t, k, desc)) return false;
  const old = own(t, k), d = descOf(desc), hard = d.c === 0;
  if (old ? !fits(old, d) || hard && old[0] & 4 || !(old[0] & 12) && old[0] & 1 && d.w === 0 : fixed(t) || hard) bad("defineProperty", "trap returned truish for " + (old ? "a property " + nameOf(k) + " that is incompatible with the existing one in the proxy target" : "adding property " + nameOf(k) + " that the proxy target cannot have")); return true; };
const must = (p, k, d) => { if (!pDefine(p, k, d)) bad("defineProperty", "trap returned falsish for property " + nameOf(k)); };
$.proxyDefine = pDefine;
$.setOps([pGet, pOwn, pSet, pHas, pDelete, pKeys,
  function (p, v) { if (arguments.length < 2) return pGetProto(p); if (!pSetProto(p, v)) bad("setPrototypeOf", "trap returned falsish for property 'undefined'"); },
  p => { if (!pFix(p)) bad("preventExtensions", "trap returned falsish"); return p; }, pFixed,
  p => { if (handler(p) === null) throw new TypeError("Cannot perform 'IsArray' on a proxy that has been revoked"); return isArray(target(p)); },
  (p, self, args, nt) => { const make = nt !== undefined, f = trap(p, make ? "construct" : "apply"), t = target(p);
    if (!make) return f ? $call(f, handler(p), t, self, args) : $call(call, t, self, args);
    if (!f) return build(t, nt, args); const r = $call(f, handler(p), t, args, nt); if (!isObj(r)) throw new TypeError("proxy [[Construct]] must return an object"); return r; },
  undefined,
  p => { const r = [], seen = new Set; for (let o = p; o !== null; o = proto(o)) for (const k of keys(o, 2)) if (!seen.has(k)) { const d = own(o, k); if (d) { seen.add(k); if (d[0] & 2) r.push(k); } } return r; },
  p => { const r = {}; for (const k of keys(p, 6)) { const d = own(p, k); if (d && d[0] & 2) put(r, k, 7, pGet(p, k, p)); } return r; },
  (p, k, at, v) => must(p, k, describe([at, v])), (p, k, at, g, s) => must(p, k, describe([at | 8, g, s]))]);

const proxy = (t, h) => { if (!isObj(t) || !isObj(h)) throw new TypeError("Cannot create proxy with a non-object as target or handler"); return $.proxy(t, h); };
function Proxy(target, handler) { if (new.target === undefined) throw new TypeError("Constructor Proxy requires 'new'"); return proxy(target, handler); }
put(Proxy, "prototype", 0, undefined); methods(Proxy, { revocable(t, h) { let p = proxy(t, h); return { proxy: p, revoke: () => { if (p) $.revoke(p); p = null; } }; } });
const R = {}, on = (o, name) => { if (!isObj(o)) throw new TypeError("Reflect." + name + " called on non-object"); return o; };
const listed = l => { if (!isObj(l)) throw new TypeError("CreateListFromArrayLike called on non-object"); const r = []; for (let i = 0, n = $.toLen(l.length); i < n; i++) r.push(l[i]); return r; };
const maker = f => { if (!$.maker(f)) throw new TypeError(say(f) + " is not a constructor"); return f; };
methods(R, {
  apply(f, t, l) { if (typeof f !== "function") throw new TypeError("Function.prototype.apply was called on " + say(f) + ", which is not a function"); return $call(call, f, t, listed(l)); },
  construct(f, l, nt = undefined) { maker(f); nt = arguments.length < 3 ? f : maker(nt); return build(f, nt, listed(l)); },
  defineProperty(o, k, d) { on(o, "defineProperty"); return apply(o, toKey(k), descOf(d)); },
  deleteProperty(o, k) { on(o, "deleteProperty"); return del(o, toKey(k)); },
  get(o, k, r = undefined) { on(o, "get"); return get(o, toKey(k), arguments.length < 3 ? o : r); },
  set(o, k, v, r = undefined) { on(o, "set"); return set(o, toKey(k), v, arguments.length < 4 ? o : r); },
  has(o, k) { on(o, "has"); return k in o; },
  getOwnPropertyDescriptor(o, k) { on(o, "getOwnPropertyDescriptor"); return describe(own(o, toKey(k))); },
  getPrototypeOf(o) { return proto(on(o, "getPrototypeOf")); },
  setPrototypeOf(o, p) { on(o, "setPrototypeOf"); if (p !== null && !isObj(p)) throw new TypeError("Object prototype may only be an Object or null: " + say(p)); return setProto(o, p); },
  isExtensible(o) { return !fixed(on(o, "isExtensible")); },
  preventExtensions(o) { return fixIt(on(o, "preventExtensions")); },
  ownKeys(o) { return keys(on(o, "ownKeys"), 6); }
});
put(R, Symbol.toStringTag, 4, "Reflect"); $.define(Proxy, "length", { value: 2 }); $.setGlobal("Reflect", R); $.setGlobal("Proxy", Proxy);
})
}TEXT
: LOAD-PROXIES ( -- )
  NEW-INFO >R  %NATIVE R@ C + !  ['] PROXY-CALL R@ 10 + !  ['] NATIVE-CALL R@ 18 + !  R> PROXY-INFO !
  NEW-INFO PROXY-INFO @ OVER INFO# BYTES  %NATIVE %MAKER OR OVER C + !  PROXY-MAKER !
  ASYNC-GLOBAL HELPER  PROXY-HELP HELPER  PROXIES OURS ;
' LOAD-PROXIES GLOBAL LAZY: Reflect Proxy ;
