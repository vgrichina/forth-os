#!/usr/bin/env node
// web/change.fth on three machines: random changes of a page's tree, against a model here; after each few of them the page is
// written out as HTML and compared with the model's, and laid out; the boxes have to be those that this HTML has when it is parsed
// and laid out anew. Every other time it is laid out beside the old page, which is painted in each PAUSE; and sometimes that is stopped.
//   change.js [js|arm|x86 ..]     ROUNDS=n SEED=n
const fs = require('fs'), { run, DIR } = require('./paint.js'); process.chdir(__dirname + '/..');
const ROUNDS = +process.env.ROUNDS || 60, SEED = +process.env.SEED || 1, hex = n => (n < 0 ? '-' : '') + Math.abs(n).toString(16).toUpperCase();
let seed = SEED; const dice = n => { seed = (Math.imul(seed, 1103515245) + 12345) & 0x7FFFFFFF; return (seed >> 12) % n; }, pick = a => a[dice(a.length)];
// --- the model ---
let nodes = []; const mk = (tag, text) => { const n = { tag, text, at: new Map(), kids: [], up: null, i: nodes.length }; nodes.push(n); return n; };
const esc = (s, q) => s.replace(/&/g, '&amp;').replace(/\u00a0/g, '&nbsp;').replace(q ? /"/g : /[<>]/g, c => ({ '"': '&quot;', '<': '&lt;', '>': '&gt;' })[c]), escA = s => esc(s, 1).replace(/</g, '&lt;').replace(/>/g, '&gt;');
const html = n => n.tag === '#text' ? n.up?.tag === 'style' ? n.text : esc(n.text) : n.tag === '#comment' ? `<!--${n.text}-->` : n.tag === '#doc' ? inner(n) : `<${n.tag}${[...n.at].map(([k, v]) => ` ${k}="${escA(v)}"`).join('')}>${inner(n)}</${n.tag}>`;
const inner = n => n.kids.map(html).join(''), put = (n, up, before) => { cut(n); up.kids.splice(before ? up.kids.indexOf(before) : up.kids.length, 0, n); n.up = up; }, cut = n => { if (n.up) { n.up.kids.splice(n.up.kids.indexOf(n), 1); n.up = null; } };
const within = (n, a) => { for (; n; n = n.up) if (n === a) return true; return false; }, all = (n, f) => { f(n); n.kids.forEach(k => all(k, f)); };
const CSS = ['.a{color:red;margin:4px}.b{padding:3px;background:#eef}#x{border:2px solid}ul>li:first-child{font-weight:bold}.a+.b{margin-left:20px}.c::before{content:"* "}.d{display:none}.e{position:relative;left:5px}div:nth-child(2n){width:70%}b:last-of-type{color:green}div:nth-last-of-type(2n+1){margin-top:7px}span:only-of-type{font-size:19px}[title]{letter-spacing:0;font-size:20px}',
  '.b{color:blue;display:inline-block}.a .c{padding:9px}li{margin:2px}.a::after{content:attr(title)}div:last-child{border:1px solid red}'];
const WORDS = ['one', 'two words', ' ', 'and a longer text of some more words here ', 'x & y', '1 < 2', 'caf\u00e9', 'a\u00a0b', ' end', 'three '], CLASS = ['a', 'b', 'c', 'd', 'e', 'a b', 'b c', 'zz', 'zz y', ''];
const TAGS = ['div', 'div', 'span', 'b', 'i', 'ul', 'em'];
const mayGo = (up, tag) => up.tag !== '#doc' && up.tag !== 'html' && up.tag !== 'head' && up.tag !== 'style' && (tag === 'li' ? up.tag === 'ul' : true) && !(tag === 'ul' && up.tag === 'ul');
const some = (up, deep) => { for (let n = 1 + dice(4); n--;) { let c; if (dice(3) === 0) c = mk('#text', pick(WORDS)); else c = mk(up.tag === 'ul' ? 'li' : pick(TAGS)); if (c.tag === '#text' && up.kids.at(-1)?.tag === '#text' || c.tag === 'ul' && up.tag === 'ul') { nodes.pop(); continue; } put(c, up); if (c.tag !== '#text') { if (dice(3) === 0) c.at.set('class', pick(CLASS)); if (deep) some(c, deep - 1); } } };
const kidsIn = (n, l = []) => { l.push(n); n.kids.forEach(k => kidsIn(k, l)); return l; };
// --- selectors, for D-FIND ---
const ARG = (s, p) => s.slice(s.indexOf(p) + p.length).match(/^\((\d*)n?\+?(\d*)\)/), nth = (n, els, v, arg) => { const kin = /type/.test(v) ? els.filter(k => k.tag === n.tag) : els, i = kin.indexOf(n) + 1, j = kin.length + 1 - i;
  if (!arg) return (/last/.test(v) || i === 1) && (/first/.test(v) || j === 1); const at = (/last/.test(v) ? j : i) - +arg[2]; return at >= 0 && at % +arg[1] === 0; }; // (an+b), a not 0
const fitsOne = (n, s) => { const m = s.match(/^([a-z]*)(.*)$/); if (m[1] && n.tag !== m[1]) return false; for (const p of m[2].match(/\.\w+|#\w+|\[\w+\]|:[a-z-]+/g) || []) { const v = p.slice(1), els = n.up ? n.up.kids.filter(k => k.tag[0] !== '#') : [n];
  if (p[0] === '.' ? !(n.at.get('class') || '').split(' ').includes(v) : p[0] === '#' ? n.at.get('id') !== v : p[0] === '[' ? !n.at.has(v.slice(0, -1)) : v === 'first-child' ? els[0] !== n : v === 'last-child' ? els.at(-1) !== n : !nth(n, els, v, p[0] === ':' && ARG(m[2], p))) return false; } return true; };
const before = n => { const l = n.up ? n.up.kids.filter(k => k.tag[0] !== '#') : []; return l[l.indexOf(n) - 1]; };
const fits = (n, s) => s.split(',').some(one => { const p = one.trim().split(/([ >+]+)(?![^(]*\))/).map(x => x.trim() || ' '); const go = (n, i) => { if (!n || n.tag[0] === '#' || !fitsOne(n, p[i])) return false; if (!i) return true; const j = p[i - 1]; if (j === '>') return go(n.up, i - 2); if (j === '+') return go(before(n), i - 2); for (let u = n.up; u; u = u.up) if (go(u, i - 2)) return true; return false; }; return go(n, p.length - 1); });
const SELECTORS = ['.a', 'div', 'div .b', 'ul>li', '#x', 'li:first-child', 'span+b, .c', 'div>div.a', '[title]', 'div:last-child i', 'body *'.replace('*', 'span'), 'b, i, em', 'b:first-of-type', 'li:last-of-type b', 'div:only-of-type', 'span:nth-of-type(2n+1)', 'ul>li:nth-last-child(2n+0)', 'i:nth-last-of-type(3n+2)'];

function story() { // -> what Forth has to do, and what comes out
  nodes = []; seed = SEED; const doc = mk('#doc'), h = mk('html'), head = mk('head'), style = mk('style'), css = mk('#text', CSS[0]), body = mk('body');
  put(h, doc); put(head, h); put(style, head); put(css, style); put(body, h); for (let i = 0; i < 6; i++) some(body, 3);
  const first = html(doc), out = [], want = []; const say = s => out.push(s), str = s => `S" ${s}"`, H = n => n ? `${hex(n.i)} H` : '0';
  kidsIn(doc).forEach((n, k) => say(`${hex(k + 1)} ${hex(n.i)} H!`)); say('KNOWN'); const live = () => nodes.filter(n => !n.dead);
  const ask = (s, v) => { say(`${s} ${hex(want.length)} ?`); want.push(v); }; let steps = 0;
  const copy = (n, deep) => { const c = mk(n.tag, n.text); c.at = new Map(n.at); if (deep) n.kids.forEach(k => put(copy(k, deep), c)); return c; };
  const forget = n => all(n, k => { k.dead = true; });
  for (let r = 0; r < ROUNDS; r++) {
    for (let k = 1 + dice(6); k--;) { steps++; const l = live(), els = l.filter(n => /^[a-z]/.test(n.tag) && !['html', 'head', 'style'].includes(n.tag)), n = pick(els), t = pick(l.filter(n => n.tag === '#text' && n !== css).concat(css));
      switch (dice(17)) {
        case 0: case 1: { const tag = pick(TAGS), e = mk(tag); say(`${str(dice(4) ? tag : tag.toUpperCase())} 0 D-NEW ${hex(e.i)} H!`); break; }
        case 2: { const e = mk('#text', pick(WORDS)); say(`${str(e.text)} D-TEXT ${hex(e.i)} H!`); break; }
        case 3: case 4: case 5: case 6: { const e = pick(l.filter(x => !['#doc', 'html', 'head', 'body', 'style'].includes(x.tag) && x !== css)); if (!e || !mayGo(n, e.tag)) break; const b = n.kids.length && dice(3) ? pick(n.kids) : null;
          if (within(n, e)) { ask(`${H(e)} ${H(n)} ${H(b)} D-PUT`, 0); break; } ask(`${H(e)} ${H(n)} ${H(b)} D-PUT 1 AND`, 1); if (b !== e) put(e, n, b); break; }
        case 7: { if (n === body || kidsIn(n).length > 25) break; say(`${H(n)} D-OUT`); cut(n); break; }
        case 8: { if (t === css && dice(4)) break; const s = t === css ? pick(CSS).replace(/"/g, "'") : pick(WORDS); ask(`${str(s)} ${H(t)} D-TEXT! 1 AND`, 1); t.text = s; break; }
        case 9: case 10: { const k = pick(['class', 'class', 'title', 'data-q', 'id', 'style']), v = k === 'class' ? pick(CLASS) : k === 'id' ? pick(['x', 'y']) : k === 'style' ? pick(['color:green', 'width: 90px; padding: 2px', '']) : pick(['t&t', 'q <r>', 'z']); ask(`${str(v)} ${H(n)} ${str(k)} D-ATTR! 1 AND`, 1); n.at.set(k, v); break; }
        case 11: { const k = pick(['class', 'title', 'id', 'style']); say(`${H(n)} ${str(k)} D-ATTR-`); n.at.delete(k); break; }
        case 12: { const box = mk(n.tag); some(box, 2); const s = inner(box); if (/"/.test(s) || n.tag === 'ul' && /<ul>/.test(s) || n === body && r % 7 || kidsIn(n).length > 40) { nodes.length = box.i; break; } ask(`${str(s)} ${H(n)} D-HTML! 1 AND`, 1); [...n.kids].forEach(k => { cut(k); forget(k); });
          say(`${H(n)} KNOW-IN`); const into = [...box.kids]; into.forEach(k => put(k, n)); box.dead = true; kidsIn(n).slice(1).forEach((k, i) => say(`${hex(i)} KIN ${hex(k.i)} H!`)); break; }
        case 13: { if (n === body || kidsIn(n).length > 20) break; const deep = dice(3) > 0, c = copy(n, deep); say(`${H(n)} ${deep ? 1 : 0} D-COPY KNOW-IN 0 KIN DROP`); say(`TOP-KIN ${hex(c.i)} H!`); kidsIn(c).slice(1).forEach((k, i) => say(`${hex(i)} KIN ${hex(k.i)} H!`)); break; }
        case 14: { const v = pick(['3px', '7px', '']); ask(`${str(v)} ${H(n)} ${str('margin-top')} D-STYLE! 1 AND`, 1); const d = (n.at.get('style') || '').split(';').map(x => x.trim()).filter(Boolean).map(x => x.split(/:\s*/)), had = d.find(x => x[0] === 'margin-top'); if (had) had[1] = v; else d.push(['margin-top', v]); n.at.set('style', d.filter(x => x[1]).map(x => `${x[0]}: ${x[1]};`).join(' ')); break; }
        case 15: { const e = pick(l.filter(x => !x.up && x !== doc)); if (!e || dice(2)) break; say(`${H(e)} D-FREE`); forget(e); break; }
        case 16: { const s = pick(SELECTORS), from = dice(3) ? body : n, hits = kidsIn(from).slice(1).filter(x => fits(x, s)); ask(`${str(s)} ${H(from)} FIND-SUM`, hits.reduce((a, x) => (Math.imul(a, 31) + x.i + 1) | 0, 0)); ask(`${H(n)} D-FITS? 1 AND`, fits(n, s) ? 1 : 0); break; } } }
    if (dice(5) === 0) say(`${hex(dice(0x7fffffff))} D-BAD`);
    say(r % 2 ? `${hex(dice(4) ? 0 : 1 + dice(20))} BESIDE-IT` : 'D-UPDATE'); say(`." HTML " 1 0 ' TYPE D-AS-HTML CR SHOWN`); want.push(html(doc));
  }
  return { first, out, want, steps };
}
const TEST = `VARIABLE HS 4000 ALLOT  VARIABLE KS 4000 ALLOT  VARIABLE #K  VARIABLE TOPK
: H ( i -- node ) 4 * HS + @ ;  : H! ( node i -- ) 4 * HS + ! ;  : KIN ( i -- node ) 1+ 4 * KS + @ ;  : TOP-KIN KS @ ;
: ALL-IN ( node -- ) DUP KS #K @ 4 * + !  1 #K +!  D-FIRST BEGIN DUP WHILE DUP RECURSE D-NEXT REPEAT DROP ;
: KNOW-IN ( node -- ) 0 #K ! ALL-IN ;  : KNOWN 1 KNOW-IN 1000 FOR R@ 1- H DUP IF 1- 4 * KS + @ THEN R@ 1- H! NEXT ;   HS 4000 ERASE
: ? ( n i -- ) ." = " . . CR ;
VARIABLE CV  VARIABLE SUM#2  : FIND-SUM ( a u node -- n ) >R D-SELECT 0= IF R> DROP -1 EXIT THEN 0 0 BEGIN R@ SWAP D-FIND DUP WHILE DUP 0 BEGIN 2DUP H = 0= WHILE 1+ DUP 1000 > IF ." LOST " EXIT THEN REPEAT NIP 1+ ROT 1F * + SWAP REPEAT R> 2DROP ;
: SHOWN ." BOXES " PAGE-H . CR .BOXES ." LINES" CR .LINES ." END" CR ;
: LSUM ( -- n ) 0 0 2000 PAINT-LIST FOR 6 FOR DUP @ ROT 1F * + SWAP 4 + NEXT 8 + NEXT DROP ;
VARIABLE TURNS VARIABLE STOPS VARIABLE OLD  VARIABLE AMISS 0 AMISS !
: TURN 1 TURNS +!  TWIN @ 2 = IF TRADE LSUM OLD @ = 0= IF 1 AMISS +! THEN TRADE THEN  TURNS @ STOPS @ = IF 9 THROW THEN ;
: ONCE ( -- n ) 1 OPENING? !  0 TWIN !  0 TURNS !  ['] TURN 'PAUSE !  ['] D-UPDATE CATCH  0 'PAUSE !  0 OPENING? ! ;
: BESIDE-IT ( stop -- ) STOPS !  LSUM OLD !  ONCE DUP 0= 0= OVER 9 = 0= AND IF ." THROWN " DUP . CR THEN  IF LSUM OLD @ = 0= IF ." NOT AS IT WAS" CR THEN 0 STOPS ! ONCE DROP THEN ;
: D-BAD ( n -- ) DUP D-KIND DROP DUP D-UP DROP DUP D-FREE DUP D-OUT DUP D-TEXT@ 2DROP DUP S" div" ROT D-TEXT! DROP DUP DUP 0 D-PUT DROP DUP 1 0 D-PUT DROP DUP D-NAME 2DROP DUP 0 D-FIND DROP DUP D-FITS? DROP
  DUP S" x" ROT S" y" D-ATTR! DROP DUP D-BOX 2DROP 2DROP DROP DUP S" color" D-SEEN IF 2DROP THEN DUP D-EMPTY DUP 1 D-COPY DROP DUP 1 ['] TYPE D-AS-HTML S" x" ROT D-HTML! DROP ;
`;
const FILES = () => [DIR + '/nodisk.fth', DIR + '/zip.fth', ...'url html text letters css rules classes layout grid places get change'.split(' ').map(f => `web/${f}.fth`)];
const pack = l => { const b = l.map(s => Buffer.from(s)); return Buffer.concat(b.flatMap(x => [Buffer.from(new Uint32Array([x.length]).buffer), x, Buffer.alloc(-x.length & 3)])); };
// the boxes without the numbers of the nodes; neighbours in a line as one
const look = s => { const [b, l] = s.split('LINES\n'), boxes = b.split('\n').slice(1).map(x => x.trim().replace(/^[\dA-F]+ /, '')).filter(x => x && !x.startsWith('#text')); const lines = [];
  for (const x of l.split('\n')) { const m = x.match(/^(-?\d+) (-?\d+) (-?\d+) (\d+) (\d+) (.*)$/); if (!m) continue; const p = lines.at(-1), v = [+m[1], +m[2], +m[3], +m[5], m[6]]; if (p && p[0] === v[0] && p[1] + p[2] === v[1] && p[3] === v[3]) { p[2] += v[2]; p[4] += v[4]; } else lines.push(v); }
  return [b.split('\n')[0], ...boxes, ...lines.map(x => x.join(' '))].join('\n'); };
const FIXED = `<!DOCTYPE html><title>T</title><style>#w{width:200px;height:50px;padding:5px;opacity:.5;color:#123456}.g{display:grid}</style><p id=w class="Q r">Hello <b>you</b> &amp; me<p id=v style="position:absolute;left:30px;top:200px;width:80px;height:40px;background:rgba(255,0,0,.5)">x<template><i id=in>t</i></template><svg><title>q</title></svg><div style="display:none"><u id=no>n</u></div><ul class=g><li>1<li>2</ul>`;
const ASKS = [ // [Forth, what it prints]
  [`S" w" D-BY-ID DUP D-HANDLERS? . DUP D-HANDLERS? . S" x()" S" w" D-BY-ID S" onClick" D-ATTR! . DUP D-HANDLERS? . DUP D-HANDLERS? . DUP S" onclick" D-ATTR- D-HANDLERS? .`, '0 0 -1 -1 -1 0'],
  [`S" p[id=w][class]" D-SELECT . D-DOC 0 D-FIND S" w" D-BY-ID = . S" v" D-BY-ID D-FITS? .`, '-1 -1 0'],
  [`S" p[id]" D-SELECT . D-BODY DUP 0 D-FIND D-FIND S" v" D-BY-ID = . S" w" D-BY-ID D-FITS? .`, '-1 -1 -1'],
  [`S" p[id=z], p#w" D-SELECT . D-DOC 0 D-FIND S" w" D-BY-ID = . S" p[id=w] b" D-SELECT . D-DOC 0 D-FIND D-NAME TYPE`, '-1 -1 -1 b'],
  [`S" w" D-BY-ID D-NAME TYPE`, 'p'], [`S" w" D-BY-ID S" width" D-SEEN . TYPE`, '-1 200px'], [`S" w" D-BY-ID S" height" D-SEEN . TYPE`, '-1 50px'], [`S" w" D-BY-ID S" color" D-SEEN . TYPE`, '-1 rgb(18, 52, 86)'],
  [`S" v" D-BY-ID S" background-color" D-SEEN . TYPE`, /^-1 rgba\(255, 0, 0, 0\.\d+\)$/], [`S" w" D-BY-ID S" font-size" D-SEEN . TYPE`, '-1 16px'], [`S" v" D-BY-ID S" position" D-SEEN . TYPE`, '-1 absolute'], [`S" no" D-BY-ID S" color" D-SEEN .`, '0'],
  [`S" v" D-BY-ID D-BOX . 40 / . 40 / . 40 / . 40 / .`, '-1 28 50 D8 1E'], [`DECIMAL 35 226 HEX D-AT S" v" D-BY-ID = .`, '-1'], [`DECIMAL 105 226 HEX ZOOM @ * SWAP ZOOM @ * SWAP D-AT D-NAME TYPE`, /^\w+$/], [`S" in" D-BY-ID .`, '0'],
  [`S" ul.g" D-SELECT . 1 0 D-FIND S" display" D-SEEN . TYPE`, '-1 -1 grid'], [`S" i" D-SELECT . 1 0 D-FIND .`, '-1 0'], [`S" template" D-SELECT DROP 1 0 D-FIND S" i" D-SELECT DROP 0 D-FIND D-NAME TYPE`, 'i'],
  [`S" w" D-BY-ID ' TYPE D-TEXTS`, 'Hello you & me'], [`S" w" D-BY-ID S" CLASS" D-ATTR@ . TYPE`, '-1 Q r'], [`S" w" D-BY-ID 1 D-ATTR# . TYPE SPACE TYPE`, '-1 Q r class'], [`S" svg" D-SELECT DROP 1 0 D-FIND DUP D-SPACE . 1 ' TYPE D-AS-HTML`, '8 <svg><title>q</title></svg>'],
  [`S" a[" D-SELECT .`, '0'], [`S" x y" 0 D-NEW .`, '0'], [`1 D-DOC 0 D-PUT .`, '0'], [`S" template" 0 D-NEW DUP S" <td>1<td>2" ROT D-HTML! . DUP 0 ' TYPE D-AS-HTML`, '-1 <td>1</td><td>2</td>'],
  [`S" tr" 0 D-NEW DUP S" <td>1<td>2" ROT D-HTML! . 0 ' TYPE D-AS-HTML`, '-1 <td>1</td><td>2</td>'], [`S" textarea" 0 D-NEW DUP S" <b>1&amp;" ROT D-HTML! . 0 ' TYPE D-AS-HTML`, '-1 &lt;b&gt;1&amp;'],
  [`S" p" 0 D-NEW DUP S" a<!--b-->c</p><i>d" ROT D-HTML! . 0 ' TYPE D-AS-HTML`, /^-1 a<!--b-->c.*<i>d<\/i>$/], [`S" w" D-BY-ID 77 OVER D-OWN ! D-OWN @ .`, '77'], [`D-BODY D-NAME TYPE D-HEAD D-NAME TYPE D-ROOT D-KIND . D-DOC D-FIRST D-KIND .`, 'bodyhead1 A'],
  [`TARGET @ S" v" D-BY-ID ROT DROP S" id" D-ATTR- S" v" D-BY-ID .`, '0'], [`D-CHANGED? . D-UPDATE D-CHANGED? .`, '-1 0'], [`S" input" 0 D-NEW DUP D-BODY 0 D-PUT . DUP S" a&b" ROT D-VALUE! DUP D-VALUE@ . TYPE SPACE DUP 0 D-ATTR# . DUP 1 ' TYPE D-AS-HTML DUP D-FOCUS! S" :focus" D-SELECT . DUP D-FITS? . 0 D-FOCUS! DUP D-FITS? . 1 OVER D-CHECK! S" :checked" D-SELECT . D-FITS? .`, '-1 -1 a&b 0 <input>-1 -1 0 -1 -1'],
  [`S" canvas" 0 D-NEW DUP D-BODY 0 D-PUT . DUP S" <b>no</b>" ROT D-HTML! . CV ! D-UPDATE CV @ D-BOX . 40 / . 40 / . 2DROP S" 50" CV @ S" width" D-ATTR! . D-UPDATE CV @ D-BOX . 40 / . 40 / . 2DROP`, '-1 -1 -1 96 12C -1 -1 96 32'],
  [`S" div" 0 D-NEW DUP CV ! D-BODY 0 D-PUT . S" width:300px;padding:0 10px;border:2px solid;line-height:1.5;margin:-3px auto 7px" CV @ S" style" D-ATTR! . S" p" 0 D-NEW DUP CV @ 0 D-PUT . CV ! S" 25%" CV @ S" margin-left" D-STYLE! . S" 10%" CV @ S" padding-top" D-STYLE! . S" -4" CV @ S" z-index" D-STYLE! . S" left" CV @ S" float" D-STYLE! . S" capitalize" CV @ S" text-transform" D-STYLE! . CV @ S" style" D-ATTR@ . TYPE`, '-1 -1 -1 -1 -1 -1 -1 -1 -1 margin-left: 25%; padding-top: 10%; z-index: -4; float: left; text-transform: capitalize;'],
  [`: SEE CV @ ROT ROT D-SEEN IF TYPE ELSE ." ?" THEN SPACE ; S" margin-left" SEE S" padding-top" SEE S" z-index" SEE S" float" SEE S" text-transform" SEE S" line-height" SEE S" border-top-width" SEE S" margin-color" SEE CV @ D-UP CV ! S" margin-top" SEE S" margin-bottom" SEE S" padding-right" SEE S" border-left-width" SEE S" line-height" SEE S" z-index" SEE S" float" SEE`, '75px 30px -4 left capitalize 24px 0px ? -3px 7px 10px 2px 24px auto none'],
  [`S" " CV @ S" border" D-STYLE! DROP CV @ S" style" D-ATTR@ . TYPE`, /^-1 width: 300px; padding: 0 10px; line-height: 1\.5; margin: -3px auto 7px;$/],
  [`S" div" 0 D-NEW DUP CV ! D-BODY 0 D-PUT . S" none" CV @ S" display" D-STYLE! . D-UPDATE S" first" D-TEXT CV @ 0 D-PUT . D-CHANGED? . D-UPDATE`, '-1 -1 -1 -1'],
  [`S" second" D-TEXT CV @ 0 D-PUT . D-CHANGED? . CV @ ' TYPE D-TEXTS`, '-1 0 firstsecond'],
  [`S" block" CV @ S" display" D-STYLE! . D-UPDATE CV @ D-BOX . 2DROP 2DROP CV @ ' TYPE D-TEXTS`, '-1 -1 firstsecond'],
  [`S" third" D-TEXT CV @ 0 D-PUT . D-CHANGED? .`, '-1 -1'],
  // A cached miss must survive text edits and never hide a newly inserted id.
  [`S" div" 0 D-NEW CV ! S" late" CV @ S" id" D-ATTR! . S" late" D-BY-ID . S" late" D-BY-ID .`, '-1 0 0'],
  [`CV @ D-BODY 0 D-PUT . S" late" D-BY-ID CV @ = . S" next" D-BY-ID . S" next" CV @ S" ID" D-ATTR! . S" next" D-BY-ID CV @ = .`, '-1 -1 0 -1 -1'],
  [`S" nested" D-BY-ID . S" <b id=nested>x</b>" CV @ D-HTML! . S" nested" D-BY-ID D-NAME TYPE`, '0 -1 b'],
  // NAME-HASH skips backslashes. A miss on the first spelling must not hide the other.
  [`S" nes\\ted" D-BY-ID . S" nested" D-BY-ID D-NAME TYPE`, '0 b'],
  [`CV @ D-OUT S" nested" D-BY-ID . CV @ D-BODY 0 D-PUT . S" nested" D-BY-ID D-NAME TYPE`, '0 -1 b'],
  [`D-OFF 1 D-KIND . D-ON? .`, '0 0'],
];
async function one(cpu) {
  let bad = 0; const say = (ok, ...w) => { if (!ok) bad++; console.log(ok ? 'ok  ' : 'FAIL', cpu, ...w); }, t0 = Date.now(), s = story();
  const START = `VARIABLE AT DATA AT !  : PAGE AT @ 4 + AT @ @ DUP 7 + -4 AND AT +! ;
: IN-WEB ( a u -- a u ) WEB-AT SWAP 2DUP + 3 + -4 AND WEB> ! >R SWAP OVER R@ MOVE R> ;`, time = cpu === 'x86' ? 600000 : 240000;
  const o0 = await run(cpu, 'change0', FILES(), `${START}\n${TEST}\nPAGE IN-WEB PARSE 168 LAYOUT D-ON ." ON " . CR\n${ASKS.map(([f], i) => `CR ." Q${i} " ${f} ." ;" CR`).join('\n')}\n." DONE" CR BYE`, pack([FIXED]), time);
  if (!/DONE/.test(o0)) say(false, 'the questions stopped', o0.slice(-500)); else ASKS.forEach(([f, w], i) => { const g = o0.match(new RegExp(`\\nQ${i} ([^]*?) *;\\n`))?.[1]; if (!(w instanceof RegExp ? w.test(g) : g === w)) say(false, f, '->', JSON.stringify(g), 'not', String(w)); });
  if (!bad) say(true, ASKS.length, 'questions about a page');
  const o1 = await run(cpu, 'change1', FILES(), `${START}\n${TEST}\nPAGE IN-WEB PARSE 168 LAYOUT D-ON ." ON " . CR\n${s.out.join('\n')}\nCR ." AMISS " AMISS @ . ." NODES " D# @ . ." DONE" CR BYE`, pack([s.first]), time);
  if (!/DONE/.test(o1)) return say(false, 'the changes stopped', o1.slice(-700)), bad;
  const shows = [...o1.matchAll(/HTML ([^\n]*)\nBOXES ([^]*?)END\n/g)], asked = new Map([...o1.matchAll(/= ([-\dA-F]+) ([-\dA-F]+) \n/g)].map(m => [parseInt(m[1], 16), parseInt(m[2], 16) | 0])); let html = 0, asks = 0;
  const want = s.want.filter(x => typeof x === 'string'), utf = x => { do x = Buffer.from(x, 'latin1').toString(); while (cpu === 'js' && /[\u00c2\u00c3]/.test(x)); return x; }; if (/THROWN|NOT AS IT WAS|LOST/.test(o1)) say(false, o1.match(/.*(THROWN|NOT AS IT WAS|LOST).*/)[0]);
  s.want.forEach((w, i) => { if (typeof w === 'number') { asks++; if (asked.get(i) !== w && bad < 5) say(false, s.out.find(x => x.endsWith(` ${hex(i)} ?`)), 'gives', asked.get(i), 'not', w); } });
  want.forEach((w, i) => { const g = utf(shows[i]?.[1] || ''); if (g !== w && !html++) { let k = 0; while (g[k] === w[k]) k++; say(false, 'round', i, 'HTML differs at', k, '\n  is  ', g.slice(Math.max(0, k - 60), k + 80), '\n  want', w.slice(Math.max(0, k - 60), k + 80)); } });
  if (!html) say(true, s.steps, 'changes,', asks, 'answers,', want.length, 'times the HTML is right');
  say(/AMISS 0 /.test(o1), 'the old page can be painted meanwhile', o1.match(/AMISS (\S+)/)?.[1]);
  const o2 = await run(cpu, 'change2', FILES(), `${START}\n${TEST}\n: EACH ${hex(want.length)} FOR PAGE PARSE 168 LAYOUT SHOWN NEXT ; EACH ." DONE" CR BYE`, pack(want), time);
  const fresh = [...o2.matchAll(/BOXES ([^]*?)END\n/g)].map(m => look(m[1])); let wrong = 0; if (!/DONE/.test(o2)) say(false, 'the pages stopped', o2.slice(-400));
  fresh.forEach((f, i) => { const g = look(shows[i][2]); if (f !== g && !wrong++) { const a = f.split('\n'), b = g.split('\n'), k = a.findIndex((x, j) => x !== b[j]); say(false, 'round', i, 'other boxes, line', k, '\n  want', a.slice(k - 1, k + 3).join(' | '), '\n  is  ', b.slice(k - 1, k + 3).join(' | ')); fs.writeFileSync(`${DIR}/change-${cpu}.html`, want[i]); } });
  say(!wrong && fresh.length === want.length, fresh.length, 'times the same boxes as if it was made anew', wrong, `${((Date.now() - t0) / 1000).toFixed(1)} s`); return bad;
}
if (process.env.STORY) { console.log(story().out.join('\n')); process.exit(); }
(async () => {
  fs.mkdirSync(DIR, { recursive: true }); fs.writeFileSync(DIR + '/zip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n');
  fs.writeFileSync(DIR + '/nodisk.fth', 'HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n2D00000 DP !\n');
  let bad = 0; for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm', 'x86']) bad += await one(cpu) || 0; console.log(bad ? 'failed' : 'all passed'); process.exit(bad ? 1 : 0);
})();
