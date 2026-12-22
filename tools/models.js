#!/usr/bin/env node
// models.js line file licence [address]   the line of web/models.txt for a file; what tools/weights.js wrote says its name itself
// models.js serve folder [port]           gives the phone the files of a folder over the local network, also from the middle:
//                                         /name is name or name.anything there. On the phone: FROM http://this.computer:8000/
const fs = require('fs'), path = require('path'), http = require('http'), crypto = require('crypto');
function line(file, licence, url = '-') {
  const b = fs.readFileSync(file), s = (p, n) => b.toString('latin1', p, p + n).replace(/\0.*$/s, '').trim().replace(/\s+/g, ',') || '-', own = b.toString('latin1', 0, 4) === 'FWTS';
  const [name, version, languages, kind] = own ? [s(48, 32), s(80, 16), s(96, 16), s(112, 16)] : [path.basename(file).replace(/\.\w+$/, ''), '1', '-', 'raw'];
  return [name.padEnd(17), version.padEnd(8), languages.padEnd(10), kind.padEnd(6), String(b.length).padEnd(9), crypto.createHash('sha256').update(b).digest('hex') + ' ', licence.padEnd(11), url].join(' ');
}
const serve = folder => http.createServer((q, r) => {
  const name = path.basename(decodeURIComponent(q.url.split('?')[0])), f = fs.readdirSync(folder).find(x => x === name || x.replace(/\.\w+$/, '') === name);
  if (!f || f[0] === '.' || !fs.statSync(path.join(folder, f)).isFile()) { r.writeHead(404); return r.end('no such file'); }
  const size = fs.statSync(path.join(folder, f)).size, m = (q.headers.range || '').match(/^bytes=(\d+)-$/), from = m ? +m[1] : 0;
  if (from >= size) { r.writeHead(416, { 'Content-Range': `bytes */${size}` }); return r.end(); }
  r.writeHead(m ? 206 : 200, { 'Content-Length': size - from, 'Accept-Ranges': 'bytes', ...m && { 'Content-Range': `bytes ${from}-${size - 1}/${size}` } });
  const t = Date.now(); fs.createReadStream(path.join(folder, f), { start: from }).on('error', () => r.destroy()).pipe(r);
  r.on('close', () => console.log(`${f} from ${from}: ${r.writableFinished ? 'all' : 'broken off'}, ${((Date.now() - t) / 1000).toFixed(1)} s`));
});
module.exports = { line, serve };
if (require.main === module) { const [what, a, b, c] = process.argv.slice(2);
  if (what === 'line') console.log(line(a, b || '?', c));
  else if (what === 'serve') serve(a).listen(+b || 8000, () => { for (const i of Object.values(require('os').networkInterfaces()).flat()) if (i.family === 'IPv4' && !i.internal) console.log(`FROM http://${i.address}:${+b || 8000}/`); });
  else console.log(fs.readFileSync(__filename, 'utf8').split('\n').slice(1, 4).join('\n')); }
