#!/usr/bin/env node
// Responsive image source selection through native browser HTML attributes.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { DIR, run } = require('./paint.js');

const prep = DIR + '/srcprep.fth';
fs.writeFileSync(prep, `
HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;
: INCLUDED 2DROP ; VARIABLE CWD VARIABLE WD VARIABLE BUF> : FOUND 2DROP 0 ; : PARENT ; : LOOKUP ; : FETCH ;
2D00000 DP !
NATIVE-ON : 2SWAP ROT >R ROT R> ; : BYTES> MOVE ; : BLANK ERASE ;
`);
const files = 'gzip url html text letters css rules classes layout grid places get png jpeg gif vp8 webp svg kinds paint pictures';
const tests = [
  ['src=base.png srcset=\'big.png 960w, small.png 240w, medium.png 480w\'', 'medium.png'],
  ['srcset=\'largest.png 300w,tiny.png 150w\'', 'largest.png'],
  ['src=base.png srcset=\'large.png 2x, medium.png 1.5x\'', 'base.png'],
  ['src=base.png srcset=\'large.png 2x, normal.png 1x\'', 'normal.png'],
  ['src=base.png srcset=\'trailing.png 0w, extra.png 2x 1x, broken.png 2q\'', 'base.png'],
  ['srcset=\'large.png 2x, normal.png, small.png .5x\'', 'normal.png'],
  ['srcset=\'data:image/png;base64,AAAA 1x, high.png 2x\'', 'data:image/png;base64,AAAA'],
  ['src=base.png srcset=\'large.png 3x, medium.png 1.5x, exact.png 2x\'', 'exact.png', 2],
  ['src=base.png srcset=\'large.png 3x, medium.png 1.5x\'', 'large.png', 2],
  ['src=base.png srcset=\'tiny.png .5x\'', 'base.png', 2],
];
const source = `
: FIRST-IMAGE ( -- node )
  #NODES @ FOR #NODES @ R@ - DUP TAG-OF T img = IF R> DROP EXIT THEN DROP NEXT 0 ;
: SHOW-SRC ( -- ) FIRST-IMAGE OWN-SRC IF ." SOURCE " TYPE CR THEN ;
${tests.map(([attributes, , zoom = 1]) =>
  `168 VW ! ${zoom} ZOOM ! S" <img ${attributes}>" PARSE SHOW-SRC`).join('\n')}
." END SRCSET" CR BYE
`;
run('arm', 'srcset', [prep, ...files.split(' ').map(f => `web/${f}.fth`)], source).then(output => {
  assert.match(output, /END SRCSET/);
  assert.deepEqual(Array.from(output.matchAll(/^SOURCE ([^\r\n]*)/gm), m => m[1]), tests.map(t => t[1]));
  console.log('Native responsive image selection passed');
}).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
