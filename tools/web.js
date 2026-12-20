#!/usr/bin/env node
// Forth in a browser, on this computer only: node tools/web.js [port] [bare], then open what it prints.
// It gives out just the files of build/page, see web-os/build.sh. With `bare` it does not send the two
// headers that allow memory shared with a Worker, as a plain server: web-os/sw.js then adds them.
const http = require('http'), fs = require('fs'), path = require('path'), root = path.join(__dirname, '../build/page');
const port = +(process.argv[2] ?? 8017), KIND = { '.html': 'text/html', '.js': 'text/javascript' };
const headers = process.argv[3] === 'bare' ? {} : { 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' };
const server = http.createServer((q, a) => {
  const name = q.url.split('?')[0].replace(/^\/$/, '/index.html');
  if (name === '/web-os/index.html') return a.writeHead(302, { Location: '/' }).end();
  if (!/^\/[\w-]+\.(html|js|img)$/.test(name)) return a.writeHead(404).end();
  fs.readFile(root + name, (e, data) => e ? a.writeHead(404).end() : a.writeHead(200, {
    'Content-Type': KIND[path.extname(name)] || 'application/octet-stream', 'Cache-Control': 'no-store', ...headers }).end(data));
}).listen(port, '127.0.0.1', () => console.log(`http://localhost:${server.address().port}/`));
