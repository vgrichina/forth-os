#!/usr/bin/env node
// web/webgl.fth against the WebGL of headless Chrome: the same calls for both; after each the error, and what it answers.
//   webgl.js             on the emulated ARM, where a list stands for the GPU: errors, answers, hostile calls; no pictures
//   webgl.js phone       writes build/webgl-test/calls.fth and .bin, which draw on the phone and compare the pictures with Chrome's
//   webgl.js phone=out   reads what the phone said                              webgl.js . blend   only tests with this in the name
const fs = require('fs'), { run, DIR } = require('./paint.js'), { chrome, hex, bits } = require('./glsl.js'), { SHADERS } = require('./glsl-shaders.js'), { TESTS } = require('./webgl-calls.js');
const D = 'build/webgl-test'; fs.mkdirSync(D, { recursive: true });

// Runs a test on a WebGL context: gives [result, error] for each call. This text goes into the page
const PAGE = `window.play = (source, more, attrs) => { const c = document.createElement('canvas'); c.width = c.height = 64;
  const gl = c.getContext('webgl', { antialias: false, preserveDrawingBuffer: true, ...attrs }), log = [], names = new Map(), ext = {}; let n = 0;
  const plain = v => v == null ? null : typeof v === 'boolean' ? +v : names.get(v) ?? (v instanceof WebGLActiveInfo ? [v.name, v.size, v.type] : v instanceof WebGLShaderPrecisionFormat ? [v.rangeMin, v.rangeMax, v.precision]
    : ArrayBuffer.isView(v) || Array.isArray(v) ? [...v].map(plain) : v instanceof WebGLUniformLocation || typeof v === 'object' ? 'there' : v);
  const g = new Proxy({}, { get: (_, k) => typeof gl[k] === 'number' ? gl[k] : k === 'VERTEX_ATTRIB_ARRAY_DIVISOR_ANGLE' ? 0x88FE : (...a) => {
    let r; try { r = k === 'getExtension' ? ext[a[0]] = gl.getExtension(...a) : gl[k] ? gl[k](...a) : (ext.ANGLE_instanced_arrays)[k](...a); } catch (e) { return log.push(null), null; }     // a handle of another kind: JavaScript itself says no
    if (/^create/.test(k)) names.set(r, 'h' + n++);
    if (k === 'readPixels') r = a[6];
    log.push([/InfoLog/.test(k) ? +!!r : plain(r), gl.getError()]); return r; } });
  new Function('g', 'more', source)(g, more); gl.getExtension('WEBGL_lose_context').loseContext(); return log; };
  window.names = () => { const r = {}; for (const k in WebGLRenderingContext) if (typeof WebGLRenderingContext[k] === 'number') r[k] = WebGLRenderingContext[k]; return { ...r, VERTEX_ATTRIB_ARRAY_DIVISOR_ANGLE: 0x88FE }; };`;

// The same calls as Forth words. i whole ~ float ? boolean h handle l place of a uniform t text d data
const WORDS = { activeTexture: 'i', attachShader: 'hh', bindAttribLocation: 'hit', bindBuffer: 'ih', bindFramebuffer: 'ih', bindRenderbuffer: 'ih', bindTexture: 'ih', blendColor: '~~~~', blendFuncSeparate: 'iiii', blendEquationSeparate: 'ii',
  bufferData: 'idi', bufferSubData: 'iid', checkFramebufferStatus: 'i=n', clear: 'i', clearColor: '~~~~', clearDepth: '~', clearStencil: 'i', colorMask: '????', compileShader: 'h', copyTexImage2D: 'iiiiiiii', copyTexSubImage2D: 'iiiiiiii',
  cullFace: 'i', depthFunc: 'i', depthMask: '?', depthRange: '~~', detachShader: 'hh', disable: 'i', disableVertexAttribArray: 'i', enable: 'i', enableVertexAttribArray: 'i', finish: '', flush: '', framebufferRenderbuffer: 'iiih',
  framebufferTexture2D: 'iiihi', frontFace: 'i', generateMipmap: 'i', getActiveAttrib: 'hi=a', getActiveUniform: 'hi=a', getAttachedShaders: 'h=k', getAttribLocation: 'ht=n', getBufferParameter: 'ii=k', getError: '=n',
  getFramebufferAttachmentParameter: 'iii=k', getParameter: 'i=k', getProgramInfoLog: 'h=s', getProgramParameter: 'hi=k', getRenderbufferParameter: 'ii=k', getShaderInfoLog: 'h=s', getShaderParameter: 'hi=k', getShaderSource: 'h=s',
  getTexParameter: 'ii=k', getUniform: 'hl=k', getVertexAttrib: 'ii=k', getVertexAttribOffset: 'ii=k', hint: 'ii', isEnabled: 'i=n', lineWidth: '~', linkProgram: 'h', pixelStorei: 'ii', polygonOffset: '~~', renderbufferStorage: 'iiii',
  sampleCoverage: '~?', scissor: 'iiii', shaderSource: 'ht', stencilFuncSeparate: 'iiii', stencilMaskSeparate: 'ii', stencilOpSeparate: 'iiii', texImage2D: 'iiiiiiiid', texParameteri: 'iii', texSubImage2D: 'iiiiiiiid', useProgram: 'h',
  validateProgram: 'h', vertexAttribPointer: 'iii?ii', viewport: 'iiii', getExtension: 't=n', getShaderPrecisionFormat: '.i=p' };
const NAME = { enableVertexAttribArray: 'ENABLEARRAY', disableVertexAttribArray: 'DISABLEARRAY', vertexAttribPointer: 'ATTRIBPOINTER', blendFuncSeparate: 'BLENDFUNC', blendEquationSeparate: 'BLENDEQUATION', stencilFuncSeparate: 'STENCILFUNC',
  stencilMaskSeparate: 'STENCILMASK', stencilOpSeparate: 'STENCILOP', texParameteri: 'TEXPARAMETER', getActiveAttrib: 'ACTIVEATTRIB', getActiveUniform: 'ACTIVEUNIFORM', getAttachedShaders: 'ATTACHED', getAttribLocation: 'ATTRIBLOCATION',
  getBufferParameter: 'BUFFER?', getFramebufferAttachmentParameter: 'ATTACHMENT?', getParameter: 'GETPARAMETER', getProgramInfoLog: 'PROGRAMLOG', getProgramParameter: 'PROGRAM?', getRenderbufferParameter: 'RENDERBUFFER?', getShaderInfoLog: 'SHADERLOG',
  getShaderParameter: 'SHADER?', getShaderSource: 'SOURCE?', getTexParameter: 'TEXPARAMETER?', getUniform: 'UNIFORM?', getVertexAttrib: 'ATTRIB?', getVertexAttribOffset: 'ATTRIB?', isEnabled: 'ENABLED?', getError: 'GETERROR', getExtension: 'EXTENSION',
  getShaderPrecisionFormat: 'PRECISION' };
const SHOW = { n: ' N.', k: ' K.', s: ' S.', a: ' A.', p: ' P.' }, KINDS = { Buffer: 1, Texture: 2, Shader: 3, Program: 4, Framebuffer: 5, Renderbuffer: 6 };
class Data { parts = []; at = 0; add(b) { b = Buffer.from(b); const r = `DATA ${hex(this.at)} + `, p = Buffer.alloc(b.length + 3 & -4); b.copy(p); this.parts.push(p); this.at += p.length; return r; } get all() { return Buffer.concat([...this.parts, Buffer.alloc(4)]); } }
const raw = v => Buffer.from(v.buffer, v.byteOffset, v.byteLength);
function record(names, test, data, wants, pictures) {
  const lines = []; let handles = 0, places = 0, calls = 0;
  const H = v => v == null ? '0' : v.h == null ? '0' : `H# ${hex(v.h)} CELL' @`, D = v => v == null ? '0 0' : typeof v === 'number' ? '0 ' + hex(v) : data.add(raw(v)) + hex(v.byteLength), T = s => data.add(Buffer.from(String(s), 'latin1')) + hex(Buffer.byteLength(String(s), 'latin1'));
  const put = (text, r) => { const want = wants?.[calls++]; lines.push(`." @" ${text} ERR.`); return r; };
  const arg = (t, v) => ({ i: () => hex(v | 0), '~': () => bits(+v), '?': () => v ? '1' : '0', h: () => H(v), l: () => v ? `L# ${hex(v.l)} CELL' @` : '-1', t: () => T(v), d: () => D(v), '.': () => '' })[t]();
  const uniform = (l, v, f, kind) => `${l ? `H# ${hex(l.p.h)} CELL' @ L# ${hex(l.l)} CELL' @` : '0 -1'} ${data.add(raw(f ? new Float32Array(v) : new Int32Array(v)))} ${hex([...v].length)} ${hex(kind)} WG-UNIFORM`;
  const more = {
    getUniformLocation: (p, s) => put(`${H(p)} ${T(s)} WG-UNIFORMLOCATION DUP N. L# ${hex(places)} CELL' !`, wants && wants[calls][0] === null ? null : { l: places++, p }),
    blendFunc: (a, b) => g.blendFuncSeparate(a, b, a, b), blendEquation: a => g.blendEquationSeparate(a, a), stencilFunc: (...a) => g.stencilFuncSeparate(0x408, ...a), stencilMask: a => g.stencilMaskSeparate(0x408, a), stencilOp: (...a) => g.stencilOpSeparate(0x408, ...a),
    texParameterf: (a, b, c) => g.texParameteri(a, b, c), drawArrays: (...a) => put(`${a.map(x => hex(x | 0)).join(' ')} 1 WG-DRAWARRAYS`), drawElements: (...a) => put(`${a.map(x => hex(x | 0)).join(' ')} 1 WG-DRAWELEMENTS`),
    drawArraysInstancedANGLE: (...a) => put(`${a.map(x => hex(x | 0)).join(' ')} WG-DRAWARRAYS`), drawElementsInstancedANGLE: (...a) => put(`${a.map(x => hex(x | 0)).join(' ')} WG-DRAWELEMENTS`), vertexAttribDivisorANGLE: (a, b) => put(`${hex(a)} ${hex(b)} WG-ATTRIBDIVISOR`),
    readPixels: (x, y, w, h, f, t, a) => { const want = wants?.[calls]?.[0], same = want && a.length === want.length && want.some(x => x); put(`${[x, y, w, h, f, t].map(n => hex(n | 0)).join(' ')} PIX ${hex(a.length)} WG-READPIXELS ` +
      (pictures && same ? `PIX ${data.add(new Uint8Array(want))} ${hex(a.length >> 2)} SAME-PIXELS` : '')); if (want) a.set(want); } };
  const g = new Proxy({}, { get: (_, k) => { let m;
    if (k in names) return names[k]; if (more[k]) return more[k];
    if (m = k.match(/^create(.*)/)) return t => put(`${t == null ? '' : hex(t)} WG-CREATE${m[1].toUpperCase()} DUP HANDLE. H# ${hex(handles)} CELL' !`, { h: handles++ });
    if (m = k.match(/^(delete|is)(Buffer|Texture|Shader|Program|Framebuffer|Renderbuffer)$/)) return h => put(`${H(h)} ${KINDS[m[2]]} WG-${m[1] === 'is' ? 'IS? N.' : 'DELETE'}`);
    if (m = k.match(/^uniform(\d)([fi])(v?)$/)) return (l, ...v) => put(uniform(l, m[3] ? v[0] : v, m[2] === 'f', +m[1] + (m[2] === 'f' ? 0 : 0x10)));
    if (m = k.match(/^uniformMatrix(\d)fv$/)) return (l, t, v) => put(uniform(l, v, true, 0x20 + +m[1]));
    if (m = k.match(/^vertexAttrib(\d)fv?$/)) return (i, ...v) => { v = v.flat(); put(`${hex(i)} ${[0, 1, 2, 3].map(j => bits(v[j] ?? (j === 3 ? 1 : 0))).join(' ')} WG-VERTEXATTRIB`); };
    if (WORDS[k] == null) throw Error('no word for ' + k);
    return (...a) => { let [args, r] = WORDS[k].split('=');
      if (k === 'texImage2D' && a.length === 6 || k === 'texSubImage2D' && a.length === 7) { const p = a.pop(); return put(`${a.map(x => hex(x | 0)).join(' ')} ${data.add(raw(p.data))} ${hex(p.width)} ${hex(p.height)} 0 WG-TEX${k === 'texImage2D' ? '' : 'SUB'}PICTURE`); }
      if (args.length !== a.length) throw Error(`${k} has ${args.length} arguments`);
      return put(`${[...args].map((t, i) => arg(t, a[i])).join(' ')} WG-${NAME[k] ?? k.toUpperCase()}${r ? SHOW[r] : ''}`, k === 'getExtension' ? {} : undefined); }; } });
  test.play ? test.play(g) : new Function('g', 'more', test.source)(g, test.more); return lines;
}
const HELP = `400 CONSTANT ROOM#   ROOM# 4 * BUFFER H#   ROOM# 4 * BUFFER L#   40000 CONSTANT PIX#
: CELL' ( a i -- a ) 2 LSHIFT + ;
: N. ." N" U. ;   : S. ." S" TYPE ." |" ;   : A. SWAP >R >R ." A" TYPE ." |" R> R> U. U. ;   : P. ." P" SWAP ROT U. U. U. ;
: K. ." K" SWAP DUP U. OVER U. F AND 4 = IF WG-ANSWER SWAP TYPE ." |" ELSE 0 BEGIN 2DUP > WHILE DUP 2 LSHIFT WG-ANSWER + @ U. 1+ REPEAT 2DROP THEN ;
: HANDLE. ." H" U. ;   : ERR. ." E" WG-GETERROR U. CR ;
VARIABLE MOST   VARIABLE FAR#
VARIABLE ONE'   VARIABLE TWO'   : APART ( i -- n ) DUP ONE' @ + C@ SWAP TWO' @ + C@ - ABS ;
: SAME-PIXELS ( a a' n -- ) 0 MOST ! 0 FAR# ! ROT ONE' ! SWAP TWO' ! FOR 0 4 FOR R@ 1- APART MAX NEXT  DUP MOST @ MAX MOST !  3 > IF 1 FAR# +! THEN 4 ONE' +! 4 TWO' +! NEXT ." D" FAR# @ U. MOST @ U. ;
VARIABLE C'
: FRESH' ( flags -- ) C' @ ?DUP IF WG-GONE THEN 40 40 ROT WG-NEW DUP C' ! 0= IF ." NO CONTEXT " THEN ;
`;
// Without a GPU: each address that it would be told has to be in pages that are in use, up to the last byte
const WATCH = `: IN-USE ( physical bytes -- ) SWAP PHYS WIDE-ROOM -  DUP WIDE-ROOM# U< 0= IF ." OUTSIDE " U. U. EXIT THEN
  DUP ROT + 1- C RSHIFT SWAP C RSHIFT  2DUP < IF 2DROP EXIT THEN  BEGIN DUP PAGE-MAP + C@ 0= IF ." FREED " U. DROP EXIT THEN 2DUP = 0= WHILE 1+ REPEAT 2DROP ;
VARIABLE R>'   : CELL ( i -- n ) R>' @ + 2 LSHIFT RING + @ ;
: SEEN-ONE ( header n -- )              \\ the cells behind it are CELL 0 ..
  OVER 1E RSHIFT 3 = IF  OVER 8 RSHIFT FF AND DUP 38 = IF DROP ." WENT " 2 CELL U. DUP 6 = IF 4 CELL 5 CELL IN-USE THEN ELSE
      30 = IF 0 CELL 100000 AND 0= 0= 1 CELL 3 AND 1 = AND 0 CELL 12 RSHIFT F AND 4 = AND IF 2 BEGIN 2DUP > WHILE DUP 4 + CELL OVER 2 + CELL 9 RSHIFT 1 MAX IN-USE 8 + REPEAT DROP THEN THEN THEN
  ELSE OVER 7FFF AND DUP 220A = IF DROP 0 BEGIN 2DUP > WHILE DUP 1+ CELL OVER 2 + CELL ?DUP IF IN-USE ELSE DROP THEN 4 + REPEAT DROP ELSE 20A6 = IF 0 CELL 1 IN-USE THEN THEN THEN 2DROP ;
: WATCH ( -- ) 0 R>' !  BEGIN R>' @ RING> @ < WHILE 0 CELL DUP 10 RSHIFT 3FFF AND 1+  1 R>' +!  DUP >R SEEN-ONE R> R>' +! REPEAT 0 RING> ! ;
: ERR. WATCH ERR. ;
\\ The way back of a picture, with a pattern where the GPU would have drawn: lines turned, not a byte too many
VARIABLE HOLE   : HOLE@ ( i -- n ) 2 LSHIFT HOLE @ + @ ;
: WAY-BACK ( -- )
  10 10 13 WG-NEW DUP 0= IF ." no context " THEN  4000 WG-CLEAR  HERE HOLE !  101 FOR 5A5A5A5A HERE R@ 1- 2 LSHIFT + ! NEXT
  100 FOR R@ 1- DUP F AND 2 LSHIFT OVER 4 RSHIFT 80 * + BACK + ! NEXT
  HOLE @ 3FF 2 PICK WG-PIXELS  WG-GETERROR 502 = 0= IF ." short room was not refused " THEN  0 HOLE@ 5A5A5A5A = 0= IF ." wrote all the same " THEN
  HOLE @ 400 2 PICK WG-PIXELS  WG-GETERROR IF ." error " THEN  0 100 FOR R@ 1- DUP HOLE@ SWAP F0 XOR = 0= - NEXT ." way back, wrong: " .  100 HOLE@ 5A5A5A5A = 0= IF ." wrote too far " THEN WG-GONE ;
\\ A completed presentation fence retires only the operations included in that fence, once.
: LOAD-BACK ( -- )
  A LOAD ! 5 LOAD-COVERED ! DUE LOAD-FENCE ! RETIRE-LOAD
  LOAD @ A = FENCE RETIRE-LOAD LOAD @ 5 = AND
  RETIRE-LOAD LOAD @ 5 = AND LOAD-COVERED @ 0= AND
  ." load back: " . 0 LOAD ! ;
\\ Repeated index lookups of different ranges and types, with a write invalidating the cached result.
CREATE CACHE-DATA 04030201 , 08070605 ,  CREATE CACHE-NEW 9 ,
: INDEX-BACK ( -- )
  10 10 13 WG-NEW WG-ON  WG-CREATEBUFFER DUP 8893 SWAP WG-BINDBUFFER
  8893 CACHE-DATA 8 88E4 WG-BUFFERDATA  1 LIVE >R
  R@ 0 0 4 BIGGEST' 4 =  R@ 0 4 4 BIGGEST' 8 = AND  R@ 0 0 4 BIGGEST' 4 = AND
  R@ 1 0 2 BIGGEST' 403 = AND  R@ 1 0 2 BIGGEST' 403 = AND
  8893 0 CACHE-NEW 4 WG-BUFFERSUBDATA
  R@ 0 0 4 BIGGEST' 9 = AND  R> 0 4 4 BIGGEST' 8 = AND
  WG-GETERROR 0= AND ." index back: " .  .ID S@ WG-GONE ;
\\ After a refused WG-OPEN no context is left, and nothing writes where its tables would be
: SHUT ( -- ) 10 10 13 WG-NEW DUP WG-ON  2000000 100 WG-OPEN SWAP WG-CREATEPROGRAM SWAP DUP WG-ON WG-GONE  WG-CREATETEXTURE  10 10 13 WG-NEW  CTX @  ." shut: " . . . . .  2000000 1800000 WG-OPEN ." again: " . ;
`;
// Calls that no sane page makes, by chance: any of the words with any numbers, and objects of any kind
function hostile(names, seed, n) {
  let s = seed; const rnd = n => (s = Math.imul(s, 1103515245) + 12345 & 0x7fffffff, (s >> 8) % n), pick = a => a[rnd(a.length)], values = Object.values(names), NUMBERS = [0, 1, 2, 3, 4, 5, 7, 8, 12, 15, 16, 17, 31, 32, 63, 64, 100, 255, 256, 1000, 4095, 4096, 4097, 65535, 65536, 0x7FFFFFFF, -1, -2, -4096, 0x80000000 | 0];
  return g => { const H = [null], L = [null], P = []; const near = ['ARRAY_BUFFER', 'ELEMENT_ARRAY_BUFFER', 'STATIC_DRAW', 'TEXTURE_2D', 'RGBA', 'RGB', 'UNSIGNED_BYTE', 'UNSIGNED_SHORT', 'FLOAT', 'FRAMEBUFFER', 'RENDERBUFFER', 'COLOR_ATTACHMENT0', 'DEPTH_ATTACHMENT', 'DEPTH_COMPONENT16', 'TEXTURE_CUBE_MAP', 'TEXTURE_CUBE_MAP_POSITIVE_X', 'FRONT', 'TEXTURE_MIN_FILTER', 'NEAREST'].map(k => names[k]);
    const v = 'attribute vec4 a, b; uniform mat4 m[3]; varying vec4 k; void main() { k = b + m[2][1]; gl_Position = a; gl_PointSize = b.x; }', f = 'precision mediump float; varying vec4 k; uniform sampler2D s; uniform samplerCube q; uniform vec4 c[4]; void main() { gl_FragColor = texture2D(s, k.xy) + textureCube(q, k.xyz) * c[3]; }';
    for (let i = 0; i < 2; i++) { const p = g.createProgram(); for (const [k, t] of [[g.VERTEX_SHADER, v], [g.FRAGMENT_SHADER, f]]) { const x = g.createShader(k); H.push(x); g.shaderSource(x, t); g.compileShader(x); g.attachShader(p, x); } g.linkProgram(p); g.useProgram(p); H.push(p); P.push(p); for (const n of ['m', 'm[1]', 's', 'q', 'c', 'c[2]']) L.push(g.getUniformLocation(p, n)); }
    for (const k of ['Buffer', 'Buffer', 'Buffer', 'Texture', 'Texture', 'Texture', 'Framebuffer', 'Framebuffer', 'Renderbuffer', 'Renderbuffer']) H.push(g['create' + k]());
    const sane = [() => { g.bindBuffer(g.ARRAY_BUFFER, pick(H)); g.bufferData(g.ARRAY_BUFFER, 48 + rnd(200), g.STATIC_DRAW); const i = rnd(2); g.enableVertexAttribArray(i); g.vertexAttribPointer(i, 1 + rnd(4), pick([g.FLOAT, g.UNSIGNED_BYTE, g.SHORT]), rnd(2) > 0, rnd(9) * 4, rnd(12) * 4); }, () => g.drawArrays(rnd(7), rnd(4), rnd(12)), () => { g.bindBuffer(g.ELEMENT_ARRAY_BUFFER, pick(H)); g.bufferData(g.ELEMENT_ARRAY_BUFFER, new Uint8Array(Array.from({ length: 40 }, () => rnd(9))), g.STATIC_DRAW); g.drawElements(4, rnd(20), g.UNSIGNED_BYTE, rnd(20)); },
      () => { g.bindTexture(pick([g.TEXTURE_2D, g.TEXTURE_CUBE_MAP]), pick(H)); g.texParameteri(g.TEXTURE_2D, g.TEXTURE_MIN_FILTER, pick([g.NEAREST, g.LINEAR_MIPMAP_LINEAR])); const w = pick([1, 2, 4, 16, 33]), h = pick([1, 2, 16, 9]); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA, w, h, 0, g.RGBA, g.UNSIGNED_BYTE, null); if (rnd(2)) g.generateMipmap(g.TEXTURE_2D); }, () => { g.bindFramebuffer(g.FRAMEBUFFER, pick(H)); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, pick(H), 0); g.checkFramebufferStatus(g.FRAMEBUFFER); }, () => g.bindFramebuffer(g.FRAMEBUFFER, null), () => g.useProgram(pick(P)),
      () => { g.bindRenderbuffer(g.RENDERBUFFER, pick(H)); g.renderbufferStorage(g.RENDERBUFFER, pick([g.RGBA4, g.DEPTH_COMPONENT16, g.DEPTH_STENCIL]), 1 + rnd(40), 1 + rnd(40)); g.framebufferRenderbuffer(g.FRAMEBUFFER, pick([g.DEPTH_ATTACHMENT, g.COLOR_ATTACHMENT0]), g.RENDERBUFFER, pick(H)); }, () => { const [k, i] = pick([['Buffer', 8], ['Texture', 11], ['Framebuffer', 14], ['Renderbuffer', 16]]); if (rnd(4) === 0) { const j = i + rnd(2) - 1; g['delete' + k](H[j]); H[j] = g['create' + k](); } },
      () => g.copyTexImage2D(g.TEXTURE_2D, 0, g.RGBA, rnd(80) - 9, rnd(80) - 9, pick([4, 16, 33]), pick([4, 16]), 0), () => g.readPixels(rnd(70) - 9, rnd(70) - 9, rnd(20), rnd(20), g.RGBA, g.UNSIGNED_BYTE, new Uint8Array(1600)), () => g.clear(pick([0x4000, 0x4100, 0x4500])), () => { g.scissor(rnd(90) - 9, rnd(90) - 9, rnd(90), rnd(90)); g.viewport(rnd(90) - 9, rnd(90) - 9, rnd(90), rnd(90)); }];
    const words = Object.keys(WORDS).filter(k => !/^get(Extension|Error)|PrecisionFormat|bufferData/.test(k));
    for (let i = 0; i < n; i++) { if (rnd(5) < 3) { pick(sane)(); continue; } const k = pick(words), num = () => rnd(3) ? pick(near) : rnd(2) ? pick(NUMBERS) : pick(values);
      g[k](...[...WORDS[k].split('=')[0]].map(t => ({ i: num, '~': () => pick([0, 1, -1, .5, 1e30, NaN, Infinity]), '?': () => rnd(2), h: () => pick(H), l: () => pick(L), t: () => pick(['a', 'b', 'm', 'c[1]', 'nothing', 'x'.repeat(rnd(300)), v, f]), d: () => rnd(3) ? new Uint8Array(rnd(600)) : null })[t]())); } };
}
function parse(line, handles) {               // what our side printed for a call, as Chrome's side has it
  const e = line.match(/E([0-9A-F]+) *$/); let r = null, d = null, m;
  const x = s => parseInt(s, 16), s = line.slice(0, e?.index);
  if (m = s.match(/D(\w+) (\w+)/)) d = [x(m[1]), x(m[2])];
  if (m = s.match(/H([0-9A-F]+) /)) { const h = x(m[1]); if (h) handles.set(h, 'h' + handles.size); r = h ? handles.get(h) : null; }
  else if (m = s.match(/^N([0-9A-F]+)/)) r = x(m[1]) | 0; else if (m = s.match(/^S([^]*)\|/)) r = m[1]; else if (m = s.match(/^A([^]*)\|(\w+) (\w+)/)) r = m[1] ? [m[1], x(m[3]), x(m[2])] : null;
  else if (m = s.match(/^P(\w+) (\w+) (\w+)/)) r = [x(m[1]), x(m[2]), x(m[3])];
  else if (m = s.match(/^K(\w+) (\w+) ([^]*)/)) { const k = x(m[1]), n = x(m[2]), v = m[3].trim().split(/\s+/).filter(Boolean).map(t => { const i = x(t); if (k % 16 === 5) return i ? handles.get(i) ?? 'unknown' : null; if (k % 16 === 2) { const b = Buffer.alloc(4); b.writeUInt32LE(i >>> 0); return b.readFloatLE(); } return i | 0; });
    r = k === 4 ? m[3].slice(0, m[3].lastIndexOf('|')) : k === 0 ? null : k >= 16 ? v : v[0]; }
  return { r, e: e ? x(e[1]) : 'none', d };
}
const alike = (a, b) => a === b || typeof a === 'number' && typeof b === 'number' && Math.abs(a - b) <= 1e-5 * Math.max(1, Math.abs(a)) || Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((x, i) => alike(x, b[i]));

// The words of the web page, web-os/sys/webgl.fth: the image for JavaScript in a Worker of Chrome, its main thread taken for Node's
async function onWeb(text, bytes) {
  fs.writeFileSync(D + '/image.fth', `HEX
VARIABLE ARENA>
: IMAGE ( w h levels kind -- image ) 2DROP HERE >R SWAP , ,  R@ @ 1F + -20 AND 2 LSHIFT R@ 4 + @ * ALLOT R> ;
: LEVEL ( n image -- a w h line ) NIP DUP 8 + SWAP DUP @ SWAP 4 + @ OVER 1F + -20 AND 2 LSHIFT ;
CODE SPEAK  -- { if (typeof process !== 'object') self.process = {}; } ;  SPEAK
`);     // gpu.fth's, without a glass; and what is printed comes out in a page too
  const node = await run('js', 'webgl', [D + '/image.fth', 'web-os/sys/webgl.fth'], text, bytes); if (!node.includes('NOT OPEN')) console.log('Node:', node.slice(0, 600));
  const image = fs.readFileSync(DIR + '/js-webgl/forth.img').toString('base64'); let out = '';
  await chrome(async ask => {
    await ask(`window.vmText = ${JSON.stringify(fs.readFileSync('vm/js.js', 'utf8'))}; window.un64 = s => Uint8Array.from(atob(s), c => c.charCodeAt(0)); window.image = un64('${image}'); window.parts = []; 1`);
    for (let i = 0; i < bytes.length; i += 3 << 18) await ask(`parts.push(un64('${bytes.subarray(i, i + (3 << 18)).toString('base64')}')); 1`);
    await ask(`(() => { const all = new Uint8Array(parts.reduce((n, p) => n + p.length, 0)); let at = 0; for (const p of parts) { all.set(p, at); at += p.length; } document.body.append(document.createElement('canvas'), document.createElement('pre')); window.out = ''; window.over = 0; window.node = 1;
      window.process = { argv: [0, 0, 0, 1], stdin: { on() { return this; } }, stdout: { write: s => { out += s; } }, exit: () => { over = 1; }, getBuiltinModule: () => ({ readFileSync: () => all }) };
      window.mem = new SharedArrayBuffer(256 << 20); new Uint8Array(mem).set(image); const w = new Worker(URL.createObjectURL(new Blob([vmText]))); w.onerror = e => { out += 'ERROR ' + e.message; over = 1; };
      w.onmessage = e => { try { (0, eval)(e.data); } catch (x) { out += 'main: ' + x.message; } }; w.postMessage([mem]); })()`);
    for (let i = 0, was = -1; i < 600; i++) { await new Promise(r => setTimeout(r, 200)); out = await ask('out'); if (await ask('over')) break; if (/ \?/.test(out.slice(-200)) && out.length === was) break; was = out.length; }
  }, ['--enable-features=SharedArrayBuffer']);
  return out.replace(/\r/g, '');
}

// Where we differ and mean it: masks are the caller's to take as unsigned; Chrome keeps a stride that it refused; draws beyond a buffer's end
// are refused here, Chrome draws with zeros (both allowed); a new size of level 0 lets the smaller levels go;
// mediump is as exact as highp; there are 16 units for textures, not 32
const KNOWN = [/8DF[01] WG-PRECISION/, /DATA 998 \+  1 11 WG-UNIFORM/, / (8CA4|8CA5|B93|B98) WG-GETPARAMETER/, /1 8624 WG-ATTRIB\?/, /DE1 1 0 0 0 0 1 1 WG-COPYTEXSUBIMAGE2D/];
async function main() {
  const [mode = '.', only] = process.argv.slice(2), phone = mode.startsWith('phone'), web = mode === 'web', list = [], body = f => { const s = f.toString(); return s.slice(s.indexOf('{') + 1, s.lastIndexOf('}')); };
  for (const [name, f, o = {}] of TESTS) list.push({ name, source: body(f), more: {}, ...o });
  for (const t of SHADERS) list.push({ name: 'shader ' + t.name, source: body(TESTS.shader), more: t, flags: 0x33, picture: 1, attrs: { alpha: true } });
  const tests = list.filter(t => !only || t.name.includes(only)), data = new Data; let names, bad = 0; const fail = (...a) => { bad++; console.log('WRONG', ...a); };
  await chrome(async ask => { await ask(PAGE); names = await ask('names()'); if (!phone && !web && (!only || only === 'hostile')) for (let i = 0; i < 12; i++) tests.push({ name: `hostile ${i}`, more: {}, play: hostile(names, 77 + i, 400) }); for (const t of tests) if (!t.play) t.want = await ask(`play(${JSON.stringify(t.source)}, ${JSON.stringify(t.more)}, ${JSON.stringify(t.attrs ?? {})})`); });
  const text = tests.filter(t => phone ? t.picture : true).map(t => { t.lines = record(names, t, data, t.want, phone || web); return `${hex(t.flags ?? 0x33)} FRESH' ." TEST ${t.name} " CR\n` + t.lines.join('\n'); }).join('\n');
  if (mode === 'phone') { fs.writeFileSync(D + '/calls.fth', text + '\n." ENDED "\n'); fs.writeFileSync(D + '/help.fth', 'HEX\n' + HELP + ': ERR. PET ERR. ;\n'); for (let i = 0; i * 0x20000 < data.at; i++) fs.writeFileSync(`${D}/data${i}.bin`, data.all.subarray(i * 0x20000, i * 0x20000 + 0x20000));     // small pieces: the watchdog bites after 8 s
     return console.log(`${text.length} bytes of calls, ${data.at} of data`); }
  const said = phone ? '' : data.add(Buffer.from(text, 'latin1')) + hex(text.length) + ' EVALUATE';
  const out = phone ? fs.readFileSync(mode.slice(6), 'latin1').replace(/\r/g, '') : web ? await onWeb(HELP + '6000000 CONSTANT PIX  : OPENS 0 0 WG-OPEN 0= IF ." NOT OPEN " CR BYE THEN ;  OPENS\n' + said + '\n." ENDED " .S CR BYE', data.all) : await run('arm', 'webgl', ['test/gpulist.fth', 'web/glsl64.fth', 'web/glslpre.fth', 'web/glsl.fth', 'web/glsla4.fth', 'web/glslgpu.fth', 'web/webgl.fth'], HELP + WATCH + '1800000 CONSTANT PIX  : OPENS 2000000 1800000 WG-OPEN 0= IF ." NOT OPEN " THEN ;  OPENS\n' + said + '\nWAY-BACK LOAD-BACK INDEX-BACK SHUT ." ENDED " .S BYE', data.all, 60000);
  fs.writeFileSync(D + '/seen.json', JSON.stringify(tests.map(t => [t.name, t.lines, t.want])));
  const parts = out.split('TEST ').slice(1); let calls = 0, refused = 0;
  for (const t of tests.filter(t => t.lines)) { const p = parts.find(p => p.startsWith(t.name + ' ')); if (!p) { fail(t.name, 'did not run'); continue; }
    const lines = p.split('@').slice(1).map(s => (s.match(/^[^]*?E[0-9A-F]+ *(?=\n)/)?.[0] ?? s.split('\n')[0]).replace(/\n/g, ' ')), handles = new Map; let wrong = 0, seen = '';
    t.lines.forEach((l, i) => { const w = t.want?.[i]; if (/OUTSIDE|FREED/.test(lines[i]) && wrong++ < 6) fail(t.name, l.slice(5, 150), 'shows the GPU', lines[i]); if (lines[i] == null) { if (!wrong++) fail(t.name, 'ended at', l, p.slice(-300)); return; } calls++; if (!w) return;
      const o = parse(lines[i], handles); let r = o.r; if (/LOG S\./.test(l)) r = +!!r; if (/GETPARAMETER/.test(l) && typeof r === 'string' || /READPIXELS|LOCATION DUP/.test(l)) r = w[0]; if (/EXTENSION/.test(l)) r = r ? 'there' : null; if (/KEEP OUT/.test(l)) return;
      const n = l.match(/ (\w+) (?:140\d \w+ )?(\w+) WG-DRAW/); if (!phone && !web && t.picture && n && !/^0+$/.test(n[1]) && n[2] !== '0' && !w[1] && !o.e && !/viewport/.test(t.name) && !lines[i].includes(`WENT ${n[1]} `) && wrong++ < 6) fail(t.name, `call ${i}:`, l.slice(5, 150), 'drew nothing');
      if (o.d) { seen = `${o.d[0]} pixels more than 3 away, at most ${o.d[1]}`; if (o.d[0] * 1000 > (t.more.loose ?? t.loose ?? 5) * 4096) { wrong++; fail(t.name, seen); } }
      if ((!alike(r, w[0]) || o.e !== w[1]) && (KNOWN.some(k => k.test(l)) || /WG-DRAW/.test(l) && o.e === 0x502 && w[1] === 0 && /drawing wrongly|instances/.test(t.name) && ++refused ? 0 : wrong++ < 6)) fail(t.name, `call ${i}:`, l.slice(5, 150), 'gives', JSON.stringify(r)?.slice(0, 90), hex(o.e), 'and Chrome', JSON.stringify(w[0])?.slice(0, 90), hex(w[1])); });
    if (!wrong && seen) console.log(t.name + ':', seen); }
  if (!phone && !web && !/way back, wrong: 0 +load back: -1 +index back: -1 +shut: 0 0 0 0 0 +again: -1 +ENDED/.test(out)) fail('the way back of a picture, or what is after a refused WG-OPEN:', out.slice(-200));
  if (!out.includes('ENDED')) fail('did not end:', out.slice(-600)); else if (!phone) console.log('stack', out.split('ENDED')[1].trim());
  console.log(`${tests.length} tests, ${calls} calls, ${refused} draws refused that Chrome did`); console.log(bad ? bad + ' wrong' : 'all right'); process.exitCode = bad ? 1 : 0;
}
globalThis.ImageData ??= class { constructor(data, width, height) { Object.assign(this, { data, width, height }); } };
if (require.main === module) main(); else module.exports = { record, Data, hostile, onWeb };
