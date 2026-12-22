\ jsmods.fth: modules: import, export, import(), import.meta. See JS.md
\ A module is read once for its list of imports and exports (jsparse.fth: ROW), then linked: each exported or imported variable
\ is a cell among the constants, which the code reads directly, and the importer's code reads the exporter's cell: live bindings.
\ Its body is an async generator: made, it has its functions; next() runs it. The host loads the texts:
\   'JS-RESOLVE ( spec base -- url )  values; base is undefined for a classic script. Null: blocked; undefined: ./ ../ / against the base
\   'JS-FETCH ( url n -- )  starts loading; later the host says  n JS-LOADED ( a u n -- )  or  JS-NOT-LOADED ( a u n -- ) why
\   JS-MODULE ( a u url-a url-u -- f ) runs a module's text, JS-IMPORT ( url-a url-u -- f ) the module there: -> a promise
HEX
VARIABLE 'JS-RESOLVE   VARIABLE 'JS-FETCH   0 'JS-FETCH !
: SELF-RESOLVE ( spec base -- url ) 2DROP 2DROP UNDEF ;   ' SELF-RESOLVE 'JS-RESOLVE !
ROOT MOD-ARRIVED   ROOT MOD-START   ROOT MOD-DYNAMIC   ROOT MOD-META
LIB: MODULE-HELP
: P-MODREAD \ (text, url) -> [function, names, rows, script]
  0 ARG V>S NEW-SCRIPT  %STRICT %GEN OR %ASYNC OR OVER C + !  7 OVER 3C + !
  0 4 OBJECT-WITH O>V 2PICK 2C + @ 8 + V!  0 NEW-ARRAY MODULE-ROWS !
  DUP ['] READ-FUNCTION CATCH MODULE-ROWS @ >R 0 MODULE-ROWS ! ?DUP IF R> DROP THROW THEN               ( info )
  0 NEW-ARRAY >R  DUP 0 NEW-FUNC O>V R@ APPEND  DUP 2C + @ 8 + V@ R@ APPEND  R> R> O>V 2PICK APPEND      ( info array )
  >R 2C + @ %INT R@ APPEND R> O>V ;   2 M: modRead
: P-CELL  0 %HOLE NEW-CONST %INT ;   0 M: cell
: CELL-ARG ( i -- a ) ARG>N -8 AND DUP CONST-CELL? 0= IF S" not a cell" JS-TYPEERROR THEN ;
: P-CELLGET 0 CELL-ARG V@ ;   1 M: cellGet
: P-CELLSET 1 ARG 0 CELL-ARG V! UNDEF ;   2 M: cellSet
: NS-GET  ( -- v ) FP@ @ 28 + V@ DROP V@  DUP %HOLE = IF 2DROP FP@ @ 20 + V@ DROP NOT-YET THEN ;
: P-NSGETTER ['] NS-GET 0 1 ARG DROP ATOM 0 NEW-NATIVE >R  0 CELL-ARG %INT R@ 28 + V!  1 ARG R@ 20 + V!  R> O>V ;   2 M: nsGetter
: P-HRESOLVE 0 ARG 1 ARG 'JS-RESOLVE @ EXECUTE ;   2 M: hostResolve
: P-HFETCH 'JS-FETCH @ ?DUP IF >R 0 ARG 1 ARG DROP R> EXECUTE TRUE ELSE FALSE THEN ;   2 M: hostFetch
: P-MDRIVERS 0 ARG DROP MOD-ARRIVED !  1 ARG DROP MOD-START !  2 ARG DROP MOD-DYNAMIC !  3 ARG DROP MOD-META !  UNDEF ;   4 M: modDrivers
TEXT{ MODULES
(function ($) { "use strict";
const { cell, cellGet, cellSet, modRead, nsGetter, held } = $, KIND = 25;
const all = { __proto__: null }, asked = [], bases = { __proto__: null };   // modules by their address, those that wait for their text, by their script
const sure = p => { p.then(undefined, () => {}); return p; };
const join = (spec, base) => { // ./ ../ / against the base
  const k = spec.indexOf(":"); if (k > 0 && !spec.slice(0, k).includes("/")) return spec;
  if (!(spec.startsWith("/") || spec.startsWith("./") || spec.startsWith("../"))) throw new TypeError(`Failed to resolve module specifier "${spec}". Relative references must start with either "/", "./", or "../".`);
  if (base === undefined) base = "/";
  let head = "", path = base; const s = base.indexOf("://"); if (s > 0) { const e = base.indexOf("/", s + 3); head = e < 0 ? base : base.slice(0, e); path = e < 0 ? "/" : base.slice(e); }
  for (const c of "?#") { const i = path.indexOf(c); if (i >= 0) path = path.slice(0, i); }
  if (spec.startsWith("//")) return (s > 0 ? base.slice(0, s + 1) : "https:") + spec;
  path = spec[0] === "/" ? spec : path.slice(0, path.lastIndexOf("/") + 1) + spec;
  const out = [], parts = path.split("/"); for (let i = 0; i < parts.length; i++) { const p = parts[i];
    if (p === "..") { if (out.length > 1) out.pop(); if (i === parts.length - 1) out.push(""); } else if (p === ".") { if (i === parts.length - 1) out.push(""); } else out.push(p); }
  return head + out.join("/"); };
const resolve = (spec, base) => { const r = $.hostResolve(spec, base); if (r === null) throw new TypeError("Blocked module specifier "+spec); return r === undefined ? join(spec, base) : `${r}`; };
const fail = (m, e) => { m.state = -1; m.error = e; m.bad(e); };
const record = url => { const m = { url, fn: undefined, names: undefined, rows: undefined, deps: undefined, state: 0, ready: undefined, ok: undefined, bad: undefined,
    p: undefined, gen: undefined, cells: undefined, local: undefined, ind: undefined, stars: undefined, nsCell: 0, ns: false, meta: undefined, error: undefined, m1: 0, m2: 0, m3: 0 };
  m.ready = sure(new Promise((ok, bad) => { m.ok = ok; m.bad = bad; })); return m; };
const get = url => { let m = all[url]; if (m) return m; m = all[url] = record(url);
  const n = asked.length; asked.push(m); if (url.slice(0, 5).toLowerCase() === "data:") arrived(n, dataText(url), "not a text"); else if (!$.hostFetch(url, n)) arrived(n, undefined, "nothing loads modules here"); return m; };
const B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
const dataText = url => { const c = url.indexOf(","); if (c < 0) return; const head = url.slice(5, c).toLowerCase(); let s = url.slice(c + 1); // data:[type][;base64],text
  try { if (!head.endsWith(";base64")) return decodeURIComponent(s);
    s = decodeURIComponent(s); let bits = 0, n = 0, out = "";
    for (let i = 0; i < s.length; i++) { const v = B64.indexOf(s[i]); if (v < 0) { if (" \t\r\n=".includes(s[i])) continue; return; } bits = bits << 6 | v; n += 6; if (n >= 8) { n -= 8; out += String.fromCharCode(bits >> n & 255); } }
    return decodeURIComponent(escape(out)); } catch (e) { return; } };
const arrived = (n, text, why) => { const m = asked[n]; if (!m || m.state) return; asked[n] = undefined;
  if (text === undefined) fail(m, new TypeError(`Failed to fetch dynamically imported module: ${m.url}` + (why === undefined ? "" : ` (${why})`))); else parse(m, `${text}`); };
const parse = (m, text) => { // rows: 4 values each, see jsparse.fth
  try { const r = modRead(text, m.url); m.fn = r[0]; m.names = r[1]; m.rows = r[2]; bases[r[3]] = m; } catch (e) { return fail(m, e); }
  const rows = m.rows, deps = m.deps = { __proto__: null }; let from = 0;
  for (let i = 0; i < rows.length; i += 4) { const k = rows[i]; if (k === 7) from = i; else if (k === 6) for (let j = from; j < i; j += 4) { rows[j + 3] = rows[i + 3]; if (rows[j] === 3) rows[j] = 4; } }
  try { for (let i = 0; i < rows.length; i += 4) if (rows[i] === 6 && !(rows[i + 3] in deps)) deps[rows[i + 3]] = get(resolve(rows[i + 3], m.url)); } catch (e) { return fail(m, e); }
  m.state = 1; m.ok(); };
let mark = 0;
const graph = async root => { const me = ++mark, todo = [root]; root.m1 = me; // all texts are there
  while (todo.length) { const m = todo.pop(); if (m.state === 0) await m.ready; if (m.state < 0) throw m.error;
    for (const s in m.deps) { const d = m.deps[s]; if (d.m1 !== me) { d.m1 = me; todo.push(d); } } } };
const tables = m => { if (m.cells) return; const cells = { __proto__: null }, local = { __proto__: null }, ind = { __proto__: null }, stars = [], imported = { __proto__: null }, rows = m.rows;
  for (let i = 0; i < rows.length; i += 4) { const k = rows[i], a = rows[i + 1], b = rows[i + 2], d = m.deps[rows[i + 3]];
    if (k === 1) imported[b] = [d, a]; else if (k === 3) local[b] = a; else if (k === 4) ind[b] = [d, a]; else if (k === 5) stars.push(d); }
  for (const name in local) { const l = local[name]; if (l in imported) { ind[name] = imported[l]; delete local[name]; } else if (!(l in cells)) cells[l] = cell(); }
  m.cells = cells; m.local = local; m.ind = ind; m.stars = stars; m.imported = imported; };
const find = (m, name, seen) => { // its cell, or null, or "ambiguous"
  for (let i = 0; i < seen.length; i += 2) if (seen[i] === m && seen[i + 1] === name) return null; seen.push(m, name); tables(m);
  if (name in m.local) return m.cells[m.local[name]];
  if (name in m.ind) { const [d, x] = m.ind[name]; return x === undefined ? nsCell(d) : find(d, x, seen); }
  if (name === "default") return null; let r = null;
  for (const d of m.stars) { const x = find(d, name, seen); if (x === "ambiguous") return x; if (x !== null) { if (r !== null && r !== x) return "ambiguous"; r = x; } } return r; };
const nsCell = m => m.nsCell || (m.nsCell = cell());
const names = (m, seen, out) => { if (seen.includes(m)) return; seen.push(m); tables(m);
  for (const n in m.local) out.push(n); for (const n in m.ind) out.push(n); for (const d of m.stars) { const l = []; names(d, seen, l); for (const n of l) if (n !== "default") out.push(n); } return out; };
const namespace = m => { if (!m.ns) { m.ns = true; const ns = { __proto__: null }, l = [...new Set(names(m, [], []))].sort();
    for (const n of l) { const c = find(m, n, []); if (typeof c === "number") $.define(ns, n, { get: nsGetter(c, n), enumerable: true }); }
    $.define(ns, Symbol.toStringTag, { value: "Module" }); Object.preventExtensions(ns); cellSet(nsCell(m), ns); } return cellGet(nsCell(m)); };
const link = root => { const me = ++mark, list = [], visit = m => { if (m.state !== 1 || m.m2 === me) return; m.m2 = me; list.push(m); for (const s in m.deps) visit(m.deps[s]); }; visit(root);
  for (const m of list) tables(m);
  for (const m of list) for (const l in m.imported) { const [d, x] = m.imported[l], c = x === undefined ? nsCell(d) : find(d, x, []);
    if (c === null) throw new SyntaxError(`The requested module '${d.url}' does not provide an export named '${x}'`);
    if (c === "ambiguous") throw new SyntaxError(`The requested module '${d.url}' contains conflicting star exports for name '${x}'`); m.names[l] = c | 4; }
  for (const m of list) for (const l in m.cells) m.names[l] = m.cells[l];
  for (const m of list) if (m.nsCell) namespace(m);
  for (const m of list) { const f = m.fn; m.gen = f(); m.state = 2; }
  for (const u in all) { const m = all[u]; if (m.nsCell && !m.ns && m.state === 2) namespace(m); } };
const evaluate = async root => { const me = ++mark, list = [], visit = m => { if (m.p || m.m3 === me) return; m.m3 = me; for (const s in m.deps) visit(m.deps[s]); list.push(m); }; visit(root);
  for (const m of list) { if (!m.p) m.p = sure(m.gen.next());
    if (held(KIND, m.p, "").s !== 1) try { await m.p; } catch (e) { for (const x of list) if (!x.p) x.p = sure(Promise.reject(e)); throw e; } }
  if (root.p) await root.p; };
const go = async m => { await graph(m); link(m); await evaluate(m); return m; };
let inline = 0;
const start = (text, url) => { let m; if (text === undefined) m = get(`${url}`); else { m = record(`${url}`); parse(m, `${text}`); } return go(m).then(() => undefined); };
const dynamic = async (spec, at) => { const b = bases[at]; return namespace(await go(get(resolve(`${spec}`, b && b.url)))); };
const meta = at => { const m = bases[at]; if (!m.meta) { const url = m.url; m.meta = { __proto__: null, url, resolve(s) { return resolve(`${s}`, url); } }; } return m.meta; };
$.modDrivers(arrived, start, dynamic, meta); $.urlOf = id => { const m = bases[id]; return m && m.url; };
})
}TEXT
: LOAD-MODULES ( -- ) MADE-LIB HELPER  ASYNC-GLOBAL HELPER  MODULE-HELP HELPER  MODULES OURS ;
: MODS-READY ( -- ) MOD-ARRIVED @ 0= IF LOAD-MODULES THEN ;
: JIMPORT ( at -- ) \ specifier -> promise
  >R MODS-READY MOD-DYNAMIC @ O>V >JS JUNDEF 2 PICKV R> %INT >JS 2 CALL JNIP ;
: JMETA   ( at -- ) \ -> import.meta
  >R MODS-READY MOD-META @ O>V >JS JUNDEF R> %INT >JS 1 CALL ;
: G-IMPORT ( node -- ) .A ?DUP IF EXPR SCRIPT @ ~N ~ JIMPORT ELSE SCRIPT @ ~N ~ JMETA THEN ;   N-IMPORT GEN

\ --- for the host ---
: MOD-CALL ( n -- ) JS-CALL IF JDROP ELSE JS> 'JS-THREW @ EXECUTE THEN ;
: JS-LOADED ( a u n -- ) >R MODS-READY MOD-ARRIVED @ O>V >JS JUNDEF R> %INT >JS UTF8>S S>V >JS 2 MOD-CALL ;
: JS-NOT-LOADED ( a u n -- ) >R MODS-READY MOD-ARRIVED @ O>V >JS JUNDEF R> %INT >JS JUNDEF UTF8>S S>V >JS 3 MOD-CALL ;
: JS-MODULE ( a u url-a url-u -- f ) \ -> promise
  MODS-READY MOD-START @ O>V >JS JUNDEF 2SWAP UTF8>S S>V >JS UTF8>S S>V >JS 2 JS-CALL ;
: JS-IMPORT ( url-a url-u -- f ) MODS-READY MOD-START @ O>V >JS JUNDEF JUNDEF UTF8>S S>V >JS 2 JS-CALL ;
