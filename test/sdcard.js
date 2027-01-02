#!/usr/bin/env node
// Unit & integration tests for phone/sdcard.fth, web/http.fth cache hook, and tools/sdpush.js.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const { execFile, spawnSync } = require('node:child_process');
const { promisify } = require('node:util');
const execFileAsync = promisify(execFile);
const mac = require('../mac/build');
const sdpush = require('../tools/sdpush');

process.chdir(path.join(__dirname, '..'));

function unpackRecord(buf) {
  assert.equal(buf.subarray(0, 4).toString('ascii'), 'SDW1');
  const status = buf.readUInt32LE(4);
  const hlen = buf.readUInt32LE(8);
  const ulen = buf.readUInt32LE(12);
  const url = buf.subarray(16, 16 + ulen).toString('utf8');
  const headers = buf.subarray(16 + ulen, 16 + ulen + hlen).toString('utf8');
  const body = buf.subarray(16 + ulen + hlen);
  return { status, url, headers, body };
}

async function runTests() {
// 1. Test tools/sdpush.js canonicalization, SHA-256 key, SDW1 packing, link extraction, and Wine helpers
{
  assert.equal(sdpush.canonUrl('https://SPELUNKY2NES.BERRRY.APP#play'), 'https://spelunky2nes.berrry.app/');
  assert.equal(sdpush.canonUrl('https://berrry.wine:443/?app=quake2_demo#top'), 'https://berrry.wine/?app=quake2_demo');
  assert.equal(sdpush.urlKey('https://example.com'), sdpush.urlKey('https://EXAMPLE.COM/#frag'));
  assert.match(sdpush.urlKey('https://example.com/'), /^[0-9a-f]{16}$/);

  const rec = sdpush.packRecord({
    status: 200,
    finalUrl: 'https://example.com/app.wasm',
    headers: { 'Content-Type': 'application/wasm', 'X-Ignored': 'nope', 'Access-Control-Allow-Origin': '*' },
    body: Buffer.from([0x00, 0x61, 0x73, 0x6d, 1, 0, 0, 0]),
  });
  const unpacked = unpackRecord(rec);
  assert.equal(unpacked.status, 200);
  assert.equal(unpacked.url, 'https://example.com/app.wasm');
  assert.match(unpacked.headers, /content-type: application\/wasm\n/);
  assert.match(unpacked.headers, /access-control-allow-origin: \*\n/);
  assert.doesNotMatch(unpacked.headers, /x-ignored/i);
  assert.deepEqual(unpacked.body, Buffer.from([0x00, 0x61, 0x73, 0x6d, 1, 0, 0, 0]));

  const links = sdpush.extractLinks(
    'https://spelunky2nes.berrry.app/',
    'text/html',
    '<link rel="stylesheet" href="/style.css"><script src="./main.js"></script><script>fetch("/game.nes")</script>'
  );
  assert.ok(links.includes('https://spelunky2nes.berrry.app/style.css'));
  assert.ok(links.includes('https://spelunky2nes.berrry.app/main.js'));
  assert.ok(links.includes('https://spelunky2nes.berrry.app/game.nes'));

  // Wine helper unit tests
  assert.equal(sdpush.wineVersionedUrl('host.js', 'abc+ 1:2'), 'host.js?v=abc%2B%201%3A2');
  assert.equal(sdpush.wineVersionedUrl('host.js?x=1', ''), 'host.js?x=1&v=dev');
  assert.equal(sdpush.assetPartUrl('https://berrry.wine/a/pak0.pak', 0), 'https://berrry.wine/a/pak0.pak.part000');
  assert.equal(sdpush.assetPartUrl('https://berrry.wine/a/x.wasm?v=1', 12), 'https://berrry.wine/a/x.wasm.part012?v=1');
  assert.equal(sdpush.isSplitPartCandidate('https://berrry.wine/a/pak0.pak'), true);
  assert.equal(sdpush.isSplitPartCandidate('https://berrry.wine/'), false);
  assert.equal(sdpush.isSplitPartCandidate('https://berrry.wine/index.html'), false);
  assert.equal(sdpush.isSplitPartCandidate('https://berrry.wine/a/pak0.pak.part000'), false);
  assert.equal(sdpush.shouldSkipGenericCrawl('https://berrry.wine/lib/apps.js?v=1'), true);
  assert.equal(sdpush.shouldSkipGenericCrawl('https://berrry.wine/lib/app-file-sizes.generated.js?v=1'), true);
  assert.equal(sdpush.shouldSkipGenericCrawl('https://berrry.wine/lib/app-icon-manifest.json'), true);
  assert.equal(sdpush.shouldSkipGenericCrawl('https://berrry.wine/lib/dll-registry.js?v=1'), true);
  assert.equal(sdpush.shouldSkipGenericCrawl('https://berrry.wine/host.js?v=1'), false);

  assert.deepEqual(
    sdpush.extractWineRuntimeScripts(`
      <script>
      const WINE_RUNTIME_SCRIPTS = Object.freeze([
        // leading comment
        "lib/apps.js",
        'host.js',
      ]);
      </script>
    `),
    ['lib/apps.js', 'host.js']
  );
  assert.equal(sdpush.extractWineRuntimeScripts('<html><body>plain page</body></html>'), null);
  assert.equal(sdpush.parseWineBuildVersion('window.WINE_BUILD = "b4e5+ 2026-12-29 05:08";'), 'b4e5+ 2026-12-29 05:08');
  assert.equal(sdpush.parseWineBuildVersion(''), 'dev');

  const parsedApps = sdpush.parseWineApps(
    `window.wineApps = { APPS: {
      a: { exe: 'bin/a.exe', iconFile: 'ico/a.ico', dlls: ['bin/x.dll'], files: [{ url: 'data/1.pak' }, 'data/2.txt'] },
      b: { exe: 'bin/b.exe' },
    }};`,
    ['a']
  );
  assert.deepEqual(parsedApps, ['bin/a.exe', 'ico/a.ico', 'bin/x.dll', 'data/1.pak', 'data/2.txt']);

  const parsedDlls = sdpush.parseWineDllRegistry(`
    const DLL_PATHS = { 'MSVCRT.DLL': 'binaries/dlls/msvcrt.dll', 'mfc30.dll': 'binaries/dlls/mfc30.dll' };
    globalThis.dllRegistry = { DLL_PATHS };
  `);
  assert.deepEqual(parsedDlls, {
    'msvcrt.dll': 'binaries/dlls/msvcrt.dll',
    'mfc30.dll': 'binaries/dlls/mfc30.dll',
  });

  const subsets = sdpush.extractFontSubsets(JSON.stringify({
    faces: [
      { styles: { regular: 'liberation/LiberationSans-Regular.ttf', bold: 'liberation/LiberationSans-Bold.ttf' } },
      { styles: { regular: 'liberation/LiberationSans-Regular.ttf' } },
    ],
  }));
  assert.deepEqual(subsets, ['subset/LiberationSans-Regular.ttf', 'subset/LiberationSans-Bold.ttf']);

  const peHits = sdpush.findPeImportedDlls(
    Buffer.from('MZ\x00noise\x00MSVCRT.dll\x00xmfC30.dll\x00MFC30.DLL\x00', 'latin1'),
    parsedDlls
  );
  assert.deepEqual(peHits, ['binaries/dlls/msvcrt.dll', 'binaries/dlls/mfc30.dll']);

  const parsedArgs = sdpush.parseCacheArgs(['--crawl', '--depth', '3', '--concurrency=4', '--no-push', '--out=/tmp/x', 'https://a.test/']);
  assert.deepEqual(parsedArgs, {
    crawl: true,
    outDir: '/tmp/x',
    noPush: true,
    forcePush: false,
    maxDepth: 3,
    concurrency: 4,
    urls: ['https://a.test/'],
  });

  console.log('ok   sdpush.js unit checks');
}

// 2. End-to-end Wine crawler test against a local mock berrry.wine HTTP server
{
  const MOCK_PART_SIZE = 4096;
  const BUILD_VER = 'deadbeef+ 2026-12-29 05:08';
  const ENC_VER = encodeURIComponent(BUILD_VER);
  const requestedPaths = [];
  let serveBuildInfo = true;

  const part0Buf = Buffer.alloc(MOCK_PART_SIZE, 0x41);
  const part1Buf = Buffer.alloc(1234, 0x42);
  const exactPart0Buf = Buffer.alloc(MOCK_PART_SIZE, 0x43);

  const routes = new Map([
    ['/', () => ({
      status: 200,
      ct: 'text/html; charset=utf-8',
      body: `<!DOCTYPE html><html><head>
        <script src="build-info.js"></script>
        <script>
          const WINE_RUNTIME_SCRIPTS = Object.freeze([
            // Wine runtime scripts
            "lib/dll-registry.js",
            "lib/app-file-sizes.generated.js",
            "lib/apps.js",
            "host.js",
          ]);
        </script>
      </head><body><img src="icons/ui.png"></body></html>`,
    })],
    ['/build-info.js', () => serveBuildInfo
      ? { status: 200, ct: 'application/javascript', body: `window.WINE_BUILD = "${BUILD_VER}";\n` }
      : { status: 404, ct: 'text/plain', body: 'not found' }
    ],
    ['/lib/dll-registry.js', async () => {
      // Delay dll-registry slightly to verify race-free scanning of already-fetched .exe/.dll binaries
      await new Promise(r => setTimeout(r, 40));
      return {
        status: 200,
        ct: 'application/javascript',
        body: `
          // Decoy link that must NOT be crawled via generic JS regex
          const _decoy = "/games/huge-unrelated.iso";
          const DLL_PATHS = {
            'msvcrt.dll': 'binaries/dlls/msvcrt.dll',
            'mfc30.dll': 'binaries/dlls/mfc30.dll',
            'msvcrt20.dll': 'binaries/dlls/msvcrt20.dll',
          };
          globalThis.dllRegistry = { DLL_PATHS };
        `,
      };
    }],
    ['/lib/app-file-sizes.generated.js', () => ({
      status: 200,
      ct: 'application/javascript',
      body: `window.WINE_APP_FILE_SIZES = { "/games/huge-unrelated.bin": 999999999 };`,
    })],
    ['/lib/apps.js', () => ({
      status: 200,
      ct: 'application/javascript',
      body: `(function() {
        const APPS = {
          winmine_wep: {
            exe: "binaries/entertainment-pack/winmine.exe",
            iconFile: "icons/winmine.ico",
            dlls: ["binaries/app/helper.dll"],
            files: [
              { url: "data/pak0.pak", vfsPath: "c:\\\\pak0.pak" },
              { url: "data/exact2.pak", vfsPath: "c:\\\\exact2.pak" },
              "data/missing.bin",
              "data/readme.txt",
            ],
          },
          giant_game: {
            exe: "binaries/giant/giant.exe",
            files: [{ url: "/games/huge-unrelated.pak" }],
          },
        };
        window.wineApps = { APPS };
      })();`,
    })],
    ['/host.js', () => ({ status: 200, ct: 'application/javascript', body: 'console.log("host");' })],
    ['/build/wine-assembly.wasm', () => ({ status: 200, ct: 'application/wasm', body: Buffer.from([0, 0x61, 0x73, 0x6d]) })],
    ['/build/wine-assembly.compat.wasm', () => ({ status: 200, ct: 'application/wasm', body: Buffer.from([0, 0x61, 0x73, 0x6d, 1]) })],
    ['/src/api_table.json', () => ({ status: 200, ct: 'application/json', body: '["CreateWindowExA"]' })],
    ['/lib/app-icon-manifest.json', () => ({ status: 200, ct: 'application/json', body: '{"decoy":"/games/huge-unrelated.png"}' })],
    ['/fonts/substitutions.json', () => ({
      status: 200,
      ct: 'application/json',
      body: JSON.stringify({
        faces: [
          {
            win98: 'Arial',
            styles: {
              regular: 'liberation/LiberationSans-Regular.ttf',
              bold: 'liberation/LiberationSans-Bold.ttf',
            },
          },
          {
            win98: 'Tahoma',
            styles: { regular: 'wine/tahoma.ttf' },
          },
        ],
      }),
    })],
    ['/fonts/subset/LiberationSans-Regular.ttf', () => ({ status: 200, ct: 'font/ttf', body: Buffer.from('TTF1') })],
    ['/fonts/subset/LiberationSans-Bold.ttf', () => ({ status: 200, ct: 'font/ttf', body: Buffer.from('TTF2') })],
    ['/fonts/subset/tahoma.ttf', () => ({ status: 200, ct: 'font/ttf', body: Buffer.from('TTF3') })],
    ['/fonts/System.fon', () => ({ status: 200, ct: 'application/octet-stream', body: Buffer.from('FON1') })],
    ['/fonts/MSSansSerif.fon', () => ({ status: 200, ct: 'application/octet-stream', body: Buffer.from('FON2') })],
    ['/fonts/Fixedsys.fon', () => ({ status: 200, ct: 'application/octet-stream', body: Buffer.from('FON3') })],
    ['/fonts/Courier.fon', () => ({ status: 200, ct: 'application/octet-stream', body: Buffer.from('FON4') })],
    ['/fonts/Terminal.fon', () => ({ status: 200, ct: 'application/octet-stream', body: Buffer.from('FON5') })],
    ['/icons/ui.png', () => ({ status: 200, ct: 'image/png', body: Buffer.from('PNG') })],
    ['/icons/winmine.ico', () => ({ status: 200, ct: 'image/x-icon', body: Buffer.from('ICO') })],
    ['/binaries/entertainment-pack/winmine.exe', () => ({
      status: 200,
      ct: 'application/octet-stream',
      body: Buffer.from('MZ\x00\x00PE\x00\x00imports:\x00MSVCRT.DLL\x00', 'latin1'),
    })],
    ['/binaries/app/helper.dll', () => ({
      status: 200,
      ct: 'application/octet-stream',
      body: Buffer.from('MZ\x00\x00imports:\x00mfc30.dll\x00', 'latin1'),
    })],
    ['/binaries/dlls/msvcrt.dll', () => ({
      status: 200,
      ct: 'application/octet-stream',
      body: Buffer.from('MZ\x00\x00self:\x00msvcrt.dll\x00', 'latin1'),
    })],
    ['/binaries/dlls/mfc30.dll', () => ({
      status: 200,
      ct: 'application/octet-stream',
      body: Buffer.from('MZ\x00\x00nested:\x00MSVCRT20.DLL\x00', 'latin1'),
    })],
    ['/binaries/dlls/msvcrt20.dll', () => ({
      status: 200,
      ct: 'application/octet-stream',
      body: Buffer.from('MZ\x00\x00crt20', 'latin1'),
    })],
    ['/data/readme.txt', () => ({ status: 200, ct: 'text/plain', body: 'hello' })],
    // Split asset 1: 404 -> part000 (full partSize) -> part001 (shorter than partSize -> stops)
    ['/data/pak0.pak.part000', () => ({ status: 200, ct: 'application/octet-stream', body: part0Buf })],
    ['/data/pak0.pak.part001', () => ({ status: 200, ct: 'application/octet-stream', body: part1Buf })],
    // Split asset 2: 404 -> part000 (full partSize) -> part001 (404 -> terminating 404 saved & stops)
    ['/data/exact2.pak.part000', () => ({ status: 200, ct: 'application/octet-stream', body: exactPart0Buf })],
  ]);

  const server = http.createServer(async (req, res) => {
    const u = new URL(req.url, 'http://127.0.0.1');
    requestedPaths.push(u.pathname + u.search);
    const handler = routes.get(u.pathname);
    if (!handler) {
      res.writeHead(404, { 'content-type': 'text/plain' });
      res.end('404 Not Found');
      return;
    }
    const r = await handler(u);
    res.writeHead(r.status, { 'content-type': r.ct });
    res.end(r.body);
  });

  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const base = `http://127.0.0.1:${port}`;
  const outDir = fs.mkdtempSync(path.join(os.tmpdir(), 'sdpush-wine-test-'));

  try {
    // Crawl with maxDepth: 1 to also verify manifest-expanded URLs bypass maxDepth
    const seedUrl = `${base}/?app=winmine_wep&no-threads`;
    await sdpush.crawlAndPack({
      urls: [seedUrl],
      crawl: true,
      maxDepth: 1,
      concurrency: 4,
      stageDir: outDir,
      partSize: MOCK_PART_SIZE,
      quiet: true,
    });

    const readCached = rawUrl => {
      const p = path.join(outDir, `${sdpush.urlKey(rawUrl)}.web`);
      assert.ok(fs.existsSync(p), `expected cached SDW1 file for ${rawUrl}`);
      return unpackRecord(fs.readFileSync(p));
    };

    // Verify seed HTML + build-info.js + versioned runtime scripts
    assert.equal(readCached(seedUrl).status, 200);
    assert.equal(readCached(`${base}/build-info.js`).status, 200);
    for (const s of ['lib/dll-registry.js', 'lib/app-file-sizes.generated.js', 'lib/apps.js', 'host.js']) {
      assert.equal(readCached(`${base}/${s}?v=${ENC_VER}`).status, 200);
    }

    // Verify Wine core runtime assets + bitmap fonts
    for (const asset of [
      `build/wine-assembly.wasm?v=${ENC_VER}`,
      `build/wine-assembly.compat.wasm?v=${ENC_VER}`,
      `src/api_table.json?v=${ENC_VER}`,
      `fonts/substitutions.json?v=${ENC_VER}`,
      'lib/app-icon-manifest.json',
      'fonts/System.fon',
      'fonts/MSSansSerif.fon',
      'fonts/Fixedsys.fon',
      'fonts/Courier.fon',
      'fonts/Terminal.fon',
    ]) {
      assert.equal(readCached(`${base}/${asset}`).status, 200);
    }

    // Verify font subsets extracted from fonts/substitutions.json
    for (const font of ['LiberationSans-Regular.ttf', 'LiberationSans-Bold.ttf', 'tahoma.ttf']) {
      assert.equal(readCached(`${base}/fonts/subset/${font}`).status, 200);
    }

    // Verify requested app assets + recursive PE DLL imports (winmine -> msvcrt; helper -> mfc30 -> msvcrt20)
    assert.equal(readCached(`${base}/binaries/entertainment-pack/winmine.exe`).status, 200);
    assert.equal(readCached(`${base}/icons/winmine.ico`).status, 200);
    assert.equal(readCached(`${base}/binaries/app/helper.dll`).status, 200);
    assert.equal(readCached(`${base}/binaries/dlls/msvcrt.dll`).status, 200);
    assert.equal(readCached(`${base}/binaries/dlls/mfc30.dll`).status, 200);
    assert.equal(readCached(`${base}/binaries/dlls/msvcrt20.dll`).status, 200);
    assert.equal(readCached(`${base}/data/readme.txt`).status, 200);

    // Verify 404 + split .part000..partNNN caching (shorter final part)
    assert.equal(readCached(`${base}/data/pak0.pak`).status, 404);
    assert.deepEqual(readCached(`${base}/data/pak0.pak.part000`).body, part0Buf);
    assert.deepEqual(readCached(`${base}/data/pak0.pak.part001`).body, part1Buf);
    assert.ok(!fs.existsSync(path.join(outDir, `${sdpush.urlKey(`${base}/data/pak0.pak.part002`)}.web`)));
    assert.ok(!requestedPaths.includes('/data/pak0.pak.part002'));

    // Verify 404 + split .part000..partNNN caching (terminating 404 part saved!)
    assert.equal(readCached(`${base}/data/exact2.pak`).status, 404);
    assert.deepEqual(readCached(`${base}/data/exact2.pak.part000`).body, exactPart0Buf);
    assert.equal(readCached(`${base}/data/exact2.pak.part001`).status, 404);

    // Verify non-split 404 asset saves its 404 record, without saving .part000
    assert.equal(readCached(`${base}/data/missing.bin`).status, 404);
    assert.ok(!fs.existsSync(path.join(outDir, `${sdpush.urlKey(`${base}/data/missing.bin.part000`)}.web`)));

    // Verify unrelated games & decoy links in skipped registries were NEVER requested
    for (const bad of requestedPaths) {
      assert.doesNotMatch(bad, /huge-unrelated|giant\.exe/);
    }

    // Verify fallback to 'dev' version when build-info.js returns 404, via CLI --no-push --out
    serveBuildInfo = false;
    const outDirDev = fs.mkdtempSync(path.join(os.tmpdir(), 'sdpush-wine-dev-'));
    try {
      await execFileAsync(
        process.execPath,
        ['tools/sdpush.js', 'cache', '--crawl', '--no-push', '--out', outDirDev, '--concurrency', '4', `${base}/?app=winmine_wep`],
        { encoding: 'utf8', timeout: 15000 }
      );
      assert.equal(unpackRecord(fs.readFileSync(path.join(outDirDev, `${sdpush.urlKey(`${base}/build-info.js`)}.web`))).status, 404);
      assert.equal(unpackRecord(fs.readFileSync(path.join(outDirDev, `${sdpush.urlKey(`${base}/host.js?v=dev`)}.web`))).status, 200);
      assert.equal(unpackRecord(fs.readFileSync(path.join(outDirDev, `${sdpush.urlKey(`${base}/build/wine-assembly.wasm?v=dev`)}.web`))).status, 200);
      assert.equal(unpackRecord(fs.readFileSync(path.join(outDirDev, `${sdpush.urlKey(`${base}/binaries/dlls/msvcrt.dll`)}.web`))).status, 200);
    } finally {
      fs.rmSync(outDirDev, { recursive: true, force: true });
    }
  } finally {
    fs.rmSync(outDir, { recursive: true, force: true });
    await new Promise(resolve => server.close(resolve));
  }
  console.log('ok   sdpush.js Wine dynamic crawl, PE DLL imports & split-part caching');
}

if (!mac.available) {
  console.log('SKIP Mac runner needs Apple Silicon');
  process.exit(0);
}
mac.build();

// 2. End-to-end Forth test on native ARM64 Mac VM:
//    loads crypto.fth + url.fth + http.fth + phone/sdcard.fth with mocked FDE + LOAD-FILE + WRITE-FILE.
const targetUrl = 'https://spelunky2nes.berrry.app/game.bin';
const finalUrl = 'https://spelunky2nes.berrry.app/game-v2.bin';
const keyHex = sdpush.urlKey(targetUrl);
const expectedPath = `userdata/media/0/forth-os/web/${keyHex}.web`;
const payload = Buffer.alloc(128);
for (let i = 0; i < payload.length; i++) payload[i] = (i * 37 + 11) & 0xff;
const packed = sdpush.packRecord({
  status: 200,
  finalUrl,
  headers: { 'content-type': 'application/octet-stream', 'access-control-allow-origin': '*' },
  body: payload,
});

const packedHex = [...packed].map(b => `${b.toString(16).toUpperCase()} C,`).join(' ');
const scriptSrc = ': SD-HELLO-TEST 2A 1 + . ; SD-HELLO-TEST CR';

const stubsFth = String.raw`
HEX
\ Stubs for net/tcp/gzip/fat/fde so http.fth and phone/sdcard.fth run cleanly on Mac
: INCLUDED 2DROP ;
VARIABLE OUR-IP  0 OUR-IP !
VARIABLE TCP-STATE  0 TCP-STATE !
VARIABLE TCP-OURS   0 TCP-OURS !
VARIABLE TCP#       0 TCP# !
4 CONSTANT #TCP
: TCP-USE DROP ;  : TCP-DO ;  : TCP-HANG-UP ;
: TCP-DIAL 2DROP DROP 0 ;  : TCP-SEND 2DROP 0 ;  : TCP-GET 2DROP -1 ;
: BLANK ERASE ;
: BYTES> MOVE ;
: 2SWAP ROT >R ROT R> ;
: NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
VARIABLE 'MORE   VARIABLE 'SPILL   : INFLATE ;
VARIABLE WHY#  0 WHY# !
: WHY S" " ;
12345 CONSTANT TROUBLE
: COMPLAIN 2DROP 1 WHY# ! TROUBLE THROW ;
VARIABLE BUF>  300000 BUF> !
: BUF BUF> @ ;
: EVAL ( a u -- ) BUF >R DUP BUF> +! ['] EVALUATE CATCH R> BUF> ! THROW ;
VARIABLE TAP  0 TAP !

\ Mock FDE state & mock /sdcard/forth-os/ backing files
VARIABLE FDE-OPEN  -1 FDE-OPEN !
VARIABLE FDE-WORK  0 FDE-WORK !
: FDE-UNLOCK 2DROP -1 FDE-OPEN ! -1 ;
: FDE-PROMPT -1 FDE-OPEN ! -1 ;

CREATE MOCK-WEB ${packedHex}
${packed.length.toString(16).toUpperCase()} CONSTANT MOCK-WEB#
CREATE MOCK-FTH
${[...Buffer.from(scriptSrc, 'ascii')].map(b => `${b.toString(16).toUpperCase()} C,`).join(' ')}
${scriptSrc.length.toString(16).toUpperCase()} CONSTANT MOCK-FTH#
CREATE MOCK-BAD  58 C, 58 C, 58 C, 58 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C, 0 C,

: FILE-SIZE ( path u -- n | -1 )
  2DUP S" ${expectedPath}" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP MOCK-WEB# EXIT THEN
  2DUP S" userdata/media/0/forth-os/hello.fth" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP MOCK-FTH# EXIT THEN
  2DUP S" userdata/media/0/forth-os/disk/a.txt" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP MOCK-FTH# EXIT THEN
  2DUP S" userdata/media/0/forth-os/disk/sd-boot.fth" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF 2DROP MOCK-FTH# EXIT THEN
  2DROP -1 ;

: LOAD-FILE ( path u a max -- n | -1 )
  >R >R
  2DUP S" ${expectedPath}" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF
    2DROP R> R> MOCK-WEB# MIN >R MOCK-WEB SWAP R@ MOVE R> EXIT THEN
  2DUP S" userdata/media/0/forth-os/hello.fth" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF
    2DROP R> R> MOCK-FTH# MIN >R MOCK-FTH SWAP R@ MOVE R> EXIT THEN
  2DUP S" userdata/media/0/forth-os/disk/a.txt" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF
    2DROP R> R> MOCK-FTH# MIN >R MOCK-FTH SWAP R@ MOVE R> EXIT THEN
  2DUP S" userdata/media/0/forth-os/disk/sd-boot.fth" ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF
    2DROP R> R> MOCK-FTH# MIN >R MOCK-FTH SWAP R@ MOVE R> EXIT THEN
  2DROP R> R> 2DROP -1 ;

: FILES 2DROP ;
VARIABLE TALKING  1 TALKING !
VARIABLE ECHO     1 ECHO !
: MY-EMIT ( c -- ) TALKING @ IF EMIT EXIT THEN TAP @ ?DUP IF OVER SWAP EXECUTE THEN DROP ;
: ALL-FILES ( a u -- ) 2DROP S"        53  sd-boot.fth" FOR COUNT MY-EMIT NEXT DROP  A MY-EMIT ;

VARIABLE WR-LEN  0 WR-LEN !
CREATE WR-PATH 80 ALLOT  VARIABLE WR-PATH#  0 WR-PATH# !
: WRITE-FILE ( a u path u -- )
  DUP WR-PATH# ! WR-PATH SWAP MOVE  WR-LEN ! DROP ;
`;

const checksFth = String.raw`
HEX
\ Test 1: SD-PATH normalization
." P1=" S" /foo/bar.fth" SD-PATH TYPE CR
." P2=" S" " SD-PATH TYPE CR

\ Test 2: SD-WEB-PATH matches Node sha256 urlKey (including #hash stripping!)
." WP1=" S" ${targetUrl}#section" SD-WEB-PATH TYPE CR

\ Test 3: SD-WEB-ON + http.fth GET hits cache offline (OUR-IP = 0), unpacks SDW1 cleanly
SD-WEB-ON
CREATE GET-BUF 4000 ALLOT
GET-BUF 4000 REGION
S" ${targetUrl}#ignored" GET
." GOT-LEN=" DUP . CR
." GOT-CODE=" HTTP-CODE @ . CR
." GOT-WHY=" WHY# @ . CR
." GOT-URL=" PAGE-URL TYPE CR
." GOT-MIME=" MIME TYPE CR
." GOT-CORS=" S" access-control-allow-origin" HTTP-FIELD TYPE CR
\ Verify payload bytes checksum (sum of all 128 bytes)
: SUM-BYTES ( a u -- n ) 0 SWAP FOR OVER C@ + SWAP 1+ SWAP NEXT NIP ;
." GOT-SUM=" SUM-BYTES . CR

\ Test 4: Cache miss increments misses and falls through (fails with WHY# = 1 since OUR-IP = 0)
S" https://example.com/missing" GET NIP
." MISS-LEN=" . CR
." MISS-WHY=" WHY# @ . CR
." STATS=" SD-WEB-HITS @ . SD-WEB-MISSES @ . SD-WEB-BYTES @ . CR

\ Test 5: Corrupt SDW1 magic is rejected cleanly
: BAD-CACHE ( url u dst max -- n | -1 ) >R >R 2DROP R> R> 10 MIN >R MOCK-BAD SWAP R@ MOVE R> ;
' BAD-CACHE 'GET-CACHE !
S" https://example.com/corrupt" GET NIP
." BAD-LEN=" . CR
SD-WEB-ON

\ Test 6: SD-INCLUDE executes Forth code from mocked /sdcard/forth-os/hello.fth
." INC=" S" hello.fth" SD-INCLUDE

\ Test 7: SD-CP copies mocked file into WRITE-FILE
S" disk/a.txt" S" /a.txt" SD-CP
." CP-OK=" . ." CP-LEN=" WR-LEN @ . ." CP-PATH=" WR-PATH WR-PATH# @ TYPE CR

\ Test 8: SD-SYNC captures ALL-FILES with TALKING=1 and copies /sd-boot.fth
SD-SYNC
." SYNC-PATH=" WR-PATH WR-PATH# @ TYPE CR
BYE
`;

const dir = fs.mkdtempSync('build/mac/sdcard-test-');
const stubsFile = path.join(dir, 'stubs.fth');
const checksFile = path.join(dir, 'checks.fth');
fs.writeFileSync(stubsFile, stubsFth, 'latin1');
fs.writeFileSync(checksFile, checksFth, 'latin1');

const res = spawnSync(
  process.execPath,
  ['mac/run.js', stubsFile, 'web/crypto.fth', 'web/url.fth', 'web/http.fth', 'phone/sdcard.fth', checksFile],
  { encoding: 'latin1', timeout: 15000 }
);
fs.rmSync(dir, { recursive: true, force: true });
assert.equal(res.status, 0, `Forth exited ${res.status}:\n${res.stdout}\n${res.stderr}`);
const out = (res.stdout + res.stderr).replaceAll('\r', '');

const payloadSum = [...payload].reduce((a, b) => a + b, 0);
assert.match(out, /P1=userdata\/media\/0\/forth-os\/foo\/bar\.fth/);
assert.match(out, /P2=userdata\/media\/0\/forth-os\n/);
assert.match(out, new RegExp(`WP1=${expectedPath.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`));
assert.match(out, new RegExp(`GOT-LEN=${payload.length.toString(16).toUpperCase()} `));
assert.match(out, /GOT-CODE=C8 /);
assert.match(out, /GOT-WHY=0 /);
assert.match(out, new RegExp(`GOT-URL=${finalUrl.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}`));
assert.match(out, /GOT-MIME=application\/octet-stream\n/);
assert.match(out, /GOT-CORS=\*\n/);
assert.match(out, new RegExp(`GOT-SUM=${payloadSum.toString(16).toUpperCase()} `));
assert.match(out, /MISS-LEN=0 /);
assert.match(out, /MISS-WHY=1 /);
assert.match(out, new RegExp(`STATS=1 1 ${packed.length.toString(16).toUpperCase()} `));
assert.match(out, /BAD-LEN=0 /);
assert.match(out, /INC=2B /);
assert.match(out, new RegExp(`CP-OK=-1 CP-LEN=${scriptSrc.length.toString(16).toUpperCase()} CP-PATH=\/a\.txt`));
assert.match(out, /SD-SYNC done: 1 copied, 0 failed\./);
assert.match(out, /SYNC-PATH=\/sd-boot\.fth/);

console.log('ok   sdcard.fth + http.fth cache hook + SD-INCLUDE + SD-CP on ARM64 Mac');
}

runTests().catch(err => {
  console.error(err);
  process.exit(1);
});
