#!/usr/bin/env node
// Exercise the bitmap sizing used by the image loader with real layout records.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { DIR, run } = require('./paint.js');
const { png } = require('./pictures.js');

const prep = DIR + '/fitprep.fth';
fs.writeFileSync(prep, `
HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED 2DROP ; VARIABLE CWD VARIABLE WD VARIABLE BUF> : FOUND 2DROP 0 ; : PARENT ; : LOOKUP ; : FETCH ;
2D00000 DP !
NATIVE-ON : 2SWAP ROT >R ROT R> ; : BYTES> MOVE ; : BLANK ERASE ;
`);
const files = 'gzip url html text letters css rules classes layout grid places get png jpeg gif vp8 webp svg kinds paint pictures';
const hex = n => n.toString(16).toUpperCase();
const image = png(400, 200, 190, 60, 20);
const img = (w, h, fit) => `<img src="/probe.png" style="display:block;width:${w}px;height:${h}px;object-fit:${fit}">`;
const pages = [
  [img(200, 40, 'contain'), [80, 40]],
  [img(40, 100, 'contain'), [40, 20]],
  [img(100, 80, 'cover'), [160, 80]],
  [img(200, 40, 'contain') + img(40, 100, 'contain'), [80, 40]],
  [img(200, 40, 'contain') + img(100, 80, 'cover'), [160, 80]],
  [img(200, 40, 'contain'), [80, 40], [160, 80]],
];
let offset = image.length;
const payload = [image];
const source = `
: FIRST-IMAGE ( -- node )
  #NODES @ FOR #NODES @ R@ - DUP TAG-OF T img = IF R> DROP EXIT THEN DROP NEXT 0 ;
VARIABLE PAGE-DATA  VARIABLE PAGE-LEN
: GET-FIT ( a u -- a u )
  DUP A > IF + A - S" /probe.png" SAME? ELSE 2DROP 0 THEN
  IF DATA ${hex(image.length)} ELSE PAGE-DATA @ PAGE-LEN @ THEN ;
' GET-FIT 'GET !
: SHOW-SIZE ( -- ) FIRST-IMAGE PICTURE-OF ?DUP IF ." BITMAP " DUP >W @ . >H @ . CR THEN ;
${pages.map(([html, , zoomed]) => {
  const body = Buffer.from('<!DOCTYPE html>' + html);
  const line = `DATA ${hex(offset)} + PAGE-DATA ! ${hex(body.length)} PAGE-LEN ! S" https://fit.test/page" GET PARSE 168 LAYOUT PICTURES SHOW-SIZE`;
  payload.push(body);
  offset += body.length;
  return zoomed ? line + ' 2 ZOOM ! 168 LAYOUT 0 400 PICTURE-IN DROP SHOW-SIZE' : line;
}).join('\n')}
." END FIT" CR BYE
`;
run('arm', 'picture-fit', [prep, ...files.split(' ').map(f => `web/${f}.fth`)], source, Buffer.concat(payload)).then(output => {
  assert.match(output, /END FIT/);
  assert.deepEqual(Array.from(output.matchAll(/^BITMAP ([0-9A-F]+) +([0-9A-F]+)/gm), m => m.slice(1).map(n => parseInt(n, 16))), pages.flatMap(([, size, zoomed]) => zoomed ? [size, zoomed] : [size]));
  console.log('Native contain, cover, shared-image allocation, and zoom upgrade passed');
}).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
