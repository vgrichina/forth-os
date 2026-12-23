#!/usr/bin/env node
// web/pictures.fth: which pictures of a page are asked for, when, and what is seen of them. Run ./build.sh first.
//   pictures.js [js|arm|x86 ..]     without: all, beside each other
const zlib = require('zlib'), fs = require('fs'), { run, DIR } = require('./paint.js'), { gif } = require('./kinds.js');
process.chdir(__dirname + '/..');
let bad = 0; const hex = n => n.toString(16).toUpperCase(), le = n => { const b = Buffer.alloc(4); b.writeInt32LE(n); return b; }, be = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
const part = (name, data) => { const b = Buffer.concat([Buffer.from(name), data]); return Buffer.concat([be(data.length), b, be(zlib.crc32(b))]); };
// one color all over, but for a blue edge of a tenth at the left and at the right
const png = (w, h, ...c) => { const row = Buffer.concat([Buffer.from([0]), ...Array.from({ length: w }, (_, x) => Buffer.from(x < w / 10 || x >= w * .9 ? [0, 0, 255] : c))]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), part('IHDR', Buffer.concat([be(w), be(h), Buffer.from([8, 2, 0, 0, 0])])), part('IDAT', zlib.deflateSync(Buffer.concat(Array(h).fill(row)))), part('IEND', Buffer.alloc(0))]); };
module.exports = { png }; if (require.main !== module) return;
const broken = png(30, 30, 9, 9, 9); broken[60] ^= 1;
const CSS = '<!DOCTYPE html><style>body{margin:0}hr{margin:0;border:0;height:10px}img{display:block}.c{width:50px;height:50px;object-fit:cover}.o{width:50px;height:50px;object-fit:contain}</style>';
const PAGE = CSS + `<img src=a.png width=20 height=15><hr><img src="/b.png"><hr><img class=c src="c.png?v=1&amp;w=2"><hr><img src=d.jpg width=30 height=30><hr><img src="http://p.test/e.png" width=30 height=30><hr>
<img src=f.png width=30 height=30><hr><img src=g.png width=30 height=30><hr><img src=h.png width=1 height=1><hr><img src=a.png width=40 height=30><hr><img src="data:image/png;base64,iVBORw0KGgo=" width=30 height=30><hr>
<img class=o src=c.png><hr><img width=30 height=30><img src="" width=30 height=30><img src="https://gone.test/x.png" width=30 height=30><hr><img src=j.png alt="words for it"><hr><svg width=20 height=20></svg><hr><img src="data:image/gif;base64,AAAA" srcset="no.png 100w, k.png 400w, no2.png 2000w" width=30 height=30><hr><img src=l.avif width=30 height=30><div style="height:5000px"></div><img src=i.png width=30 height=30>
<hr><img src=m.svg style="width:60px"><hr><div style="color:#c86400"><svg viewBox="0 0 10 10" style="display:block;width:40px;height:40px"><rect width=5 height=10 /><rect x=5 width=5 height=5 fill="#0064c8" /></svg></div>`;
const MANY = CSS + Array.from({ length: 14 }, (_, i) => `<img src="${i}.png" style="width:100%;height:240px">`).join('');
const dataPNG = png(40, 20, 180, 70, 120), percent = b => [...b].map(n => '%' + n.toString(16).padStart(2, '0')).join('');
const dataJPEG = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAIBAQEBAQIBAQECAgICAgQDAgICAgUEBAMEBgUGBgYFBgYGBwkIBgcJBwYGCAsICQoKCgoKBggLDAsKDAkKCgr/2wBDAQICAgICAgUDAwUKBwYHCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgr/wAARCAAIAAgDAREAAhEBAxEB/8QAFAABAAAAAAAAAAAAAAAAAAAACP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/xAAVAQEBAAAAAAAAAAAAAAAAAAAECP/EABQRAQAAAAAAAAAAAAAAAAAAAAD/2gAMAwEAAhEDEQA/AD2YvR//2Q==';
const dataSVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20"><rect width="40" height="20" fill="#3264c8"/></svg>';
const DATA_PAGE = CSS + [
  'data:image/png;base64,' + dataPNG.toString('base64'),
  'data:image/png,' + percent(dataPNG),
  'DATA:IMAGE/JPEG;BASE64,' + dataJPEG.replace(/\+/g, '%2B').replace(/=/g, '%3D'),
  'data:image/svg+xml;charset=UTF-8,' + encodeURIComponent(dataSVG),
  'data:image/svg+xml;charset=utf-8;base64,' + Buffer.from(dataSVG).toString('base64').replace(/=+$/, ''),
  'data:image/png;base64,AA!A', 'data:image/png,%ZZ', 'data:image/png;base64,AAA===',
].map(src => `<img src="${src}" width=40 height=20>`).join('')
  + `<div style="width:40px;height:20px;background:url('data:image/png;base64,${dataPNG.toString('base64')}')"></div>`;
const AFTER_PAGE = CSS + Array.from({ length: 4 }, (_, i) => `<img src="missing-${i + 1}.png" width=40 height=20>`).join('')
  + `<img src="data:image/png;base64,${dataPNG.toString('base64')}" width=40 height=20><svg width=40 height=20 style="display:block"><rect width="40" height="20" fill="#3264c8"/></svg>`;
// pictures behind boxes, 60 apart: each 100 x 50
const BACK = CSS + '<link rel=stylesheet href=s/x.css><style>div{position:relative;width:100px;height:50px;margin-bottom:10px;background-color:#eee}.q::before{content:"";position:absolute;left:50px;top:0;width:40px;height:30px;background:url("a.png")}</style>'
  + ['background-image:url(c.png);background-size:cover;border-radius:20px', 'background:#eee url(a.png) no-repeat center', "background-image:url('a.png')", 'background:url(b.png) 0 0/contain no-repeat #eee', '" class=q x="', '" class=y x="', '" class=z x="', 'background:url(no.avif)', 'background:url(a.png) right bottom no-repeat,url(b.png);opacity:.5'].map(s => `<div style="${s}"></div>`).join('');
const files = { page: Buffer.from(PAGE), abs: Buffer.from(CSS + '<img src="a.png" style="position:absolute;left:15px;top:20px;width:40px;height:30px">'), back: Buffer.from(BACK), 's/x.css': Buffer.from('.y{background:url(q.png)}.z{background:url(../a.png)}'), 's/q.png': png(100, 50, 0, 120, 120), 'no.avif': Buffer.from('no'), many: Buffer.from(MANY), 'a.png': png(40, 30, 200, 0, 0), 'b.png': png(60, 20, 0, 200, 0), 'c.png': png(100, 50, 200, 200, 0), 'd.jpg': gif({ w: 10, h: 10, p: Buffer.alloc(100, 2), colors: [[0, 0, 0], [1, 1, 1], [10, 200, 30], [3, 3, 3]], size: 2 }), 'k.png': png(30, 30, 90, 0, 90), 'm.svg': Buffer.from('<?xml version="1.0"?><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><path d="M0 0h5v10H0z" fill="#00f"/></svg>'), 'e.png': png(9, 9, 1, 1, 1), 'f.png': broken, 'h.png': png(1, 1, 1, 1, 1), 'i.png': png(30, 30, 0, 200, 200), 'j.png': png(800, 100, 200, 0, 200) };
files['data-page'] = Buffer.from(DATA_PAGE);
files['data-after-failure'] = Buffer.from(AFTER_PAGE);
for (let i = 0; i < 14; i++) files[i + '.png'] = png(1000, 720, 100 + i, 10 * i, 0);
const table = [], blobs = []; let at = 0; for (const [n, b] of Object.entries(files)) { table.push(`S" ${n}" DATA ${hex(at)} + ${hex(b.length)} FILE`); blobs.push(b, Buffer.alloc(-b.length & 3)); at += b.length + (-b.length & 3); }
const FORTH = `
CREATE FILES 40 10 * ALLOT  VARIABLE #FILES 0 #FILES !
: FILE ( name u a u -- ) #FILES @ 10 * FILES + >R  R@ C + !  R@ 8 + !  HERE R> ! DUP C, S, ALIGN 1 #FILES +! ;
${table.join('\n')}
: ITS-NAME ( -- a u ) U-PATH @ 1+ U-QUERY @ OVER - ;
VARIABLE QUIET 0 QUIET !
: GET-IT ( url u -- a u ) QUIET @ 0= IF 2DUP ." ASKED " TYPE CR THEN  2DUP ADDRESS! URL-PARSE 2DROP  URL-HOST DROP C@ 67 = IF S" nobody there" CANNOT THEN
  #FILES @ FOR R@ 1- 10 * FILES + DUP @ COUNT ITS-NAME ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN IF R> DROP DUP 8 + @ SWAP C + @ EXIT THEN DROP NEXT 0 0 ;   ' GET-IT 'GET !
3000000 CONSTANT GLASS
: SEE ( x y -- ) 2DUP SWAP . . ." IS " >R >R GLASS 4 1 1 R> R> PAINT-TO GLASS COUNT . COUNT . C@ . CR ;
: GUARD  1FF0000 40 FOR 5A5AA5A5 OVER ! 4 + NEXT DROP ;
: GUARD? 0 1FF0000 40 FOR DUP @ 5A5AA5A5 = 0= IF SWAP 1+ SWAP THEN 4 + NEXT DROP ." GUARD " . ." DEPTH " SP@ U. CR ;
: SUM ." SUM " -1 DATA ${hex(at)} CRC+ U. CR ;     ( the files, which lie outside all that belongs to us )
: STATE ." STATE " THE-PAGE @ WEB> @ + NEW-ADDRESS NEW-ADDRESS# @ -1 ROT ROT CRC+ + NOTE# @ + PAGE-ADDRESS TYPE SPACE U. CR ;
: OPEN ( a u -- ) GET PARSE 168 LAYOUT ;
GUARD 1 ZOOM !  DECIMAL`;
const TEST = `HEX SUM DECIMAL S" https://p.test/page" OPEN ." LAID " PAGE-H . CR 25 2 SEE STATE
: SOME BEGIN DUP 100 PICTURE-IN WHILE REPEAT DROP ;  NO-PICTURES 360 LAYOUT ." PART" CR 0 SOME SIZES . ." SIZES" CR STATE
." ALL" CR PICTURES STATE ." HIGH " PAGE-H . CR
1 5 SEE 10 5 SEE 18 5 SEE 25 5 SEE   30 35 SEE 70 35 SEE  25 80 SEE 2 80 SEE  5 120 SEE 5 160 SEE
." DRAWN" CR 28 PAGE-H 80 - SEE 31 PAGE-H 80 - SEE 18 PAGE-H 30 - SEE 21 PAGE-H 30 - SEE 21 PAGE-H 10 - SEE
." BOXES" CR .BOXES ." END" CR
." AGAIN" CR PICTURES  3 ZOOM ! 360 LAYOUT 1 QUIET ! PICTURES 30 15 SEE  1 ZOOM ! 0 QUIET ! ." BACK" CR S" https://p.test/back" GET PARSE SHEETS 360 LAYOUT PICTURES
5 25 SEE 50 25 SEE 1 1 SEE  5 65 SEE 31 85 SEE 50 85 SEE 90 85 SEE  41 165 SEE 50 165 SEE 97 125 SEE 85 165 SEE  5 190 SEE 50 190 SEE 50 225 SEE  45 245 SEE 51 245 SEE 70 245 SEE 70 275 SEE
5 325 SEE 50 325 SEE 1 385 SEE 20 385 SEE 50 445 SEE 80 505 SEE 20 505 SEE 97 525 SEE 1 QUIET !  3 ZOOM !  ." MANY" CR
S" https://p.test/many" OPEN HEX LOOP-MANY GUARD? SUM DECIMAL
1 ZOOM ! 0 QUIET ! ." ABS" CR S" https://p.test/abs" OPEN PICTURES ." ABSH " PAGE-H . CR 30 30 SEE
." DATA" CR S" https://p.test/data-page" OPEN PICTURES
20 10 SEE 20 30 SEE 20 50 SEE 20 70 SEE 20 90 SEE 20 110 SEE 20 130 SEE 20 150 SEE 20 170 SEE
HEX 0 DATA-PIC-MAX 1+ DATA-PICTURE GUARD? SUM DECIMAL
." AFTER" CR S" https://p.test/data-after-failure" OPEN PICTURES 20 90 SEE 20 110 SEE ." DONE" CR
BYE`;
// each screen of the second page in turn, at 3 pixels to one of CSS: more than there is room for
const MANYTEST = `: LOOP-MANY E FOR E R@ - 2D0 * DUP BEGIN DUP 600 PICTURE-IN WHILE REPEAT DROP ALL-BYTES POOL# > IF ." TOO MANY" CR THEN  21C SWAP 100 + SEE NEXT ;`;
(async () => {
  const list = process.argv.slice(2).length ? process.argv.slice(2) : ['js', 'arm', 'x86'];
  fs.writeFileSync(DIR + '/zip.fth', 'HEX NATIVE-ON : 2SWAP ROT >R ROT R> ;  : BYTES> MOVE ;  : BLANK ERASE ;\n');
  fs.writeFileSync(DIR + '/nodisk.fth', 'HEX : NYBBLE UPC 30 - DUP A U< IF EXIT THEN 7 - DUP A U< IF DROP -1 THEN ;\n: INCLUDED 2DROP ;  VARIABLE CWD  VARIABLE WD  VARIABLE BUF>  : FOUND 2DROP 0 ;  : PARENT ;  : LOOKUP ;  : FETCH ;\n2D00000 DP !\n');
  await Promise.all(list.map(async cpu => {
    const out = await run(cpu, 'pictures', [DIR + '/nodisk.fth', DIR + '/zip.fth', ...'gzip url html text letters css rules classes layout grid places get png jpeg gif vp8 webp svg kinds paint pictures'.split(' ').map(f => `web/${f}.fth`)],
      FORTH + '\n' + `HEX ${MANYTEST} DECIMAL\n` + TEST, Buffer.concat(blobs), cpu === 'x86' ? 600000 : 120000);     // emulated: 211 s on a Mac with much else to do
    const say = (ok, ...w) => { if (!ok) bad++; console.log(ok ? 'ok  ' : 'FAIL', cpu, ...w); }, between = (a, b) => out.slice(out.indexOf('\n' + a) + 1, out.indexOf('\n' + b)), asked = s => [...s.matchAll(/ASKED (\S+)/g)].map(m => m[1].replace('https://p.test/', '')).join(' ');
    const see = (s, x, y) => s.match(new RegExp(`^${x} ${y} IS (.*?) *$`, 'm'))?.[1], states = [...out.matchAll(/STATE .*/g)].map(m => m[0]);
    if (!/DONE/.test(out)) return say(false, 'ran to the end', out.slice(-600));
    say(asked(between('LAID', 'PART')) === '' && /LAID/.test(out), 'nothing is fetched without PICTURES');
    const some = between('PART', 'ALL'); say(asked(some) === 'a.png c.png?v=1&w=2 d.jpg f.png b.png', 'asked for at the top of the page', asked(some));
    say(/^-1 SIZES/m.test(some), 'a size is known only now');
    say(states.length === 3 && states.every(s => s === states[0]), 'the page, its address and its notes are as before', states.join(' | '));
    const all = between('ALL', 'BOXES'); say(/i\.png/.test(asked(all)) && /d\.jpg/.test(asked(all)) && /k\.png/.test(asked(all)) && !/no2?\.png|avif|e\.png|h\.png|data/.test(asked(all)), 'PICTURES: also far down; the right one of a srcset; no AVIF, nothing over http, no counting pixel', asked(all));
    const want = { '1 5': '0 0 255', '10 5': '200 0 0', '18 5': '0 0 255', '25 5': '255 255 255', '30 35': '0 200 0', '70 35': '255 255 255', '25 80': '200 200 0', '2 80': '200 200 0', '5 120': '10 200 30', '5 160': '238 238 238' };
    for (const [p, c] of Object.entries(want)) if (see(all, ...p.split(' ')) !== c) say(false, 'color at', p, see(all, ...p.split(' ')), 'instead of', c);
    const drawn = [...between('DRAWN', 'BOXES').matchAll(/IS (.*?) *$/gm)].map(m => m[1]).join(', ');
    say(drawn === '0 0 255, 255 255 255, 200 100 0, 0 100 200, 255 255 255', 'drawings, one of them in the page and in the color of its text: sharp at any size', drawn);
    say(/ img 0 25 60 20 /.test(between('BOXES', 'AGAIN')), 'the page is laid out with a size that came with the picture', between('BOXES', 'AGAIN').match(/.* img .*/g)?.slice(0, 3).join(' | '));
    { const sums = [...out.matchAll(/SUM (.*)/g)].map(m => m[1]); say(sums.length === 3 && sums.every(s => s === sums[0]), 'nothing is written into the files', sums.join(' ')); }
    say(see(between('AGAIN', 'MANY'), 30, 15) === '200 0 0', 'and at another zoom');
    { const back = between('BACK', 'MANY'), want = { '5 25': '0 0 255', '50 25': '200 200 0', '1 1': '255 255 255', '5 65': '238 238 238', '31 85': '0 0 255', '50 85': '200 0 0', '90 85': '238 238 238', '41 165': '0 0 255', '50 165': '200 0 0', '97 125': '200 0 0', '85 165': '200 0 0',
        '5 190': '0 0 255', '50 190': '0 200 0', '50 225': '238 238 238', '45 245': '238 238 238', '51 245': '0 0 255', '70 245': '200 0 0', '70 275': '238 238 238', '5 325': '0 0 255', '50 325': '0 120 120', '1 385': '0 0 255', '20 385': '200 0 0', '50 445': '255 255 255', '80 505': '228 127 127', '20 505': '255 255 255', '97 525': '127 127 255' };
      const off = Object.entries(want).filter(([p, c]) => (see(back, ...p.split(' ')) || 'x').split(' ').some((v, i) => !(Math.abs(v - c.split(' ')[i]) < 3))).map(([p, c]) => p + ': ' + see(back, ...p.split(' ')) + ' instead of ' + c);
      say(!off.length, 'pictures behind boxes: large and small, once and again, by ::before and from a sheet elsewhere', off.join(' | ')); say(asked(back) === 'back s/x.css c.png a.png b.png s/q.png a.png', 'each asked for once, but for one that is written in two ways', asked(back)); }
    const abs = between('ABS', 'DATA'); say(/ABSH 0 /.test(abs) && asked(abs) === 'abs a.png' && see(abs, 30, 30) === '200 0 0', 'an absolute picture is fetched and painted in a zero-height page', abs);
    const data = between('DATA', 'AFTER'), colors = [10,30,50,70,90,110,130,150,170].map(y => see(data,20,y));
    const jpegOK = colors[2]?.split(' ').every((c,i) => Math.abs(Number(c) - [180,50,100][i]) <= 4);
    say(asked(data) === 'data-page' && colors[0] === '180 70 120' && colors[1] === colors[0] && jpegOK && colors[3] === '50 100 200' && colors[4] === colors[3] && colors.slice(5,8).every(c => c === '238 238 238') && colors[8] === colors[0], 'data images: PNG, JPEG, SVG, CSS background, invalid payloads and no image network requests', colors.join(' | '), asked(data));
    say(/GUARD 0 DEPTH F0000/.test(data), 'oversize data image is refused with memory guard intact');
    const after = between('AFTER', 'DONE');
    say(asked(after) === 'data-after-failure missing-1.png missing-2.png missing-3.png' && see(after, 20, 90) === '180 70 120' && see(after, 20, 110) === '50 100 200', 'inline data and SVG still render after three failed network images', asked(after), see(after, 20, 90), see(after, 20, 110));
    const many = between('MANY', 'ABS'), wrong = Array.from({ length: 14 }, (_, i) => [see(many, '21C', hex(i * 720 + 256)), `${hex(100 + i)} ${hex(10 * i)} 0`]).filter(([a, b]) => a !== b);
    say(!wrong.length && !/TOO MANY/.test(many) && /GUARD 0 DEPTH F0000/.test(many), 'more than there is room for: those we look at are there', wrong.slice(0, 3).join(' | '), many.match(/GUARD.*/)?.[0]);
  }));
  process.exit(bad ? 1 : 0);
})();
