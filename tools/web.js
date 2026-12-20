#!/usr/bin/env node
// Forth in a browser, on this computer only: node tools/web.js [port], then open what it prints.
// It gives out just the files the page needs. The two headers allow memory shared with a Worker.
const http = require('http'), fs = require('fs'), path = require('path'), root = path.join(__dirname, '..');
const port = +process.argv[2] || 8017, KIND = { '.html': 'text/html', '.js': 'text/javascript' };
http.createServer((q, a) => {
  const name = q.url.split('?')[0];
  if (name === '/') return a.writeHead(302, { Location: '/web-os/index.html' }).end();
  if (!/^\/(web-os\/[\w-]+\.(html|js)|vm\/js\.js|build\/js\.img)$/.test(name)) return a.writeHead(404).end();
  fs.readFile(root + name, (e, data) => e ? a.writeHead(404).end() : a.writeHead(200, {
    'Content-Type': KIND[path.extname(name)] || 'application/octet-stream', 'Cache-Control': 'no-store',
    'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' }).end(data));
}).listen(port, '127.0.0.1', () => console.log(`http://localhost:${port}/`));
