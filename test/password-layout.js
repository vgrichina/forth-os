#!/usr/bin/env node
// The layout and paint list must never expose an initial password value.
const { run, DIR } = require('./paint.js'), fs = require('fs');
const html = '<!doctype html><style>input{display:block;width:300px}</style>' +
  '<input id=a type=password value="Alpha9">' +
  '<input id=b type=PASSWORD value="B&amp;é😀">' +
  '<input id=c type=password placeholder="Enter password">' +
  '<input id=d type=password value="">' +
  '<input id=e type=text value="Visible">' +
  `<input id=long type=password value="${'secret'.repeat(50)}">`;
const data = Buffer.from(html, 'utf8');
const source = `HEX
DATA ${data.length.toString(16)} PARSE 168 LAYOUT
: FORM-LINE ( rec -- ) DUP KIND-OF 1 = IF DUP NODE-AT DUP TAG-OF T input = IF
  S" id" ATTR-OF IF TYPE ELSE ." ?" THEN SPACE DUP H-OF SWAP END-OF TYPE CR ELSE 2DROP THEN ELSE DROP THEN ;
CR ." LINES" CR ' FORM-LINE FOR-BOXES
: DRAWN ( -- ) 0 PAGE-H PAINT-LIST FOR DUP C@ 2 = IF DUP 18 + @ OVER 1C + @ FOR DUP W@ EMIT 2 + NEXT DROP CR THEN 20 + NEXT DROP ;
CR ." DRAWN" CR DRAWN
S" input[type=password]" SELECT FIRST S" #a" SELECT FIRST = .
S" input[placeholder][type='password']" SELECT FIRST S" #c" SELECT FIRST = .
S" input#e[type=password]" SELECT FIRST . S" input[type" SELECT FIRST . ." ATTRS" CR
S" #long" SELECT FIRST VALUE-OF NIP DECIMAL . ." MASK-LENGTH" CR BYE`;
(async () => {
  fs.writeFileSync(DIR + '/pwdhigh.fth', 'HEX 2D00000 DP !\n');
  for (const cpu of process.argv.slice(2).length ? process.argv.slice(2) : ['arm', 'js']) {
    const out = await run(cpu, 'password-layout', [DIR + '/pwdhigh.fth', ...'html letters css rules classes layout grid places'.split(' ').map(n => `web/${n}.fth`)], source, data, 30000);
    const lines = out.slice(out.indexOf('LINES'), out.indexOf('DRAWN'));
    const drawn = out.slice(out.indexOf('DRAWN'));
    if (!/-1 -1 0 0 ATTRS/.test(out) || !/^a \*{6}$/m.test(lines) || !/^b \*{4}$/m.test(lines) || !/^c Enter password$/m.test(lines) || !/^e Visible$/m.test(lines) || !/255 MASK-LENGTH/.test(out) || /Alpha9|B&amp;|secret/.test(lines + drawn) || !/^\*{6}$/m.test(drawn) || !/^\*{4}$/m.test(drawn)) throw Error(`${cpu}: ${out.slice(-1800)}`);
    console.log('ok', cpu, 'passwords are masked in layout and painted glyphs; placeholders and text remain visible');
  }
})().catch(e => { console.error(e.message); process.exitCode = 1; });
