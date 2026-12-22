\ jsdate.fth: Date for JavaScript, and dates as people in the US write them. See JS.md
HEX
VARIABLE 'JS-CLOCK                 \ ( -- minutes ) since the start of 2000, UTC, or 0 if nobody knows: TODAY of x509.fth
VARIABLE 'JS-ZONE                  \ ( d -- minutes ) how far the clocks here are ahead of UTC at this time (ms since 1970)
: NO-CLOCK ( -- 0 ) 0 ;   ' NO-CLOCK 'JS-CLOCK !
: NO-ZONE  ( d -- 0 ) 2DROP 0 ;   ' NO-ZONE 'JS-ZONE !
VARIABLE T-BASE   0 ,              \ Date.now() when JS-OPEN ran
: SET-BASE ( -- ) 'JS-CLOCK @ EXECUTE N>F EA60 N>F F* 386D4380 N>F 3E8 N>F F* F+ T-BASE V! ;
' SET-BASE +LIB
: JS-NOW  ( -- d ) MS-NOW FLOOR T-BASE V@ F+ ;
ROOT DATE-PROTO
: A-DATE  ( i -- o ) DUP ARG OBJECT? IF DUP ARG DROP C@ %DATE = ELSE 0 THEN 0= IF S" this is not a Date object." JS-TYPEERROR THEN ARG DROP ;
LIB: DATE-HELP
: P-DATED ( -- v ) 0 ARG DROP PROTO-FOR ?DUP 0= IF DATE-PROTO @ THEN 1 1 ROOT-SHAPE 1 %DATE MADE 1 ARG 2PICK 10 + V! O>V ;   2 M: dated
: P-TIME  0 A-DATE 10 + V@ ;   1 M: time
: P-TIME! 1 ARG 2DUP 0 A-DATE 10 + V! ;   2 M: setTime
: P-ZONE  0 ARG>D 2DUP NAN? IF 2DROP 0 ELSE 'JS-ZONE @ EXECUTE THEN %INT ;   1 M: zone
: P-NOW   JS-NOW F>V ;   0 M: now
: P-DATEPROTO 0 ARG DROP DATE-PROTO ! UNDEF ;   1 M: dateProto
: P-ISDATE 0 ARG OBJECT? IF 0 ARG DROP C@ %DATE = ELSE 0 THEN BOOL>V ;   1 M: isDate
TEXT{ DATES
(function ($) { "use strict";
const { isObj, isDate, methods, put, define, dated, time, setTime, zone, toInt, must } = $, floor = Math.floor, DAY = 86400000;
const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const week = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const mod = (a, b) => a - b * floor(a / b), two = n => n < 10 ? "0" + n : "" + n, three = n => n < 100 ? "0" + two(n) : "" + n;
const days = (y, m) => { // since 1970, of the first of that month: years begin in March here
  y += floor(m / 12); m = mod(m, 12); if (m < 2) y--; m = mod(m + 10, 12); const c = floor(y / 400), r = y - c * 400;
  return c * 146097 + r * 365 + floor(r / 4) - floor(r / 100) + floor((m * 153 + 2) / 5) - 719468; };
const clip = t => t - t === 0 && Math.abs(t) <= 8.64e15 ? toInt(t) : NaN;
const joined = (y, m, d, h, i, s, ms) => { const sum = y + m + d + h + i + s + ms; if (sum - sum !== 0) return NaN;
  y = toInt(y); m = toInt(m); if (Math.abs(y) > 400000 || Math.abs(m) > 5000000) return NaN;
  return (days(y, m) + toInt(d) - 1) * DAY + toInt(h) * 3600000 + toInt(i) * 60000 + toInt(s) * 1000 + toInt(ms); };
const split = t => { const n = floor(t / DAY), r = t - n * DAY, z = n + 719468, c = floor(z / 146097), e = z - c * 146097;
  const q = floor((e - floor(e / 1460) + floor(e / 36524) - floor(e / 146096)) / 365), j = e - (365 * q + floor(q / 4) - floor(q / 100)), p = floor((5 * j + 2) / 153), m = p < 10 ? p + 2 : p - 10;
  return [q + c * 400 + (m < 2 ? 1 : 0), m, j - floor((153 * p + 2) / 5) + 1, floor(r / 3600000), floor(r / 60000) % 60, floor(r / 1000) % 60, r % 1000, mod(n + 4, 7)]; };
const local = t => t + zone(t) * 60000, utc = t => t - zone(t - zone(t) * 60000) * 60000;

// reading them
const isDigit = c => c >= "0" && c <= "9";
const iso = s => { let i = 0, bad = false; const n = k => { let r = 0; for (; k > 0; k--, i++) { if (!isDigit(s[i])) { bad = true; return 0; } r = r * 10 + +s[i]; } return r; };
  let y, m = 1, d = 1, h = 0, u = 0, sec = 0, ms = 0, z = 0; const sign = s[0]; if (sign === "+" || sign === "-") { i = 1; y = n(6); if (sign === "-") { if (y === 0) return NaN; y = -y; } } else y = n(4);
  if (!bad && s[i] === "-") { i++; m = n(2); if (!bad && s[i] === "-") { i++; d = n(2); } } if (bad) return;
  if (s[i] === "T" || s[i] === "t" || s[i] === " " && isDigit(s[i + 1])) { i++; h = n(2); if (s[i] !== ":") return; i++; u = n(2); if (s[i] === ":") { i++; sec = n(2); if (s[i] === "." || s[i] === ",") { i++; let f = 100; if (!isDigit(s[i])) return; while (isDigit(s[i])) { ms += +s[i++] * f; f /= 10; } ms = floor(ms + 1e-6); } } if (bad) return;
    const c = s[i]; if (c === "Z" || c === "z") i++; else if (c === "+" || c === "-") { i++; z = n(2) * 60; if (s[i] === ":") i++; z += n(2); if (bad) return; if (c === "-") z = -z; } else z = undefined; }
  if (i < s.length) return; if (m < 1 || m > 12 || d < 1 || d > 31 || h > 24 || u > 59 || sec > 59 || h === 24 && u + sec + ms > 0) return NaN;
  const t = joined(y, m - 1, d, h, u, sec, ms); return z === undefined ? utc(t) : t - z * 60000; };
const loose = s => { let i = 0, y, m, d, h, u = 0, sec = 0, ms = 0, z; const nums = [], n = s.length;
  while (i < n) { const c = s[i];
    if (c === "(") { let k = 1; for (i++; i < n && k; i++) if (s[i] === "(") k++; else if (s[i] === ")") k--; }
    else if (isDigit(c)) { let r = 0, a = i; while (isDigit(s[i])) r = r * 10 + +s[i++];
      if (s[i] === ":" && h === undefined) { h = r; const part = () => { let r = 0; if (!isDigit(s[i])) return NaN; while (isDigit(s[i])) r = r * 10 + +s[i++]; return r; }; i++; u = part(); if (s[i] === ":") { i++; sec = part(); if (s[i] === ".") { i++; let f = 100; while (isDigit(s[i])) { ms += +s[i++] * f; f /= 10; } ms = floor(ms + 1e-6); } } }
      else { nums.push([r, i - a]); if (s[i] === "-" || s[i] === "/" || s[i] === ".") i++; } }
    else if ((c === "+" || c === "-") && (h !== undefined || z !== undefined) && isDigit(s[i + 1])) { let r = 0, a = ++i; while (isDigit(s[i])) r = r * 10 + +s[i++]; if (s[i] === ":" ) { i++; r = r * 60; let q = 0; while (isDigit(s[i])) q = q * 10 + +s[i++]; r += q; } else r = i - a <= 2 ? r * 60 : floor(r / 100) * 60 + r % 100; z = c === "-" ? -r : r; }
    else { const k = c.toLowerCase(); if (k >= "a" && k <= "z") { let w = ""; while (i < n) { const k = s[i].toLowerCase(); if (!(k >= "a" && k <= "z")) break; w += k; i++; }
        if (w === "am" || w === "pm") { if (h === undefined || h < 1 || h > 12) return NaN; h = h % 12 + (w === "pm" ? 12 : 0); } else if (w === "z" || w === "gmt" || w === "ut" || w === "utc") z = z || 0; else if (w === "t" && nums.length) ;
        else { const at = ["est", "edt", "cst", "cdt", "mst", "mdt", "pst", "pdt"].indexOf(w); if (at >= 0) z = [-300, -240, -360, -300, -420, -360, -480, -420][at];
          else { const e = w.slice(0, 3), j = months.findIndex(x => x.slice(0, 3).toLowerCase() === e); if (j >= 0) m = j; else if (nums.length || !week.some(x => x.slice(0, 3).toLowerCase() === e)) if (nums.length || m !== undefined) return NaN; } } }
      else i++; } }
  if (m === undefined) { if (nums.length < 2) return NaN; if (nums[0][1] > 2) { y = nums[0][0]; m = nums[1][0] - 1; d = nums.length > 2 ? nums[2][0] : 1; } else { m = nums[0][0] - 1; d = nums[1][0]; y = nums.length > 2 ? nums[2] : [2001, 4]; } }
  else { if (!nums.length) return NaN; if (nums.length === 1) { if (nums[0][0] > 31) { y = nums[0]; d = 1; } else { d = nums[0][0]; y = [2001, 4]; } } else if (nums[0][1] > 2 || nums[0][0] > 31) { y = nums[0]; d = nums[1][0]; } else { d = nums[0][0]; y = nums[1]; } }
  if (typeof y !== "number") y = y[1] > 2 ? y[0] : y[0] < 50 ? y[0] + 2000 : y[0] < 100 ? y[0] + 1900 : y[0];
  if (!(m >= 0 && m < 12) || d < 1 || d > 31 || h > 24 || !(u < 60) || !(sec < 60)) return NaN;
  const t = joined(y, m, d, h || 0, u, sec, ms); return z === undefined ? utc(t) : t - z * 60000; };
const parse = s => { s = s.trim(); const t = iso(s); return clip(t === undefined ? loose(s) : t); };

// writing them
const year = y => (y < 0 ? "-" : "") + String(Math.abs(y)).padStart(4, "0");
const dayText = a => week[a[7]].slice(0, 3) + " " + months[a[1]].slice(0, 3) + " " + two(a[2]) + " " + year(a[0]);
const clock = a => two(a[3]) + ":" + two(a[4]) + ":" + two(a[5]);
const gmt = z => { const q = Math.abs(z); return "GMT" + (z < 0 ? "-" : "+") + two(floor(q / 60)) + two(q % 60); };
const timeText = (a, z) => clock(a) + " " + gmt(z) + (z ? "" : " (Coordinated Universal Time)");
const bad = "Invalid Date", text = t => { if (t !== t) return bad; const a = split(local(t)); return dayText(a) + " " + timeText(a, zone(t)); };
const isoText = t => { const a = split(t), y = a[0]; return (y < 0 ? "-" + String(-y).padStart(6, "0") : y > 9999 ? "+" + String(y).padStart(6, "0") : year(y)) + "-" + two(a[1] + 1) + "-" + two(a[2]) + "T" + clock(a) + "." + three(a[6]) + "Z"; };

function Date(year, month, date, hours, minutes, seconds, ms) {
  if (new.target === undefined) return text($.now());
  const n = arguments.length; let t;
  if (n === 0) t = $.now();
  else if (n === 1) { let v = year; if (isObj(v)) { if (isDate(v)) return dated(new.target, time(v)); v = $.plain(v); } t = typeof v === "string" ? parse(v) : clip(+v); }
  else t = clip(utc(joined(fullYear(+year), +month, n > 2 ? +date : 1, n > 3 ? +hours : 0, n > 4 ? +minutes : 0, n > 5 ? +seconds : 0, n > 6 ? +ms : 0)));
  return dated(new.target, t); }
const fullYear = y => { const k = toInt(y); return y === y && k >= 0 && k <= 99 ? 1900 + k : y; };
$.plain = v => { const f = v[Symbol.toPrimitive]; if (f != null) { const r = $call(f, v, "default"); if (isObj(r)) throw new TypeError("Cannot convert object to primitive value"); return r; } return ordinary(v, "number"); };
const ordinary = (o, hint) => { for (const k of hint === "string" ? ["toString", "valueOf"] : ["valueOf", "toString"]) { const f = o[k]; if (typeof f === "function") { const r = $call(f, o); if (!isObj(r)) return r; } } throw new TypeError("Cannot convert object to primitive value"); };
const D = Date.prototype; $.dateProto(D); put(Date, "prototype", 0, D); put(D, "constructor", 5, Date);
methods(Date, { now() { return $.now(); }, parse(s) { return parse(String(s)); },
  UTC(year, month, date, hours, minutes, seconds, ms) { const n = arguments.length; return clip(joined(fullYear(+year), n > 1 ? +month : 0, n > 2 ? +date : 1, n > 3 ? +hours : 0, n > 4 ? +minutes : 0, n > 5 ? +seconds : 0, n > 6 ? +ms : 0)); } });
const parts = [["FullYear", 0, 3], ["Month", 1, 2], ["Date", 2, 1], ["Hours", 3, 4], ["Minutes", 4, 3], ["Seconds", 5, 2], ["Milliseconds", 6, 1], ["Day", 7, 0]];
for (const [name, at, count] of parts) for (const there of [false, true]) { const u = there ? "UTC" : "";
  methods(D, { ["get" + u + name]() { const t = time(this); return t !== t ? t : split(there ? t : local(t))[at]; } });
  if (count) { const m = { ["set" + u + name](x) { let t = time(this); const v = []; for (let i = 0; i < count && i < (arguments.length || 1); i++) v.push(+arguments[i]);
      if (t !== t) { if (at) return NaN; t = 0; } else if (!there) t = local(t); const a = split(t); for (let i = 0; i < v.length; i++) a[at + i] = v[i];
      t = joined(a[0], a[1], a[2], a[3], a[4], a[5], a[6]); return setTime(this, clip(there ? t : utc(t))); } };
    define(m["set" + u + name], "length", { value: count }); methods(D, m); } }

methods(D, {
  getTime() { return time(this); }, valueOf() { return time(this); }, setTime(t) { time(this); return setTime(this, clip(+t)); },
  getTimezoneOffset() { const t = time(this); return t !== t ? t : 0 - zone(t); }, getYear() { const t = time(this); return t !== t ? t : split(local(t))[0] - 1900; },
  setYear(y) { return this.setFullYear(fullYear(+y)); },
  toString() { return text(time(this)); }, toDateString() { const t = time(this); return t !== t ? bad : dayText(split(local(t))); },
  toTimeString() { const t = time(this); return t !== t ? bad : timeText(split(local(t)), zone(t)); },
  toUTCString() { const t = time(this); if (t !== t) return bad; const a = split(t); return week[a[7]].slice(0, 3) + ", " + two(a[2]) + " " + months[a[1]].slice(0, 3) + " " + year(a[0]) + " " + clock(a) + " GMT"; },
  toISOString() { const t = time(this); if (t !== t) throw new RangeError("Invalid time value"); return isoText(t); },
  toJSON(key) { const o = $.obj(this), v = $.isDate(o) ? time(o) : ordinary(o, "number"); return typeof v === "number" && v - v !== 0 ? null : o.toISOString(); },
  toLocaleString(where, how) { return $.localeDate(time(this), how, 3); },
  toLocaleDateString(where, how) { return $.localeDate(time(this), how, 1); },
  toLocaleTimeString(where, how) { return $.localeDate(time(this), how, 2); }
});
put(D, "toGMTString", 5, D.toUTCString);
put(D, Symbol.toPrimitive, 4, { [Symbol.toPrimitive](hint) { if (hint !== "string" && hint !== "default" && hint !== "number") throw new TypeError("Invalid hint: " + $.say(hint)); return ordinary(must(this, "Date.prototype[Symbol.toPrimitive]"), hint === "number" ? "number" : "string"); } }[Symbol.toPrimitive]);

// en-US, by the options of Intl.DateTimeFormat. usual: 1 the date, 2 the time, if the options name neither
$.localeDate = (t, how, usual) => { if (t !== t) return bad; const o = Object.assign({}, how); let at = ", ";
  if (o.dateStyle || o.timeStyle) { const d = o.dateStyle, c = o.timeStyle; if (d === "full" || d === "long") at = " at "; if (d === "full") o.weekday = "long";
    if (d) { o.month = d === "short" ? "numeric" : d === "medium" ? "short" : "long"; o.day = "numeric"; o.year = d === "short" ? "2-digit" : "numeric"; }
    if (c) { o.hour = "numeric"; o.minute = "2-digit"; if (c !== "short") o.second = "2-digit"; if (c === "full" || c === "long") o.timeZoneName = "short"; } }
  else { const d = o.weekday || o.year || o.month || o.day, c = o.hour || o.minute || o.second || o.fractionalSecondDigits; if (usual === 1 ? !d : usual === 2 ? !c : !d && !c) { if (usual & 1) o.year = o.month = o.day = "numeric"; if (usual & 2) { o.hour = "numeric"; o.minute = o.second = "2-digit"; } } }
  const there = o.timeZone === "UTC" || o.timeZone === "GMT", a = split(there ? t : local(t)), num = (n, k) => k === "2-digit" ? two(n % 100) : "" + n;
  let r = o.weekday ? o.weekday === "long" ? week[a[7]] : week[a[7]].slice(0, o.weekday === "narrow" ? 1 : 3) : ""; const m = o.month;
  const y = o.year && num(a[0] > 0 ? a[0] : 1 - a[0], o.year), d = o.day && num(a[2], o.day);
  if (m === "long" || m === "short" || m === "narrow") { if (r) r += ", "; r += m === "long" ? months[a[1]] : months[a[1]].slice(0, m === "short" ? 3 : 1); if (d) r += " " + d; if (y) r += (d ? ", " : " ") + y; if (o.hour && m === "long") at = " at "; }
  else { const list = []; if (m) list.push(num(a[1] + 1, m)); if (d) list.push(d); if (y) list.push(y); if (list.length) r = r ? m ? r + ", " + list.join("/") : list.join("/") + " " + r : list.join("/"); else if (r) at = " "; }
  if (o.hour || o.minute || o.second) { const half = o.hour12 !== undefined ? o.hour12 : !(o.hourCycle === "h23" || o.hourCycle === "h24"), h = half ? a[3] % 12 || 12 : a[3], list = [];
    if (o.hour) list.push(o.hour === "2-digit" || !half ? two(h) : "" + h); if (o.minute) list.push(o.hour || o.second ? two(a[4]) : "" + a[4]); if (o.second) list.push(o.minute ? two(a[5]) : "" + a[5]);
    r += (r ? at : "") + list.join(":"); if (o.fractionalSecondDigits) r += "." + three(a[6]).slice(0, o.fractionalSecondDigits); if (o.hour && half) r += a[3] < 12 ? " AM" : " PM"; }
  if (o.timeZoneName) { const z = there ? 0 : zone(t), q = Math.abs(z); r += (o.hour ? " " : ", ") + (z ? "GMT" + (z < 0 ? "-" : "+") + floor(q / 60) + (q % 60 ? ":" + two(q % 60) : "") : "UTC"); }
  return r; };
$.setDate(Date);
})
}TEXT
: P-SETDATE 0 ARG S" Date" A>S ATOM GLOBAL @ SET-NEW UNDEF ;   1 M: setDate
: LOAD-DATE ( -- ) DATE-HELP HELPER DATES OURS ;
' LOAD-DATE GLOBAL LAZY: Date ;
