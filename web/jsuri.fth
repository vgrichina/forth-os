\ jsuri.fth: encodeURI and the others, escape, unescape, EvalError, URIError See JS.md
HEX
TEXT{ URIS
(function ($) { "use strict"; const HEX = "0123456789ABCDEF";
const kind = (name, msg) => { const E = function (message, options) { return Reflect.construct(Error, [message, options], new.target || E); }, p = Object.create(Error.prototype);
  Object.defineProperty(E, "name", { value: name, configurable: true });
  Object.defineProperties(p, { name: { value: name, writable: true, configurable: true }, message: { value: "", writable: true, configurable: true }, constructor: { value: E, writable: true, configurable: true } });
  Object.defineProperty(E, "prototype", { value: p }); Object.setPrototypeOf(E, Error); return E; };
const EvalError = kind("EvalError"), URIError = kind("URIError"), bad = () => { throw new URIError("URI malformed"); };
const set = (s, only) => { const t = new Uint8Array(128); for (let i = 0; i < s.length; i++) t[s.charCodeAt(i)] = 1; if (!only) for (let c = 48; c < 58; c++) t[c] = 1;
  if (!only) for (let c = 65; c < 91; c++) { t[c] = 1; t[c + 32] = 1; } return t; };
const MARK = "-_.!~*'()", RESERVED = ";/?:@&=+$,#", KEEP = set(MARK), KEEP_URI = set(MARK + RESERVED), NO_DECODE = set(RESERVED, true);
const pct = b => "%" + HEX[b >> 4] + HEX[b & 15];
const encode = (s, keep) => { s = String(s); let r = "";
  for (let i = 0; i < s.length; i++) { let c = s.charCodeAt(i); if (c < 128 && keep[c]) { r += s[i]; continue; }
    if (c >= 0xdc00 && c < 0xe000) bad();
    if (c >= 0xd800 && c < 0xdc00) { const d = s.charCodeAt(++i); if (!(d >= 0xdc00 && d < 0xe000)) bad(); c = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00); }
    if (c < 0x80) r += pct(c); else if (c < 0x800) r += pct(0xc0 | c >> 6) + pct(0x80 | c & 63);
    else if (c < 0x10000) r += pct(0xe0 | c >> 12) + pct(0x80 | c >> 6 & 63) + pct(0x80 | c & 63);
    else r += pct(0xf0 | c >> 18) + pct(0x80 | c >> 12 & 63) + pct(0x80 | c >> 6 & 63) + pct(0x80 | c & 63); }
  return r; };
const hex = (s, i) => { const a = parseInt(s.substr(i + 1, 2), 16); if (s[i] !== "%" || !/^[0-9a-fA-F]{2}$/.test(s.substr(i + 1, 2))) bad(); return a; };
const decode = (s, keep) => { s = String(s); if (!s.includes("%")) return s; let r = "";
  for (let i = 0; i < s.length; i++) { if (s[i] !== "%") { r += s[i]; continue; }
    const b = hex(s, i); if (b < 0x80) { r += keep[b] ? s.substr(i, 3) : String.fromCharCode(b); i += 2; continue; }
    const n = b >= 0xf8 ? bad() : b >= 0xf0 ? 3 : b >= 0xe0 ? 2 : b >= 0xc0 ? 1 : bad(); let c = b & (0x3f >> n), from = i; i += 2;
    for (let k = 0; k < n; k++) { i++; const x = hex(s, i); if ((x & 0xc0) !== 0x80) bad(); c = c << 6 | x & 63; i += 2; }
    if (c < [0x80, 0x800, 0x10000][n - 1] || c > 0x10ffff || c >= 0xd800 && c < 0xe000) bad();
    r += String.fromCodePoint(c); }
  return r; };
const ESC = set("@*_+-./");
const escape = s => { s = String(s); let r = ""; for (let i = 0; i < s.length; i++) { const c = s.charCodeAt(i);
  r += c < 128 && ESC[c] ? s[i] : c < 256 ? pct(c) : "%u" + HEX[c >> 12] + HEX[c >> 8 & 15] + HEX[c >> 4 & 15] + HEX[c & 15]; } return r; };
const unescape = s => { s = String(s); return s.replace(/%u([0-9a-fA-F]{4})|%([0-9a-fA-F]{2})/g, (m, u, b) => String.fromCharCode(parseInt(u || b, 16))); };
const G = 0, fn = (o, k, f) => $.setGlobal(k, f);
fn(G, "EvalError", EvalError); fn(G, "URIError", URIError);
fn(G, "encodeURIComponent", { encodeURIComponent(s) { return encode(s, KEEP); } }.encodeURIComponent);
fn(G, "encodeURI", { encodeURI(s) { return encode(s, KEEP_URI); } }.encodeURI);
fn(G, "decodeURIComponent", { decodeURIComponent(s) { return decode(s, []); } }.decodeURIComponent);
fn(G, "decodeURI", { decodeURI(s) { return decode(s, NO_DECODE); } }.decodeURI);
fn(G, "escape", { escape(s) { return escape(s); } }.escape); fn(G, "unescape", { unescape(s) { return unescape(s); } }.unescape);
})
}TEXT
: LOAD-URIS ( -- ) ASYNC-GLOBAL HELPER URIS OURS ;
' LOAD-URIS GLOBAL LAZY: EvalError URIError encodeURI encodeURIComponent decodeURI decodeURIComponent escape unescape ;
