#!/usr/bin/env node
// Offline layout/paint of the optional page in build/wiki/page.html.
// wiki.js chrome | js | arm | compare [snapshot=before]
// WIKI_SECTIONS=1 also paints selected content sections. Build bootvm64 first for ARM.
// WIKI_FIXTURE=name uses a synthetic test/layout/name.htm instead of the saved page.
// WIKI_MATCHED_FONTS=1 uses the matched fonts from layout.js in a separate output folder.
require('./ends');
const fs = require('fs'), crypto = require('crypto');
const { run } = require('./paint.js'), { chrome, FILES, WORDS, packed, FACES } = require('./layout.js');
const fixture = process.env.WIKI_FIXTURE;
if (fixture && !/^[a-zA-Z0-9_-]+$/.test(fixture)) throw Error('Bad fixture name');
const matched = !!process.env.WIKI_MATCHED_FONTS;
const base = fixture ? `build/wiki-fixtures/${fixture}` : 'build/wiki';
const dir = matched ? `${base}/matched-fonts` : base;
const source = fixture ? `test/layout/${fixture}.htm` : `${base}/page.html`, widths = [360, 412], height = 640;
const sections = { infobox: '.infobox', toc: '#toc', heading: '.mw-heading', hatnote: '.hatnote', figure: 'figure', lists: 'ul', references: 'ol.references', navbox: '.navbox' };
const [mode, snapshot = 'before'] = process.argv.slice(2);
if (!fs.existsSync(source)) { console.log('skip: no saved page'); process.exit(0); }
if (!/^[a-zA-Z0-9_-]+$/.test(snapshot)) throw Error('Bad snapshot name');
const out = `${dir}/${snapshot}`;
fs.mkdirSync(out, { recursive: true });
// Number only opening tags, keeping comments, attribute strings and raw text intact.
let id = 0;
const html = fs.readFileSync(source, 'utf8').replace(/<!--[\s\S]*?-->|<(script|style|textarea|title)\b((?:"[^"]*"|'[^']*'|[^'">])*)>([\s\S]*?<\/\1\s*>)|<([a-z][\w:-]*)(?=[\s/>])((?:"[^"]*"|'[^']*'|[^'">])*)>/gi,
  (tag, raw, attrs, tail, name, other) => raw ? `<${raw} data-wiki-box="${++id}"${attrs}>${tail}` : name ? `<${name} data-wiki-box="${++id}"${other}>` : tag);
const hash = crypto.createHash('sha256').update(html + (matched ? FACES : '')).digest('hex');
const save = (file, value) => fs.writeFileSync(file, JSON.stringify(value, null, 1) + '\n');
const read = file => JSON.parse(fs.readFileSync(file));
const hex = n => n.toString(16).toUpperCase();

async function reference() {
  await chrome(async send => {
    await send('Network.enable');
    await send('Network.setBlockedURLs', { urls: ['http://*', 'https://*'] });
    await send('Emulation.setScriptExecutionDisabled', { value: true });
    for (const width of widths) {
      await send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
      const { frameTree } = await send('Page.getFrameTree');
      const page = matched ? (/<head\b/i.test(html) ? html.replace(/<head[^>]*>/i, m => m + `<style>${FACES}</style>`) : html.replace(/<title\b/i, `<style>${FACES}</style><title`)) : html;
      await send('Page.setDocumentContent', { frameId: frameTree.frame.id, html: page });
      const { result } = await send('Runtime.evaluate', { expression: `(async () => {
        ${matched ? "await document.fonts.load('20px T'); await document.fonts.load('20px M');" : ''}
        await document.fonts.ready;
        const boxes = [];
        for (const e of document.querySelectorAll('[data-wiki-box]')) {
          const s = getComputedStyle(e);
          if (!e.getClientRects().length || (s.display === 'inline' && e.tagName !== 'IMG')) continue;
          const r = e.getBoundingClientRect();
          boxes.push({ id: +e.dataset.wikiBox, tag: e.tagName.toLowerCase(), class: e.getAttribute('class') || '', domId: e.id, rect: [r.x, r.y, r.width, r.height] });
        }
        const anchors = {};
        for (const [name, selector] of Object.entries(${JSON.stringify(sections)})) {
          const e = document.querySelector(selector);
          if (e && e.getClientRects().length) anchors[name] = Math.max(0, Math.floor(e.getBoundingClientRect().top));
        }
        const root = document.documentElement;
        return { height: Math.max(root.getBoundingClientRect().height, root.scrollHeight > innerHeight ? root.scrollHeight : 0), boxes, anchors };
      })()`, returnByValue: true, awaitPromise: true });
      if (!result.value) throw Error('Chrome returned no boxes');
      save(`${dir}/chrome-${width}.json`, { hash, ...result.value });
      const shot = await send('Page.captureScreenshot', { format: 'png' });
      fs.writeFileSync(`${dir}/chrome-${width}.png`, Buffer.from(shot.data, 'base64'));
      for (const [name, y] of Object.entries(result.value.anchors)) {
        const crop = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y, width, height: 320, scale: 1 } });
        fs.writeFileSync(`${dir}/chrome-${width}-${name}.png`, Buffer.from(crop.data, 'base64'));
      }
      console.log(`Chrome ${width}: ${result.value.boxes.length} boxes, height ${result.value.height}`);
    }
  });
}

async function render(cpu) {
  // Supply the same character translations as the web-os browser, which loads
  // text.fth. Disk words are unused because all resources are offline.
  const setup = `${dir}/setup.fth`;
  fs.writeFileSync(setup, `HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: 2SWAP ROT >R ROT R> ; : BYTES> MOVE ; : BLANK ERASE ;
: INCLUDED 2DROP ; VARIABLE CWD VARIABLE WD VARIABLE BUF> : FOUND 2DROP 0 ; : PARENT ; : LOOKUP ; : FETCH ;
2D00000 DP !\n`);
  const files = [setup, 'web/url.fth', ...FILES.flatMap(f => f === 'web/letters.fth' ? ['web/text.fth', f] : [f]), 'web/paint.fth'];
  const bytes = Buffer.from(html), data = matched ? packed([html]) : Buffer.concat([Buffer.alloc(4), bytes]);
  if (!matched) data.writeUInt32LE(bytes.length);
  for (const w of widths) {
    const shots = process.env.WIKI_SECTIONS ? Object.entries(sections).map(([name, selector]) => `S" ${selector}" SELECT FIRST ?DUP IF NODE-Y 0 MAX S" ${name}" 140 WIKI-SHOT THEN`).join('\n  ') : '';
    const text = `${matched ? WORDS : ''}
: WIKI-REC ( rec -- ) DUP KIND-OF DUP 0= SWAP 2 = OR IF
  DUP NODE-AT S" data-wiki-box" ATTR-OF IF ." BOX " TYPE SPACE
    DUP X-OF . DUP Y-OF . DUP W-OF . H-OF . CR ELSE DROP THEN ELSE DROP THEN ;
: WIKI-SIX ( n digits -- ) FOR DUP R@ 1- 4 * RSHIFT F AND 41 + EMIT NEXT DROP ;
: WIKI-ALIKE ( a end -- a n ) OVER >R SWAP BEGIN 2DUP SWAP U< OVER R@ - 3FFC < AND IF DUP @ R@ @ = ELSE 0 THEN WHILE 4 + REPEAT NIP R> SWAP OVER - 2 RSHIFT ;
VARIABLE WIKI-Y VARIABLE WIKI-H
: WIKI-SHOT ( y a u h -- ) WIKI-H ! ROT WIKI-Y !
  ." PIXELS " TYPE SPACE DECIMAL WIKI-Y @ . WIKI-H @ . HEX CR
  2000000 ${hex(w * 4)} ${hex(w)} WIKI-H @ 0 WIKI-Y @ PAINT-TO
  2000000 BEGIN DUP 2000000 WIKI-H @ ${hex(w * 4)} * + U< WHILE
    DUP @ 6 WIKI-SIX 2000000 WIKI-H @ ${hex(w * 4)} * + WIKI-ALIKE DUP 3 WIKI-SIX 4 * + REPEAT DROP CR ." ENDPIXELS" CR ;
: WIKI-ALL ${matched ? 'FONTS PAGE' : 'DATA 4 + DATA @'} PARSE 1 ZOOM ! ${hex(w)} LAYOUT
  DECIMAL ." PAGE " PAGE-W . PAGE-H . CR ['] WIKI-REC FOR-BOXES HEX
  0 S" top" ${hex(height)} WIKI-SHOT
  ${shots}
  ." DONE" CR ;
WIKI-ALL BYE`;
    const runId = ['wiki', fixture, matched && 'matched', snapshot, w].filter(Boolean).join('-');
    const s = await run(cpu, runId, files, text, data, 180000);
    const page = s.match(/^PAGE (\d+) (\d+)/m), boxes = [...s.matchAll(/^BOX (\d+) (-?\d+) (-?\d+) (\d+) (\d+)/gm)].map(m => ({ id: +m[1], rect: m.slice(2).map(Number) }));
    if (!page || !s.includes('DONE')) throw Error(`${cpu} ${w} stopped: ${s.slice(-300)}`);
    save(`${out}/${cpu}-${w}.json`, { hash, height: +page[2], boxes });
    let top = false;
    for (const shot of s.matchAll(/^PIXELS (\w+) (\d+) (\d+) \n([^]*?)ENDPIXELS/gm)) {
      const [, name, , h, payload] = shot, encoded = payload.replace(/[^A-P]/g, '');
      const pix = Buffer.alloc(w * +h * 3); let at = 0;
      const num = t => [...t].reduce((n, c) => n * 16 + c.charCodeAt(0) - 65, 0);
      for (let i = 0; i < encoded.length; i += 9) {
        const b = num(encoded.slice(i, i + 2)), g = num(encoded.slice(i + 2, i + 4)), r = num(encoded.slice(i + 4, i + 6));
        for (let n = num(encoded.slice(i + 6, i + 9)); n > 0; n--) { pix[at++] = r; pix[at++] = g; pix[at++] = b; }
      }
      if (at !== pix.length) throw Error(`${cpu} ${w} ${name}: incomplete screenshot (${at} of ${pix.length} bytes)`);
      const suffix = name === 'top' ? '' : '-' + name;
      if (!suffix) top = true;
      fs.writeFileSync(`${out}/${cpu}-${w}${suffix}.ppm`, Buffer.concat([Buffer.from(`P6 ${w} ${h} 255\n`), pix]));
    }
    if (!top) throw Error(`${cpu} ${w}: missing top screenshot`);
    console.log(`${cpu} ${w}: ${boxes.length} boxes, height ${page[2]}`);
  }
}

function compare() {
  let failures = 0;
  for (const w of widths) {
    const file = `${dir}/chrome-${w}.json`;
    if (!fs.existsSync(file)) { console.log(`Chrome ${w}: pending`); failures++; continue; }
    const ref = read(file);
    if (ref.hash !== hash) throw Error('Chrome reference is stale');
    for (const cpu of ['js', 'arm']) {
      const local = `${out}/${cpu}-${w}.json`;
      if (!fs.existsSync(local)) { console.log(`${cpu} ${w}: pending`); failures++; continue; }
      const got = read(local);
      if (got.hash !== hash) throw Error('Local snapshot is stale');
      const byId = new Map();
      for (const b of got.boxes) { if (!byId.has(b.id)) byId.set(b.id, []); byId.get(b.id).push(b.rect); }
      const wrong = [], groups = {}, categories = {};
      const category = b => Object.entries(sections).find(([, selector]) => {
        if (selector === '#toc') return b.domId === 'toc';
        const [tag, cls] = selector.split('.');
        return (!tag || b.tag === tag) && (!cls || b.class.split(/\s+/).includes(cls));
      })?.[0];
      let near = 0, sizeNear = 0;
      for (const b of ref.boxes) {
        const rects = byId.get(b.id) || [], ok = rects.some(r => r.every((x, i) => Math.abs(x - b.rect[i]) <= 4));
        if (rects.some(r => r.slice(2).every((x, i) => Math.abs(x - b.rect[i + 2]) <= 4))) sizeNear++;
        const group = groups[b.tag] ??= [0, 0]; group[1]++; if (ok) { near++; group[0]++; } else wrong.push({ ...b, ours: rects });
        const name = category(b);
        if (name) { const g = categories[name] ??= [0, 0]; g[1]++; if (ok) g[0]++; }
      }
      const expected = new Set(ref.boxes.map(b => b.id));
      const extra = [...byId.keys()].filter(i => !expected.has(i));
      save(`${out}/${cpu}-${w}-diff.json`, { near, sizeNear, total: ref.boxes.length, groups, categories, wrong, extra });
      console.log(`${cpu} ${w}: ${near}/${ref.boxes.length} boxes within 4 px (${(100 * near / ref.boxes.length).toFixed(2)}%), sizes ${sizeNear}/${ref.boxes.length}, ${extra.length} additional IDs, height ${got.height} vs ${ref.height}`);
      failures += wrong.length + extra.length;
    }
  }
  if (process.env.WIKI_ASSERT && failures) throw Error(`${failures} box differences`);
}
(async () => {
  if (mode === 'chrome') await reference();
  else if (mode === 'arm' || mode === 'js') await render(mode);
  else if (mode === 'compare') compare();
  else throw Error('Use chrome, arm, js or compare');
})().catch(e => { console.error(e.message); process.exitCode = 1; });
