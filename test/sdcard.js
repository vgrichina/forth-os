#!/usr/bin/env node
// Unit & integration tests for phone/sdcard.fth, web/http.fth cache hook, and tools/sdpush.js.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const mac = require('../mac/build');
const sdpush = require('../tools/sdpush');

process.chdir(path.join(__dirname, '..'));

// 1. Test tools/sdpush.js canonicalization, SHA-256 key, SDW1 packing, and link extraction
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
  assert.equal(rec.subarray(0, 4).toString('ascii'), 'SDW1');
  assert.equal(rec.readUInt32LE(4), 200);
  const hlen = rec.readUInt32LE(8);
  const ulen = rec.readUInt32LE(12);
  assert.equal(rec.subarray(16, 16 + ulen).toString('utf8'), 'https://example.com/app.wasm');
  const hdr = rec.subarray(16 + ulen, 16 + ulen + hlen).toString('utf8');
  assert.match(hdr, /content-type: application\/wasm\n/);
  assert.match(hdr, /access-control-allow-origin: \*\n/);
  assert.doesNotMatch(hdr, /x-ignored/i);
  assert.deepEqual(rec.subarray(16 + ulen + hlen), Buffer.from([0x00, 0x61, 0x73, 0x6d, 1, 0, 0, 0]));

  const links = sdpush.extractLinks(
    'https://spelunky2nes.berrry.app/',
    'text/html',
    '<link rel="stylesheet" href="/style.css"><script src="./main.js"></script><script>fetch("/game.nes")</script>'
  );
  assert.ok(links.includes('https://spelunky2nes.berrry.app/style.css'));
  assert.ok(links.includes('https://spelunky2nes.berrry.app/main.js'));
  assert.ok(links.includes('https://spelunky2nes.berrry.app/game.nes'));
  console.log('ok   sdpush.js unit checks');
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
