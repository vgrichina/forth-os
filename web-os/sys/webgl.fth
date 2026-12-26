\ webgl.fth: the words of web/webgl.fth for a web page: WebGL 1 and a WebGL 2 subset on a canvas that nobody sees, in the Worker that Forth runs in.
\ The top of web/webgl.fth says what they take and give. The picture gets to the glass as an IMAGE of gpu.fth, a copy here.
\ Node has no WebGL: there WG-OPEN says 0. The pictures lie in the memory that WG-OPEN gets; with none, among the images of gpu.fth, and when there is no room there either, in JavaScript (WG-IMAGE is 0 then).
HEX  NATIVE-ON
200 BUFFER WG-ANSWER
CREATE WG-SCRATCH 2000 ALLOT          \ texts that we give
CODE WG-HOST  {
  const W = J.wg = { all: new Map, objects: [null], n: 0, on: null, answer: 0, scratch: 0 }, f32 = new Float32Array(1), i32 = new Int32Array(f32.buffer);
  const kinds = [, 'WebGLBuffer', 'WebGLTexture', 'WebGLShader', 'WebGLProgram', 'WebGLFramebuffer', 'WebGLRenderbuffer', 'WebGLVertexArrayObjectOES', 'WebGLVertexArrayObject'];
  W.used = new Map; W.room = [0, 0];      /* pictures: where, how long */
  W.take = n => { n = n + 63 & -64; let at = W.room[0] + 63 & -64; for (const [a, m] of [...W.used].sort((x, y) => x[0] - y[0])) { if (a - at >= n) break; at = Math.max(at, a + m); }
    if (at + n > W.room[0] + W.room[1]) return 0; W.used.set(at, n); return at; };
  W.f = n => (i32[0] = n, f32[0]);  W.bits = x => (f32[0] = x, i32[0]);
  W.text = (a, u) => String.fromCharCode(...B.slice(a, a + u));
  W.put = (s, a, most) => { s = String(s ?? '').slice(0, most); for (let i = 0; i < s.length; i++) B[a + i] = s.charCodeAt(i); return s.length; };
  W.keep = x => { if (!x) return 0; let i = W.objects.indexOf(x); if (i < 0) i = W.objects.push(x) - 1; return i; };
  W.kinds = kinds; W.vaoKinds = new WeakMap;
  W.vao = g => typeof WebGL2RenderingContext === "function" && g instanceof WebGL2RenderingContext ? g : g.getExtension("OES_vertex_array_object");
  W.vaoCall = (g, method, ...args) => { const v = W.vao(g); return v[method + (v === g ? "" : "OES")](...args); };
  const err = 1282;
  W.obj = (h, kind) => { if (!h) return null; const x = W.objects[h]; if (kind >= 7) return W.vaoKinds.get(x) === kind ? x : undefined; const K = globalThis[kinds[kind]]; return x && K && x instanceof K ? x : undefined; };
  /* one call: nothing happens without a context; an exception or a handle of the wrong kind is INVALID_OPERATION */
  W.go = (f, no = 0) => { const c = W.on; if (!c) return no; try { const r = f(c.g, c); return r === undefined ? no : r; } catch (e) { c.error ||= err; return no; } };
  W.h = (h, kind) => { const x = W.obj(h, kind); if (x === undefined) throw Error('handle'); return x; };
  W.data = (a, u) => a ? new Uint8Array(B.slice(a, a + u).buffer) : null;
  W.pixels = (a, u, type) => { if (!a) return null; const b = B.slice(a, a + (u & -2)).buffer; return type === 0x1401 ? W.data(a, u) : new Uint16Array(b); };
  W.reply = v => { const A = W.answer >> 2, one = (x, i) => { M[A + i] = x; };
    if (v == null) return [0, 0]; if (typeof v === 'boolean') return one(+v, 0), [3, 1]; if (typeof v === 'string') return [4, W.put(v, W.answer, 0x200)];
    if (typeof v === 'number') return (v | 0) === v || v >>> 0 === v ? (one(v, 0), [1, 1]) : (one(W.bits(v), 0), [2, 1]);
    if (v instanceof Float32Array) return v.forEach((x, i) => one(W.bits(x), i)), [0x12, v.length];
    if (ArrayBuffer.isView(v)) return v.forEach((x, i) => one(x, i)), [0x11, v.length];
    if (Array.isArray(v)) return typeof v[0] === 'boolean' ? (v.forEach((x, i) => one(+x, i)), [0x13, v.length]) : (v.forEach((x, i) => one(W.keep(x), i)), [0x15, v.length]);
    one(W.keep(v), 0); return [5, 1]; };
  const FLOATS = new Set([0x0B73, 0x0B21, 0x8038, 0x2A00, 0x80AA]);
  W.ask = f => { const c = W.on; if (!c) return [0, 0]; try { return W.reply(f(c.g, c)); } catch (e) { c.error ||= err; return [0, 0]; } };
  W.param = n => { const c = W.on; if (!c) return [0, 0]; const v = c.g.getParameter(n); if (FLOATS.has(n) && typeof v === 'number') { M[W.answer >> 2] = W.bits(v); return [2, 1]; } return W.reply(v); };
  W.unpremultiply = d => { for (let i = 0; i < d.length; i += 4) { const a = d[i + 3]; if (a && a < 255) for (let k = 0; k < 3; k++) d[i + k] = Math.min(255, d[i + k] * 255 / a + .5 | 0); } return d; };
} ;
CODE WG-START  a s room n -- ok { J.wg.answer = a; J.wg.scratch = s; J.wg.room = [room, n]; J.wg.used.clear(); const ok = typeof OffscreenCanvas === 'function' && !!new OffscreenCanvas(1, 1).getContext('webgl') ? -1 : 0 } ;
CODE WG-FORGET J.wg.all.forEach(c => c.g.getExtension('WEBGL_lose_context')?.loseContext()); J.wg.all.clear(); J.wg.on = null; J.wg.objects = [null]; J.wg.used.clear() ;
: WG-OPEN   ( a n -- ok? ) >R >R WG-HOST WG-ANSWER WG-SCRATCH R> R> WG-START ;
: WG-TIDY   ( -- ) WG-FORGET ;
CODE (NEW)  w h flags -- c { let c = 0; const W = J.wg, o = { alpha: !!(flags & 1), depth: !!(flags & 2), stencil: !!(flags & 4), antialias: false, premultipliedAlpha: !!(flags & 16), preserveDrawingBuffer: true };
  const g = J.wg && W.all.size < 8 && new OffscreenCanvas(Math.min(4096, Math.max(1, w)), Math.min(4096, Math.max(1, h))).getContext(flags & 64 ? 'webgl2' : 'webgl', o);
  if (g) { c = ++W.n; W.all.set(c, W.on = { g, c, flags, drew: 0, error: 0, image: 0, was: 0 }); } } ;
CODE WG-WEBGL2? -- f { const f = typeof OffscreenCanvas === "function" && typeof WebGL2RenderingContext === "function" ? -1 : 0 } ;
: WG-NEW    ( w h flags -- c | 0 ) (NEW) ;
CODE WG-ON    c -- { J.wg.on = J.wg.all.get(c) ?? null } ;
CODE WG-GONE  c -- { const W = J.wg, x = W.all.get(c); if (x) { W.used.delete(x.image); x.g.getExtension('WEBGL_lose_context')?.loseContext(); W.all.delete(c); if (W.on === x) W.on = null; } } ;
CODE WG-SIZE  w h -- { J.wg.go((g, c) => { g.canvas.width = Math.min(4096, Math.max(1, w)); g.canvas.height = Math.min(4096, Math.max(1, h)); c.drew = 0; c.pix = null; }) } ;
CODE WG-SIZE? -- w h { const g = J.wg.on?.g, w = g ? g.drawingBufferWidth : 0, h = g ? g.drawingBufferHeight : 0 } ;

\ --- the picture. The context always keeps what it drew; without preserveDrawingBuffer it is wiped here, all but the script's state ---
CODE (READ-ALL)  to flip -- { J.wg.go((g, c) => { const w = g.drawingBufferWidth, h = g.drawingBufferHeight, b = new Uint8Array(w * h * 4), f = g.getParameter(g.FRAMEBUFFER_BINDING), p = g.getParameter(g.PACK_ALIGNMENT);
  g.bindFramebuffer(g.FRAMEBUFFER, null); g.pixelStorei(g.PACK_ALIGNMENT, 4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, b); g.bindFramebuffer(g.FRAMEBUFFER, f); g.pixelStorei(g.PACK_ALIGNMENT, p);
  if ((c.flags & 17) === 1) for (let i = 0; i < b.length; i += 4) for (let k = 0; k < 3; k++) b[i + k] = b[i + k] * b[i + 3] / 255 + .5 | 0;
  if (!to) c.pix = b; else if (flip > 0) { const line = w * 4 + 31 & -32; for (let y = 0; y < h; y++) B.set(b.subarray(y * w * 4, (y + 1) * w * 4), to + y * line); }
  else for (let y = 0; y < h; y++) B.set(b.subarray(y * w * 4, (y + 1) * w * 4), to + (h - 1 - y) * w * 4); }) } ;
CODE (DREW?)  -- f { const c = J.wg.on, f = c && c.drew && !c.g.isContextLost() ? -1 : 0 } ;
CODE (AFTER)  J.wg.go((g, c) => { c.drew = 0; if (c.flags & 32) return; const f = g.getParameter(g.FRAMEBUFFER_BINDING), s = g.isEnabled(g.SCISSOR_TEST), m = g.getParameter(g.COLOR_WRITEMASK), cc = g.getParameter(g.COLOR_CLEAR_VALUE), z = g.getParameter(g.DEPTH_CLEAR_VALUE), d = g.getParameter(g.DEPTH_WRITEMASK), t = g.getParameter(g.STENCIL_CLEAR_VALUE), w = g.getParameter(g.STENCIL_WRITEMASK), W = g.getParameter(g.STENCIL_BACK_WRITEMASK);
  g.bindFramebuffer(g.FRAMEBUFFER, null); g.disable(g.SCISSOR_TEST); g.colorMask(true, true, true, true); g.clearColor(0, 0, 0, 0); g.clearDepth(1); g.depthMask(true); g.clearStencil(0); g.stencilMask(255); g.clear(17664);
  g.bindFramebuffer(g.FRAMEBUFFER, f); if (s) g.enable(g.SCISSOR_TEST); g.colorMask(...m); g.clearColor(...cc); g.clearDepth(z); g.depthMask(d); g.clearStencil(t); g.stencilMaskSeparate(g.FRONT, w); g.stencilMaskSeparate(g.BACK, W); }) ;
CODE (PICTURE)  -- image wh { const c = J.wg.on, image = c ? c.image : 0, wh = c ? c.was : 0 } ;
CODE (PICTURE!) image wh -- { const c = J.wg.on; if (c) { if (c.image !== image) J.wg.used.delete(c.image); c.image = image; c.was = wh; } } ;
CODE (TAKE) bytes -- a { const W = J.wg, a = W.room[1] ? W.take(bytes) : -1 } ;
: OWN-IMAGE ( w h -- image | 0 )        \ in the room of WG-OPEN; with none, 0: the frame stays in JavaScript
  OVER 4 * 1F + -20 AND OVER * 80 + (TAKE)  DUP 1 < IF NIP NIP 0 MAX EXIT THEN
  ARENA> @ >R  ARENA> !  1 10 IMAGE  R> ARENA> ! ;
CODE (WRONG)  { const c = J.wg.on; if (c) c.error ||= 1282 } ;
CODE (ON?)  -- c { const c = J.wg.on ? J.wg.on.c : 0 } ;
: (FRAME)   ( -- new? )
  (DREW?) 0= IF 0 EXIT THEN  WG-SIZE? 10 LSHIFT OR  (PICTURE) ROT DUP >R = 0= IF DROP WG-SIZE? OWN-IMAGE THEN  DUP R> (PICTURE!)
  DUP 0= IF 1 (READ-ALL) (AFTER) -1 EXIT THEN  0 SWAP LEVEL DROP 2DROP 1 (READ-ALL) (AFTER) -1 ;
: WG-FRAME  ( c -- new? ) (ON?) >R WG-ON (FRAME) R> WG-ON ;
: WG-IMAGE  ( c -- image | 0 ) (ON?) >R WG-ON (PICTURE) DROP R> WG-ON ;
CODE (FROM-JS) to -- { const c = J.wg.on, b = c && c.pix, w = c ? c.g.drawingBufferWidth : 0, h = c ? c.g.drawingBufferHeight : 0;
  if (b && b.length === w * h * 4) for (let y = 0; y < h; y++) B.set(b.subarray(y * w * 4, (y + 1) * w * 4), to + (h - 1 - y) * w * 4); else B.fill(0, to, to + w * h * 4); } ;
CODE (UPSIDE) to a w h line -- { for (let y = 0; y < h; y++) B.copyWithin(to + y * w * 4, a + (h - 1 - y) * line, a + (h - 1 - y) * line + w * 4); } ;
: FROM-PICTURE ( to -- )                \ what it drew is in the picture now
  (PICTURE) DROP ?DUP 0= IF (FROM-JS) EXIT THEN  0 SWAP LEVEL (UPSIDE) ;
: WG-PIXELS ( to bytes c -- )
  (ON?) >R WG-ON  WG-SIZE? * 2 LSHIFT < IF DROP (WRONG) ELSE (DREW?) IF 0 (READ-ALL) ELSE FROM-PICTURE THEN THEN R> WG-ON ;

\ --- objects ---
CODE WG-CREATEBUFFER -- h { const h = J.wg.go(g => J.wg.keep(g.createBuffer())) } ;            CODE WG-CREATETEXTURE -- h { const h = J.wg.go(g => J.wg.keep(g.createTexture())) } ;
CODE WG-CREATEPROGRAM -- h { const h = J.wg.go(g => J.wg.keep(g.createProgram())) } ;          CODE WG-CREATEFRAMEBUFFER -- h { const h = J.wg.go(g => J.wg.keep(g.createFramebuffer())) } ;
CODE WG-CREATERENDERBUFFER -- h { const h = J.wg.go(g => J.wg.keep(g.createRenderbuffer())) } ; CODE WG-CREATESHADER k -- h { const h = J.wg.go(g => J.wg.keep(g.createShader(k))) } ;
CODE WG-CREATEVERTEXARRAY -- h { const h = J.wg.go((g, c) => { const x = J.wg.vaoCall(g, "createVertexArray"); if (x) J.wg.vaoKinds.set(x, c.flags & 64 ? 8 : 7); return J.wg.keep(x); }) } ;
CODE WG-BINDVERTEXARRAY h -- { J.wg.go((g, c) => J.wg.vaoCall(g, "bindVertexArray", J.wg.h(h, c.flags & 64 ? 8 : 7))) } ;
CODE WG-DELETE h k -- { J.wg.go(g => { const W = J.wg, x = W.h(h, k); if (x && k >= 7) W.vaoCall(g, 'deleteVertexArray', x); else if (x) g['delete' + ['', 'Buffer', 'Texture', 'Shader', 'Program', 'Framebuffer', 'Renderbuffer'][k]](x); }) } ;
CODE WG-LET-GO h k -- f { J.wg.objects[h] = null; const f = -1 } ;   \ it lives on as long as WebGL needs it
CODE WG-KIND? h -- k { const x = J.wg.objects[h], k = x ? J.wg.vaoKinds.get(x) || J.wg.kinds.findIndex(n => n && globalThis[n] && x instanceof globalThis[n]) : 0 } ;
CODE WG-ERROR! n -- { const c = J.wg.on; if (c && !c.g.isContextLost()) c.error ||= n } ;
CODE WG-IS? h k -- f { const f = J.wg.go(g => { const x = J.wg.obj(h, k); return x && (k >= 7 ? J.wg.vaoCall(g, 'isVertexArray', x) : g['is' + ['', 'Buffer', 'Texture', 'Shader', 'Program', 'Framebuffer', 'Renderbuffer'][k]](x)) ? 1 : 0; }) } ;
CODE WG-BINDBUFFER t h -- { J.wg.go(g => g.bindBuffer(t, J.wg.h(h, 1))) } ;                    CODE WG-BINDTEXTURE t h -- { J.wg.go(g => g.bindTexture(t, J.wg.h(h, 2))) } ;
CODE WG-BINDFRAMEBUFFER t h -- { J.wg.go(g => g.bindFramebuffer(t, J.wg.h(h, 5))) } ;          CODE WG-BINDRENDERBUFFER t h -- { J.wg.go(g => g.bindRenderbuffer(t, J.wg.h(h, 6))) } ;
CODE WG-ACTIVETEXTURE u -- { J.wg.go(g => g.activeTexture(u)) } ;
CODE WG-BUFFERDATA t a u usage -- { J.wg.go(g => g.bufferData(t, a ? J.wg.data(a, u) : u, usage)) } ;   CODE WG-BUFFERSUBDATA t o a u -- { J.wg.go(g => g.bufferSubData(t, o, J.wg.data(a, u))) } ;
CODE WG-PIXELSTOREI k n -- { J.wg.go(g => g.pixelStorei(k, n)) } ;
CODE WG-TEXIMAGE2D t l i w h b f y a u -- { J.wg.go(g => g.texImage2D(t, l, i, w, h, b, f, y, J.wg.pixels(a, u, y))) } ;
CODE WG-TEXSUBIMAGE2D t l px py w h f y a u -- { J.wg.go(g => g.texSubImage2D(t, l, px, py, w, h, f, y, J.wg.pixels(a, u, y))) } ;
CODE WG-TEXPICTURE t l i f y a w h m -- { J.wg.go(g => { const d = J.wg.data(a, w * h * 4); if (m) J.wg.unpremultiply(d); g.texImage2D(t, l, i, f, y, new ImageData(new Uint8ClampedArray(d.buffer), w, h)); }) } ;
CODE WG-TEXSUBPICTURE t l px py f y a w h m -- { J.wg.go(g => { const d = J.wg.data(a, w * h * 4); if (m) J.wg.unpremultiply(d); g.texSubImage2D(t, l, px, py, f, y, new ImageData(new Uint8ClampedArray(d.buffer), w, h)); }) } ;
CODE WG-COPYTEXIMAGE2D t l i a b w h c -- { J.wg.go(g => g.copyTexImage2D(t, l, i, a, b, w, h, c)) } ;   CODE WG-COPYTEXSUBIMAGE2D t l a b c d w h -- { J.wg.go(g => g.copyTexSubImage2D(t, l, a, b, c, d, w, h)) } ;
CODE WG-TEXPARAMETER t k n -- { J.wg.go(g => g.texParameteri(t, k, n)) } ;                    CODE WG-GENERATEMIPMAP t -- { J.wg.go(g => g.generateMipmap(t)) } ;

\ --- programs. The number of a uniform's place is its index in a list of the program ---
CODE WG-SHADERSOURCE h a u -- { J.wg.go(g => g.shaderSource(J.wg.h(h, 3), J.wg.text(a, u))) } ;  CODE WG-COMPILESHADER h -- { J.wg.go(g => g.compileShader(J.wg.h(h, 3))) } ;
CODE WG-ATTACHSHADER p h -- { J.wg.go(g => g.attachShader(J.wg.h(p, 4), J.wg.h(h, 3))) } ;        CODE WG-DETACHSHADER p h -- { J.wg.go(g => g.detachShader(J.wg.h(p, 4), J.wg.h(h, 3))) } ;
CODE WG-LINKPROGRAM p -- { J.wg.go(g => g.linkProgram(J.wg.h(p, 4))) } ;                      CODE WG-VALIDATEPROGRAM p -- { J.wg.go(g => g.validateProgram(J.wg.h(p, 4))) } ;
CODE WG-USEPROGRAM p -- { J.wg.go(g => g.useProgram(J.wg.h(p, 4))) } ;
CODE WG-SOURCE? h -- a u { const a = J.wg.scratch, u = J.wg.go(g => J.wg.put(g.getShaderSource(J.wg.h(h, 3)), a, 0x2000)) } ;
CODE WG-SHADERLOG h -- a u { const a = J.wg.scratch, u = J.wg.go(g => J.wg.put(g.getShaderInfoLog(J.wg.h(h, 3)), a, 0x2000)) } ;
CODE WG-PROGRAMLOG h -- a u { const a = J.wg.scratch, u = J.wg.go(g => J.wg.put(g.getProgramInfoLog(J.wg.h(h, 4)), a, 0x2000)) } ;
CODE WG-SHADER? h k -- x n { const [x, n] = J.wg.ask(g => g.getShaderParameter(J.wg.h(h, 3), k)) } ;   CODE WG-PROGRAM? h k -- x n { const [x, n] = J.wg.ask(g => g.getProgramParameter(J.wg.h(h, 4), k)) } ;
CODE WG-ATTACHED p -- x n { const [x, n] = J.wg.ask(g => g.getAttachedShaders(J.wg.h(p, 4))) } ;
CODE WG-ACTIVEUNIFORM p i -- a u n k { const a = J.wg.scratch, x = J.wg.go(g => g.getActiveUniform(J.wg.h(p, 4), i), null), u = x ? J.wg.put(x.name, a, 0x200) : 0, n = x ? x.size : 0, k = x ? x.type : 0 } ;
CODE WG-ACTIVEATTRIB p i -- a u n k { const a = J.wg.scratch, x = J.wg.go(g => g.getActiveAttrib(J.wg.h(p, 4), i), null), u = x ? J.wg.put(x.name, a, 0x200) : 0, n = x ? x.size : 0, k = x ? x.type : 0 } ;
CODE WG-BINDATTRIBLOCATION p n a u -- { J.wg.go(g => g.bindAttribLocation(J.wg.h(p, 4), n, J.wg.text(a, u))) } ;
CODE WG-ATTRIBLOCATION p a u -- n { const n = J.wg.go(g => g.getAttribLocation(J.wg.h(p, 4), J.wg.text(a, u)), -1) } ;
CODE WG-UNIFORMLOCATION p a u -- l { const l = J.wg.go(g => { const o = J.wg.h(p, 4), x = g.getUniformLocation(o, J.wg.text(a, u)); return x ? (o.places ||= []).push(x) - 1 : -1; }, -1) } ;
CODE WG-UNIFORM p l a n k -- { J.wg.go(g => { if (l === -1) return; const o = J.wg.h(p, 4), x = o?.places?.[l]; if (!x) throw Error('place'); const v = k & 0x10 ? M.slice(a >> 2, (a >> 2) + n) : new Float32Array(M.slice(a >> 2, (a >> 2) + n).buffer);
  k & 0x20 ? g['uniformMatrix' + (k & 15) + 'fv'](x, false, v) : g['uniform' + (k & 15) + (k & 0x10 ? 'iv' : 'fv')](x, v); }) } ;
CODE WG-UNIFORM? p l -- x n { const [x, n] = J.wg.ask(g => { const o = J.wg.h(p, 4); return g.getUniform(o, o?.places?.[l]); }) } ;

\ --- state ---
CODE WG-ENABLEARRAY i -- { J.wg.go(g => g.enableVertexAttribArray(i)) } ;                     CODE WG-DISABLEARRAY i -- { J.wg.go(g => g.disableVertexAttribArray(i)) } ;
CODE WG-VERTEXATTRIB i a b c d -- { const f = J.wg.f; J.wg.go(g => g.vertexAttrib4f(i, f(a), f(b), f(c), f(d))) } ;
CODE WG-ATTRIBPOINTER i n y z s o -- { J.wg.go(g => g.vertexAttribPointer(i, n, y, !!z, s, o)) } ;
CODE WG-ATTRIBDIVISOR i n -- { J.wg.go((g, c) => c.flags & 64 ? g.vertexAttribDivisor(i, n) : g.getExtension('ANGLE_instanced_arrays').vertexAttribDivisorANGLE(i, n)) } ;
CODE WG-ATTRIB? i k -- x n { const [x, n] = J.wg.ask(g => k === 0x8645 ? g.getVertexAttribOffset(i, k) : g.getVertexAttrib(i, k)) } ;
CODE WG-ENABLE k -- { J.wg.go(g => g.enable(k)) } ;   CODE WG-DISABLE k -- { J.wg.go(g => g.disable(k)) } ;   CODE WG-ENABLED? k -- f { const f = J.wg.go(g => +g.isEnabled(k)) } ;
CODE WG-BLENDCOLOR a b c d -- { const f = J.wg.f; J.wg.go(g => g.blendColor(f(a), f(b), f(c), f(d))) } ;   CODE WG-CLEARCOLOR a b c d -- { const f = J.wg.f; J.wg.go(g => g.clearColor(f(a), f(b), f(c), f(d))) } ;
CODE WG-BLENDEQUATION a b -- { J.wg.go(g => g.blendEquationSeparate(a, b)) } ;                CODE WG-BLENDFUNC a b c d -- { J.wg.go(g => g.blendFuncSeparate(a, b, c, d)) } ;
CODE WG-CLEARDEPTH a -- { J.wg.go(g => g.clearDepth(J.wg.f(a))) } ;   CODE WG-CLEARSTENCIL n -- { J.wg.go(g => g.clearStencil(n)) } ;
CODE WG-COLORMASK a b c d -- { J.wg.go(g => g.colorMask(!!a, !!b, !!c, !!d)) } ;               CODE WG-DEPTHMASK f -- { J.wg.go(g => g.depthMask(!!f)) } ;
CODE WG-DEPTHFUNC n -- { J.wg.go(g => g.depthFunc(n)) } ;   CODE WG-DEPTHRANGE a b -- { J.wg.go(g => g.depthRange(J.wg.f(a), J.wg.f(b))) } ;
CODE WG-CULLFACE n -- { J.wg.go(g => g.cullFace(n)) } ;     CODE WG-FRONTFACE n -- { J.wg.go(g => g.frontFace(n)) } ;       CODE WG-LINEWIDTH a -- { J.wg.go(g => g.lineWidth(J.wg.f(a))) } ;
CODE WG-POLYGONOFFSET a b -- { J.wg.go(g => g.polygonOffset(J.wg.f(a), J.wg.f(b))) } ;
CODE WG-STENCILFUNC f a b c -- { J.wg.go(g => g.stencilFuncSeparate(f, a, b, c)) } ;          CODE WG-STENCILMASK f a -- { J.wg.go(g => g.stencilMaskSeparate(f, a)) } ;
CODE WG-STENCILOP f a b c -- { J.wg.go(g => g.stencilOpSeparate(f, a, b, c)) } ;
CODE WG-SCISSOR a b c d -- { J.wg.go(g => g.scissor(a, b, c, d)) } ;                          CODE WG-VIEWPORT a b c d -- { J.wg.go(g => g.viewport(a, b, c, d)) } ;
CODE WG-HINT a b -- { J.wg.go(g => g.hint(a, b)) } ;                                          CODE WG-SAMPLECOVERAGE a b -- { J.wg.go(g => g.sampleCoverage(J.wg.f(a), !!b)) } ;
CODE WG-RENDERBUFFERSTORAGE a b c d -- { J.wg.go(g => g.renderbufferStorage(a, b, c, d)) } ;
CODE WG-FRAMEBUFFERRENDERBUFFER a b c h -- { J.wg.go(g => g.framebufferRenderbuffer(a, b, c, J.wg.h(h, 6))) } ;
CODE WG-FRAMEBUFFERTEXTURE2D a b c h l -- { J.wg.go(g => g.framebufferTexture2D(a, b, c, J.wg.h(h, 2), l)) } ;
CODE WG-CHECKFRAMEBUFFERSTATUS a -- n { const n = J.wg.go(g => g.checkFramebufferStatus(a)) } ;

\ --- drawing, questions ---
CODE WG-DREW  J.wg.go((g, c) => { if (!g.getParameter(g.FRAMEBUFFER_BINDING)) c.drew = 1; }) ;
CODE (CLEAR)  m -- { J.wg.go(g => g.clear(m)) } ;      : WG-CLEAR ( mask -- ) (CLEAR) WG-DREW ;
CODE (ARRAYS) m a n i -- { J.wg.go((g, c) => i === 1 ? g.drawArrays(m, a, n) : c.flags & 64 ? g.drawArraysInstanced(m, a, n, i) : g.getExtension('ANGLE_instanced_arrays').drawArraysInstancedANGLE(m, a, n, i)) } ;
CODE (ELEMENTS) m n y o i -- { J.wg.go((g, c) => i === 1 ? g.drawElements(m, n, y, o) : c.flags & 64 ? g.drawElementsInstanced(m, n, y, o, i) : g.getExtension('ANGLE_instanced_arrays').drawElementsInstancedANGLE(m, n, y, o, i)) } ;
: WG-DRAWARRAYS ( mode first n instances -- ) (ARRAYS) WG-DREW ;   : WG-DRAWELEMENTS ( mode n type offset instances -- ) (ELEMENTS) WG-DREW ;
: WG-IDLE-ACTION ( -- action ) 0 ;
: WG-REMEMBER-FLUSH ( -- healthy? ) 0 ;
CODE WG-FLUSH J.wg.go(g => g.flush()) ;   CODE WG-FINISH J.wg.go(g => g.finish()) ;
CODE WG-READPIXELS a b w h f y to u -- { J.wg.go(g => { if (!to) return g.readPixels(a, b, w, h, f, y, null); const d = B.slice(to, to + u); g.readPixels(a, b, w, h, f, y, y === 0x1401 ? d : new Uint16Array(d.buffer, 0, u >> 1)); B.set(d, to); }) } ;
CODE WG-GETERROR -- n { const c = J.wg.on, n = c ? c.error || c.g.getError() : 0; if (c) c.error = 0 } ;
CODE WG-LOST? -- f { const f = J.wg.on && !J.wg.on.g.isContextLost() ? 0 : -1 } ;             CODE WG-LOSE J.wg.go(g => g.getExtension('WEBGL_lose_context').loseContext()) ;
CODE WG-GETPARAMETER k -- x n { const [x, n] = J.wg.param(k) } ;                              CODE WG-TEXPARAMETER? t k -- x n { const [x, n] = J.wg.ask(g => g.getTexParameter(t, k)) } ;
CODE WG-BUFFER? t k -- x n { const [x, n] = J.wg.ask(g => g.getBufferParameter(t, k)) } ;     CODE WG-RENDERBUFFER? t k -- x n { const [x, n] = J.wg.ask(g => g.getRenderbufferParameter(t, k)) } ;
CODE WG-ATTACHMENT? t a k -- x n { const [x, n] = J.wg.ask(g => g.getFramebufferAttachmentParameter(t, a, k)) } ;
CODE WG-WEBGL2-ON? -- f { const f = J.wg.on?.flags & 64 ? -1 : 0 } ;
: WG-EXTENSIONS ( -- a u ) WG-WEBGL2-ON? IF S" WEBGL_lose_context" EXIT THEN S" OES_element_index_uint OES_standard_derivatives ANGLE_instanced_arrays WEBGL_lose_context OES_vertex_array_object" ;
CODE (EXTENSION) a u b n -- f { const s = J.wg.text(a, u).toLowerCase(), x = J.wg.text(b, n).split(' ').find(x => x.toLowerCase() === s), f = x && J.wg.go(g => g.getExtension(x) ? -1 : 0) || 0 } ;
: WG-EXTENSION ( a u -- f ) WG-EXTENSIONS (EXTENSION) ;
CODE WG-PRECISION k -- a b c { const f = k < 0x8DF3, a = f ? 127 : 31, b = f ? 127 : 30, c = f ? 23 : 0 } ;
WG-HOST
NATIVE-OFF
