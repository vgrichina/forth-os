\ gpu.fth: the words of forth/gpu.fth for a web page. They write a list of what to draw into shared memory;
\ NEXT-SHOWN gives it to the page, which draws it with WebGL on a canvas of its own, and waits until that is
\ done. What does not touch the hardware comes from forth/gpu.fth itself, see web-os/build.sh.
HEX
B000000 CONSTANT GL-LIST           \ cells: a number from below, then what it needs
10B0A0 CONSTANT GL-SENT            \ pictures; 4 further: drawn, 8: cells in the list, C: 1 it works, 2 not
F000000 CONSTANT GPU-RAM   GPU-RAM 9800 + CONSTANT CORNERS
D000000 CONSTANT ARENA   2000000 CONSTANT ARENA#   VARIABLE ARENA>
C000000 CONSTANT FRESH-AT   VARIABLE FRESH>       \ below ARENA, as FRESH ends there
0 CONSTANT ORIGIN
NATIVE-ON
CODE POUR   from to u -- { B.copyWithin(to,from,from+u) } ;
CODE INKS   from colors to n -- { for (; n-- > 0; to += 4) put(to, at(colors + B[from++] * 4)) } ;
INCLUDE sys/gpuparts.fth
\ The page looks at an image again if somebody has asked where to write
: LEVEL     ( n image -- a w h line ) 1 OVER 3C + +! LEVEL ;
INCLUDE sys/gpupixels.fth

CODE GL-HOST  tell(`
  var gl, glw, picture, gpuOn = upright => {
    const c = document.createElement('canvas'), G = gl = c.getContext('webgl2', { alpha: false, antialias: false, desynchronized: false });
    I[0x10B0AC >> 2] = G ? 1 : 2; if (!G) return;
    c.width = 1080; c.height = 1920; canvas.replaceWith(c); face = c; turned = !upright; fit();
    const F = new Float32Array(mem), p = G.createProgram(), images = new Map(), meshes = new Map(), elements = G.createBuffer();
    const part = (kind, text) => { const s = G.createShader(kind); G.shaderSource(s, '#version 300 es\\nprecision highp float; precision highp int;' + text);
      G.compileShader(s); if (!G.getShaderParameter(s, G.COMPILE_STATUS)) throw Error(G.getShaderInfoLog(s)); G.attachShader(p, s); };
    part(G.VERTEX_SHADER, 'layout(location=0) in vec4 a; layout(location=1) in vec4 uv; layout(location=2) in vec4 ink;' +
      'uniform mat4 m; uniform vec4 tint; uniform int flat2; out vec4 c, t;' +
      'void main() { gl_Position = m * a; if (flat2 > 0) gl_Position.yz = vec2(-gl_Position.y, -gl_Position.w); c = ink * tint; t = uv; }');
    part(G.FRAGMENT_SHADER, 'in vec4 c, t; out vec4 o; uniform sampler2D skin, light; uniform int kind, holes;' +
      'void main() { o = kind > 2 ? texture(skin, t.xy) : kind > 0 ? texture(skin, t.xy) * c : c; if (kind == 2) o.rgb *= 2. * texture(light, t.zw).r;' +
      'if (holes > 0 && o.a < .5) discard; }');
    G.linkProgram(p); G.useProgram(p);
    const U4 = {}; for (const n of ['m', 'tint', 'flat2', 'skin', 'light', 'kind', 'holes']) U4[n] = G.getUniformLocation(p, n);
    G.uniform1i(U4.light, 1); for (const i of [0, 1, 2]) G.enableVertexAttribArray(i);
    G.enable(G.CULL_FACE); G.frontFace(G.CW); G.depthFunc(G.LEQUAL); G.pixelStorei(G.UNPACK_ALIGNMENT, 1);
    const copy = (a, n) => U.slice(a, a + n);
    const bind = (unit, a) => { G.activeTexture(G.TEXTURE0 + unit);
      let x = images.get(a), v = I[a + 0x3C >> 2]; if (x) G.bindTexture(G.TEXTURE_2D, x.t); if (x && x.v === v) return;
      const h = i => I[a + i >> 2], one = h(0x38) & 1, bytes = one ? 1 : 4, all = (h(0) >> 16 & 15) + 1, set = (n, x) => G.texParameteri(G.TEXTURE_2D, n, x);
      if (!x) { images.set(a, x = { t: G.createTexture() }); G.bindTexture(G.TEXTURE_2D, x.t);
        const far = h(0x38) & 16 ? G.CLAMP_TO_EDGE : G.REPEAT, soft = !(h(0x38) & 32);
        set(G.TEXTURE_WRAP_S, far); set(G.TEXTURE_WRAP_T, far); set(G.TEXTURE_MAX_LEVEL, all - 1); set(G.TEXTURE_MAG_FILTER, soft ? G.LINEAR : G.NEAREST);
        set(G.TEXTURE_MIN_FILTER, all > 1 ? soft ? G.LINEAR_MIPMAP_LINEAR : G.NEAREST_MIPMAP_LINEAR : soft ? G.LINEAR : G.NEAREST); }
      x.v = v;
      for (let n = 0, from = h(0x28); n < all; n++) {
        const w = Math.max(1, h(0x2C) >> n), y = Math.max(1, h(0x30) >> n), line = Math.max(1, h(0x34) >> n) + 31 & -32;
        G.pixelStorei(G.UNPACK_ROW_LENGTH, line / bytes);
        const data = new Uint8Array(line * y); data.set(U.subarray(from, from + line * y));
        G.texImage2D(G.TEXTURE_2D, n, one ? G.LUMINANCE : G.RGBA8, w, y, 0, one ? G.LUMINANCE : G.RGBA, G.UNSIGNED_BYTE, data);
        from += line * y; } };
    const raw = (a, w, h) => { G.activeTexture(G.TEXTURE0); let t = images.get('raw'); if (!t) images.set('raw', t = G.createTexture()); G.bindTexture(G.TEXTURE_2D, t);
      for (const n of [G.TEXTURE_MIN_FILTER, G.TEXTURE_MAG_FILTER]) G.texParameteri(G.TEXTURE_2D, n, G.LINEAR);
      G.pixelStorei(G.UNPACK_ROW_LENGTH, 0); G.texImage2D(G.TEXTURE_2D, 0, G.RGBA8, w, h, 0, G.RGBA, G.UNSIGNED_BYTE, copy(a, w * h * 4)); };
    const upload = (key, from, n, gpuAt) => { let b = meshes.get(key); if (!b) meshes.set(key, b = { b: G.createBuffer(), n: 0 });
      G.bindBuffer(G.ARRAY_BUFFER, b.b); if (b.n < gpuAt + n) G.bufferData(G.ARRAY_BUFFER, b.n = (gpuAt + n) * 1.5, G.DYNAMIC_DRAW);
      G.bufferSubData(G.ARRAY_BUFFER, gpuAt, copy(from, n)); };
    const SIZES = [1, 2, 2, 2, 2, 2, 5, 3, 17, 2, 7, 22];
    picture = () => {
      if (I[0x10B0A0 >> 2] === I[0x10B0A4 >> 2]) return;
      const end = I[0x10B0A8 >> 2], L = 0xB000000 >> 2;
      /* all corners and numbers of corners that this picture needs, first */
      const used = new Map(); let total = 0;
      for (let i = 0; i < end; i += SIZES[I[L + i]] || 2) if (I[L + i] === 10) {
        const mesh = I[L + i + 4], a = I[L + i + 5] >> 2, n = I[L + i + 6]; let u = used.get(mesh); if (!u) used.set(mesh, u = [1e9, 0]);
        for (let k = a; k < a + n; k++) { const x = I[k]; if (x < u[0]) u[0] = x; if (x > u[1]) u[1] = x; }
        total += n; }
      for (const [mesh, [from, to]] of used) upload(mesh, mesh + from * 32, (to + 1 - from) * 32, from * 32);
      const list = new Int32Array(total); let k = 0;
      for (let i = 0; i < end; i += SIZES[I[L + i]] || 2) if (I[L + i] === 10) { const a = I[L + i + 5] >> 2, n = I[L + i + 6]; list.set(I.subarray(a, a + n), k); k += n; }
      G.bindBuffer(G.ELEMENT_ARRAY_BUFFER, elements); G.bufferData(G.ELEMENT_ARRAY_BUFFER, list, G.STREAM_DRAW);
      const f = new Float32Array(16), tint = [1, 1, 1, 1], place = new Float32Array(16); let now; k = 0;
      const rgba = n => [n & 255, n >> 8 & 255, n >> 16 & 255, n >>> 24].map(x => x / 255);
      for (let i = 0; i < end; i += SIZES[I[L + i]] || 2) {
        const x = L + i, n = I[x + 1];
        switch (I[x]) {
        case 1: G.disable(G.SCISSOR_TEST); G.depthMask(true); G.clearDepth(1); G.clearColor((n >> 16 & 255) / 255, (n >> 8 & 255) / 255, (n & 255) / 255, 1); G.clear(G.COLOR_BUFFER_BIT | G.DEPTH_BUFFER_BIT); break;
        case 2: n ? G.enable(G.BLEND) : G.disable(G.BLEND); if (n === 1) G.blendFunc(G.SRC_ALPHA, G.ONE_MINUS_SRC_ALPHA); if (n === 2) G.blendFunc(G.ZERO, G.SRC_COLOR); if (n === 3) G.blendFunc(G.ONE, G.ONE); if (n === 4) G.blendFunc(G.ONE, G.ONE_MINUS_SRC_ALPHA); break;
        case 3: n ? G.disable(G.CULL_FACE) : G.enable(G.CULL_FACE); break;
        case 4: n ? G.enable(G.DEPTH_TEST) : G.disable(G.DEPTH_TEST); G.depthMask(n === 1); break;
        case 5: G.uniform1i(U4.holes, n); break;
        case 6: { const y = 1920 - I[x + 2] - I[x + 4]; G.viewport(n, y, I[x + 3], I[x + 4]); G.scissor(n, y, I[x + 3], I[x + 4]); G.enable(G.SCISSOR_TEST); } break;
        case 7: G.depthRange(F[x + 1], F[x + 2]); break;
        case 8: place.set(F.subarray(x + 1, x + 17)); break;
        case 9: tint.splice(0, 4, ...rgba(n)); break;
        case 10: { const mesh = I[x + 4];
          if (now !== mesh) { now = mesh; G.bindBuffer(G.ARRAY_BUFFER, meshes.get(mesh).b);
            G.vertexAttribPointer(0, 3, G.FLOAT, false, 32, 0); G.vertexAttribPointer(1, 4, G.FLOAT, false, 32, 12); G.vertexAttribPointer(2, 4, G.UNSIGNED_BYTE, true, 32, 28); }
          G.uniform1i(U4.flat2, 0); G.uniformMatrix4fv(U4.m, false, place); G.uniform4fv(U4.tint, tint); G.uniform1i(U4.kind, n);
          if (n > 0) bind(0, I[x + 2]); if (n > 1) bind(1, I[x + 3]);
          G.drawElements(G.TRIANGLES, I[x + 6], G.UNSIGNED_INT, k * 4); k += I[x + 6]; } break;
        case 11: { for (let j = 0; j < 16; j++) f[j] = I[x + 6 + j] / 65536;
          upload('corners' + i, n, I[x + 2] * 12, 0); now = 0; if (I[x + 3]) raw(I[x + 3], I[x + 4], I[x + 5]);
          G.viewport(0, 0, 1080, 1920); G.vertexAttribPointer(0, 4, G.BYTE, true, 12, 0); G.vertexAttribPointer(1, 4, G.UNSIGNED_BYTE, true, 12, 8); G.vertexAttribPointer(2, 4, G.UNSIGNED_BYTE, true, 12, 4);
          G.uniform1i(U4.flat2, 1); G.uniformMatrix4fv(U4.m, false, f); G.uniform4f(U4.tint, 1, 1, 1, 1); G.uniform1i(U4.kind, I[x + 3] ? 3 : 0);
          G.drawArrays(G.TRIANGLES, 0, I[x + 2]); } break; } }
      const e = G.getError(); if (e) console.error('WebGL error ' + e);
      frames++; Atomics.store(I, 0x10B0A4 >> 2, I[0x10B0A0 >> 2]); Atomics.notify(I, 0x10B0A4 >> 2); }; };
  gpuOff = () => { if (face === canvas) return; face.replaceWith(canvas); gl.getExtension('WEBGL_lose_context')?.loseContext(); face = canvas; picture = gl = undefined; W = 0; }; `) ;
GL-HOST
CODE GL-START  upright -- { tell(`gpuOn(${upright})`) } ;
\ --- the list ---
CODE SAYER  J.say = (...c) => { let n = at(0x10B0A8); for (const x of c) M[0xB000000 + n++ * 4 >> 2] = x; put(0x10B0A8, n); } ;  SAYER
CODE SHOW-COLOR rgb -- { J.say(1,rgb) } ;
CODE BLEND      n -- { J.say(2,n) } ;                 \ 0: no, 1: by alpha, 2: multiply, 3: add, 4: by alpha, premultiplied
CODE BACKS      f -- { J.say(3,f) } ;                 \ draw those that are not clockwise?
CODE DEPTH      n -- { J.say(4,n) } ;                 \ 0: off, 1: test and write, 2: test
CODE HOLES      f -- { J.say(5,f?1:0) } ;             \ leave out what has an alpha below 80
CODE WINDOW     x y w h -- { J.say(6,x,y,w,h) } ;
CODE DEPTHS     near far -- { J.say(7,near,far) } ;
CODE PLACE      a -- { J.say(8,...M.subarray(a>>2,(a>>2)+16)) } ;
CODE TINT       n -- { J.say(9,n) } ;                 \ aabbggrr
VARIABLE PART   VARIABLE SKINNED   VARIABLE GLOWING   VARIABLE MESHED
: LIGHTMAPPED ( -- ) 2 PART ! ;
: SHADED    ( -- ) 1 PART ! ;
: PLAIN     ( -- ) 0 PART ! ;
: USE       ( image -- ) SKINNED ! ;
: LIGHTS    ( image -- ) GLOWING ! ;
: MESH      ( a -- ) MESHED ! ;
CODE DRAW-MESH  a n part skin light mesh -- { J.say(10,part,skin,light,mesh,a,n) } ;
: BATCH     ( a n -- ) DUP IF PART @ SKINNED @ GLOWING @ MESHED @ DRAW-MESH ELSE 2DROP THEN ;
40 BUFFER MATRIX                   \ 4 columns of x y z w, for the corners of bytes
: UNTURNED  ( -- ) MATRIX 40 ERASE  MATRIX 4 FOR 10000 OVER ! 14 + NEXT DROP ;
VARIABLE TEXTURE-AT  0 , 0 ,
: COLORED   ( -- ) 0 TEXTURE-AT ! ;
: TEXTURE   ( a width height -- ) TEXTURE-AT 8 + ! TEXTURE-AT 4 + ! TEXTURE-AT ! ;
CODE DRAW-CORNERS  a n t m -- { J.say(11,a,n,at(t),at(t+4),at(t+8),...M.subarray(m>>2,(m>>2)+16)) } ;
: TRIANGLES ( a corners -- ) TEXTURE-AT MATRIX DRAW-CORNERS ;
: CLEAR     ( rrggbb -- )
  SHOW-COLOR  -1 BACKS  0 BLEND  0 HOLES  COLORED UNTURNED  0 DEPTH  0 3F800000 DEPTHS  -1 TINT  0 0 438 780 WINDOW ;

\ --- pictures ---
CODE GL-WAIT  Atomics.wait(J.cells ||= new Int32Array(mem), 0x10B0A4 >> 2, at(0x10B0A4), 20) ;
: GL-NEW    ( -- ) 0 GL-SENT 8 + !  FRESH-AT FRESH> ! ;
: NEXT-SHOWN ( -- ok? ) 1 GL-SENT +!  BEGIN GL-SENT @ GL-SENT 4 + @ = 0= WHILE GL-WAIT REPEAT  GL-NEW -1 ;
: GPU-OPEN  ( -- ok? )
  UPRIGHT  0 PIXELS !  438 WIDTH !  780 HEIGHT !  0 GL-SENT C + !  0 GL-SENT !  0 GL-SENT 4 + !  GL-NEW  ARENA ARENA> !  UNTURNED COLORED
  CLEAN-UP  ALL-OFF  FELT @ 1 AND GL-START  BEGIN GL-SENT C + @ DUP 0= WHILE DROP 5 NAP REPEAT  1 = ;
: OWN       ( xt -- ) CATCH  0 FELT !  ALL-OFF  THROW ;
INCLUDE sys/gpucube.fth
NATIVE-OFF
DECIMAL
