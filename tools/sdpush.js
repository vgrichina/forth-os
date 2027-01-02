#!/usr/bin/env node
// sdpush.js: stage persistent files & cached web apps onto Android /sdcard/forth-os/ via adb push.
// Forth OS reads /sdcard/forth-os/ strictly read-only via Android 8.1 FDE (phone/sdcard.fth).
//
// Usage:
//   node tools/sdpush.js ls [subpath]
//   node tools/sdpush.js push <local-file-or-dir> [remote-relpath]
//   node tools/sdpush.js sync <local-file> <ramdisk-path>       (pushes to /sdcard/forth-os/disk/<ramdisk-path>)
//   node tools/sdpush.js cache [--crawl] [--depth <n>] [--concurrency <n>] [--out <dir>] [--no-push] [--force] <url...>
//   node tools/sdpush.js rm <remote-relpath>

const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const vm = require('vm');
const { execFileSync } = require('child_process');

const SD_ROOT = '/sdcard/forth-os';
const MAGIC = Buffer.from('SDW1', 'ascii');
const ASSET_PART_SIZE = 10 * 1024 * 1024;
const DEFAULT_CONCURRENCY = 6;
const KEEP_HEADERS = new Set([
  'content-type',
  'access-control-allow-origin',
  'access-control-expose-headers',
  'cache-control',
  'etag',
  'last-modified',
]);

const WINE_BITMAP_FONTS = [
  'fonts/System.fon',
  'fonts/MSSansSerif.fon',
  'fonts/Fixedsys.fon',
  'fonts/Courier.fon',
  'fonts/Terminal.fon',
];

const SKIP_LINK_CRAWL_SUFFIXES = [
  '/lib/apps.js',
  '/lib/app-file-sizes.generated.js',
  '/lib/app-icon-manifest.json',
  '/lib/dll-registry.js',
];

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

function wineVersionedUrl(source, version) {
  const sep = source.includes('?') ? '&' : '?';
  return `${source}${sep}v=${encodeURIComponent(String(version || 'dev'))}`;
}

function assetPartUrl(rawUrl, index) {
  const match = String(rawUrl).match(/^([^?#]*)(.*)$/);
  return `${match[1]}.part${String(index).padStart(3, '0')}${match[2]}`;
}

function isSplitPartCandidate(rawUrl) {
  try {
    const pathname = new URL(rawUrl).pathname;
    if (!pathname || pathname === '/' || pathname.endsWith('/')) return false;
    if (/\.html?$/i.test(pathname)) return false;
    if (/\.part\d{3}$/i.test(pathname)) return false;
    return true;
  } catch {
    return false;
  }
}

function shouldSkipGenericCrawl(rawUrl) {
  try {
    const pathname = new URL(rawUrl).pathname.toLowerCase();
    return SKIP_LINK_CRAWL_SUFFIXES.some(suffix => pathname.endsWith(suffix));
  } catch {
    return false;
  }
}

function isPeBinaryUrl(rawUrl) {
  try {
    return /\.(?:exe|dll)$/i.test(new URL(rawUrl).pathname);
  } catch {
    return false;
  }
}

function extractWineRuntimeScripts(htmlText) {
  const match = htmlText.match(/\bWINE_RUNTIME_SCRIPTS\s*=\s*Object\.freeze\(\s*(\[[\s\S]*?\])\s*\)/);
  if (!match) return null;
  try {
    const list = vm.runInNewContext(`(${match[1]})`, Object.create(null), { timeout: 1000 });
    if (!Array.isArray(list)) return null;
    return Array.from(list).filter(item => typeof item === 'string' && item.length > 0);
  } catch {
    return null;
  }
}

function parseWineBuildVersion(jsText) {
  if (typeof jsText === 'string' && jsText.trim()) {
    try {
      const ctx = vm.createContext({ window: {} });
      vm.runInContext(jsText, ctx, { timeout: 1000 });
      if (ctx.window && ctx.window.WINE_BUILD) return String(ctx.window.WINE_BUILD);
    } catch {}
    const m = jsText.match(/\bWINE_BUILD\s*=\s*["']([^"']+)["']/);
    if (m && m[1]) return m[1];
  }
  return 'dev';
}

function parseWineApps(jsText, appIds) {
  const out = [];
  const added = new Set();
  const add = rel => {
    if (typeof rel !== 'string' || !rel || added.has(rel)) return;
    added.add(rel);
    out.push(rel);
  };
  try {
    const ctx = vm.createContext({ window: {} });
    vm.runInContext(jsText, ctx, { timeout: 2000 });
    const apps = ctx.window && ctx.window.wineApps && ctx.window.wineApps.APPS;
    if (!apps || typeof apps !== 'object') return out;
    for (const appId of appIds) {
      const app = apps[appId];
      if (!app || typeof app !== 'object') continue;
      add(app.exe);
      add(app.iconFile);
      if (Array.isArray(app.dlls)) {
        for (const item of app.dlls) {
          add(typeof item === 'string' ? item : item && item.url);
        }
      }
      if (Array.isArray(app.files)) {
        for (const item of app.files) {
          add(typeof item === 'string' ? item : item && item.url);
        }
      }
    }
  } catch {}
  return out;
}

function parseWineDllRegistry(jsText) {
  const result = {};
  try {
    const ctx = vm.createContext({ window: {}, module: { exports: {} } });
    vm.runInContext(
      `${jsText}\n;if (typeof DLL_PATHS !== 'undefined') globalThis.__DLL_PATHS = DLL_PATHS;`,
      ctx,
      { timeout: 2000 }
    );
    const raw =
      (ctx.dllRegistry && ctx.dllRegistry.DLL_PATHS) ||
      (ctx.window && ctx.window.dllRegistry && ctx.window.dllRegistry.DLL_PATHS) ||
      (ctx.window && ctx.window.DLL_PATHS) ||
      (ctx.module && ctx.module.exports && ctx.module.exports.DLL_PATHS) ||
      ctx.__DLL_PATHS;
    if (raw && typeof raw === 'object') {
      for (const [k, v] of Object.entries(raw)) {
        if (typeof k === 'string' && typeof v === 'string' && k && v) {
          result[k.toLowerCase()] = v;
        }
      }
    }
  } catch {}
  return result;
}

function extractFontSubsets(jsonText) {
  const out = [];
  const added = new Set();
  try {
    const data = JSON.parse(jsonText);
    for (const face of Array.isArray(data && data.faces) ? data.faces : []) {
      if (!face || !face.styles || typeof face.styles !== 'object') continue;
      for (const style of Object.keys(face.styles)) {
        const file = face.styles[style];
        if (typeof file !== 'string' || !file) continue;
        const basename = file.slice(file.lastIndexOf('/') + 1);
        if (!basename) continue;
        const rel = `subset/${basename}`;
        if (!added.has(rel)) {
          added.add(rel);
          out.push(rel);
        }
      }
    }
  } catch {}
  return out;
}

function findPeImportedDlls(buf, dllPathsMap) {
  if (!buf || !buf.length || !dllPathsMap) return [];
  const entries = dllPathsMap instanceof Map ? [...dllPathsMap.entries()] : Object.entries(dllPathsMap);
  if (!entries.length) return [];
  const lower = buf.toString('latin1').toLowerCase();
  const hits = [];
  const seenTargets = new Set();
  for (const [rawName, target] of entries) {
    const name = rawName.toLowerCase();
    if (!lower.includes(name)) continue;
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    if (new RegExp(`(?<![a-z0-9_])${escaped}(?![a-z0-9_])`).test(lower)) {
      if (!seenTargets.has(target)) {
        seenTargets.add(target);
        hits.push(target);
      }
    }
  }
  return hits;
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

function listRemoteWebSizes(remoteDir) {
  const sizes = new Map();
  let out;
  try {
    out = adb(['shell', 'ls', '-l', remoteDir]);
  } catch {
    return sizes;
  }
  for (const line of out.split(/\r?\n/)) {
    const m = line.match(/\s(\d+)\s+\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}\s+([0-9a-f]{16}\.web)\s*$/);
    if (m) sizes.set(m[2], Number(m[1]));
  }
  return sizes;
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

async function crawlAndPack({
  urls,
  crawl = false,
  maxDepth = 2,
  concurrency = DEFAULT_CONCURRENCY,
  stageDir,
  partSize = ASSET_PART_SIZE,
  quiet = false,
}) {
  fs.mkdirSync(stageDir, { recursive: true });
  const maxWorkers = Math.max(1, Number.isFinite(concurrency) ? Math.floor(concurrency) : DEFAULT_CONCURRENCY);

  const seen = new Set();
  const origins = new Set(urls.map(u => new URL(u).origin));
  const requestedApps = new Set();
  const seedUrls = new Set();
  for (const raw of urls) {
    const u = new URL(raw);
    for (const appId of u.searchParams.getAll('app')) {
      if (appId) requestedApps.add(appId);
    }
    seedUrls.add(canonUrl(raw));
  }

  const queue = [];
  const indexLines = [];
  const savedKeys = new Map();
  const buildVersionPromises = new Map();
  const dllRegistryMap = new Map();
  const pendingBinaries = [];
  let dllRegistryLoaded = false;
  let totalBytes = 0;
  let pumpFn = null;

  const log = msg => {
    if (!quiet) console.log(msg);
  };

  function saveRecord(url, rec, { isCore = false } = {}) {
    const packed = packRecord(rec);
    const k1 = urlKey(url);
    const f1 = `${k1}.web`;
    fs.writeFileSync(path.join(stageDir, f1), packed);
    savedKeys.set(f1, { size: packed.length, url, isCore });
    const k2 = urlKey(rec.finalUrl);
    if (k2 !== k1) {
      const f2 = `${k2}.web`;
      fs.writeFileSync(path.join(stageDir, f2), packed);
      savedKeys.set(f2, { size: packed.length, url: rec.finalUrl, isCore });
    }
    totalBytes += packed.length;
    indexLines.push(`${f1}\t${rec.status}\t${rec.body.length}\t${url}`);
    log(`fetch ${url} -> ${rec.status} (${rec.body.length} B -> ${f1})`);
    return { k1, packed };
  }

  function enqueue(rawUrl, depth, bypassDepth = false) {
    let url;
    try {
      url = canonUrl(rawUrl);
    } catch {
      return false;
    }
    if (!origins.has(new URL(url).origin)) return false;
    if (seen.has(url)) return false;
    if (!bypassDepth && depth > maxDepth) return false;
    seen.add(url);
    queue.push({ url, depth, bypassDepth });
    if (pumpFn) pumpFn();
    return true;
  }

  function getBuildVersion(baseUrl) {
    const buildInfoUrl = canonUrl(new URL('build-info.js', baseUrl).href);
    if (buildVersionPromises.has(buildInfoUrl)) {
      return buildVersionPromises.get(buildInfoUrl);
    }
    seen.add(buildInfoUrl);
    const promise = (async () => {
      try {
        const biRec = await fetchUrl(buildInfoUrl);
        saveRecord(buildInfoUrl, biRec, { isCore: true });
        if (biRec.status >= 200 && biRec.status < 300) {
          return parseWineBuildVersion(biRec.body.toString('utf8'));
        }
      } catch (e) {
        log(`fetch ${buildInfoUrl} -> ERROR: ${e.message}`);
      }
      return 'dev';
    })();
    buildVersionPromises.set(buildInfoUrl, promise);
    return promise;
  }

  async function probeSplitParts(baseUrl) {
    const p0Url = canonUrl(assetPartUrl(baseUrl, 0));
    if (seen.has(p0Url)) return;
    seen.add(p0Url);
    let p0Rec;
    try {
      p0Rec = await fetchUrl(p0Url);
    } catch (e) {
      log(`probe ${p0Url} -> ERROR: ${e.message}`);
      return;
    }
    if (p0Rec.status !== 200) return;
    saveRecord(p0Url, p0Rec);
    if (p0Rec.body.length < partSize) return;

    for (let idx = 1; ; idx++) {
      const pUrl = canonUrl(assetPartUrl(baseUrl, idx));
      if (seen.has(pUrl)) break;
      seen.add(pUrl);
      let pRec;
      try {
        pRec = await fetchUrl(pUrl);
      } catch (e) {
        log(`fetch ${pUrl} -> ERROR: ${e.message}`);
        break;
      }
      saveRecord(pUrl, pRec);
      if (pRec.status === 404 || pRec.status < 200 || pRec.status >= 300) break;
      if (pRec.body.length < partSize) break;
    }
  }

  async function processItem({ url, depth }) {
    let rec;
    try {
      rec = await fetchUrl(url);
    } catch (e) {
      log(`fetch ${url} -> ERROR: ${e.message}`);
      return;
    }
    saveRecord(url, rec, { isCore: seedUrls.has(url) });

    if (!crawl) return;

    // 404 on a non-HTML asset URL: probe .part000..partNNN split-asset chain
    if (rec.status === 404 && isSplitPartCandidate(url)) {
      await probeSplitParts(url);
      return;
    }

    if (rec.status < 200 || rec.status >= 300) return;

    const ct = rec.headers['content-type'] || '';
    const pathname = new URL(rec.finalUrl).pathname.toLowerCase();

    // 1. Wine app HTML detection: fetch build-info.js, versioned runtime scripts, and core runtime assets
    if (/html/i.test(ct)) {
      const text = rec.body.toString('utf8');
      const runtimeScripts = extractWineRuntimeScripts(text);
      if (runtimeScripts) {
        const version = await getBuildVersion(rec.finalUrl);
        for (const scriptPath of runtimeScripts) {
          enqueue(new URL(wineVersionedUrl(scriptPath, version), rec.finalUrl).href, depth + 1, true);
        }
        const coreAssets = [
          wineVersionedUrl('build/wine-assembly.wasm', version),
          wineVersionedUrl('build/wine-assembly.compat.wasm', version),
          wineVersionedUrl('src/api_table.json', version),
          wineVersionedUrl('fonts/substitutions.json', version),
          'lib/app-icon-manifest.json',
          ...WINE_BITMAP_FONTS,
        ];
        for (const assetRel of coreAssets) {
          enqueue(new URL(assetRel, rec.finalUrl).href, depth + 1, true);
        }
      }
      if (depth < maxDepth && !shouldSkipGenericCrawl(rec.finalUrl) && rec.body.length < 2 * 1024 * 1024) {
        for (const nextUrl of extractLinks(rec.finalUrl, ct, text)) {
          enqueue(nextUrl, depth + 1, false);
        }
      }
      return;
    }

    // 2. Wine font substitutions manifest -> enqueue fonts/subset/<basename>
    if (pathname.endsWith('/fonts/substitutions.json')) {
      for (const rel of extractFontSubsets(rec.body.toString('utf8'))) {
        enqueue(new URL(rel, rec.finalUrl).href, depth + 1, true);
      }
      return;
    }

    // 3. Wine app registry -> parse via vm and enqueue ONLY requested ?app=<id> assets
    if (pathname.endsWith('/lib/apps.js')) {
      if (requestedApps.size > 0) {
        const appBase = new URL('../', rec.finalUrl).href;
        for (const rel of parseWineApps(rec.body.toString('utf8'), requestedApps)) {
          enqueue(new URL(rel, appBase).href, depth + 1, true);
        }
      }
      return;
    }

    // 4. Wine DLL registry -> parse DLL_PATHS via vm and scan any already-fetched PE binaries
    if (pathname.endsWith('/lib/dll-registry.js')) {
      const parsed = parseWineDllRegistry(rec.body.toString('utf8'));
      const dllBase = new URL('../', rec.finalUrl).href;
      for (const [dllName, relPath] of Object.entries(parsed)) {
        dllRegistryMap.set(dllName, canonUrl(new URL(relPath, dllBase).href));
      }
      dllRegistryLoaded = true;
      while (pendingBinaries.length) {
        const bin = pendingBinaries.shift();
        for (const dllUrl of findPeImportedDlls(bin.body, dllRegistryMap)) {
          enqueue(dllUrl, depth + 1, true);
        }
      }
      return;
    }

    // 5. PE binary (.exe / .dll) -> scan imports against DLL_PATHS recursively
    if (isPeBinaryUrl(rec.finalUrl)) {
      if (dllRegistryLoaded) {
        for (const dllUrl of findPeImportedDlls(rec.body, dllRegistryMap)) {
          enqueue(dllUrl, depth + 1, true);
        }
      } else {
        pendingBinaries.push({ url: rec.finalUrl, body: rec.body });
      }
      return;
    }

    // 6. Generic same-origin HTML/JS/CSS link crawling (skipping huge Wine registries)
    if (depth < maxDepth && !shouldSkipGenericCrawl(rec.finalUrl)) {
      if (/html|javascript|css/i.test(ct) && rec.body.length < 2 * 1024 * 1024) {
        const text = rec.body.toString('utf8');
        for (const nextUrl of extractLinks(rec.finalUrl, ct, text)) {
          enqueue(nextUrl, depth + 1, false);
        }
      }
    }
  }

  for (const u of urls) {
    enqueue(u, 0, true);
  }

  let active = 0;
  await new Promise((resolve, reject) => {
    let finished = false;
    const pump = () => {
      if (finished) return;
      while (active < maxWorkers && queue.length > 0) {
        const item = queue.shift();
        active++;
        processItem(item).then(() => {
          active--;
          if (queue.length > 0) {
            pump();
          } else if (active === 0 && !finished) {
            finished = true;
            resolve();
          }
        }, err => {
          if (!finished) {
            finished = true;
            reject(err);
          }
        });
      }
      if (active === 0 && queue.length === 0 && !finished) {
        finished = true;
        resolve();
      }
    };
    pumpFn = pump;
    pump();
  });

  fs.writeFileSync(path.join(stageDir, 'index.txt'), indexLines.join('\n') + '\n');
  log(`packed ${indexLines.length} URL(s), ${(totalBytes / 1024).toFixed(1)} KiB total`);

  return {
    stageDir,
    indexLines,
    totalBytes,
    savedKeys,
    count: indexLines.length,
  };
}

function parseCacheArgs(args) {
  let crawl = false;
  let outDir = null;
  let noPush = false;
  let forcePush = false;
  let maxDepth = 2;
  let concurrency = DEFAULT_CONCURRENCY;
  const urls = [];

  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === '--crawl') crawl = true;
    else if (a === '--no-push') noPush = true;
    else if (a === '--force') forcePush = true;
    else if (a === '--out') outDir = args[++i];
    else if (a.startsWith('--out=')) outDir = a.slice('--out='.length);
    else if (a === '--depth') maxDepth = Number(args[++i] || 2);
    else if (a.startsWith('--depth=')) maxDepth = Number(a.slice('--depth='.length) || 2);
    else if (a === '--concurrency') concurrency = Number(args[++i] || DEFAULT_CONCURRENCY);
    else if (a.startsWith('--concurrency=')) concurrency = Number(a.slice('--concurrency='.length) || DEFAULT_CONCURRENCY);
    else urls.push(a);
  }
  return { crawl, outDir, noPush, forcePush, maxDepth, concurrency, urls };
}

async function cmdCache(args) {
  const { crawl, outDir, noPush, forcePush, maxDepth, concurrency, urls } = parseCacheArgs(args);
  if (!urls.length) {
    console.error('Usage: node tools/sdpush.js cache [--crawl] [--depth <n>] [--concurrency <n>] [--out <dir>] [--no-push] [--force] <url...>');
    process.exit(1);
  }

  const stageDir = outDir ? path.resolve(outDir) : fs.mkdtempSync(path.join(os.tmpdir(), 'forth-sdweb-'));
  const result = await crawlAndPack({
    urls,
    crawl,
    maxDepth,
    concurrency,
    stageDir,
  });

  const shouldPush = !outDir && !noPush;
  if (shouldPush) {
    const remoteWebDir = `${SD_ROOT}/web`;
    adb(['shell', 'mkdir', '-p', remoteWebDir]);
    const existing = forcePush ? new Map() : listRemoteWebSizes(remoteWebDir);
    let skipped = 0;
    let pushed = 0;
    for (const [fname, info] of result.savedKeys.entries()) {
      if (!forcePush && !info.isCore && existing.get(fname) === info.size) {
        fs.unlinkSync(path.join(stageDir, fname));
        skipped++;
      } else {
        pushed++;
      }
    }
    adb(['push', `${stageDir}/.`, remoteWebDir], { stdio: 'inherit' });
    fs.rmSync(stageDir, { recursive: true, force: true });
    console.log(`pushed ${pushed} cached record(s) (${skipped} unchanged skipped) -> ${remoteWebDir}/`);
  } else {
    console.log(`written to ${stageDir}`);
  }
  return result;
}

async function main() {
  const [cmd, ...rest] = process.argv.slice(2);
  if (!cmd || cmd === '-h' || cmd === '--help') {
    console.log([
      'Usage:',
      '  node tools/sdpush.js ls [subpath]',
      '  node tools/sdpush.js push <local-file-or-dir> [remote-relpath]',
      '  node tools/sdpush.js sync <local-file> <ramdisk-path>',
      '  node tools/sdpush.js cache [--crawl] [--depth <n>] [--concurrency <n>] [--out <dir>] [--no-push] [--force] <url...>',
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

module.exports = {
  ASSET_PART_SIZE,
  WINE_BITMAP_FONTS,
  canonUrl,
  urlKey,
  packRecord,
  extractLinks,
  wineVersionedUrl,
  assetPartUrl,
  isSplitPartCandidate,
  shouldSkipGenericCrawl,
  extractWineRuntimeScripts,
  parseWineBuildVersion,
  parseWineApps,
  parseWineDllRegistry,
  extractFontSubsets,
  findPeImportedDlls,
  parseCacheArgs,
  crawlAndPack,
};
