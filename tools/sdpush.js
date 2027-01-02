#!/usr/bin/env node
// sdpush.js: stage persistent files & cached web apps onto Android /sdcard/forth-os/ via adb push.
// Forth OS reads /sdcard/forth-os/ strictly read-only via Android 8.1 FDE (phone/sdcard.fth).
//
// Usage:
//   node tools/sdpush.js ls [subpath]
//   node tools/sdpush.js push <local-file-or-dir> [remote-relpath]
//   node tools/sdpush.js sync <local-file> <ramdisk-path>       (pushes to /sdcard/forth-os/disk/<ramdisk-path>)
//   node tools/sdpush.js cache [--crawl] [--out <dir>] <url...> (fetches & packs SDW1 .web cache records)
//   node tools/sdpush.js rm <remote-relpath>

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');

const SD_ROOT = '/sdcard/forth-os';
const MAGIC = Buffer.from('SDW1', 'ascii');
const KEEP_HEADERS = new Set([
  'content-type',
  'access-control-allow-origin',
  'access-control-expose-headers',
  'cache-control',
  'etag',
  'last-modified',
]);

function adb(args, opts = {}) {
  return execFileSync('adb', args, { encoding: 'utf8', stdio: opts.stdio || 'pipe' });
}

function canonUrl(raw) {
  const u = new URL(raw);
  u.hash = '';
  return u.href;
}

function urlKey(raw) {
  return crypto.createHash('sha256').update(canonUrl(raw), 'utf8').digest('hex').slice(0, 16);
}

function packRecord({ status, finalUrl, headers, body }) {
  const urlBuf = Buffer.from(canonUrl(finalUrl), 'utf8');
  const hdrLines = [];
  for (const [k, v] of Object.entries(headers || {})) {
    const lk = k.toLowerCase();
    if (KEEP_HEADERS.has(lk) && v != null) hdrLines.push(`${lk}: ${String(v).replace(/[\r\n]+/g, ' ')}`);
  }
  const hdrBuf = Buffer.from(hdrLines.length ? hdrLines.join('\n') + '\n' : '', 'utf8');
  const head = Buffer.alloc(16);
  MAGIC.copy(head, 0);
  head.writeUInt32LE(status >>> 0, 4);
  head.writeUInt32LE(hdrBuf.length >>> 0, 8);
  head.writeUInt32LE(urlBuf.length >>> 0, 12);
  return Buffer.concat([head, urlBuf, hdrBuf, body]);
}

function extractLinks(baseUrl, contentType, text) {
  const found = new Set();
  const add = rel => {
    if (!rel || /^(data:|javascript:|mailto:|blob:|#)/i.test(rel)) return;
    try {
      const u = new URL(rel, baseUrl);
      if (u.protocol === 'http:' || u.protocol === 'https:') {
        u.hash = '';
        found.add(u.href);
      }
    } catch {}
  };
  if (/html/i.test(contentType)) {
    for (const m of text.matchAll(/<(?:script|img|source)\b[^>]*?\bsrc=["']([^"']+)["']/gi)) add(m[1]);
    for (const m of text.matchAll(/<link\b[^>]*?\bhref=["']([^"']+)["']/gi)) {
      if (!/rel=["'](?:preconnect|dns-prefetch|canonical|alternate)["']/i.test(m[0])) add(m[1]);
    }
  }
  if (/html|javascript/i.test(contentType)) {
    // Explicit same-origin asset references (wasm, js, css, roms, pak, json, png, svg)
    for (const m of text.matchAll(/["']((?:\/|\.\/|\.\.\/|https?:\/\/)[^"'`\s<>]{1,200}\.(?:js|mjs|css|wasm|nes|rom|pak|wad|bin|dat|json|png|jpg|webp|svg|ico|woff2?)(?:\?[^"'`\s<>]*)?)["']/gi)) {
      add(m[1]);
    }
    for (const m of text.matchAll(/fetch\(\s*["']([^"'`\s<>]+)["']/g)) add(m[1]);
  }
  return [...found];
}

async function fetchUrl(raw) {
  const res = await fetch(raw, {
    redirect: 'follow',
    headers: { 'user-agent': 'Mozilla/5.0' },
  });
  const buf = Buffer.from(await res.arrayBuffer());
  const headers = {};
  res.headers.forEach((v, k) => { headers[k.toLowerCase()] = v; });
  return {
    status: res.status,
    finalUrl: res.url || raw,
    headers,
    body: buf,
  };
}

function pushFile(localPath, remoteRel) {
  const cleanRel = remoteRel.replace(/^\/+/, '');
  const remotePath = `${SD_ROOT}/${cleanRel}`;
  const isDir = fs.statSync(localPath).isDirectory();
  const remoteDir = isDir ? remotePath : path.posix.dirname(remotePath);
  adb(['shell', 'mkdir', '-p', remoteDir]);
  if (isDir) {
    adb(['push', `${localPath}/.`, remotePath], { stdio: 'inherit' });
  } else {
    adb(['push', localPath, remotePath], { stdio: 'inherit' });
  }
  console.log(`pushed -> ${remotePath}`);
}

async function cmdCache(args) {
  let crawl = false;
  let outDir = null;
  let maxDepth = 2;
  const urls = [];
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--crawl') crawl = true;
    else if (args[i] === '--out') outDir = args[++i];
    else if (args[i] === '--depth') maxDepth = Number(args[++i] || 2);
    else urls.push(args[i]);
  }
  if (!urls.length) {
    console.error('Usage: node tools/sdpush.js cache [--crawl] [--out <dir>] <url...>');
    process.exit(1);
  }
  const stageDir = outDir ? path.resolve(outDir) : fs.mkdtempSync(path.join(os.tmpdir(), 'forth-sdweb-'));
  fs.mkdirSync(stageDir, { recursive: true });

  const seen = new Set();
  const origins = new Set(urls.map(u => new URL(u).origin));
  const queue = urls.map(u => ({ url: canonUrl(u), depth: 0 }));
  const indexLines = [];
  let totalBytes = 0;

  while (queue.length) {
    const { url, depth } = queue.shift();
    if (seen.has(url)) continue;
    seen.add(url);
    process.stdout.write(`fetch ${url} ... `);
    let rec;
    try {
      rec = await fetchUrl(url);
    } catch (e) {
      console.log(`ERROR: ${e.message}`);
      continue;
    }
    const packed = packRecord(rec);
    const k1 = urlKey(url);
    fs.writeFileSync(path.join(stageDir, `${k1}.web`), packed);
    const k2 = urlKey(rec.finalUrl);
    if (k2 !== k1) fs.writeFileSync(path.join(stageDir, `${k2}.web`), packed);
    totalBytes += packed.length;
    console.log(`${rec.status} (${rec.body.length} B -> ${k1}.web)`);
    indexLines.push(`${k1}.web\t${rec.status}\t${rec.body.length}\t${url}`);

    if (crawl && depth < maxDepth && rec.status >= 200 && rec.status < 300) {
      const ct = rec.headers['content-type'] || '';
      if (/html|javascript|css/i.test(ct) && rec.body.length < 2 * 1024 * 1024) {
        const text = rec.body.toString('utf8');
        for (const nextUrl of extractLinks(rec.finalUrl, ct, text)) {
          if (origins.has(new URL(nextUrl).origin) && !seen.has(nextUrl)) {
            queue.push({ url: nextUrl, depth: depth + 1 });
          }
        }
      }
    }
  }

  fs.writeFileSync(path.join(stageDir, 'index.txt'), indexLines.join('\n') + '\n');
  console.log(`packed ${indexLines.length} URL(s), ${(totalBytes / 1024).toFixed(1)} KiB total`);

  if (!outDir) {
    adb(['shell', 'mkdir', '-p', `${SD_ROOT}/web`]);
    for (const f of fs.readdirSync(stageDir)) {
      adb(['push', path.join(stageDir, f), `${SD_ROOT}/web/${f}`]);
    }
    fs.rmSync(stageDir, { recursive: true, force: true });
    console.log(`pushed ${indexLines.length} cached record(s) -> ${SD_ROOT}/web/`);
  } else {
    console.log(`written to ${stageDir}`);
  }
}

async function main() {
  const [cmd, ...rest] = process.argv.slice(2);
  if (!cmd || cmd === '-h' || cmd === '--help') {
    console.log([
      'Usage:',
      '  node tools/sdpush.js ls [subpath]',
      '  node tools/sdpush.js push <local-file-or-dir> [remote-relpath]',
      '  node tools/sdpush.js sync <local-file> <ramdisk-path>',
      '  node tools/sdpush.js cache [--crawl] [--out <dir>] <url...>',
      '  node tools/sdpush.js rm <remote-relpath>',
    ].join('\n'));
    return;
  }
  if (cmd === 'ls') {
    const sub = rest[0] ? `${SD_ROOT}/${rest[0].replace(/^\/+/, '')}` : SD_ROOT;
    adb(['shell', 'mkdir', '-p', SD_ROOT]);
    process.stdout.write(adb(['shell', 'ls', '-laR', sub]));
  } else if (cmd === 'push') {
    if (!rest[0]) throw new Error('push requires <local-file-or-dir>');
    const local = path.resolve(rest[0]);
    const rel = rest[1] || path.basename(local);
    pushFile(local, rel);
  } else if (cmd === 'sync') {
    if (!rest[0] || !rest[1]) throw new Error('sync requires <local-file> <ramdisk-path>');
    pushFile(path.resolve(rest[0]), `disk/${rest[1].replace(/^\/+/, '')}`);
  } else if (cmd === 'cache') {
    await cmdCache(rest);
  } else if (cmd === 'rm') {
    if (!rest[0]) throw new Error('rm requires <remote-relpath>');
    const rel = rest[0].replace(/^\/+/, '');
    if (!rel || rel.includes('..')) throw new Error('refusing unsafe path');
    adb(['shell', 'rm', '-rf', `${SD_ROOT}/${rel}`], { stdio: 'inherit' });
    console.log(`removed ${SD_ROOT}/${rel}`);
  } else {
    throw new Error(`unknown command: ${cmd}`);
  }
}

if (require.main === module) {
  main().catch(err => {
    console.error(err.message || err);
    process.exit(1);
  });
}

module.exports = { canonUrl, urlKey, packRecord, extractLinks };
