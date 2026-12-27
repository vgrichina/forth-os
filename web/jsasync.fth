\ jsasync.fth: generators, Promise, async functions, and the jobs that wait. See JS.md
HEX
\ --- generators ---
: THIS-GEN ( async? -- o )
  THIS OBJECT? IF THIS DROP C@ %GENERATOR = IF THIS DROP 2C + @ %UNDEF = 0= OVER = ELSE 0 THEN ELSE 0 THEN 0= IF
    S" next method called on incompatible receiver " A>S THIS SAY-WHAT CONCAT THROW-TYPEERROR THEN DROP THIS DROP ;
: ENDED   ( o -- ) -2 OVER 10 + !  UNDEF ROT 18 + V! ;     \ it does not go on any more
: GEN-STEP ( mode -- v )
  0 THIS-GEN SWAP  OVER 10 + @                            ( o mode state )
  DUP -1 = IF S" Generator is already running" JS-TYPEERROR THEN
  DUP 1 = 2PICK 0<> AND IF DROP OVER ENDED -2 THEN
  -2 = IF NIP DUP 0= IF DROP UNDEF -1 IT-RESULT EXIT THEN  1 = IF 0 ARG JS-THROW THEN  0 ARG -1 IT-RESULT EXIT THEN
  0 ARG>JS RESUME JS>  G-WHAT @ DUP 2 = IF DROP EXIT THEN  3 = IT-RESULT ;
LIB: GEN-LIB
: GN-NEXT 0 GEN-STEP ;   1 M: next
: GN-RETURN 2 GEN-STEP ;   1 M: return
: GN-THROW 1 GEN-STEP ;   1 M: throw
LIB: ASELF-LIB
: AI-SELF THIS ;   0 M: @@asyncIterator
ROOT AITER-PROTO
: FUNC-KIND ( proto-of-objects|0 shape-root a u -- ) \ the prototype of such functions
  2DUP A>S ATOM >R  FUNCTION-PROTO @ 4 OBJECT-WITH >R  R@ ROT ROT TAGGED    ( proto root   R: name o )
  R@ 4 4 ROOT-SHAPE SWAP !
  ?DUP IF DUP O>V R@ $PROTOTYPE @ %C PUT  R@ O>V ROT $CONSTRUCTOR @ %C PUT THEN
  ['] F-NEW 1 R> R> SWAP >R %MAKER NEW-NATIVE  R@ O>V 2PICK $PROTOTYPE @ 0 PUT  O>V R> $CONSTRUCTOR @ %C PUT ;
: LIB-GEN ( -- )
  ITER-PROTO @ 4 OBJECT-WITH DUP GEN-PROTO !  GEN-LIB OVER INSTALL  S" Generator" TAGGED
  NEW-OBJECT DUP AITER-PROTO !  ASELF-LIB SWAP INSTALL  AITER-PROTO @ 4 OBJECT-WITH DUP AGEN-PROTO !  S" AsyncGenerator" TAGGED
  GEN-PROTO @ GEN-SHAPE S" GeneratorFunction" FUNC-KIND  0 ASYNC-SHAPE S" AsyncFunction" FUNC-KIND
  AGEN-PROTO @ AGEN-SHAPE S" AsyncGeneratorFunction" FUNC-KIND ;

\ --- what the JavaScript below needs ---
VARIABLE 'JS-REJECTED              \ ( promise reason -- ) both values: nobody handles this
VARIABLE 'JS-THREW                 \ ( v -- ) a job threw this
: NO-ONE-CARES ( v v -- ) 2DROP 2DROP ;   ' NO-ONE-CARES 'JS-REJECTED !
: NOR-HERE ( v -- ) 2DROP ;   ' NOR-HERE 'JS-THREW !
ROOT RUN-JOBS   ROOT DROP-JOBS     \ the function that does them, and the one that forgets them
LIB: MADE-LIB                      \ things with something inside that scripts cannot see
: P-MADE  \ (kind, new.target or undefined, prototype, what is inside)
  1 ARG OBJECT? IF 1 ARG DROP PROTO-FOR ELSE 0 THEN ?DUP 0= IF 2 ARG DROP THEN 1 1 ROOT-SHAPE 1 0 ARG DROP MADE  3 ARG 2PICK 10 + V! O>V ;   4 M: made
: IS-KIND? ( v kind -- f ) >R DUP %OBJ = IF DROP C@ R> = ELSE R> DROP 2DROP 0 THEN ;
: P-HELD  \ (kind, object, name of the method): what is inside
  1 ARG 0 ARG DROP IS-KIND? 0= IF S" Method " A>S 2 ARG V>S CONCAT S"  called on incompatible receiver " S+ 1 ARG SAY-WHAT CONCAT THROW-TYPEERROR THEN
  1 ARG DROP 10 + V@ ;   3 M: held
: P-ISKIND 1 ARG 0 ARG>N IS-KIND? BOOL>V ;   2 M: isKind
LIB: ASYNC-HELP
: P-RESUME 2 ARG>JS 0 ARG DROP 1 ARG>N 0 MAX 2 MIN RESUME JS> ;   3 M: resume      \ (generator, mode, value)
: P-AWAIT-STATE  ( -- v ) \ a Promise's state, undefined for other objects, null for primitives
  0 ARG DUP %OBJ <> IF 2DROP NULL EXIT THEN
  DROP DUP C@ %PROMISE = IF 10 + V@ ELSE DROP UNDEF THEN ;   1 M: awaitState
: P-WHAT  G-WHAT @ %INT ;   0 M: what
: P-FROMSYNC 0 ARG DROP FROM-SYNC ! UNDEF ;   1 M: setFromSync
: P-GSTATE 0 ARG DROP 10 + @ %INT ;   1 M: genState
: P-GENDED 0 ARG DROP ENDED UNDEF ;   1 M: ended
: P-GHOLD \ (generator): what we keep there. (generator, v): keep it
  0 ARG %GENERATOR IS-KIND? 0= IF UNDEF EXIT THEN  0 ARG DROP 28 + ARGC 2 < IF V@ ELSE 1 ARG ROT V! UNDEF THEN ;   2 M: genHold
: P-REJECTED 0 ARG 1 ARG 'JS-REJECTED @ EXECUTE UNDEF ;   2 M: rejected
: P-THREW 0 ARG 'JS-THREW @ EXECUTE UNDEF ;   1 M: threw
: P-DRIVERS 0 ARG DROP ASYNC-START !  1 ARG DROP RUN-JOBS !  2 ARG DROP DROP-JOBS !  UNDEF ;   3 M: drivers
: P-AGENPROTO AGEN-PROTO @ O>V ;   0 M: agenProto
LIB: ASYNC-GLOBAL
: P-SETGLOBAL 1 ARG 0 KEY-ARG GLOBAL @ SET-NEW UNDEF ;   2 M: setGlobal
TEXT{ PROMISES
(function ($) { "use strict";
const { fn, must, isObj, made, held, isKind, resume, awaitState, what, put, proto, methods, genState, genHold, ended } = $, KIND = 25;

// jobs: a function and three things for it. Those that come while some are done wait in the next list
let now = [], at = 0, next = [], late = [];
const job = (f, a, b, c) => { next.push(f, a, b, c); };
const run = () => { for (;;) {
    while (at < now.length) { const f = now[at], a = now[at + 1], b = now[at + 2], c = now[at + 3]; at += 4; f(a, b, c); }
    if (next.length) { now = next; at = 0; next = []; continue; } now = []; at = 0;
    if (!late.length) return; const l = late; late = []; for (let i = 0; i < l.length; i++) if (!l[i].h) $.rejected(l[i].p, l[i].v); } };
const micro = f => { try { f(); } catch (e) { $.threw(e); } };

// inside a promise: p itself, s 0 waits, 1 has a value, 2 was rejected, v the value, r who waits, h does somebody handle it?
const fresh = target => { const s = { p: undefined, s: 0, v: undefined, r: undefined, h: false }; s.p = made(KIND, target, P, s); return s; };
const settle = (s, how, v) => { const r = s.r; s.s = how; s.v = v; s.r = undefined; if (how === 2 && !s.h) late.push(s); if (r) for (let i = 0; i < r.length; i++) job(react, r[i], how, v); };
const resolve = (s, v) => { if (!isObj(v)) return settle(s, 1, v); if (v === s.p) return settle(s, 2, new TypeError("Chaining cycle detected for promise #<Promise>"));
  let then; try { then = v.then; } catch (e) { return settle(s, 2, e); } if (typeof then === "function") job(adopt, s, v, then); else settle(s, 1, v); };
const adopt = (s, v, then) => { const f = pair(s); try { $call(then, v, f[0], f[1]); } catch (e) { f[1](e); } };
const pair = s => { let done = false; return [v => { if (!done) { done = true; resolve(s, v); } }, e => { if (!done) { done = true; settle(s, 2, e); } }]; };
// who waits: ok and bad the functions, s the promise that follows, or c its functions if it is no Promise of ours, or f(x, mode, value)
const react = (x, how, v) => { if (x.f) return x.f(x, how - 1, v);
  const f = how === 1 ? x.ok : x.bad; let fine = how === 1; if (typeof f === "function") { try { v = f(v); fine = true; } catch (e) { v = e; fine = false; } }
  if (x.s) { if (fine) resolve(x.s, v); else settle(x.s, 2, v); } else if (fine) x.c.ok(v); else x.c.bad(v); };
const wait = (s, x) => { if (s.s) job(react, x, s.s, s.v); else if (s.r) s.r.push(x); else s.r = [x]; s.h = true; };
const cap = C => { if (C === Promise) { const s = fresh(), f = pair(s); return { p: s.p, ok: f[0], bad: f[1] }; }
  if (typeof C !== "function" || !$.maker(C)) throw new TypeError($.say(C) + " is not a constructor");
  const c = { p: undefined, ok: undefined, bad: undefined }; c.p = new C((ok, bad) => { if (c.ok !== undefined || c.bad !== undefined) throw new TypeError("Promise executor has already been invoked with non-undefined arguments"); c.ok = ok; c.bad = bad; });
  fn(c.ok); fn(c.bad); return c; };

function Promise(executor) {
  if (new.target === undefined) throw new TypeError("Promise constructor cannot be invoked without 'new'");
  if (typeof executor !== "function") throw new TypeError("Promise resolver " + $.say(executor) + " is not a function");
  const s = fresh(new.target), f = pair(s); try { executor(f[0], f[1]); } catch (e) { f[1](e); } return s.p; }
const P = Promise.prototype; put(Promise, "prototype", 0, P); $.setGlobal("Promise", Promise);
const kindOf = p => { const C = must(p, "Promise.prototype.then").constructor; if (C === Promise || C === undefined) return Promise; const S = must(C, "The .constructor property")[Symbol.species]; return S == null ? Promise : S; };
const promised = (C, v) => { if (isKind(KIND, v) && v.constructor === C) return v; if (C === Promise) { const s = fresh(); resolve(s, v); return s.p; } const c = cap(C); (0, c.ok)(v); return c.p; };
methods(P, {
  then(ok, bad) { const s = held(KIND, this, "Promise.prototype.then"), C = kindOf(this);
    if (C === Promise) { const t = fresh(); wait(s, { f: undefined, ok, bad, s: t, c: undefined }); return t.p; }
    const c = cap(C); wait(s, { f: undefined, ok, bad, s: undefined, c }); return c.p; },
  catch(bad) { return this.then(undefined, bad); },
  finally(f) { const C = kindOf(this); if (typeof f !== "function") return this.then(f, f);
    return this.then(v => { const r = f(); return promised(C, r).then(() => v); }, e => { const r = f(); return promised(C, r).then(() => { throw e; }); }); } });
const every = (C, list, each) => { // each(x's promise, its number, ends): ends(f) lets f through once and counts
  const c = cap(C); try { const res = fn(C.resolve), out = []; let left = 1, i = 0; const end = () => { if (--left === 0) each.end(c, out); };
    for (const x of list) { const k = i++; out.push(undefined); left++; each.one($call(res, C, x), c, f => { let done = false; return v => { if (!done) { done = true; out[k] = f(v); end(); } }; }); }
    end(); } catch (e) { c.bad(e); } return c.p; };
const same = v => v, fill = { end(c, out) { c.ok(out); } };
methods(Promise, {
  resolve(v) { return promised(must(this, "PromiseResolve"), v); },
  reject(e) { const c = cap(this); (0, c.bad)(e); return c.p; },
  withResolvers() { const c = cap(this); return { promise: c.p, resolve: c.ok, reject: c.bad }; },
  try(f, ...more) { const c = cap(this); try { (0, c.ok)(f(...more)); } catch (e) { (0, c.bad)(e); } return c.p; },
  all(list) { return every(this, list, { end: fill.end, one(p, c, once) { p.then(once(same), c.bad); } }); },
  allSettled(list) { return every(this, list, { end: fill.end, one(p, c, once) { let done = false; const f = once(same), g = h => v => { if (!done) { done = true; f(h(v)); } };
    p.then(g(value => ({ status: "fulfilled", value })), g(reason => ({ status: "rejected", reason }))); } }); },
  any(list) { return every(this, list, { end(c, out) { c.bad(new AggregateError(out, "All promises were rejected")); }, one(p, c, once) { p.then(c.ok, once(same)); } }); },
  race(list) { const C = this, c = cap(C); try { const res = fn(C.resolve); for (const x of list) $call(res, C, x).then(c.ok, c.bad); } catch (e) { c.bad(e); } return c.p; } });
put(P, Symbol.toStringTag, 4, "Promise"); $.getter(Promise, Symbol.species, Array);
$.setGlobal("queueMicrotask", { queueMicrotask(f) { job(micro, fn(f)); } }.queueMicrotask);

function AggregateError(errors, message, options) { const e = message === undefined ? new Error(undefined, options) : new Error(message, options);
  proto(e, new.target === undefined ? A : new.target.prototype); put(e, "errors", 5, [...errors]); return e; }
const A = AggregateError.prototype; proto(A, Error.prototype); proto(AggregateError, Error); put(AggregateError, "prototype", 0, A); put(A, "name", 5, "AggregateError"); put(A, "message", 5, "");
$.setGlobal("AggregateError", AggregateError); $.define(AggregateError, "length", { value: 2 });

// async functions: g goes on with what came until it waits for the next thing
const waitFor = (x, v) => { let s = awaitState(v); if (s === null) return job(react, x, 1, v);
  try { if (s !== undefined && v.constructor !== Promise) s = undefined; } catch (e) { return x.f(x, 1, e); }
  if (s === undefined) { s = fresh(); resolve(s, v); } wait(s, x); };
const step = (x, mode, v) => { let r; try { r = resume(x.g, mode, v); } catch (e) { return settle(x.s, 2, e); } if (what() === 3) resolve(x.s, r); else waitFor(x, r); };
const start = g => { const s = fresh(); step({ f: step, ok: undefined, bad: undefined, s, c: undefined, g }, 0, undefined); return s.p; };

// async generators: what is asked for waits in a list
const G = $.agenProto();
const answer = (x, fine, v, done) => { const s = x.list.shift().s; if (fine) resolve(s, { value: v, done }); else settle(s, 2, v); };
const work = x => { while (!x.busy && x.list.length) { const { mode, v } = x.list[0], st = genState(x.g);
    if (st === -2 || st === 1 && mode) { ended(x.g); if (mode === 0) answer(x, true, undefined, true); else if (mode === 1) answer(x, false, v);
      else { x.busy = true; waitFor({ f(y, bad, v) { x.busy = false; answer(x, !bad, v, true); work(x); } }, v); } }
    else { x.busy = true; go(x, mode, v); } } };
const go = (x, mode, v) => { let r; try { r = resume(x.g, mode, v); } catch (e) { x.busy = false; return answer(x, false, e); }
  const w = what(); if (w === 1) return waitFor(x, r); x.busy = false; answer(x, true, r, w === 3); };
const ask = (g, mode, v) => { const s = fresh(); let x = isKind(26, g) && genState(g) !== undefined ? genHold(g) : undefined;
  if (x === null) { x = { f(x, mode, v) { go(x, mode, v); work(x); }, g, busy: false, list: [] }; genHold(g, x); }
  if (x === undefined) settle(s, 2, new TypeError("next method called on incompatible receiver " + $.say(g))); else { x.list.push({ mode, v, s }); work(x); } return s.p; };
methods(G, { next(v) { return ask(this, 0, v); }, return(v) { return ask(this, 2, v); }, throw(v) { return ask(this, 1, v); } });
$.drivers(start, run, () => { now = []; at = 0; next = []; late = []; });   // the last: a script was stopped, its jobs are gone
// yield* of a usual iterable in an async generator: each value is waited for
const fromSync = it => { const next = it.next, step = (f, v) => new Promise((ok, bad) => { const r = $call(f, it, v);
    if (!isObj(r)) throw new TypeError("Iterator result " + $.say(r) + " is not an object"); const done = !!r.done; Promise.resolve(r.value).then(v => ok({ value: v, done }), bad); });
  return { next(v) { return step(next, v); }, return(v) { const f = it.return; return f == null ? Promise.resolve({ value: v, done: true }) : step(f, v); },
    throw(v) { const f = it.throw; if (f != null) return step(f, v); const g = it.return; if (g != null) $call(g, it); return Promise.reject(new TypeError("The iterator does not provide a 'throw' method")); } }; };
$.setFromSync(fromSync);
})
}TEXT
: LOAD-PROMISES ( -- ) MADE-LIB HELPER ASYNC-HELP HELPER ASYNC-GLOBAL HELPER PROMISES OURS ;   ' LOAD-PROMISES 'PROMISES !
' LOAD-PROMISES GLOBAL LAZY: Promise queueMicrotask AggregateError ;
' LOAD-PROMISES AGEN-PROTO LAZY: next return throw ;
' LIB-GEN +LIB
