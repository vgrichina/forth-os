// The pages of test/dom.js as a server has them, for Chrome and for the box. A file is a text or { status, heads, type, body };
// $H in a line of the head is where the page is, $O the same place under another name
const TYPES = { js: 'text/javascript', json: 'application/json', html: 'text/html; charset=utf-8', htm: 'text/html; charset=utf-8', txt: 'text/plain; charset=utf-8', png: 'image/png', svg: 'image/svg+xml' };
exports.entries = pages => { const all = new Map(); for (const p of pages) { all.set(p.name + '/', { status: 200, type: 'html', body: p.html }); for (const [n, f] of Object.entries(p.files || {})) all.set(p.name + '/' + n, { status: 200, type: n.split('.').pop(), ...typeof f === 'string' ? { body: f } : f }); } return all; };
const head = (e, host) => { const h = { 'Content-Type': TYPES[e.type] || 'text/plain', ...e.heads }; for (const k in h) h[k] = h[k].replaceAll('$H', host).replaceAll('$O', host.replace('127.0.0.1', 'localhost')); return h; };
exports.bytes = e => { const b = Buffer.from(e.body || ''), h = { ...head(e, '127.0.0.1:1234'), 'Content-Length': String(b.length) }; return Buffer.concat([Buffer.from(`HTTP/1.1 ${e.status} X\r\n` + Object.entries(h).map(([k, v]) => `${k}: ${v}\r\n`).join('') + '\r\n'), b]); };
exports.serve = (all, port) => (q, r) => { const name = q.url.split('?')[0].slice(1), b = []; q.on('data', d => b.push(d)).on('end', () => {
  if (name.endsWith('/echo')) { r.writeHead(200, { 'Content-Type': 'text/plain', 'Access-Control-Allow-Origin': '*' }); let s = `${q.method} ${q.url} HTTP/1.1\r\n`; for (let i = 0; i < q.rawHeaders.length; i += 2) s += q.rawHeaders[i] + ': ' + q.rawHeaders[i + 1] + '\r\n'; return r.end(Buffer.concat([Buffer.from(s + '\r\n'), ...b])); }
  const e = all.get(name); if (!e || q.method === 'OPTIONS') { r.writeHead(404); return r.end(); }
  setTimeout(() => { r.writeHead(e.status, head(e, '127.0.0.1:' + port())); r.end(e.body || ''); }, name.includes('slow') ? 3000 : 0); }); };
