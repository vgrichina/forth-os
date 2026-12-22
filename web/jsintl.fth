\ jsintl.fth: a small Intl, English only (en-US): NumberFormat, DateTimeFormat, Collator, PluralRules, RelativeTimeFormat,
\ ListFormat. Enough for sites that look for it. See JS.md
HEX
TEXT{ INTLS
(function ($) { "use strict";
const LOCALE = "en-US", locales = () => [LOCALE];
const opt = (o, k, d) => o && o[k] !== undefined ? o[k] : d;
const make = (name, init, methods, getters) => {
  const F = function (l, o) { const t = new.target ? this : Object.create(F.prototype); if (o !== undefined && (o === null || typeof o !== "object" && typeof o !== "function")) o = Object(o); init(t, o || {}); return t; };
  Object.defineProperty(F, "name", { value: name, configurable: true }); Object.defineProperty(F, "length", { value: 0, configurable: true });
  $.methods(F.prototype, methods); $.methods(F, { supportedLocalesOf(l) { return [].concat(l === undefined ? [] : l).length ? locales() : []; } });
  for (const k in getters || {}) { const g = getters[k]; Object.defineProperty(F.prototype, k, { get() { return g(this); }, configurable: true }); }
  Object.defineProperty(F.prototype, Symbol.toStringTag, { value: "Intl." + name, configurable: true }); return F; };
// numbers
const group = s => { let i = s.length; const p = []; while (i > 3) { p.unshift(s.slice(i - 3, i)); i -= 3; } p.unshift(s.slice(0, i)); return p.join(","); };
const fixed = (n, min, max) => { let s = n.toFixed(max), cut = 0; while (cut < max - min && s[s.length - 1 - cut] === "0") cut++; s = s.slice(0, s.length - cut); return s.endsWith(".") ? s.slice(0, -1) : s; };
const SYMBOLS = { USD: "$", EUR: "\u20ac", GBP: "\u00a3", JPY: "\u00a5", INR: "\u20b9", CNY: "CN\u00a5", KRW: "\u20a9", CAD: "CA$", AUD: "A$" };
const numInit = (t, o) => { const style = opt(o, "style", "decimal"), cur = style === "currency" ? String(opt(o, "currency", "")).toUpperCase() : undefined;
  if (style === "currency" && !cur) throw new TypeError("Currency code is required with currency style.");
  const digits = cur === "JPY" || cur === "KRW" ? 0 : 2, min = +opt(o, "minimumFractionDigits", style === "currency" ? digits : 0);
  let max = +opt(o, "maximumFractionDigits", style === "currency" ? Math.max(min, digits) : style === "percent" ? Math.max(min, 0) : Math.max(min, 3));
  if (!(min >= 0 && min <= 100 && max >= min && max <= 100)) throw new RangeError("maximumFractionDigits value is out of range.");
  t.o = { locale: LOCALE, numberingSystem: "latn", style, currency: cur, currencyDisplay: opt(o, "currencyDisplay", "symbol"), minimumIntegerDigits: +opt(o, "minimumIntegerDigits", 1),
    minimumFractionDigits: min, maximumFractionDigits: max, maximumSignificantDigits: o.maximumSignificantDigits, minimumSignificantDigits: o.minimumSignificantDigits,
    useGrouping: opt(o, "useGrouping", true) !== false, notation: opt(o, "notation", "standard"), signDisplay: opt(o, "signDisplay", "auto"), unit: o.unit, unitDisplay: opt(o, "unitDisplay", "short") }; };
const numText = (o, n) => {
  if (typeof n === "bigint") n = Number(n); n = +n; if (n !== n) return "NaN";
  const neg = n < 0 || n === 0 && 1 / n < 0 && o.signDisplay !== "auto"; let a = Math.abs(n), s, suffix = "";
  if (o.style === "percent") a *= 100;
  if (a === Infinity) s = "\u221e";
  else { if (o.notation === "compact") { const k = [[1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]].find(x => a >= x[0]); if (k) { a /= k[0]; suffix = k[1]; }
      s = a < 100 ? String(+a.toPrecision(2)) : String(Math.round(a)); }
    else if (o.maximumSignificantDigits !== undefined) { s = String(+a.toPrecision(o.maximumSignificantDigits)); if (s.includes("e")) s = a.toFixed(0); }
    else s = fixed(a, o.minimumFractionDigits, o.maximumFractionDigits);
    let [i, f] = s.split("."); while (i.length < o.minimumIntegerDigits) i = "0" + i; if (o.useGrouping) i = group(i); s = (f ? i + "." + f : i) + suffix; }
  if (o.style === "percent") s += "%";
  if (o.style === "currency") s = o.currencyDisplay === "code" ? o.currency + "\u00a0" + s : o.currencyDisplay === "name" ? s + " " + (o.currency === "USD" ? "US dollars" : o.currency) : (SYMBOLS[o.currency] || o.currency + "\u00a0") + s;
  if (o.style === "unit" && o.unit) s += (o.unitDisplay === "long" ? " " + o.unit + "s" : " " + o.unit);
  return neg ? "-" + s : o.signDisplay === "always" || o.signDisplay === "exceptZero" && n !== 0 ? "+" + s : s; };
const parts = s => { const r = []; const re = /(\d+)|([.,])|([^\d.,]+)/g; let m; let seenDot = false;
  while ((m = re.exec(s))) r.push(m[1] ? { type: seenDot ? "fraction" : "integer", value: m[1] } : m[2] ? (m[2] === "." ? (seenDot = true, { type: "decimal", value: "." }) : { type: "group", value: "," }) : { type: m[3] === "-" ? "minusSign" : m[3] === "%" ? "percentSign" : "literal", value: m[3] }); return r; };
const NumberFormat = make("NumberFormat", numInit, { formatToParts(n) { return parts(numText(this.o, n)); }, resolvedOptions() { const r = {}; for (const k in this.o) if (this.o[k] !== undefined) r[k] = this.o[k]; return r; } },
  { format: t => n => numText(t.o, n) });
// dates
const MONTHS = "January February March April May June July August September October November December".split(" "), DAYS = "Sunday Monday Tuesday Wednesday Thursday Friday Saturday".split(" ");
const two = n => (n < 10 ? "0" : "") + n;
const dateInit = (t, o) => { const tz = o.timeZone === undefined ? "UTC" : String(o.timeZone); if (!/^(UTC|GMT|Etc\/UTC|Etc\/GMT)$/i.test(tz) && !/^[A-Za-z_]+\/[A-Za-z_\/]+$/.test(tz)) throw new RangeError("Invalid time zone specified: " + tz);
  const r = { locale: LOCALE, calendar: "gregory", numberingSystem: "latn", timeZone: /^(GMT|Etc\/UTC|Etc\/GMT)$/i.test(tz) ? "UTC" : tz };
  const ks = ["weekday", "era", "year", "month", "day", "hour", "minute", "second", "timeZoneName"]; let any = false;
  for (const k of ks) if (o[k] !== undefined) { r[k] = o[k]; any = true; }
  if (o.dateStyle !== undefined || o.timeStyle !== undefined) { if (o.dateStyle) r.dateStyle = o.dateStyle; if (o.timeStyle) r.timeStyle = o.timeStyle; any = true; }
  if (!any) { r.year = "numeric"; r.month = "numeric"; r.day = "numeric"; }
  if (r.hour !== undefined || r.timeStyle) r.hour12 = opt(o, "hour12", opt(o, "hourCycle", "h12") === "h12"); t.o = r; };
const dateText = (o, d) => { d = d === undefined ? new Date() : new Date(typeof d === "object" ? d.valueOf() : d); if (isNaN(d)) throw new RangeError("Invalid time value");
  const Y = d.getUTCFullYear(), M = d.getUTCMonth(), D = d.getUTCDate(), W = d.getUTCDay(), h = d.getUTCHours(), m = d.getUTCMinutes(), s = d.getUTCSeconds();
  const hour = () => { const h12 = o.hour12 === false ? two(h) : String(h % 12 || 12); return o.hour === "2-digit" && o.hour12 !== false ? two(h % 12 || 12) : h12; }, ap = () => o.hour12 === false ? "" : h < 12 ? " AM" : " PM";
  if (o.dateStyle || o.timeStyle) { const ds = { full: DAYS[W] + ", " + MONTHS[M] + " " + D + ", " + Y, long: MONTHS[M] + " " + D + ", " + Y, medium: MONTHS[M].slice(0, 3) + " " + D + ", " + Y, short: (M + 1) + "/" + D + "/" + String(Y).slice(-2) }[o.dateStyle];
    const tt = o.timeStyle ? hour() + ":" + two(m) + (o.timeStyle === "short" ? "" : ":" + two(s)) + ap() + (o.timeStyle === "full" || o.timeStyle === "long" ? " UTC" : "") : undefined;
    return ds && tt ? ds + (o.dateStyle === "full" || o.dateStyle === "long" ? " at " : ", ") + tt : ds || tt; }
  const mon = { numeric: String(M + 1), "2-digit": two(M + 1), long: MONTHS[M], short: MONTHS[M].slice(0, 3), narrow: MONTHS[M][0] }[o.month];
  const day = o.day === "2-digit" ? two(D) : o.day ? String(D) : undefined, year = o.year === "2-digit" ? two(Y % 100) : o.year ? String(Y) : undefined;
  const wd = o.weekday ? { long: DAYS[W], short: DAYS[W].slice(0, 3), narrow: DAYS[W][0] }[o.weekday] : undefined;
  let date;
  if (o.month === "long" || o.month === "short" || o.month === "narrow") date = [mon, day].filter(x => x).join(" ") + (year ? (day ? ", " : " ") + year : "");
  else date = [mon, day, year].filter(x => x).join("/");
  if (wd) date = date ? wd + ", " + date : wd;
  let time; if (o.hour !== undefined || o.minute !== undefined || o.second !== undefined) {
    time = [o.hour !== undefined ? hour() : undefined, o.minute !== undefined ? two(m) : undefined, o.second !== undefined ? two(s) : undefined].filter(x => x !== undefined).join(":") + (o.hour !== undefined ? ap() : "");
    if (o.timeZoneName) time += " UTC"; }
  return date && time ? date + ", " + time : date || time || ""; };
const DateTimeFormat = make("DateTimeFormat", dateInit, {
  formatToParts(d) { return [{ type: "literal", value: dateText(this.o, d) }]; }, formatRange(a, b) { return dateText(this.o, a) + " \u2013 " + dateText(this.o, b); },
  resolvedOptions() { return Object.assign({}, this.o); } }, { format: t => d => dateText(t.o, d) });
// the rest
const Collator = make("Collator", (t, o) => { t.o = { locale: LOCALE, usage: opt(o, "usage", "sort"), sensitivity: opt(o, "sensitivity", "variant"), ignorePunctuation: false, collation: "default", numeric: !!opt(o, "numeric", false), caseFirst: "false" }; },
  { resolvedOptions() { return Object.assign({}, this.o); } },
  { compare: t => (a, b) => { a = String(a); b = String(b); const o = t.o;
      if (o.numeric) { const re = /(\d+)|\D+/g, x = a.match(re) || [], y = b.match(re) || []; for (let i = 0; i < x.length && i < y.length; i++) { const p = x[i], q = y[i];
          const c = /^\d/.test(p) && /^\d/.test(q) ? +p - +q : cmp(p, q, o); if (c) return c < 0 ? -1 : 1; } return x.length - y.length < 0 ? -1 : x.length > y.length ? 1 : 0; }
      return cmp(a, b, o); } });
const cmp = (a, b, o) => { const base = o.sensitivity === "base" || o.sensitivity === "accent"; const x = a.toLowerCase(), y = b.toLowerCase();
  if (x !== y) return x < y ? -1 : 1; if (base || a === b) return 0; return a > b ? -1 : 1; };            // lower case first, as ICU does
const PluralRules = make("PluralRules", (t, o) => { t.o = { locale: LOCALE, type: opt(o, "type", "cardinal"), minimumIntegerDigits: 1, minimumFractionDigits: 0, maximumFractionDigits: 3, pluralCategories: opt(o, "type", "cardinal") === "ordinal" ? ["few", "one", "two", "other"] : ["one", "other"] }; },
  { select(n) { n = +n; if (this.o.type === "ordinal") { const a = Math.abs(n), t = a % 100, u = a % 10; return u === 1 && t !== 11 ? "one" : u === 2 && t !== 12 ? "two" : u === 3 && t !== 13 ? "few" : "other"; }
      return n === 1 || n === -1 ? "one" : "other"; }, resolvedOptions() { return Object.assign({}, this.o); } });
const UNITS = ["year", "quarter", "month", "week", "day", "hour", "minute", "second"];
const RelativeTimeFormat = make("RelativeTimeFormat", (t, o) => { t.o = { locale: LOCALE, style: opt(o, "style", "long"), numeric: opt(o, "numeric", "always"), numberingSystem: "latn" }; },
  { format(v, unit) { v = +v; unit = String(unit).replace(/s$/, ""); if (!UNITS.includes(unit)) throw new RangeError("Invalid unit argument for format() '" + unit + "'");
      if (this.o.numeric === "auto") { const w = { day: ["yesterday", "today", "tomorrow"], year: ["last year", "this year", "next year"], month: ["last month", "this month", "next month"], week: ["last week", "this week", "next week"] }[unit];
        if (w && (v === -1 || v === 0 || v === 1)) return w[v + 1]; if (v === 0 && unit === "second") return "now"; }
      const a = Math.abs(v), n = numText({ minimumFractionDigits: 0, maximumFractionDigits: 3, useGrouping: true, minimumIntegerDigits: 1, notation: "standard", signDisplay: "auto" }, a), u = a === 1 ? unit : unit + "s";
      return v < 0 || v === 0 && 1 / v < 0 ? n + " " + u + " ago" : "in " + n + " " + u; },
    resolvedOptions() { return Object.assign({}, this.o); } });
const ListFormat = make("ListFormat", (t, o) => { t.o = { locale: LOCALE, type: opt(o, "type", "conjunction"), style: opt(o, "style", "long") }; },
  { format(l) { const a = [...l].map(String), w = this.o.type === "disjunction" ? "or" : "and"; if (a.length < 2) return a.join("");
      if (this.o.type === "unit") return a.join(", "); return a.length === 2 ? a[0] + " " + w + " " + a[1] : a.slice(0, -1).join(", ") + ", " + w + " " + a[a.length - 1]; },
    resolvedOptions() { return Object.assign({}, this.o); } });
const Intl = {};
for (const [k, v] of Object.entries({ NumberFormat, DateTimeFormat, Collator, PluralRules, RelativeTimeFormat, ListFormat })) Object.defineProperty(Intl, k, { value: v, writable: true, configurable: true });
$.methods(Intl, { getCanonicalLocales(l) { return l === undefined ? [] : [].concat(l).map(String); }, supportedValuesOf(k) { return { calendar: ["gregory"], currency: Object.keys(SYMBOLS), numberingSystem: ["latn"], timeZone: ["UTC"], unit: [], collation: ["default"] }[k] || []; } });
Object.defineProperty(Intl, Symbol.toStringTag, { value: "Intl", configurable: true });
$.setGlobal("Intl", Intl);
})
}TEXT
: LOAD-INTLS ( -- ) ASYNC-GLOBAL HELPER INTLS OURS ;   ' LOAD-INTLS GLOBAL LAZY: Intl ;
