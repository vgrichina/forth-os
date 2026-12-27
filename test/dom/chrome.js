// What Chrome says of the pages, into chrome.json: node test/dom/chrome.js [page ..]   BROWSER=path of another one
const { spawn } = require('child_process'), http = require('http'), fs = require('fs'), os = require('os'), path = require('path');
const { entries, serve } = require('./server.js'), pages = require('./pages.js'), only = process.argv.slice(2), FILE = __dirname + '/chrome.json', sleep = ms => new Promise(ok => setTimeout(ok, ms));
const BROWSER = process.env.BROWSER || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
(async () => {
  const server = http.createServer(serve(entries(pages), () => server.address().port)).listen(0); await new Promise(ok => server.on('listening', ok));
  const port = server.address().port, dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dom-')), q = spawn(BROWSER, ['--headless=new', '--no-first-run', '--no-default-browser-check', '--lang=en-US', '--accept-lang=en-US', '--user-data-dir=' + dir, '--remote-debugging-port=0', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const away = () => { q.kill('SIGKILL'); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 9 }); }; process.on('exit', away); for (const s of ['SIGINT', 'SIGTERM']) process.on(s, () => process.exit(1));
  const url = await new Promise((ok, no) => { let s = ''; q.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/[^\s]+/); if (m) ok(m[0]); }); setTimeout(() => no(new Error('Chrome does not start')), 20000).unref(); });
  const ws = new WebSocket(url), wait = new Map(); let id = 0, seen; await new Promise(ok => ws.onopen = ok);
  ws.onmessage = m => { m = JSON.parse(m.data); if (!m.id) return seen?.(m); const w = wait.get(m.id); wait.delete(m.id); m.error ? w[1](new Error(m.error.message)) : w[0](m.result); };
  const raw = (method, params = {}, sessionId) => new Promise((ok, no) => { wait.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params, sessionId })); });
  const out = JSON.parse(fs.readFileSync(FILE)), text = a => a.type === 'object' && a.subtype === 'null' ? 'null' : a.type === 'undefined' ? 'undefined' : String(a.value ?? a.unserializableValue ?? a.description);
  for (const p of pages) { if (only.length && !only.includes(p.name)) continue;
    const { targetId } = await raw('Target.createTarget', { url: 'about:blank' }), { sessionId } = await raw('Target.attachToTarget', { targetId, flatten: true }), send = (m, a) => raw(m, a, sessionId), log = []; let loaded; const load = new Promise(ok => loaded = ok);
    seen = m => { if (m.sessionId !== sessionId) return; if (m.method === 'Runtime.consoleAPICalled') log.push(m.params.args.map(text).join(' ')); if (m.method === 'Page.loadEventFired') loaded();
      if (m.method === 'Runtime.exceptionThrown') { const d = m.params.exceptionDetails; log.push((d.text.includes('promise') ? 'Uncaught (in promise) ' : 'Uncaught ') + (d.exception?.description || d.text).split('\n')[0]); } };
    await send('Runtime.enable'); await send('Page.enable'); await send('Emulation.setDeviceMetricsOverride', { width: 360, height: 640, deviceScaleFactor: 1, mobile: true }); await send('Emulation.setTouchEmulationEnabled', { enabled: true }); await send('Emulation.setFocusEmulationEnabled', { enabled: true });
    await send('Page.navigate', { url: `http://127.0.0.1:${port}/${p.name}/` }); await load; await sleep(700);
    for (const [k, a, b] of p.act || []) if (k === 'tap') { await send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: a, y: b }] }); await send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await sleep(400); }
      else if (k === 'resize') { await send('Emulation.setDeviceMetricsOverride', { width: a, height: 640, deviceScaleFactor: 1, mobile: true }); await sleep(100); }
      else if (k === 'wait') await sleep(400);
      else {
        // Phone key actions represent a complete key stroke. CDP needs
        // the modifier transitions explicitly even when text is uppercase.
        const one = a.length === 1, code = { Enter: 13, Backspace: 8, Escape: 27, Tab: 9 }[a] || 8;
        const text = one ? a : a === 'Enter' ? '\r' : '', modifiers = /^[A-Z]$/.test(a) ? 8 : 0;
        const shift = { key: 'Shift', code: 'ShiftLeft', windowsVirtualKeyCode: 16, location: 1 };
        const o = { key: a, code: one ? 'Key' + a.toUpperCase() : a, modifiers, windowsVirtualKeyCode: one ? a.toUpperCase().charCodeAt(0) : code };
        if (modifiers) await send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...shift, modifiers });
        await send('Input.dispatchKeyEvent', { type: text ? 'keyDown' : 'rawKeyDown', ...o, ...text ? { text } : {} });
        await send('Input.dispatchKeyEvent', { type: 'keyUp', ...o });
        if (modifiers) await send('Input.dispatchKeyEvent', { type: 'keyUp', ...shift });
        await sleep(50);
      }
    const { result } = await send('Runtime.evaluate', { expression: 'document.documentElement.outerHTML' }); out[p.name] = JSON.parse(JSON.stringify({ log, tree: result.value }).replaceAll(':' + port, ':1234')); await raw('Target.closeTarget', { targetId }); }
  fs.writeFileSync(FILE, JSON.stringify(out, null, 1) + '\n'); process.exit();
})().catch(e => { console.error(e.message); process.exit(1); });
