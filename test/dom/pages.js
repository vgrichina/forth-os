// pages of our own: name, html, files, and what a finger and the keys do after load
const p = (name, html, more = {}) => ({ name, html: '<!DOCTYPE html><html><head><title>T</title><meta name=viewport content="width=device-width"></head><body>' + html + '</body></html>', ...more });
const js = s => `<script>${s}</script>`;
// --- forms: what is sent, and how a field behaves ---
const ECHO = `const t = document.getElementById("e").value.replace(/\\r\\n?/g, "\\n"), k = t.indexOf("\\n\\n"), head = t.slice(0, k).split("\\n"), body = t.slice(k + 2), type = (head.find(l => /^content-type:/i.test(l)) || "").replace(/^[^:]*:\\s*/, ""), b = (type.match(/boundary=(.*)/) || [])[1];
document.getElementById("e").remove(); console.log("echo", head[0].replace(/ HTTP\\/1\\.1$/, ""), location.hash, type.replace(/boundary=.*/, "boundary=B"), JSON.stringify(b ? body.split(b).join("B") : body));`;
const sent = (name, form, s, more = {}) => p(name, form + js(`const L = console.log, f = document.forms[0]; f.addEventListener("submit", e => L("submit", e.submitter && (e.submitter.id || e.submitter.name), e instanceof SubmitEvent, e.cancelable, e.bubbles, e.defaultPrevented));
let fd = 0; f.addEventListener("formdata", e => { if (!fd++) L("formdata", e instanceof FormDataEvent, [...e.formData.keys()].join()); });   // Chrome fires it twice when there is no submitter
${s}`), { ms: 2500, files: { 'echo.js': ECHO }, ...more });
module.exports = [
p('atomics-integer-views', js(`
  const A = Atomics;
  for (const T of [Int8Array, Uint8Array, Int16Array, Uint16Array, Int32Array, Uint32Array]) {
    const a = new T(2), value = T.BYTES_PER_ELEMENT === 1 ? 2 : 258;
    if (A.store(a, 1.9, 258.9) !== 258 || A.load(a, 1) !== value) throw Error("integer conversion");
    if (A.load(a, NaN) !== 0 || A.store(a, -0.5, NaN) !== 0) throw Error("zero conversion");
  }
  const a = new Int32Array(new ArrayBuffer(16), 8, 2);
  let order = "";
  A.store(a, { valueOf() { order += "i"; return 0; } }, { valueOf() { order += "v"; return -4.9; } });
  if (order !== "iv" || A.load(a, 0) !== -4 || A.notify(a, 0) !== 0) throw Error("offset view");
  A.notify(a, { valueOf() { order += "i"; return 0; } }, { valueOf() { order += "c"; return 1; } });
  if (order !== "ivic") throw Error("notify conversion order");
  Object.setPrototypeOf(a, null);
  if (A.load(a, 0) !== -4) throw Error("typed array brand");
  const throws = (call, name) => { try { call(); } catch (e) { if (e.name === name) return; } throw Error(name); };
  let traps = 0;
  const proxy = new Proxy(new Int32Array(2), {
    get() { traps++; return 2; },
    getPrototypeOf() { traps++; return Int32Array.prototype; }
  });
  throws(() => A.load(proxy, 0), "TypeError");
  throws(() => A.store(proxy, { valueOf() { traps++; return 0; } }, 1), "TypeError");
  throws(() => A.notify(proxy, 0), "TypeError");
  if (traps) throw Error("atomic proxy traps");
  throws(() => A.load(new Float32Array(1), 0), "TypeError");
  throws(() => A.load(new Uint8ClampedArray(1), 0), "TypeError");
  throws(() => A.notify(new Uint32Array(1), 0), "TypeError");
  throws(() => A.load(a, 2), "RangeError");
  throws(() => A.load(a, Infinity), "RangeError");
  throws(() => A.store(a, -1, { valueOf() { throw Error("called"); } }), "RangeError");
  console.log("atomic integer views");
`), { want: ['atomic integer views'] }),
p('script-utf8', '<script src="latin.js"></script><script src="mixed.js"></script>' + js(`
  for (const text of ['éA'.repeat(350), 'aé€🍷'.repeat(150)]) {
    const node = document.createTextNode(text);
    console.log("roundtrip", node.data === text);
  }
`), {
  files: {
    'latin.js': '/*' + 'éA'.repeat(350) + '*/\nconsole.log("Latin", "é");',
    'mixed.js': '/*' + 'ASCII '.repeat(16000) + '*/\nconsole.log("ASCII", "é", "€", "🍷");',
  },
  want: ['Latin é', 'ASCII é € 🍷', 'roundtrip true', 'roundtrip true'],
}),
p('document-write-frozen-scripts', js(`
const sources = Object.freeze([
  "first.js", "second.js", "noop.js", "noop.js", "noop.js", "noop.js",
  "noop.js", "noop.js", "noop.js", "noop.js", "noop.js", "noop.js",
]);
console.log(sources.length, Object.keys(sources).length, Object.isFrozen(sources));
document.write(sources.map(src => '<script src="' + src + '"><' + '/script>').join(''));
`) + js('console.log("following", globalThis.written)'), {
  files: {
    'first.js': 'globalThis.written = 1; console.log("first");',
    'second.js': 'console.log("second", globalThis.written);',
    'noop.js': '',
  },
  want: ['12 12 true', 'first', 'second 1', 'following 1'],
}),
p('overflow-size', `<div id="outer" style="width:100px;height:30px;overflow:hidden;border:2px solid"><div style="position:relative;left:80px;width:100px;height:90px"></div></div>` + js(`
const el = document.getElementById('outer');
console.log(el.clientWidth, el.clientHeight, el.scrollWidth, el.scrollHeight);
el.firstElementChild.style.height = "130px";
console.log(el.scrollHeight);
el.style.maxHeight = "0px";
console.log(el.clientHeight, el.scrollHeight);
el.style.display = "none";
console.log(el.scrollWidth, el.scrollHeight);
`)),
p('encoding', js(`
const log = console.log, enc = new TextEncoder(), sample = "A\u20ac\ud83d\ude00B";
for (let n=0; n<=9; n++) {
  const dest = new Uint8Array(n), result = enc.encodeInto(sample,dest);
  log(n,result.read,result.written,[...dest].join());
}
log([...enc.encode(String.fromCharCode(55296))].join());
for (const [name, data] of [['utf8',[239,187,191,65,226,130,172,240,159,152,128,239,187,191]],['utf-16',[255,254,65,0,61,216,0,222]],['utf-16be',[254,255,0,65,216,61,222,0]],['latin1',[128,146,233]]]) {
  const d = new TextDecoder(name);
  const raw = new Uint8Array(data);
  let all = '';
  for(let i=0;i<raw.length;i++) all += d.decode(raw.subarray(i,i+1),{stream:true});
  log(d.encoding,all+d.decode() === d.decode(raw),[...d.decode(raw)].map(x=>x.codePointAt(0)).join());
}
const d = new TextDecoder('utf-8',{fatal:true});
try { d.decode(new Uint8Array([240,159]),{stream:true}); d.decode(); } catch(e) { log(e.name); }
log(d.decode(new Uint8Array([65])),new TextDecoder('utf-8',{ignoreBOM:true}).decode(new Uint8Array([239,187,191])).length);
for (const a of [[192,128],[237,160,128],[224,128,129],[244,144,128,128],[226,130,65]]) log([...new TextDecoder().decode(new Uint8Array(a))].map(x=>x.codePointAt(0)).join());
try { new TextDecoder('nonsense'); } catch(e) { log(e.name); }
`)),
p('tree', '<div id=a><p>one<b>two</b></p><!--c--></div><ul id=l></ul>' + js(`
const a = document.getElementById('a'), log = console.log; log(a.nodeName, a.childNodes.length, a.firstChild.textContent, a.lastChild.nodeType, a.lastChild.data);
const l = document.querySelector('#l'); for (let i = 0; i < 4; i++) { const li = document.createElement('li'); li.textContent = 'x' + i; l.appendChild(li); }
l.insertBefore(l.lastChild, l.firstChild); l.removeChild(l.children[1]); log(l.innerHTML, l.children.length, l.childElementCount);
const f = document.createDocumentFragment(); f.append('t', document.createElement('i'), 'u'); log(f.childNodes.length, f.nodeType, f.nodeName); l.prepend(f); log(f.childNodes.length, l.innerHTML);
try { a.appendChild(document.documentElement); } catch (e) { log(e.name, e instanceof DOMException, e.code); } try { a.insertBefore(l, document.body); } catch (e) { log(e.name, e.code); } try { a.removeChild(l); } catch (e) { log(e.name, e.message); } try { a.appendChild('x'); } catch (e) { log(e.name); }
const c = a.cloneNode(true); log(c === a, c.outerHTML === a.outerHTML, c.isConnected, a.isConnected, c.parentNode); const d = a.cloneNode(false); log(d.outerHTML);
log(a.contains(a.firstChild.lastChild), a.contains(l), a.contains(a), a.compareDocumentPosition(l), l.compareDocumentPosition(a), a.compareDocumentPosition(a.firstChild));
a.firstChild.firstChild.splitText(1); log(a.firstChild.childNodes.length); a.normalize(); log(a.firstChild.childNodes.length); a.replaceChild(document.createTextNode('new'), a.firstChild); log(a.innerHTML);
a.before('B'); a.after('A', document.createElement('hr')); a.replaceWith(d); d.remove(); log(document.body.innerHTML.slice(0, 40)); log(document.title, document.body === document.documentElement.lastChild, document.nodeType, document.doctype.name, document.readyState);
document.title = 'N'; log(document.head.innerHTML, Object.prototype.toString.call(l), l.constructor.name, l instanceof HTMLElement, l instanceof HTMLUListElement, l instanceof Node, String(document));`)),
p('html', '<div id=a class="x  y" title="q&quot;" data-foo-bar=1 style="color:red; margin-top: 2px"></div><template id=t><tr><td>1</td></tr></template><table><tbody id=b></tbody></table>' + js(`
const a = document.getElementById('a'), log = console.log; log(a.className, a.classList.length, a.classList.contains('y'), a.title, a.dataset.fooBar, 'fooBar' in a.dataset, a.style.color, a.style.marginTop, a.style.length);
a.classList.add('z', 'x'); log(a.className); log(a.classList.toggle('y'), a.classList.toggle('n'), a.classList.toggle('n', true), a.className, [...a.classList].join('|'), a.classList.replace('z', 'w'), a.className); try { a.classList.add('a b'); } catch (e) { log(e.name); } try { a.classList.add(''); } catch (e) { log(e.name); }
a.dataset.newOne = 5; delete a.dataset.fooBar; log(Object.keys(a.dataset).join(), a.getAttribute('data-new-one'), a.dataset.none); a.style.backgroundColor = 'blue'; a.style.color = ''; a.style.setProperty('--v', '7'); log(a.style.getPropertyValue('--v'), a.style.backgroundColor, a.style.color === '', a.getAttribute('style'));
a.setAttribute('ARIA-Label', 'l'); log(a.getAttributeNames().join(), a.hasAttribute('aria-label'), a.getAttribute('none'), a.toggleAttribute('hidden'), a.hidden, a.toggleAttribute('hidden'), a.attributes.length, a.attributes[0].name, a.attributes.id.value);
a.innerHTML = '<p class=k>1 &lt; 2 &amp; "3"<br>x</p><img alt="a&quot;b">tail'; log(a.innerHTML, a.childNodes.length, a.querySelector('.k').textContent, a.textContent); a.insertAdjacentHTML('beforebegin', '<i>1</i>'); a.insertAdjacentHTML('afterbegin', '<i>2</i>'); a.insertAdjacentHTML('beforeend', '<i>3</i>'); a.insertAdjacentHTML('afterend', '<i>4</i>'); log(a.outerHTML);
const t = document.getElementById('t'), n = t.content.cloneNode(true); n.querySelector('td').textContent = '<2>'; document.getElementById('b').appendChild(n); b.innerHTML += '<tr><td>3'; log(b.innerHTML, t.innerHTML, t.childNodes.length, t.content.nodeType); a.firstChild.outerHTML = '<u>U</u><s>S</s>'; log(a.innerHTML);
a.textContent = '<b>&'; log(a.innerHTML, a.childNodes.length); a.textContent = ''; log(a.childNodes.length); const img = document.createElement('img'); img.src = 'x/y.png'; log(img.getAttribute('src'), img.src.endsWith('/x/y.png'), img.outerHTML);
const x = new DOMParser().parseFromString('<p>hi</p>', 'text/html'); log(x.body.innerHTML, x.querySelector('p').textContent);`)),
p('find', '<div id=a class=k><p class="k m">1</p><p>2<span name=s data-x="a b">3</span></p></div><div><a href="/q">l</a><input type=checkbox checked><input disabled></div>' + js(`
const log = console.log, q = s => { try { return [...document.querySelectorAll(s)].map(n => n.localName + (n.id ? '#' + n.id : '')).join(); } catch (e) { return e.name; } };
for (const s of ['.k', '#a > p', 'div p + p span', '[data-x~=b]', '[data-x^="a"]', 'p:not(.k)', 'p:first-child, p:last-child', 'a[href]', ':checked', 'input:disabled', 'div ~ div', 'p:nth-child(2n)', '*|', '>>', 'p:nth-of-type(1)', 'body *:empty']) log(s, q(s));
const a = document.getElementById('a'); log(a.matches('div.k'), a.querySelector('p').closest('.k') === a.firstChild, a.firstChild.closest('body') === document.body, a.closest('table'), a.querySelector('#a'), document.querySelector('none'));
const ps = document.getElementsByTagName('p'), ks = document.getElementsByClassName('k'); log(ps.length, ks.length, ps[1] === a.lastChild, ps.item(9)); a.appendChild(document.createElement('p')).className = 'k'; log(ps.length, ks.length, document.querySelectorAll('p').length); let n = 0; for (const x of ps) n++; log(n);
while (ks.length) ks[0].className = ''; log(q('.k'), document.links.length, document.forms.length, document.getElementsByName('s').length);`)),
p('events', '<div id=a onclick="console.log(\'attr\', this.id, event.type)"><button id=b type=button><i id=i>x</i></button></div>' + js(`
const log = console.log, $ = s => document.getElementById(s), a = $('a'), b = $('b'), i = $('i'); let who = [];
for (const [n, o] of [['window', window], ['document', document], ['body', document.body], ['a', a], ['b', b], ['i', i]]) for (const c of [true, false]) o.addEventListener('click', e => who.push(n + (c ? '+' : '-') + e.eventPhase + (e.currentTarget === o) + e.target.id), c);
i.click(); log(who.join(' ')); who = []; const stop = e => e.stopPropagation(); b.addEventListener('click', stop, true); i.dispatchEvent(new Event('click', { bubbles: true })); log(who.join(' ')); who = []; b.removeEventListener('click', stop, true); b.removeEventListener('click', stop); i.dispatchEvent(new Event('click')); log(who.join(' '));
let n = 0; const f = () => n++; b.addEventListener('x', f); b.addEventListener('x', f); b.addEventListener('x', f, true); b.addEventListener('x', f, { once: true }); b.dispatchEvent(new Event('x')); b.dispatchEvent(new Event('x')); log(n); b.addEventListener('y', () => n = 100, { once: true }); b.dispatchEvent(new Event('y')); n = 0; b.dispatchEvent(new Event('y')); log(n);
b.addEventListener('z', e => { e.preventDefault(); log(e.defaultPrevented, e.cancelable, e.detail && e.detail.k, e.isTrusted); }); log(b.dispatchEvent(new CustomEvent('z', { cancelable: true, detail: { k: 3 } })), b.dispatchEvent(new CustomEvent('z')));
b.addEventListener('p', e => { e.preventDefault(); log('passive', e.defaultPrevented); }, { passive: true }); b.dispatchEvent(new Event('p', { cancelable: true })); b.addEventListener('h', { handleEvent(e) { log('object', this !== b, e.type); } }); b.dispatchEvent(new Event('h'));
b.addEventListener('m', e => { log(1); e.stopImmediatePropagation(); }); b.addEventListener('m', () => log(2)); b.dispatchEvent(new Event('m')); a.onclick = e => { log('prop'); return false; }; const ev = new MouseEvent('click', { bubbles: true, cancelable: true, clientX: 5 }); log(b.dispatchEvent(ev), ev.defaultPrevented, ev.clientX, ev.target === b, ev.currentTarget); a.onclick = null; log(a.onclick, b.onclick);
b.addEventListener('late', () => b.addEventListener('late', () => log('added while it ran'))); b.dispatchEvent(new Event('late')); const g = () => log('gone'); b.addEventListener('rm', () => { b.removeEventListener('rm', g); }); b.addEventListener('rm', g); b.dispatchEvent(new Event('rm'));
b.addEventListener('err', () => { throw new Error('in a listener'); }); b.addEventListener('err', () => log('the next one runs')); b.dispatchEvent(new Event('err')); const t = new EventTarget(); t.addEventListener('q', function (e) { log(this === t, e.target === t); }); t.dispatchEvent(new Event('q')); log(new Event('e') + '', ev.composedPath().length); a.addEventListener('w', e => { b.remove(); log('removed', e.eventPhase); }, true); document.addEventListener('w', () => log('still up here')); b.dispatchEvent(new Event('w', { bubbles: true }));
const ac = new AbortController(); a.addEventListener('s', () => log('signal'), { signal: ac.signal }); a.dispatchEvent(new Event('s')); ac.abort(); a.dispatchEvent(new Event('s')); log(ac.signal.aborted);`)),
p('event-lifecycle', js(`
const t = new EventTarget(), ac = new AbortController();
let calls = 0; const f = () => calls++;
t.addEventListener("x", f, { signal: ac.signal });
t.removeEventListener("x", f);
t.addEventListener("x", f);
ac.abort(); t.dispatchEvent(new Event("x")); console.log(calls);
const b = new AbortController(), s = b.signal;
s.addEventListener("abort", () => console.log("first"));
s.onabort = e => console.log("handler", e.target === s, e.currentTarget === s, e.isTrusted);
s.addEventListener("abort", () => console.log("last"));
b.abort(); b.abort();
const c = new AbortController();
t.addEventListener("y", f, { once: true, signal: c.signal });
t.dispatchEvent(new Event("y")); t.addEventListener("y", f);
c.abort(); t.dispatchEvent(new Event("y")); console.log(calls);
`), { want: ["1", "first", "handler true true true", "last", "3"] }),
p('animation-frame', js(`
let stamp, cancel, microCancel;
requestAnimationFrame(t => {
  stamp = t; console.log("first");
  cancelAnimationFrame(cancel);
  Promise.resolve().then(() => { console.log("microtask"); return Promise.resolve(); }).then(() => { console.log("chained"); cancelAnimationFrame(microCancel); });
  requestAnimationFrame(t => console.log("next", t >= stamp));
});
cancel = requestAnimationFrame(() => console.log("unexpected"));
microCancel = requestAnimationFrame(() => console.log("unexpected microtask"));
requestAnimationFrame(t => console.log("same", t === stamp));
`), { want: ["first", "microtask", "chained", "same true", "next true"] }),
p('async', js(`const log = console.log; (async () => { log('async 1'); await null; log('async 2'); try { await Promise.reject(new Error('no')); } catch (e) { log(e.message); } for await (const x of [1, fetch('none.json').then(r => r.status)]) log(x); })(); log('sync'); function* g() { yield* [1, 2]; } log([...g()].join());`)),
p('order', `<script>console.log('1 inline', document.readyState, document.currentScript.id)</script><script src=a.js></script><script defer src=d.js></script><script>console.log('3 inline')</script><script type="text/template">no js</script><script nomodule></script><script src=none.js onerror="console.log('did not come')"></script><p id=p>x</p>` + js(`
document.addEventListener('readystatechange', () => console.log(document.readyState)); document.addEventListener('DOMContentLoaded', e => console.log('DOMContentLoaded', e.bubbles)); window.addEventListener('load', e => { console.log('load', e.target === document, e.currentTarget === window); setTimeout(() => console.log('after'), 0); }); window.onload = () => console.log('onload');
const s = document.createElement('script'); s.textContent = 'console.log("made", !!document.currentScript)'; document.body.appendChild(s); document.body.appendChild(s); const h = document.createElement('div'); h.innerHTML = '<script>console.log("never")<' + '/script>'; document.body.appendChild(h); var shared = 1; let lexical = 2;`) + js(`console.log(shared, lexical, window.shared, window.lexical); undefinedThing();`) + js(`console.log('goes on'); setTimeout("console.log('text')", 300)`), { files: { 'a.js': `console.log('2 external', document.currentScript.src.split('/').pop())`, 'd.js': `console.log('4 deferred', document.readyState, document.getElementById('p').textContent)` } }),
p('time', js(`
const log = console.log; setTimeout(() => log('t0'), 0); setTimeout((a, b) => log('t10', a, b), 340, 'x', 'y'); const c = setTimeout(() => log('never'), 5); clearTimeout(c); queueMicrotask(() => log('micro')); Promise.resolve().then(() => log('then')); log('sync');
let n = 0; const i = setInterval(() => { if (++n === 3) { clearInterval(i); log('interval', n); } }, 3); setTimeout(() => { log('a'); Promise.resolve().then(() => log('between')); }, 200); setTimeout(() => log('b'), 200);
setTimeout(() => requestAnimationFrame(t => { log('raf', typeof t, t <= performance.now()); const r = requestAnimationFrame(() => log('never')); cancelAnimationFrame(r); }), 260); const t0 = performance.now(); setTimeout(() => log(performance.now() - t0 > 98, Date.now() > 1e12), 400); setTimeout(() => { throw new TypeError('late'); }, 420); setTimeout(() => log('fine'), 421); setTimeout(() => Promise.reject(new Error('nobody')), 450);`)),
p('walk', '<ul id=l><li>0<li>1<li>2<li>3<li>4</ul>' + js(`
const log = console.log, l = document.getElementById('l'); for (const c of l.children) { log(c.textContent); c.remove(); } log(l.children.length); [...l.children].forEach(c => c.remove()); log(l.innerHTML); for (let i = 0; i < 5; i++) l.append(document.createElement('li')); let n = 0; for (let c = l.firstChild; c; c = c.nextSibling) { n++; l.innerHTML = ''; } log(n); l.innerHTML = '<li><b>x</b></li>'; const b = l.querySelector('b'); l.innerHTML = ''; log(b.outerHTML, b.isConnected, b.textContent); l.appendChild(b); log(l.innerHTML);
l.addEventListener('k', () => { l.remove(); l.innerHTML = 'gone'; log(l.isConnected); }); b.dispatchEvent(new Event('k', { bubbles: true })); document.body.innerHTML = '<p>all new</p>'; log(document.scripts.length, document.currentScript !== null); const deep = document.createElement('div'); let d = deep; for (let i = 0; i < 200; i++) d = d.appendChild(document.createElement('div')); d.textContent = 'bottom'; log(deep.textContent, deep.outerHTML.length);`)),
p('forms', '<form id=f><input name=a value=1><input type=checkbox name=c value=yes><input type=radio name=r value=1 checked><input type=radio name=r value=2><select name=s><option value=x>X<option selected>Y y</select><textarea name=t>\ntext</textarea><input type=hidden name=h value="ä &"><button name=go value=1>Go</button></form>' + js(`
const log = console.log, f = document.getElementById('f'), [a, c, r1, r2, s, t, h, go] = f.elements; log(f.elements.length, a.value, c.checked, c.value, s.value, s.selectedIndex, s.options.length, t.value, go.type, a.type, a.form === f); a.value = 'new'; log(a.value, a.getAttribute('value'), a.defaultValue); r2.checked = true; log(r1.checked, r2.checked); s.value = 'x'; log(s.selectedIndex, s.options[0].selected, s.selectedOptions[0].text); s.value = 'none'; log(s.selectedIndex, s.value === '');
s.selectedIndex = 1; c.addEventListener('click', e => log('click', c.checked)); c.addEventListener('input', e => log('input', c.checked)); c.addEventListener('change', e => log('change', c.checked)); c.click(); c.addEventListener('click', e => e.preventDefault()); c.click(); log(c.checked); log(new URLSearchParams(new FormData(f)).toString()); f.addEventListener('submit', e => { e.preventDefault(); log('submit', e.submitter && e.submitter.name); }); go.click(); f.requestSubmit(); a.required = true; a.value = ''; log(f.checkValidity(), a.validity.valueMissing); a.addEventListener('invalid', () => log('invalid')); go.click(); f.reset(); log(a.value, r1.checked, c.checked, s.value);
s.add(new Option('Z', 'z')); log(s.length, s.innerHTML); const l = document.createElement('label'); l.innerHTML = '<input type=checkbox>q'; document.body.append(l); l.click(); log(l.firstChild.checked, l.control === l.firstChild); a.focus(); log(document.activeElement === a); a.addEventListener('blur', () => log('blur')); a.blur(); log(document.activeElement === document.body);`)),
p('urls', js(`
const log = console.log, u = (s, b) => { try { return new URL(s, b).href; } catch (e) { return e.name; } }; for (const [s, b] of [['http://A.com'], ['../x/./y?q=1 2#h', 'http://a.b/c/d/e'], ['//h/p', 'https://x/'], ['?q', 'http://a/b?c#d'], ['#z', 'http://a/b?c#d'], ['http://a:80/'], ['http://a:8080/%7Ex/ä'], ['mailto:x@y'], ['x'], ['http://'], ['http://u:p@h/'], ['data:text/plain,hi'], ['http://1.2.3/'], ['http://a/b/..'], ['HTTP:x', 'http://a/b/c'], ['http://a\\\\b'], ['file:///x/y'], ['javascript:1']]) log(s, u(s, b));
const x = new URL('https://ex.org:444/p/q.html?a=1&b=2&a=3#f'); log(x.origin, x.host, x.hostname, x.port, x.pathname, x.search, x.hash, x.protocol); x.searchParams.append('c', 'd e&'); x.searchParams.delete('b'); x.pathname = 'n w'; x.hash = ''; log(x.href, x.searchParams.getAll('a').join(), JSON.stringify({ x })); const p = new URLSearchParams({ a: 1, b: 'x+y' }); p.set('a', '2'); p.sort(); log(p.toString(), [...p].length, p.has('b'), p.get('zz'));
log(btoa('Hello!'), atob('SGVsbG8h'), btoa(''), [...new TextEncoder().encode('ä€😀')].join(), new TextDecoder().decode(new Uint8Array([195, 164, 226, 130, 172])), encodeURIComponent('ä &')); try { atob('***'); } catch (e) { log(e.name); } localStorage.setItem('k', 5); localStorage.other = 'o'; log(localStorage.getItem('k'), localStorage.k, localStorage.length, localStorage.getItem('n'), Object.keys(localStorage).sort().join()); localStorage.removeItem('k'); log(localStorage.length); localStorage.clear(); log(typeof sessionStorage, localStorage.length);
onload = () => setTimeout(() => { history.pushState({ n: 1 }, '', '?p=1'); log(location.search, history.state.n, history.length > 1); history.replaceState(null, '', '#q'); log(location.hash, location.search, history.state); try { history.pushState(1, '', 'http://other.org/'); } catch (e) { log(e.name); } window.addEventListener('hashchange', e => log('hashchange', location.hash)); window.addEventListener('popstate', e => log('popstate', JSON.stringify(e.state), location.search)); location.hash = 'two'; log(location.hash); setTimeout(() => history.go(-1), 50); }, 20);
const s = structuredClone({ a: [1, { b: new Date(0) }], m: new Map([[1, 2]]) }); log(s.a[1].b.getTime(), s.m.get(1)); try { structuredClone(() => 1); } catch (e) { log(e.name); } log(matchMedia('(min-width: 100px)').matches, matchMedia('(max-width: 100px)').matches, matchMedia('print').matches, matchMedia('(orientation: portrait) and (min-width:1px)').matches, CSS.escape('1a.b'), innerWidth, devicePixelRatio, document.cookie === '');`)),
p('net', js(`
const log = console.log; let r, y; const no = e => log(e.name), steps = [() => fetch('d.json'), a => { r = a; log(r.ok, r.status, r.headers.get('Content-Type'), r.url.endsWith('/d.json'), r.type); return r.json(); }, j => { log(j.a[1], j.t); return r.text().catch(no); }, () => fetch('none.json'), n => { log(n.ok, n.status); return fetch('data:text/plain;base64,aGk='); }, n => n.text(), t => { log(t); return fetch('d.json'); }, n => n.arrayBuffer(), b => { log(new Uint8Array(b).length); return fetch('http://127.0.0.1:1/').catch(e => log(e.name, e.message)); },
() => { const c = new AbortController(), q = fetch('d.json', { signal: c.signal }); c.abort(); return q.catch(no); }, () => { const x = new XMLHttpRequest(); x.open('GET', 'd.json'); x.onreadystatechange = () => log('state', x.readyState); x.onload = () => { log('load', x.status, x.responseText.length, x.getResponseHeader('content-type')); y.send(); }; x.onloadend = () => log('loadend'); x.send(); y = new XMLHttpRequest(); y.open('GET', 'd.json'); y.responseType = 'json'; y.onload = () => log(y.response.t); return new Promise(ok => y.onloadend = ok); },
() => { const b = new Blob(['a', 'ä']); log(b.size); return b.text(); }, t => { log(t); return new Response('x').text(); }, t => log(t, new Headers({ A: 1 }).get('a'))]; steps.reduce((p, f) => p.then(f), Promise.resolve()).catch(e => log('broken', e.message));`), { files: { 'd.json': '{"a":[1,"two"],"t":"täxt"}' } }),
p('watch', '<div id=a></div>' + js(`
const log = console.log, a = document.getElementById('a'); const m = new MutationObserver(l => log('seen', l.map(r => r.type + (r.attributeName || '') + r.addedNodes.length + r.removedNodes.length + (r.oldValue === null ? '' : r.oldValue)).join(' '))); m.observe(a, { childList: true, attributes: true, attributeOldValue: true, subtree: true, characterData: true });
a.id = 'z'; a.append('t', document.createElement('b')); a.firstChild.data = 'u'; a.lastChild.setAttribute('q', 1); a.lastChild.setAttribute('q', 2); a.innerHTML = '<i></i>'; a.textContent = ''; Promise.resolve().then(() => { m.disconnect(); a.id = 'a'; log('off', m.takeRecords().length); });
class X extends HTMLElement { static observedAttributes = ['k']; constructor() { super(); this.n = 1; log('made', this.localName); } connectedCallback() { log('in', this.n, this.getAttribute('k')); this.innerHTML = '<b>' + this.getAttribute('k') + '</b>'; } disconnectedCallback() { log('out'); } attributeChangedCallback(k, o, v) { log('attr', k, o, v); } get hi() { return 'hi'; } }
a.innerHTML = '<x-y k=1></x-y>'; log(a.firstChild.hi, a.firstChild instanceof X); customElements.define('x-y', X); log(a.firstChild.hi, a.firstChild instanceof X, a.innerHTML); a.firstChild.setAttribute('k', 2); a.firstChild.remove(); const x = document.createElement('x-y'); a.append(x); log(new X().outerHTML, customElements.get('x-y') === X); customElements.whenDefined('x-y').then(() => log('defined')); try { new HTMLElement(); } catch (e) { log(e.name); }`)),
p('touch', '<style>*{margin:0}button,div,input{display:block;height:50px;width:200px}</style><button id=b>B</button><div id=d>D</div><input id=i>' + js(`
const log = console.log; for (const id of ['b', 'd', 'i']) for (const t of ['pointerdown', 'touchstart', 'pointerup', 'touchend', 'mousedown', 'mouseup', 'click', 'focus', 'blur']) document.getElementById(id).addEventListener(t, e => log(id, t, e.isTrusted, e.cancelable)); d.addEventListener('touchend', e => e.preventDefault()); for (const t of ['keydown', 'keypress', 'beforeinput', 'input', 'keyup', 'change']) i.addEventListener(t, e => log(t, e.key || e.data || '', i.value));`), { act: [['tap', 20, 20], ['tap', 20, 70], ['tap', 20, 120], ['key', 'a'], ['key', 'B'], ['key', 'Backspace'], ['tap', 20, 20]] }),
p('box', '<style>*{margin:0;padding:0}#a{width:100px;height:40px;border:2px solid;margin:10px 5px}#s{height:3000px}#n{display:none}</style><div id=a></div><div id=n></div><div id=s></div>' + js(`
const log = console.log, r = a.getBoundingClientRect(); log(r.x, r.y, r.width, r.height, r.bottom, a.offsetWidth, a.offsetHeight, a.offsetTop, a.offsetLeft, a.clientWidth, a.clientHeight, a.clientTop); log(getComputedStyle(a).width, getComputedStyle(a).display, getComputedStyle(n).display, n.offsetWidth, n.getClientRects().length, a.offsetParent === document.body); a.style.width = '50px'; log(a.offsetWidth); a.style.display = 'none'; log(a.getBoundingClientRect().width, a.offsetParent); a.style.display = '';
window.addEventListener('scroll', () => log('scroll', scrollY), { once: true }); new IntersectionObserver((l, o) => { for (const e of l) log('meet', e.target.id, e.isIntersecting); }).observe(a); new ResizeObserver(l => log('size', l[0].contentRect.width)).observe(a); setTimeout(() => scrollTo(0, 500), 100); setTimeout(() => { log(scrollY, a.getBoundingClientRect().top, document.documentElement.scrollTop, document.elementFromPoint(3, 3).id); }, 400);`)),
p('port-message-record', js(`
  const channel = new MessageChannel(), events = [];
  channel.port1.onmessage = e => {
    const current = events.length;
    if (!(e instanceof MessageEvent) || e.type !== 'message' || !e.isTrusted ||
        e.source !== null || e.origin !== '' || e.target !== channel.port1 ||
        e.currentTarget !== channel.port1 || e.composedPath()[0] !== channel.port1 ||
        e.ports.length !== 0 || events.includes(e)) throw Error('message metadata');
    events.push(e);
    if (current === 0) {
      if (e.data !== 7) throw Error('primitive message');
      e.ports.push('previous event only');
    } else {
      if (e.data.self !== e.data || e.data.n !== 4) throw Error('cyclic message');
      console.log('fresh events and cloned cyclic payload');
    }
  };
  channel.port2.postMessage(7);
  const data = { n: 4 }; data.self = data;
  channel.port2.postMessage(data);
`), { want: ['fresh events and cloned cyclic payload'] }),
{ name: 'port', html: `<!DOCTYPE html><title>port</title><button id=b>b</button><script>
const c = new MessageChannel(); c.port1.onmessage = e => { console.log('one', JSON.stringify(e.data), e.type, e instanceof MessageEvent); c.port1.close(); };
c.port2.addEventListener('message', e => { console.log('two', e.data, event === e); c.port2.postMessage({ back: [e.data] }); }); c.port1.postMessage('waits'); console.log('sent'); setTimeout(() => { console.log('open'); c.port2.start(); }, 20);
b.addEventListener('click', e => { console.log(event === e, window.event.type); }); b.click(); console.log(window.event, typeof ShadowRoot, b.getRootNode() instanceof ShadowRoot);
new PerformanceObserver(() => {}).observe({ entryTypes: [] });
</script>` },
{ name: 'cors', ms: 4000, files: {
  'd.json': '{"d":1}', 'open.json': { type: 'json', body: '{"open":1}', heads: { 'Access-Control-Allow-Origin': '*', 'X-Secret': 's', 'X-Told': 't', 'Access-Control-Expose-Headers': 'X-Told', 'Set-Cookie': 'a=b' } },
  'closed.json': { type: 'json', body: '{"closed":1}' }, 'mine.json': { type: 'json', body: '{"mine":1}', heads: { 'Access-Control-Allow-Origin': 'http://$H' } }, 'wrong.json': { type: 'json', body: '{"wrong":1}', heads: { 'Access-Control-Allow-Origin': 'http://$O' } },
  'near': { status: 302, heads: { Location: 'd.json' } }, 'far': { status: 302, heads: { Location: 'http://$O/cors/open.json' } }, 'farshut': { status: 302, heads: { Location: 'http://$O/cors/closed.json' } }, 'to303': { status: 303, heads: { Location: 'echo' } }, 'to302': { status: 302, heads: { Location: 'echo' } }, 'to307': { status: 307, heads: { Location: 'echo' } }, 'round': { status: 302, heads: { Location: 'round' } },
  'cookie.txt': { type: 'txt', body: 'c', heads: { 'Set-Cookie': 'a=b', 'X-Mine': 'm' } }, 'other.js': 'console.log("a script from elsewhere runs");', 'gone.txt': { type: 'txt', status: 500, body: 'broken' } }, html: `<!DOCTYPE html><title>cors</title><script>
const log = console.log, far = location.href.replace("127.0.0.1", "localhost"), no = e => log("no:", e.name), get = (u, o, f) => () => fetch(u, o).then(r => r.text().then(t => f ? f(r, t) : log(u.replace(far, "far "), r.status, t, r.type))).catch(no);
const echo = (r, t) => { const [h, b] = t.split("\\r\\n\\r\\n"), l = h.split("\\r\\n"), one = n => { const x = l.find(s => s.toLowerCase().startsWith(n + ":")); return x ? x.slice(n.length + 1).trim().split(":" + location.port).join("") : "none"; }; log(l[0], "|", b, "|", one("content-type"), one("origin"), one("x-a"), one("cookie").includes("c=1")); };
const steps = [get(far + "open.json"), get(far + "closed.json"), get(far + "mine.json"), get(far + "wrong.json"), get(far + "open.json", {}, r => log(r.headers.get("x-secret"), r.headers.get("x-told"), r.headers.get("content-type"), r.headers.get("set-cookie"))),
get("cookie.txt", {}, r => log(r.headers.get("set-cookie"), r.headers.get("x-mine"))), get("near", {}, (r, t) => log(t, r.redirected, r.url.endsWith("/d.json"))), get("far", {}, (r, t) => log(t, r.redirected, r.type)), get("farshut"), get("round"), get("near", { redirect: "error" }), get("gone.txt"),
get(far + "open.json", { headers: { "X-A": "1" } }), get(far + "echo", { method: "PUT", body: "x" }), get(far + "echo", { method: "POST", headers: { "Content-Type": "application/json; text/plain" }, body: "x" }), get(far + "echo", { method: "POST", body: "simple" }, echo), get(far + "closed.json", { mode: "no-cors" }, (r, t) => log(r.type, r.status, t.length)), get(far + "open.json", { mode: "same-origin" }),
get("echo", { method: "PUT", headers: { "X-A": "1", "Content-Type": "application/json" }, body: '{"b":2}' }, echo), get("echo", { headers: { Host: "evil", Cookie: "c=1", Origin: "http://evil" } }, echo), get("to303", { method: "POST", body: "b" }, echo), get("to302", { method: "POST", body: "b" }, echo), get("to307", { method: "POST", body: "b" }, echo), get("d.json", { method: "HEAD" }, (r, t) => log(r.status, t.length)),
() => new Promise(ok => { const x = new XMLHttpRequest(); x.open("GET", far + "closed.json"); x.onerror = () => log("xhr error", x.status, x.readyState, x.responseText.length); x.onloadend = ok; x.send(); }), () => new Promise(ok => { const s = document.createElement("script"); s.src = far + "other.js"; s.onload = ok; document.head.append(s); }), () => log("end")];
steps.reduce((p, f) => p.then(f), Promise.resolve());
</script>` },
// what of the Web APIs is there: those the 14 saved sites use, and more of the common ones. A line for each object, with what it lacks
p('apis', js(`const at = p => p.split(".").reduce((o, k) => o == null ? o : o[k], { window: globalThis, CSS: globalThis.CSS, document, navigator, location, history, performance, screen, Element: globalThis.Element, HTMLElement: globalThis.HTMLElement, Node: globalThis.Node, Event: globalThis.Event, HTMLScriptElement: globalThis.HTMLScriptElement, HTMLInputElement: globalThis.HTMLInputElement, HTMLAnchorElement: globalThis.HTMLAnchorElement, HTMLImageElement: globalThis.HTMLImageElement });
for (const [o, l] of [
  ["document", "activeElement addEventListener adoptNode adoptedStyleSheets body characterSet close compatMode contentType cookie createDocumentFragment createElement createElementNS createEvent createNodeIterator createRange createTextNode createTreeWalker currentScript defaultView designMode dir dispatchEvent doctype documentElement documentMode domain elementFromPoint elementsFromPoint execCommand fonts forms getElementById getElementsByClassName getElementsByTagName getSelection hasFocus head hidden images implementation importNode lastModified links location open prerendering querySelector querySelectorAll readyState referrer removeEventListener scripts scrollingElement styleSheets title visibilityState write writeln"],
  ["location", "ancestorOrigins assign hash host hostname href origin pathname port protocol reload replace search"],
  ["window", "AbortController AbortSignal Animation AnimationEvent Array Attr Audio Blob BroadcastChannel CSS CSSStyleDeclaration CSSStyleSheet CharacterData ClipboardEvent Comment CompositionEvent CustomEvent DOMException DOMMatrix DOMParser DOMPoint DOMRect DOMRectReadOnly DOMTokenList Date Document DocumentFragment DragEvent Element ElementInternals Error ErrorEvent Event EventSource EventTarget File FileReader FinalizationRegistry FocusEvent FontFace FormData Function HTMLAnchorElement HTMLButtonElement HTMLCanvasElement HTMLCollection HTMLDivElement HTMLElement HTMLFormElement HTMLIFrameElement HTMLImageElement HTMLInputElement HTMLLinkElement HTMLMediaElement HTMLMetaElement HTMLScriptElement HTMLSelectElement HTMLStyleElement HTMLTemplateElement HTMLTextAreaElement HTMLUnknownElement HTMLVideoElement HashChangeEvent Headers History Image InputEvent Int32Array IntersectionObserver IntersectionObserverEntry Intl KeyboardEvent KeyframeEffect Location MediaQueryList MessageChannel MessageEvent MouseEvent MutationObserver MutationRecord NamedNodeMap Navigator Node NodeFilter NodeList Option Performance PerformanceEntry PerformanceObserver PointerEvent PopStateEvent ProgressEvent Promise PromiseRejectionEvent Proxy Range RangeError ReadableStream ReferenceError RegExp Request ResizeObserver ResizeObserverEntry SVGElement Screen Selection ShadowRoot StaticRange Storage StorageEvent SubmitEvent Text TextDecoder TextEncoder TouchEvent TransformStream TransitionEvent TreeWalker TypeError UIEvent URLSearchParams Uint32Array Uint8Array WeakRef WebSocket WheelEvent Worker WritableStream XMLHttpRequest XMLSerializer __tcfapi addEventListener atob btoa cancelAnimationFrame cancelIdleCallback clearInterval clearTimeout clipboardData console crypto customElements dataLayer devicePixelRatio dispatchEvent document event external fetch focus frames getComputedStyle getSelection googletag grecaptcha history innerHeight innerWidth isSecureContext localStorage location matchMedia navigator open opener origin outerHeight outerWidth pageXOffset pageYOffset parent performance postMessage queueMicrotask removeEventListener reportError requestAnimationFrame requestIdleCallback require screen screenLeft screenTop scrollBy scrollTo scrollX scrollY self sessionStorage setInterval setTimeout structuredClone top trustedTypes visualViewport"],
  ["performance", "getEntriesByType mark measure now timing"],
  ["navigator", "appName appVersion canShare clipboard connection cookieEnabled deviceMemory doNotTrack hardwareConcurrency language languages locks maxTouchPoints mediaDevices onLine permissions platform product sendBeacon share storage userAgent userAgentData vendor vibrate webdriver"],
  ["history", "replaceState state"],
  ["screen", "height width"],
  ["Element.prototype", "after animate append assignedSlot attachShadow attributes before checkVisibility childElementCount children classList className clientHeight clientLeft clientTop clientWidth closest dataset firstElementChild getAnimations getAttribute getAttributeNS getAttributeNames getBoundingClientRect getClientRects getElementsByClassName getElementsByTagName getRootNode hasAttribute hasAttributes hasPointerCapture id innerHTML insertAdjacentElement insertAdjacentHTML insertAdjacentText lastElementChild localName matches namespaceURI nextElementSibling outerHTML part prefix prepend previousElementSibling querySelector querySelectorAll releasePointerCapture remove removeAttribute replaceChildren replaceWith requestFullscreen scrollBy scrollHeight scrollIntoView scrollLeft scrollTo scrollTop scrollWidth setAttribute setAttributeNS setPointerCapture shadowRoot slot tagName toggleAttribute webkitMatchesSelector"],
  ["HTMLElement.prototype", "accessKey attachInternals autofocus blur click contentEditable dir draggable enterKeyHint focus hidden hidePopover inert innerText inputMode isContentEditable lang nonce offsetHeight offsetLeft offsetParent offsetTop offsetWidth outerText popover showPopover spellcheck style tabIndex title togglePopover translate"],
  ["Node.prototype", "appendChild baseURI childNodes cloneNode compareDocumentPosition contains firstChild getRootNode hasChildNodes insertBefore isConnected isEqualNode isSameNode lastChild lookupNamespaceURI nextSibling nodeName nodeType nodeValue normalize ownerDocument parentElement parentNode previousSibling removeChild replaceChild textContent"],
  ["Event.prototype", "cancelBubble composed composedPath currentTarget defaultPrevented eventPhase initEvent isTrusted preventDefault returnValue srcElement stopImmediatePropagation stopPropagation timeStamp"],
  ["HTMLScriptElement.prototype", "async blocking charset crossOrigin defer event fetchPriority htmlFor integrity noModule referrerPolicy src text type"],
  ["HTMLInputElement.prototype", "checkValidity files form labels placeholder reportValidity required select selectionEnd selectionStart setCustomValidity setSelectionRange showPicker validity valueAsDate valueAsNumber"],
  ["HTMLAnchorElement.prototype", "download hash host hostname href origin pathname port protocol rel relList search target"],
  ["HTMLImageElement.prototype", "complete crossOrigin currentSrc decode decoding loading naturalHeight naturalWidth sizes srcset"],
  ["CSS", "escape supports"],
  ["window.MediaQueryList.prototype", "addEventListener addListener matches media onchange removeListener"],
]) { const t = at(o); console.log(o, t == null ? "missing" : l.split(" ").filter(n => !(n in Object(t))).join(" ")); }`)),
// how they behave: observers' entries, Range and Selection, streams, channels, and what fails as offline
p('storage', js(`
localStorage.clear(); sessionStorage.clear();
localStorage.setItem("k", "first"); localStorage.extra = "hello";
sessionStorage.setItem("k", "session");
console.log("start", localStorage.getItem("k"), sessionStorage.getItem("k"), localStorage.length);
setTimeout(() => location.href = "next.htm", 30);
`), { ms: 4000, files: {
  "next.htm": '<!DOCTYPE html><title>Next</title>' + js(`
console.log("same origin", localStorage.k, sessionStorage.k, localStorage.extra);
localStorage.k = "second"; delete localStorage.extra; localStorage.setItem("unicode", "h\u00e9\u20ac");
setTimeout(() => location.href = location.href.replace("127.0.0.1", "localhost").replace("next.htm", "foreign.htm"), 30);
`),
  "foreign.htm": '<!DOCTYPE html><title>Foreign</title>' + js(`
console.log("foreign origin", localStorage.getItem("k"), sessionStorage.getItem("k"));
localStorage.k = "foreign"; sessionStorage.k = "foreign";
setTimeout(() => location.href = location.href.replace("localhost", "127.0.0.1").replace("foreign.htm", "last.htm"), 30);
`),
  "last.htm": '<!DOCTYPE html><title>Last</title>' + js(`
console.log("return", localStorage.k, sessionStorage.k, localStorage.getItem("extra"), localStorage.unicode);
localStorage.clear(); sessionStorage.clear();
console.log("clear", localStorage.length, sessionStorage.length);
`)
}}),
p('storage-quota', js(`
localStorage.clear(); localStorage.k = "kept";
try { localStorage.k = "x".repeat(140000); } catch (e) { console.log(e.name); }
console.log(localStorage.k, localStorage.length);
localStorage.clear();
`), { want: ["QuotaExceededError", "kept 1"], ms: 3000 }),
p('media-queries', js(`
const L = console.log;
for (const query of [
  "", "SCREEN and ( min-width : 20em )", "(320px<=width<400px)", "(width=360px)",
  "(width: 360nonsense)", "(width > 200px < 400px)", "(width > 400px) or (height > 500px)",
  "not ((width < 400px) and (orientation: portrait))", "(aspect-ratio > 1 / 2)",
  "(resolution >= 288dpi)", "(100vw = width)", "(prefers-reduced-motion)", "(pointer: coarse)",
  "not print", "(unknown: x), (width >= 360px)", "screen and", "(width: 360px", "width: 360px)"
]) { const m = matchMedia(query); L(JSON.stringify(m.media), m.matches); }
const m = matchMedia("(width > 400px)"), seen = [], log = e => seen.push(e.matches + ":" + (e.target === m) + ":" + e.isTrusted);
m.addListener(log); m.removeListener(log); m.addListener(log);
m.onchange = function (e) { seen.push("on:" + (this === m) + ":" + e.media); };
m.addEventListener("change", () => { seen.push("once"); throw new Error("change"); }, { once: true });
m.addEventListener("change", () => seen.push("last"));
m.dispatchEvent(new MediaQueryListEvent("change", { matches: true, media: m.media }));
m.onchange = null; m.dispatchEvent(new MediaQueryListEvent("change", { matches: false, media: m.media }));
L(seen.join("|"));
`), { want: [
  '"" true', '"screen and (min-width: 20em)" true', '"(320px <= width < 400px)" true', '"(width = 360px)" true',
  '"(width: 360nonsense)" false', '"(width > 200px < 400px)" false', '"(width > 400px) or (height > 500px)" true',
  '"not ((width < 400px) and (orientation: portrait))" false', '"(aspect-ratio > 1 / 2)" true',
  '"(resolution >= 288dpi)" true', '"(100vw = width)" true', '"(prefers-reduced-motion)" false', '"(pointer: coarse)" true',
  '"not print" true', '"(unknown: x), (width >= 360px)" true', '"not all" false', '"(width: 360px)" true', '"not all" false',
  'Uncaught Error: change', 'true:true:false|on:true:(width > 400px)|once|last|false:true:false|last'
] }),
p('media-resize', js(`
const q = matchMedia("(width >= 400px)"), c = new AbortController();
const legacy = e => console.log("legacy", e.matches, e.target === q, e.isTrusted);
q.addListener(legacy);
q.onchange = function(e) { console.log("onchange", this === q, q.matches, e.media); };
q.addEventListener("change", () => console.log("once"), { once: true });
q.addEventListener("change", () => console.log("removed by signal"), { signal: c.signal }); c.abort();
addEventListener("resize", () => console.log("resize", innerWidth));
console.log("initial", q.matches);
`), { act: [["resize", 420], ["resize", 420], ["resize", 360]], want: [
  "initial false", "resize 420", "legacy true true true", "onchange true true (width >= 400px)", "once",
  "resize 360", "legacy false true true", "onchange true false (width >= 400px)"
] }),
p('selection', '<p id=sel>abc<b>def</b>ghi</p>' + js(`
const p = document.getElementById("sel"), a = p.firstChild, b = p.querySelector("b").firstChild, c = p.lastChild;
const s = getSelection(), L = console.log, E = f => { try { f(); return "ok"; } catch (e) { return e.name; } };
const state = () => [s.rangeCount, s.type, s.direction, s.anchorNode?.nodeName, s.anchorOffset, s.focusNode?.nodeName, s.focusOffset, JSON.stringify(String(s))].join("|");
let changes = 0;
document.addEventListener("selectionchange", e => { changes++; L("change", changes, e.target === document, e.bubbles, e.cancelable, e.isTrusted, state()); });
L("identity", s === document.getSelection(), s === Document.prototype.getSelection.call(document), E(() => new Selection()), state());
const r = new Range(); r.setStart(a, 1); r.setEnd(c, 2); s.addRange(r); L("add", s.getRangeAt(0) === r, state());
r.setStart(a, 2); L("mutated range", state());
s.setBaseAndExtent(c, 1, a, 1); L("backward", state(), s.getRangeAt(0) === r);
const detached = document.createTextNode("lost");
L("detached", E(() => s.collapse(detached, 1)), state(), E(() => s.extend(detached, 0)), state());
L("invalid", E(() => s.setBaseAndExtent(a, 0, b, 99)), state());
L("contains", s.containsNode(document), s.containsNode(p), s.containsNode(p, true), s.containsNode(a), s.containsNode(a, true));
s.getRangeAt(0).collapse(true); L("range collapse", state());
s.setBaseAndExtent(a, 1, c, 1); L("forward", state());
s.extend(a, 1); L("extend caret", state());
s.setBaseAndExtent(c, 1, a, 1);

setTimeout(() => {
  L("after", changes);
  s.collapseToEnd(); L("collapse", state());
  s.selectAllChildren(b); L("text children", state());
  s.removeAllRanges(); s.removeAllRanges(); L("empty", state());
  setTimeout(() => L("final changes", changes), 100);
}, 100);
`)),
p('apis2', '<p id=p>ab<b>cd</b>ef</p><div id=d style="width:50px;height:20px">x</div>' + js(`const L = console.log, A = [], Z = (...a) => A.push(a.join(" ")), T = f => { try { return f(); } catch (e) { return e.name; } }, b = p.querySelector("b");
const r = document.createRange(); r.setStart(p.firstChild, 1); r.setEnd(p.lastChild, 1); L(r.toString(), r.collapsed, r.commonAncestorContainer === p, r.startOffset, r.endOffset);
L(r.cloneContents().textContent, r.compareBoundaryPoints(Range.START_TO_START, r), r.isPointInRange(b, 0), r.intersectsNode(b), r.comparePoint(p, 0));
const r2 = document.createRange(); r2.selectNodeContents(b); L(r2.toString(), r2.startContainer === b, r2.endOffset, r.compareBoundaryPoints(Range.START_TO_END, r2), r2.compareBoundaryPoints(Range.END_TO_START, r));
L(T(() => r.setStart(p.firstChild, 9)), T(() => r.compareBoundaryPoints(7, r2)), T(() => r.selectNode(document)));
const s = getSelection(); L(s.rangeCount, s.type, s.isCollapsed, String(s), s === document.getSelection(), s instanceof Selection, r instanceof AbstractRange);
s.addRange(r); L(s.rangeCount, s.type, s.anchorNode === p.firstChild, s.focusOffset, String(s), s.containsNode(b), s.containsNode(p), s.containsNode(p, true));
s.collapse(b.firstChild, 1); L(s.type, s.anchorOffset, s.isCollapsed); s.extend(p.firstChild, 0); L(String(s), s.anchorNode === b.firstChild, s.focusOffset);
s.selectAllChildren(b); L(String(s), s.getRangeAt(0).endOffset); s.removeAllRanges(); L(s.rangeCount, T(() => s.getRangeAt(0)));
const x = document.createRange(); x.setStart(p.firstChild, 1); x.setEnd(b.firstChild, 1); const got = x.extractContents(); L(got.childNodes.length, got.textContent, p.innerHTML, x.collapsed, x.startContainer === p, x.startOffset);
const y = document.createRange(); y.setStart(p, 1); y.collapse(true); const n = document.createElement("i"); n.textContent = "N"; y.insertNode(n); L(p.innerHTML, y.endOffset);
const z = document.createRange(); z.selectNodeContents(n); const u = document.createElement("u"); z.surroundContents(u); L(p.innerHTML);
const st = new StaticRange({ startContainer: p, startOffset: 0, endContainer: p, endOffset: 0 }); L(st.collapsed, st instanceof AbstractRange);
new IntersectionObserver((l, o) => { const e = l[0]; Z("io", l.length, e instanceof IntersectionObserverEntry, "intersectionRatio" in IntersectionObserverEntry.prototype, e.isIntersecting, e.target === d, typeof e.time, o.constructor.name); o.disconnect(); }).observe(d);
new ResizeObserver((l, o) => { const e = l[0]; Z("ro", e instanceof ResizeObserverEntry, e.target === d, e.contentRect.width, e.contentBoxSize[0].inlineSize, e.contentBoxSize[0].blockSize); o.disconnect(); }).observe(d);
const mo = new MutationObserver(l => Z("mo", l.length, l[0] instanceof MutationRecord, l[0].type, l[0].attributeName)); mo.observe(d, { attributes: true }); d.title = "t";
const m2 = new MutationObserver(() => {}); m2.observe(d, { childList: true }); d.append("y"); const rec = m2.takeRecords(); L("take", rec.length, rec[0] instanceof MutationRecord, rec[0].type);
const ce = new CustomEvent("hi", { detail: { a: 1 } }); class Box extends EventTarget { constructor() { super(); this.n = 0; } } const bx = new Box(); bx.addEventListener("hi", e => { bx.n += e.detail.a; }); bx.dispatchEvent(ce); L("custom", bx.n, ce instanceof Event, "composed" in Event.prototype, ce.composed);
const ac = new AbortController(); let hits = 0; bx.addEventListener("hi", () => hits++, { signal: ac.signal }); ac.abort(); bx.dispatchEvent(new CustomEvent("hi", { detail: { a: 0 } })); L("abort", hits, ac.signal.aborted, ac.signal.reason?.name, T(() => ac.signal.throwIfAborted()));
const c = structuredClone({ m: new Map([[1, { d: new Date(5) }]]), s: new Set([2]), a: [1, , 3] }); L("clone", c.m.get(1).d.getTime(), c.s.has(2), c.a.length, 1 in c.a, T(() => structuredClone(() => 1)));
const enc = new TextEncoder().encode("h\u00e9\u20ac"); L("text", enc.length, [...enc].join(), new TextDecoder().decode(enc), new TextDecoder().decode(new Uint8Array([0xff, 0x41])));
const rnd = crypto.getRandomValues(new Uint8Array(8)); L("crypto", rnd.length, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(crypto.randomUUID()), T(() => crypto.getRandomValues(new Uint8Array(70000))));
const mq = matchMedia("(min-width: 1px)"); let mqs = 0; mq.addEventListener("change", () => mqs++); mq.addListener(() => mqs++); L("media", mq.matches, mq.media, matchMedia("(max-width: 1px)").matches, mq instanceof MediaQueryList, mq instanceof EventTarget);
requestIdleCallback(dl => Z("idle", typeof dl.timeRemaining(), dl.didTimeout));
const rs = new ReadableStream({ start(k) { k.enqueue("a"); k.enqueue("b"); k.close(); } }); const rd = rs.getReader(); L("locked", rs.locked, T(() => rs.getReader()));
rd.read().then(a => rd.read().then(b => rd.read().then(e => Z("stream", a.value, b.value, e.done))));
let pulls = 0; const ps = new ReadableStream({ pull(k) { pulls++; k.enqueue(pulls); if (pulls === 3) k.close(); } });
const it = ps[Symbol.asyncIterator](), l = [], more = () => it.next().then(x => { if (x.done) return Z("pulled", l.join(), pulls); l.push(x.value); return more(); }); more();     // for await: see the page forawait
const ts = new TransformStream({ transform(ch, k) { k.enqueue(ch.toUpperCase()); } }); const w = ts.writable.getWriter(); w.write("q"); w.close(); ts.readable.getReader().read().then(v => Z("transform", v.value));
const ch1 = new BroadcastChannel("k"), ch2 = new BroadcastChannel("k"); ch2.onmessage = e => { Z("channel", e.data.v, e instanceof MessageEvent); ch1.close(); ch2.close(); }; ch1.onmessage = () => Z("self"); ch1.postMessage({ v: 7 });
const ws = new WebSocket("ws://127.0.0.1:9/x"); L("ws", ws.readyState, WebSocket.CLOSED, T(() => ws.send("x")), T(() => new WebSocket("ftp://a/"))); ws.onerror = () => Z("ws error", ws.readyState); ws.onclose = e => Z("ws close", e.code, e.wasClean);
L("names", typeof DOMPoint, new DOMPoint(1, 2).x, typeof FontFace, typeof trustedTypes?.createPolicy, typeof navigator.userAgentData?.getHighEntropyValues, "noModule" in HTMLScriptElement.prototype, "getRootNode" in Element.prototype, typeof window.origin);
const pol = trustedTypes.createPolicy("x", { createHTML: s => s + "!" }); const th = pol.createHTML("<i>a</i>"); d.innerHTML = th; L("trusted", String(th), d.innerHTML, trustedTypes.isHTML(th));
L("attrs", d.attributes.getNamedItem("id").value, d.attributes.item(0).name, d.attributes instanceof NamedNodeMap, d.attributes.length);
setTimeout(() => { for (const l of A.sort()) L(l); }, 500);
`), { ms: 4000 }),
// for await over an async generator, including suspension and resumption of its body
p('forawait', js(`async function* g() { yield 1; yield await Promise.resolve(2); }
(async () => { const l = []; for await (const v of g()) l.push(v); console.log("gen", l.join()); })();`)),
// modules: import() of data:, blob: and a file of the page, and one that is not there; their text comes through the page's fetch
p('modules', js(`const A = [], Z = (...a) => A.push(a.join(" ")), N = e => e.constructor.name;
import("data:text/javascript,export default 6; export const b = 'x';").then(m => Z("data", m.default, m.b), e => Z("data", N(e)));
import(URL.createObjectURL(new Blob(["export const c = 7; export { default as d } from './two.js';"], { type: "text/javascript" }))).then(m => Z("blob", m.c), e => Z("blob", N(e)));
import("./one.js").then(m => Z("file", m.one, m.two, typeof m.default), e => Z("file", N(e)));
import("./nothere.js").then(m => Z("missing", "loaded"), e => Z("missing", N(e)));
setTimeout(() => { for (const l of A.sort()) console.log(l); }, 500);`), { ms: 1500, files: { 'one.js': 'import { two } from "./two.js"; export const one = 1; export { two };', 'two.js': 'export const two = 2; export default 3;' } }),
// Import maps: bare names, longest prefix, URL keys, nested scope fallback and a blocked name.
p('importmaps', `<script type=importmap>{"imports":{"lib":"./global.js","pkg/":"./pkg/","pkg/deep/":"./deep/","./alias.js":"./global.js","blocked":null},"scopes":{"./scope/":{"lib":"./scoped.js"},"./scope/nested/":{"pkg/":"./nested/"}}}</script><script type=module>import a from "lib"; import b from "pkg/deep/item.js"; import c from "./alias.js"; import d from "./scope/nested/main.js"; console.log("map", a,b,c,d,HTMLScriptElement.supports("importmap")); try { await import("blocked"); } catch(e) { console.log("blocked", e.name); }</script>`, { ms: 3000, waitLoad: true, want: ['map global deep global scoped/nested true', 'blocked TypeError'], files: {
  'global.js': 'export default "global";', 'scoped.js': 'export default "scoped";', 'pkg/item.js': 'export default "pkg";', 'deep/item.js': 'export default "deep";', 'nested/item.js': 'export default "nested";',
  'scope/nested/main.js': 'import a from "lib"; import b from "pkg/item.js"; export default a + "/" + b;' } }),
// <script type=module>: inline and from a file, after the classic ones and in order with defer, before DOMContentLoaded; nomodule does not run.
// new Image(): its size before it is in the page, and its pixels for a canvas
p('modscripts', `<script type=module>import { two } from "./two.js"; console.log("inline module", two, typeof document.currentScript, import.meta.url.startsWith(location.href.split("#")[0]));</script>
<script nomodule>console.log("nomodule ran")</script><script defer src="d.js"></script><script type=module src="m.js"></script><script type=module>throw new Error("thrown")</script>
<script>console.log("classic", HTMLScriptElement.supports("module")); document.addEventListener("DOMContentLoaded", () => console.log("DOMContentLoaded"));</script>` + js(`addEventListener("load", () => { const i = new Image(), log = console.log; i.onerror = () => log("image error");
i.onload = () => { log("image", i.width, i.height, i.naturalWidth, i.naturalHeight, i.complete, i.isConnected); const c = document.createElement("canvas"); c.width = c.height = 256; const x = c.getContext("2d"); x.drawImage(i, 0, 0);
  log("its pixels", [[10, 10], [128, 128], [200, 60]].map(([a, b]) => x.getImageData(a, b, 1, 1).data.join()).join(" ")); }; i.src = "cube.png"; });`),
  { ms: 3000, files: { 'two.js': 'export const two = 2; export default 3;', 'd.js': 'console.log("defer")', 'm.js': 'import t, { two } from "./two.js"; console.log("module file", t, two);',
    'cube.png': { type: 'png', body: require('fs').readFileSync(__dirname + '/../domgl/mdn6/cubetexture.png') } } }),
sent('sendget', `<form action="echo.htm?old=1#h"><input name=a value="x y&z+"><input type=checkbox name=c checked><input type=checkbox name=d value=no><textarea name=t>l1
l2</textarea><select name=s multiple><option selected>o1<option value=v2 selected>o2<option>o3</select><select name=s1><option value="">none<option>o</select><input type=radio name=r value=1><input type=radio name=r value=2 checked><input name=dis value=1 disabled><fieldset disabled><input name=fd value=1></fieldset><input type=hidden name=_charset_><input name=u value="ä€ 😀"><input name="" value=noname><input type=number name=n value=5><input type=range name=g><input type=color name=co><input type=date name=dt value=2024-02-30><output name=o>out</output><button name=b value=bv id=b>B</button><button name=b2 value=no>N</button><input type=submit name=sub value=S><input type=reset name=re><input type=button name=bu value=x></form>`,
  `f.addEventListener("formdata", e => e.formData.append("extra", "1")); setTimeout(() => f.requestSubmit(document.getElementById("b")), 0);`),
sent('sendpost', `<form method=get action="echo.htm"><input name=a value="1 + 1 = 2"><textarea name=t>a
b
</textarea><input name="ä k" value="&amp;=%"><input type=submit id=s formmethod=post formaction="echo.htm?q=1" name=go value="Go!"></form>`,
  `setTimeout(() => document.getElementById("s").click(), 0);`),
sent('sendmulti', `<form method=post enctype=MULTIPART/form-data action=echo.htm><input name='a"b' value="x
y"><input type=checkbox name=c checked><textarea name=t>ä€</textarea><input type=file name=fi></form>`,
  `setTimeout(() => f.submit(), 0);`),
sent('sendtext', `<form method=post enctype=text/plain action=echo.htm><input name=a value="1 2"><input name=b value="x=y"><input type=submit id=s></form>`,
  `setTimeout(() => f.requestSubmit(), 0);`),
sent('sendenter', `<form method=post action=echo.htm><input name=a value=typed><input type=checkbox name=c checked></form>`,
  `const a = f.elements.a; a.addEventListener("keydown", e => L("keydown", e.key)); a.addEventListener("keypress", e => L("keypress", e.key)); setTimeout(() => a.focus(), 0);`, { act: [['key', 'x'], ['key', 'Enter'], ['wait']] }),
sent('sendenter2', `<form action=echo.htm><input name=a value=1><input name=b value=2><button type=button name=no>no</button><input type=submit name=yes id=y formaction="echo.htm?by=default" value=Y><input type=submit name=last value=L></form>`,
  `document.getElementById("y").addEventListener("click", e => L("click", e.isTrusted, e.detail)); setTimeout(() => f.elements.b.focus(), 0);`, { act: [['key', 'Enter'], ['wait']] }),
sent('sendenter3', `<form action=echo.htm><input name=a value=1><input name=b value=2></form>`,
  `f.elements.b.addEventListener("keydown", e => L("keydown", e.key)); setTimeout(() => { f.elements.b.focus(); setTimeout(() => L("still here"), 800); }, 0);`, { act: [['key', 'Enter'], ['wait']] }),
sent('sendinvalid', `<form action=echo.htm><input name=a required><input type=email name=m value=bad><input name=p pattern="[0-9]+" value=12><button id=b>B</button></form>`,
  `let n = 0; f.addEventListener("invalid", e => L("invalid", e.target.name, e.bubbles, e.cancelable), true); f.addEventListener("submit", e => { if (!n++) { e.preventDefault(); L("prevented"); } });
setTimeout(() => { f.requestSubmit(); L("blocked", document.activeElement === f.elements.a); f.elements.a.value = "x"; f.elements.m.value = "a@b.c"; f.requestSubmit(document.getElementById("b")); L("after prevent"); f.requestSubmit();
  try { f.requestSubmit(f.elements.a); } catch (e) { L(e.name); } const o = document.createElement("button"); try { f.requestSubmit(o); } catch (e) { L(e.name); } }, 0);`),
p('formvals', `<form id=f name=fo><input name=a id=ai value=" x\ny "><input type=email name=e value=" a@b.c " multiple><input type=url name=u value=" http://x/ "><input type=number name=n value=" 5"><input type=number name=n2 value=1e3><input type=number name=n3 value=abc><input type=range name=r><input type=range name=r2 min=0 max=10 step=3 value=8><input type=range name=r3 min=10 max=5><input type=color name=c value="#ABCDEF"><input type=color name=c2 value=red><input type=date name=d value=2024-02-29><input type=date name=d2 value=2023-02-29><input type=month name=mo value=2024-05><input type=time name=ti value="10:30"><input type=datetime-local name=dl value="2024-01-02 03:04"><input type=week name=w value=2024-W10><input type=checkbox name=cb><input type=radio name=ra value=1><input type=radio name=ra value=2 checked><select name=s><option>a<option selected>b</select><textarea name=t>q</textarea><button name=bt>B</button><input type=password name=pw value=pp><input type=hidden name=h value=" h "></form>` + js(`
const L = console.log, f = document.forms.fo, E = f.elements; L(f === document.forms[0], f.length, E.length, E instanceof HTMLFormControlsCollection, E.namedItem("a") === E.a, E.ai === E.a, f.a === E.a, f.ra instanceof RadioNodeList, f.ra.value, f.ra.length);
f.ra.value = "1"; L(E.ra[0].checked, E.ra[1].checked, f.ra.value); L(JSON.stringify(["a", "e", "u", "n", "n2", "n3", "r", "r2", "r3", "c", "c2", "d", "d2", "mo", "ti", "dl", "w", "cb", "pw", "h"].map(k => E[k].value)));
L(JSON.stringify(["n", "n2", "r", "r2", "d", "mo", "ti", "dl", "w", "a", "cb"].map(k => E[k].valueAsNumber)));
L(E.d.valueAsDate && E.d.valueAsDate.toISOString(), E.ti.valueAsDate && E.ti.valueAsDate.toISOString(), E.a.valueAsDate);
E.n.value = "12abc"; L(JSON.stringify(E.n.value)); E.n.value = "7.50"; L(E.n.value, E.n.valueAsNumber); E.n.valueAsNumber = 3; L(E.n.value); E.n.stepUp(); E.n.stepUp(2); L(E.n.value); E.n.stepDown(10); L(E.n.value);
E.r2.value = 1; L(E.r2.value); E.r2.value = 100; L(E.r2.value); E.r2.stepDown(); L(E.r2.value); E.d.stepUp(3); L(E.d.value); E.d.valueAsNumber = 0; L(E.d.value); E.c.value = "#ZZZZZZ"; L(E.c.value); E.c.value = "#00FF00"; L(E.c.value);
try { E.a.stepUp(); } catch (e) { L(e.name); } try { E.a.valueAsNumber = 1; } catch (e) { L(e.name); } E.d.value = "bad"; L(JSON.stringify(E.d.value)); E.a.value = "a\\r\\nb"; L(JSON.stringify(E.a.value));
L(f.method, f.enctype, f.encoding, f.target, f.action === location.href, f.noValidate, E.bt.formAction === location.href, E.bt.formMethod, E.bt.formEnctype, E.bt.formNoValidate, E.bt.type, E.s.type, E.t.type, E.h.type);
f.method = "POST"; f.enctype = "text/plain"; E.bt.formMethod = "dialog"; L(f.method, f.getAttribute("method"), f.enctype, E.bt.formMethod); f.enctype = "x"; L(f.enctype);
E.a.value = "changed"; E.cb.checked = true; E.s.selectedIndex = 0; E.t.value = "t2"; E.r2.value = 3; f.addEventListener("reset", e => L("reset", e.cancelable));
f.reset(); L(E.a.value, E.cb.checked, E.s.value, E.t.value, E.r2.value, E.ra[1].checked);`)),
p('validity', `<form id=f><input name=a required><input name=b required value=x readonly><input type=checkbox name=c required><input type=radio name=r required><input type=radio name=r value=2><select name=s required><option value="">pick<option>x</select><select name=s2 required><option>only</select><textarea name=t required></textarea><input type=email name=e value="x"><input type=email name=e2 value="a@b"><input type=email name=e3 value="a@b,c@d" multiple><input type=url name=u value="nope"><input name=p pattern="[a-c]+" value="abd"><input name=p2 pattern="a|b" value="a"><input type=number name=n min=2 max=8 step=2 value=1><input type=number name=n2 min=2 max=8 step=2 value=9><input type=number name=n3 min=2 max=8 step=2 value=5><input type=number name=n4 step=any value=5.5><input type=date name=d min=2024-01-10 value=2024-01-01><input type=date name=d2 max=2024-01-10 value=2024-02-01><input name=ml maxlength=2 value=abcd><input name=mn minlength=5 value=ab><input name=h type=hidden required><input name=dis required disabled><fieldset name=fs><input name=inner required></fieldset><button name=bt>B</button></form><input id=out required>` + js(`
const L = console.log, f = document.forms[0], E = f.elements, M = m => m.replace("fill in this", "fill out this").replace("tick this", "check this").replace("the format requested", "the requested format").replace(/\\d+[./]\\d+[./]\\d{4}/, "D"), flags = v => Object.keys(Object.getPrototypeOf(v)).filter(k => k !== "valid" && v[k]).join("+") || (v.valid ? "valid" : "?");
for (const n of [...E, document.getElementById("out")]) L(n.name || n.id, n.willValidate, flags(n.validity), JSON.stringify(M(n.validationMessage)));
L(E.a.validity instanceof ValidityState, f.checkValidity(), E.fs.checkValidity());
let inv = []; f.addEventListener("invalid", e => inv.push(e.target.name), true); L(f.checkValidity(), inv.join()); inv = []; L(f.reportValidity(), inv.join());
E.a.setCustomValidity("mine"); L(flags(E.a.validity), E.a.validationMessage); E.a.setCustomValidity(""); E.a.value = "v"; L(flags(E.a.validity));
E.c.checked = true; E.r[1].checked = true; E.s.value = "x"; L(flags(E.c.validity), flags(E.r[0].validity), flags(E.s.validity));
L(document.querySelectorAll(":invalid").length, document.querySelectorAll("input:valid").length, document.querySelectorAll(":required").length, document.querySelectorAll(":optional").length, f.matches(":invalid"), E.fs.matches(":invalid"), document.querySelectorAll("input:placeholder-shown").length);`)),
{ name: 'canvas', html: `<!DOCTYPE html><title>canvas</title><canvas id=c width=40 height=30></canvas><canvas id=d></canvas><script>
const T = f => { try { return f(); } catch (e) { return e.name; } }, x = c.getContext("2d"), px = (a, b, k = x) => [...k.getImageData(a, b, 1, 1).data].join(); console.log(x === c.getContext("2d"), x.canvas === c, x instanceof CanvasRenderingContext2D, d.width, d.height, String(x));
console.log(x.fillStyle, x.strokeStyle, x.lineWidth, x.lineCap, x.lineJoin, x.miterLimit, x.globalAlpha, x.globalCompositeOperation, x.font, x.textAlign, x.textBaseline, x.shadowBlur, x.shadowColor, x.lineDashOffset, x.imageSmoothingEnabled);
x.fillStyle = "red"; console.log(x.fillStyle); x.fillStyle = "nonsense"; console.log(x.fillStyle); x.fillStyle = "rgba(1,2,3,.5)"; console.log(x.fillStyle); x.fillStyle = "#0a0b0c"; x.strokeStyle = "hsl(120,100%,25%)"; console.log(x.fillStyle, x.strokeStyle);
for (const [k, v] of Object.entries({ lineWidth: 3.5, lineCap: "round", lineJoin: "bevel", miterLimit: 4, globalCompositeOperation: "destination-over", textAlign: "center", textBaseline: "top", shadowBlur: 3, shadowOffsetX: -2, shadowOffsetY: 5, shadowColor: "#123456", lineDashOffset: 2 })) { x[k] = v; const good = x[k]; x[k] = -1; x[k] = "bad"; console.log(k, good, x[k]); }
x.reset(); x.fillStyle = "#c00"; x.fillRect(0, 0, 10, 10); console.log(px(5, 5), px(15, 5)); x.save(); x.translate(20, 0); x.scale(2, 1); x.fillStyle = "blue"; x.fillRect(0, 0, 5, 5); x.restore(); console.log(px(29, 4), px(31, 4), x.fillStyle);
x.beginPath(); x.moveTo(0, 15); x.lineTo(20, 15); x.lineTo(20, 30); x.lineTo(0, 30); x.closePath(); x.fill(); console.log(px(10, 20), x.isPointInPath(10, 20), x.isPointInPath(30, 20)); const p = new Path2D("M22 15h10v10h-10z"); p.rect(24, 17, 4, 4); x.fillStyle = "lime"; x.fill(p, "evenodd"); console.log(px(23, 16), px(26, 19), x.isPointInPath(p, 23, 16), x.isPointInPath(p, 26, 19, "evenodd"), x.isPointInPath(10, 20));
x.clearRect(0, 0, 40, 30); const g = x.createLinearGradient(0, 0, 40, 0); g.addColorStop(0, "#000"); g.addColorStop(1, "#000"); x.fillStyle = g; console.log(x.fillStyle === g, g instanceof CanvasGradient); x.fillRect(0, 0, 40, 30); console.log(px(20, 10));
const i = x.createImageData(2, 2); i.data.set([1, 2, 3, 255, 255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 0, 0]); x.putImageData(i, 3, 4); console.log(px(3, 4), px(4, 4), px(3, 5), px(4, 5), i.data.length, i.width);
d.width = 20; d.height = 10; const y = d.getContext("2d"); y.drawImage(c, 0, 0); console.log(px(4, 4, y), d.getAttribute("width")); y.fillRect(0, 0, 20, 10); d.width = 20; console.log(px(5, 5, y)); y.fillStyle = y.createPattern(c, "repeat"); y.fillRect(0, 0, 20, 10); console.log(px(4, 4, y));
console.log(T(() => x.arc(0, 0, -1, 0, 1)), T(() => x.fillRect(1, 2)), T(() => x.getImageData(0, 0, 0, 1)), T(() => x.drawImage({}, 0, 0)), T(() => g.addColorStop(2, "red")), T(() => g.addColorStop(0, "nix")), T(() => CanvasRenderingContext2D.prototype.fill.call({})), T(() => new CanvasRenderingContext2D()), c.getContext("nix"));
x.setLineDash([1, 2, 3]); console.log(x.getLineDash().join()); x.setTransform(1, 0, 0, 2, 5, 6); const m = x.getTransform(); console.log(m.a, m.d, m.e, m.f); x.font = "20px monospace"; console.log(x.font); x.fillRect(NaN, 0, 5, 5); x.fillRect(Infinity, 0, 5, 5);
const again = { valueOf() { d.getContext("2d").fillRect(0, 0, 1, 1); return 1; } }; x.setTransform(1, 0, 0, 1, 0, 0); x.clearRect(0, 0, 40, 30); x.fillStyle = "#010203"; x.fillRect(again, 0, 3, 3); console.log(px(0, 0), px(2, 2)); for (let n = 0; n < 200; n++) document.createElement("canvas").getContext("2d"); console.log("end");
</script>` }
];
