// Shaders like those of small WebGL demos, written for test/glsl.js: name, vertex and fragment shader, uniforms, attributes ...
const H = 'precision mediump float;\n', P = 'precision highp float;\n';
const FULL = 'attribute vec2 a; varying vec2 v; void main() { v = a * .5 + .5; gl_Position = vec4(a, 0., 1.); }';
const SCREEN = { a: [2, [-1, -1, 1, -1, -1, 1, 1, 1]] };
// a cube: places, normals, corners of a picture
const cube = { pos: [3, []], normal: [3, []], uv: [2, []] };
for (let f = 0; f < 6; f++) for (const [s, t] of [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]) {
  const k = f >> 1, d = f & 1 ? -1 : 1, p = [0, 0, 0], n = [0, 0, 0]; p[k] = n[k] = d; p[(k + 1) % 3] = s * d; p[(k + 2) % 3] = t;
  cube.pos[1].push(...p); cube.normal[1].push(...n); cube.uv[1].push(s * .5 + .5, t * .5 + .5); }
const mul = (a, b) => a.map((_, i) => [0, 1, 2, 3].reduce((s, k) => s + a[k * 4 + i % 4] * b[(i & 12) + k], 0));
const look = (() => { const f = 1.8, n = .5, r = 20, proj = [f, 0, 0, 0, 0, f, 0, 0, 0, 0, (r + n) / (n - r), -1, 0, 0, 2 * r * n / (n - r), 0];
  const c = Math.cos(.7), s = Math.sin(.7), C = Math.cos(.5), S = Math.sin(.5);
  const turn = mul([1, 0, 0, 0, 0, C, S, 0, 0, -S, C, 0, 0, 0, 0, 1], [c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1]);
  const view = [...turn]; view[14] = -5; return { mvp: mul(proj, view), turn, view, proj }; })();
const M3 = m => [0, 1, 2, 4, 5, 6, 8, 9, 10].map(i => m[i]);
// pictures: a chequer with colours, smooth waves; a cube of six
const picture = (w, h, f) => ({ w, h, data: Array.from({ length: w * h }, (_, i) => f(i % w, i / w | 0)).flat() });
const board = picture(8, 8, (x, y) => (x ^ y) & 1 ? [255, 220, 40, 255] : [x * 30, y * 30, 160, 255]);
const waves = picture(32, 32, (x, y) => [128 + 100 * Math.sin(x / 5) | 0, 128 + 100 * Math.cos(y / 4) | 0, (x * y) & 255, 255]);
const sky = { cube: 1, w: 4, h: 4, data: Array.from({ length: 6 }, (_, f) => picture(4, 4, (x, y) => [f & 1 ? 255 : 60, f * 40, x * 40 + y * 20, 255]).data).flat() };
const frag = (name, fs, u = {}, more = {}) => ({ name, vs: FULL, fs, u, attr: SCREEN, mode: 5, n: 4, ...more });
const box = (name, vs, fs, u = {}, more = {}) => ({ name, vs, fs, u, attr: cube, mode: 4, n: 36, depth: 1, ...more });

const SHADERS = [
  frag('ceil scalar and vector', P + `varying vec2 v;
void main() {
  vec2 c = ceil(v * 4. - 2.) * .25 + .25;
  gl_FragColor = vec4(c, ceil(v.x - .5), 1.);
}`),
  { name: 'triangle', vs: 'attribute vec2 p; void main() { gl_Position = vec4(p, 0., 1.); }', fs: 'void main() { gl_FragColor = vec4(1., .5, .2, 1.); }', u: {}, attr: { p: [2, [-.8, -.7, .9, -.5, .1, .8]] }, mode: 4, n: 3 },
  { name: 'colours', vs: 'attribute vec2 p; attribute vec3 c; varying vec3 k; void main() { k = c; gl_Position = vec4(p, 0., 1.); }', fs: H + 'varying vec3 k; void main() { gl_FragColor = vec4(k, 1.); }', u: {}, attr: { p: [2, [-.8, -.7, .9, -.5, .1, .8]], c: [3, [1, 0, 0, 0, 1, 0, 0, 0, 1]] }, mode: 4, n: 3 },
  box('cube', 'attribute vec3 pos; attribute vec3 normal; uniform mat4 mvp; uniform mat3 turn; varying vec3 n; void main() { n = turn * normal; gl_Position = mvp * vec4(pos, 1.); }',
    H + 'varying vec3 n; uniform vec3 light; uniform vec4 color; void main() { float d = max(dot(normalize(n), normalize(light)), 0.); gl_FragColor = vec4(color.rgb * (.2 + .8 * d), color.a); }',
    { mvp: look.mvp, turn: M3(look.turn), light: [.4, .7, 1], color: [.9, .6, .3, 1] }),
  box('cube with a picture', 'attribute vec3 pos; attribute vec2 uv; uniform mat4 mvp; varying highp vec2 vuv; void main() { vuv = uv; gl_Position = mvp * vec4(pos, 1.); }',
    H + 'varying highp vec2 vuv; uniform sampler2D map; void main() { gl_FragColor = texture2D(map, vuv); }', { mvp: look.mvp, map: { unit: 0, ...board } }),
  box('phong', `attribute vec3 pos, normal; uniform mat4 view, proj; varying vec3 n, p;
void main() { vec4 q = view * vec4(pos, 1.0); p = q.xyz; n = (view * vec4(normal, 0.0)).xyz; gl_Position = proj * q; }`,
    P + `varying vec3 n, p;
struct Light { vec3 at; vec3 color; float power; };
uniform Light lights[2]; uniform float shine;
vec3 lit(in Light l, vec3 N, vec3 V) {
  vec3 L = normalize(l.at - p); vec3 R = reflect(-L, N);
  float d = max(dot(N, L), 0.0), s = 0.0;
  if (d > 0.0) s = pow(max(dot(R, V), 0.0), shine);
  return l.color * (d + s) * l.power;
}
void main() {
  vec3 N = normalize(n), V = normalize(-p), c = vec3(0.05);
  for (int i = 0; i < 2; i++) c += lit(lights[i], N, V);
  gl_FragColor = vec4(c, 1.0);
}`, { view: look.view, proj: look.proj, 'lights[0].at': [3, 3, 2], 'lights[0].color': [1, .8, .6], 'lights[0].power': .8, 'lights[1].at': [-3, 1, 0], 'lights[1].color': [.3, .5, 1], 'lights[1].power': .6, shine: 24 }),
  box('fog', 'attribute vec3 pos; attribute vec2 uv; uniform mat4 mvp; varying float far; varying vec2 t; void main() { t = uv; gl_Position = mvp * vec4(pos, 1.); far = gl_Position.w; }',
    H + `varying float far; varying vec2 t; uniform vec3 fog; uniform float density;
#define LOG2 1.442695
void main() { float f = exp2(-density * density * far * far * LOG2); f = clamp(f, 0., 1.); vec3 c = vec3(t, .5); gl_FragColor = vec4(mix(fog, c, f), 1.); }`, { mvp: look.mvp, fog: [.7, .75, .8], density: .15 }),
  box('sky', 'attribute vec3 pos; uniform mat4 mvp; varying vec3 dir; void main() { dir = pos; gl_Position = mvp * vec4(pos, 1.); }',
    H + 'varying vec3 dir; uniform samplerCube env; void main() { gl_FragColor = textureCube(env, normalize(dir)); }', { mvp: look.mvp, env: { unit: 1, ...sky } }),
  box('outlines with derivatives', 'attribute vec3 pos; attribute vec2 uv; uniform mat4 mvp; varying vec2 t; void main() { t = uv; gl_Position = mvp * vec4(pos, 1.); }',
    '#extension GL_OES_standard_derivatives : enable\n' + P + 'varying vec2 t; void main() { vec2 w = fwidth(t); vec2 a = smoothstep(vec2(0.), w * 3., t) * smoothstep(vec2(0.), w * 3., 1. - t); gl_FragColor = vec4(mix(vec3(0., 1., .5), vec3(.1), a.x * a.y), 1.); }', { mvp: look.mvp }, { loose: 40 }),
  box('faces', 'attribute vec3 pos; uniform mat4 mvp; void main() { vec3 p = pos; if (p.y > 0. && p.x > 0.) p *= .5; gl_Position = mvp * vec4(p, 1.); }',
    H + 'void main() { gl_FragColor = gl_FrontFacing ? vec4(gl_FragCoord.xy / 64., gl_FragCoord.z, 1.) : vec4(1., 0., 1., 1.); }', { mvp: look.mvp }),
  box('waves of vertices', `attribute vec3 pos; attribute vec3 normal; uniform mat4 mvp; uniform float time; varying vec3 c;
float wave(float x) { return sin(x * 3.0 + time) * 0.2; }
void main() { vec3 p = pos + normal * wave(pos.y); p.xz = mat2(cos(time), sin(time), -sin(time), cos(time)) * p.xz; c = normal * .5 + .5; gl_Position = mvp * vec4(p, 1.); }`,
    H + 'varying vec3 c; void main() { gl_FragColor = vec4(c, 1.); }', { mvp: look.mvp, time: .4 }),
  box('bones', `attribute vec3 pos; attribute vec2 uv; uniform mat4 mvp; uniform vec4 shift[4]; varying vec2 t;
void main() { t = uv; int i = int(uv.x * 1.5 + uv.y * 1.5 + .1); vec4 p = vec4(pos, 1.) + shift[i]; gl_Position = mvp * p; }`,
    H + 'varying vec2 t; void main() { gl_FragColor = vec4(t, .3, 1.); }', { mvp: look.mvp, 'shift[0]': [.2, 0, 0, 0, 0, .3, 0, 0, 0, 0, -.4, 0, .1, .1, .1, 0] }),

  frag('plasma', P + `varying vec2 v; uniform float time;
void main() { vec2 p = v * 8.0 - 4.0; float c = sin(p.x + time) + sin(p.y * 1.3 + time * .7) + sin((p.x + p.y) * .8) + sin(length(p) * 1.7 - time);
  gl_FragColor = vec4(.5 + .5 * sin(c * 3.14159), .5 + .5 * cos(c * 2.), .5 + .25 * c, 1.0); }`, { time: 2.3 }),
  frag('ball by steps', P + `varying vec2 v; uniform float time;
float map(vec3 p) { return min(length(p - vec3(0., .1 * sin(time), 0.)) - 1.0, p.y + 1.0); }
vec3 normal(vec3 p) { vec2 e = vec2(.01, 0.); return normalize(vec3(map(p + e.xyy) - map(p - e.xyy), map(p + e.yxy) - map(p - e.yxy), map(p + e.yyx) - map(p - e.yyx))); }
void main() {
  vec3 o = vec3(0., 0., -3.), d = normalize(vec3(v * 2. - 1., 1.7)); float t = 0.;
  for (int i = 0; i < 64; i++) { float h = map(o + d * t); if (h < .002 || t > 12.) break; t += h; }
  vec3 c = vec3(.4, .6, .9);
  if (t < 12.) { vec3 p = o + d * t, n = normal(p); c = vec3(.9, .5, .3) * (.2 + .8 * max(dot(n, normalize(vec3(.7, .9, -.6))), 0.)); }
  gl_FragColor = vec4(c, 1.); }`, { time: 1 }, { loose: 0 }),
  frag('noise', P + `varying vec2 v;
float hash(vec2 p) { p = fract(p * vec2(.3183, .3678) + .1); p += dot(p, p + 19.19); return fract(p.x * p.y); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float s = 0., a = .5; for (int i = 0; i < 5; i++) { s += a * noise(p); p = mat2(1.6, 1.2, -1.2, 1.6) * p; a *= .5; } return s; }
void main() { float f = fbm(v * 5.); gl_FragColor = vec4(vec3(f, f * .9, sqrt(f)), 1.); }`, {}, { loose: 10 }),
  frag('mandelbrot', P + `varying vec2 v; uniform vec2 at; uniform float zoom;
void main() { vec2 c = at + (v - .5) * zoom, z = vec2(0.); float n = 0.;
  for (int i = 0; i < 100; i++) { z = vec2(z.x * z.x - z.y * z.y, 2. * z.x * z.y) + c; if (dot(z, z) > 4.) break; n += 1.; }
  gl_FragColor = n > 99. ? vec4(0., 0., 0., 1.) : vec4(fract(n * .05), n / 50., .4, 1.); }`, { at: [-.6, 0], zoom: 2.6 }, { loose: 0 }),
  frag('loops in a loop', P + `varying vec2 v; uniform float w[4];
void main() { float s = 0.; for (int i = 20; i > 2; i -= 2) { float q = v.x; for (int j = 3; j <= 90; j += 3) { if (q > 2.) continue; q += w[j - j / 4 * 4] * v.y * .1; if (float(j) > v.y * 100.) break; q = fract(q * 1.1) + .1; } s += q * float(i) / 100.; }
  gl_FragColor = vec4(s, fract(s * 3.), s * .3, 1.); }`, { 'w[0]': [.3, .5, .9, .1] }, { loose: 5 }),
  frag('julia, a counted loop', P + `varying vec2 v; uniform vec2 k;
void main() { vec2 z = v * 3. - 1.5; float m = 1e9; for (int i = 0; i < 40; ++i) { vec2 s = vec2(z.x * z.x - z.y * z.y, 2. * z.x * z.y) + k; z = clamp(s, -8., 8.); m = min(m, dot(z, z)); }
  gl_FragColor = vec4(sqrt(m), m * 4., 1. - m, 1.); }`, { k: [-.3, .2] }, { loose: 10 }),
  frag('picture, blurred', H + `varying vec2 v; uniform sampler2D map; uniform vec2 size;
void main() { vec4 s = vec4(0.); for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) s += texture2D(map, v + vec2(float(x), float(y)) / size); gl_FragColor = s / 9.; }`, { map: { unit: 0, linear: 1, ...waves }, size: [32, 32] }),
  frag('kernel', H + `varying vec2 v; uniform sampler2D map; uniform float kernel[9];
void main() { vec3 s = vec3(0); int k = 0; for (int i = 0; i < 9; i++) { vec2 o = vec2(mod(float(i), 3.) - 1., floor(float(i) / 3.) - 1.); s += texture2D(map, v + o / 32.).rgb * kernel[i]; }
  gl_FragColor = vec4(s + .5, 1.0); }`, { map: { unit: 0, ...waves }, 'kernel[0]': [-1, -1, -1, -1, 8, -1, -1, -1, -1] }),
  frag('water', P + `varying vec2 v; uniform sampler2D map; uniform float time;
void main() { vec2 p = v; p.x += sin(p.y * 20. + time) * .02; p.y += cos(p.x * 15. + time) * .02; vec4 c = texture2D(map, p); gl_FragColor = vec4(c.bgr * vec3(.8, .9, 1.1), 1.); }`, { map: { unit: 2, linear: 1, wrap: 2, ...waves }, time: 1.1 }, { loose: 4 }),
  frag('two pictures', H + 'varying vec2 v; uniform sampler2D one, two; uniform float t; void main() { gl_FragColor = mix(texture2D(one, v * 2.), texture2D(two, v), smoothstep(t - .1, t + .1, v.x)); }',
    { one: { unit: 0, wrap: 0, ...board }, two: { unit: 1, linear: 1, ...waves }, t: .5 }),
  frag('rings and discard', H + '#define TAU 6.2831853\nvarying vec2 v; void main() { vec2 p = v - .5; float r = length(p) * 2.; if (r > .9 || (r < .5 && r > .3)) discard; float a = atan(p.y, p.x) / TAU + .5; gl_FragColor = vec4(a, r, fract(a * 6.), 1.); }', {}, { loose: 6 }),
  frag('board of the screen', H + 'void main() { vec2 p = floor(gl_FragCoord.xy / 8.); float k = mod(p.x + p.y, 2.); gl_FragColor = vec4(vec3(k), 1.); }'),
  frag('hue', H + `varying vec2 v; vec3 hsv(vec3 c) { vec4 K = vec4(1., 2. / 3., 1. / 3., 3.); vec3 p = abs(fract(c.xxx + K.xyz) * 6. - K.www); return c.z * mix(K.xxx, clamp(p - K.xxx, 0., 1.), c.y); }
void main() { gl_FragColor = vec4(hsv(vec3(v.x, v.y, 1.)), 1.); }`),
  frag('angles', P + 'varying vec2 v; void main() { float x = v.x * 1.9 - .95; float k = v.y * 5.; float f = k < 1. ? asin(x) : k < 2. ? acos(x) - 1.5 : k < 3. ? atan(x * 4.) : k < 4. ? tan(x) : radians(degrees(x)); gl_FragColor = vec4(f * .3 + .5, log(1. + v.x), exp(-v.y), 1.); }'),
  frag('glass ball', P + `varying vec2 v; uniform samplerCube env;
void main() { vec2 p = v * 2. - 1.; float r = dot(p, p); if (r > .95) { gl_FragColor = textureCube(env, vec3(p, 1.)); return; }
  vec3 n = vec3(p, sqrt(1. - r)), i = vec3(0., 0., -1.); vec3 t = refract(i, n, .75), m = reflect(i, n); float f = pow(1. - n.z, 3.);
  gl_FragColor = mix(textureCube(env, t), textureCube(env, m), f); }`, { env: { unit: 0, ...sky } }, { loose: 40 }),
  frag('light by numbers', H + `#ifdef GL_ES
#define N 4
#endif
#if N > 3 && defined(N) && !defined(NOPE)
#define FALL(d) (1.0 / (1.0 + (d) * (d) * 20.0))
#else
#error no
#endif
varying vec2 v; uniform vec3 spots[N];
void main() { float s = 0.; for (int i = 0; i < N; i++) { float d = distance(v, spots[i].xy); s += FALL(d) * spots[i].z; } gl_FragColor = vec4(s, s * s, s * .5, 1.); }`,
    { 'spots[0]': [.2, .2, .5, .8, .3, .4, .5, .8, .6, .1, .9, .3] }),
  frag('matrices', P + `varying vec2 v; uniform mat3 m; uniform float t;
mat3 turn(float a) { float c = cos(a), s = sin(a); return mat3(c, s, 0., -s, c, 0., 0., 0., 1.); }
void main() { mat3 k = turn(t) * m; k[2][0] += .1; vec3 p = k * vec3(v, 1.); p = p * mat3(1.); mat3 h = matrixCompMult(k, k); gl_FragColor = vec4(fract(p.xy), h[0].x + h[1].y, 1.); }`, { m: [2, .3, 0, -.4, 1.5, 0, .2, .1, 1], t: .6 }, { loose: 10 }),
  frag('bools and ints', P + `varying vec2 v; uniform bool on; uniform int n; uniform ivec2 k;
void main() { ivec2 p = ivec2(v * 10.); int s = p.x * 7 + p.y; int q = s / 3; bvec3 b = bvec3(q * 3 == s, p.x > p.y, on); int r = s - (s / n) * n;
  bvec2 e = lessThanEqual(p, k); gl_FragColor = vec4(any(b.xy) ? .8 : .1, all(b) ? 1. : .3, float(r) / float(n) + (on ^^ e.x ? .2 : 0.), not(e).y ? 1. : .5); }`, { on: 1, n: 5, k: [4, 6] }),
  frag('structs and arrays', P + `varying vec2 v; struct Ray { vec3 o, d; }; struct Hit { float t; Ray r; bool yes; };
const vec3 C = vec3(0., 0., 3.); const float R = 1.;
Hit ball(Ray r) { vec3 q = r.o - C; float b = dot(q, r.d), c = dot(q, q) - R * R, h = b * b - c; return Hit(h > 0. ? -b - sqrt(h) : 0., r, h > 0.); }
void main() { Ray r; r.o = vec3(0.); r.d = normalize(vec3(v * 2. - 1., 2.)); Hit h = ball(r); vec3 c[3]; c[0] = vec3(.1, .2, .3); c[1] = vec3(.9, .4, .1); c[2] = c[0] + c[1];
  int i = h.yes ? 1 : 0; if (h.yes && h.r.d.x > 0.) i++; vec3 k = c[0]; for (int j = 0; j < 3; j++) if (j == i) k = c[j];
  gl_FragColor = vec4(k * (h.yes ? h.t * .4 : 1.), 1.); }`, {}, { loose: 8 }),
  frag('out and inout', P + `varying vec2 v; void swap(inout float a, inout float b) { float t = a; a = b; b = t; }
void polar(vec2 p, out float r, out float a) { r = length(p); a = atan(p.y, p.x + 1e-5); }
float f(float x) { if (x > .8) return 1.; for (int i = 0; i < 4; i++) { x += .1; if (x > .7) return x; } return .2; }
void main() { vec2 p = v; swap(p.x, p.y); float r, a; polar(p, r, a); vec4 o; o.zyx = vec3(f(r * .5), a, p.x); o.w = 1.; gl_FragColor = o; }`, {}, { loose: 8 }),
  frag('voronoi', P + `varying vec2 v;
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(1.7, 3.1)), dot(p, vec2(2.9, 1.3)))) * 3.7); }
void main() { vec2 p = v * 5., i = floor(p), f = fract(p); float m = 8.; vec2 w = vec2(0.); for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { vec2 g = vec2(float(x), float(y)); vec2 o = h2(i + g); float d = length(g + o - f); if (d < m) { m = d; w = o; } }
  gl_FragColor = vec4(m, w, 1.); }`, {}, { loose: 6 }),
  frag('grey of a frame', H + `varying vec2 v; uniform sampler2D map; const vec3 W = vec3(.2126, .7152, .0722);
void main() { vec4 c = texture2D(map, v); float g = dot(c.rgb, W), e = 1. - smoothstep(.3, .75, distance(v, vec2(.5))); gl_FragColor = vec4(vec3(g) * e, 1.); }`, { map: { unit: 0, linear: 1, ...waves } }),
  frag('tunnel', P + `varying vec2 v; uniform sampler2D map; uniform float t;
void main() { vec2 p = v * 2. - 1.; float a = atan(p.y, p.x), r = max(length(p), .15); vec2 uv = vec2(.3 / r + t, a / 3.1415927 * 2.); vec3 c = texture2D(map, uv).rgb; gl_FragColor = vec4(c * min(r * 1.4, 1.), 1.); }`, { map: { unit: 0, linear: 1, wrap: 0, ...waves }, t: .3 }, { loose: 12 }),
];

// What must be refused, and a word of our message
const main = s => H + 'varying vec2 v; uniform float u; ' + s;
const BAD = [
  ['', 'main'], ['void main() {', '}'], ['void main() { gl_FragColor = vec4(1.) }', 'syntax'], ['void main() { x = 1.; }', 'undeclared'],
  [main('void main() { float a = 1; }'), 'type'], [main('void main() { gl_FragColor = vec3(1.); }'), 'type'], [main('void main() { gl_FragColor = vec4(1., 1.); }'), 'constructor'],
  [main('float f(float x) { return f(x); } void main() { gl_FragColor = vec4(f(1.)); }'), 'recursion'],
  [main('float g(float x); float f(float x) { return g(x); } float g(float x) { return f(x); } void main() { gl_FragColor = vec4(f(1.)); }'), 'recursion'],
  [main('void main() { while (true) { } }'), ''], [main('void main() { for (;;) { } }'), ''],   [main('void main() { for (float i = 0.; i < u; i++) { } }'), 'constant'], [main('void main() { for (int i = 0; i < 9; i++) { i = 0; } }'), ''],
  [main('void main() { u = 1.; }'), ''], [main('void main() { v.x = 1.; }'), ''], [main('void main() { float a[2]; a[5] = 1.; }'), 'range'], [main('void main() { vec2 a; a.z = 1.; }'), 'field'],
  [main('void main() { gl_FragColor = vec4(1.) + 1; }'), 'type'], [main('#if 1\nvoid main() { }'), ''], [main('\n#error wrong\nvoid main() { }'), 'wrong'], [main('void main() { break; }'), 'break'],
  [main('float f() { } float f() { } void main() { }'), 'exists'], ['attribute vec2 a; void main() { }', 'attribute'], [main('uniform sampler2D s; void main() { gl_FragColor = s; }'), ''],
  [main('void main() { gl_FragColor = nothing(1.); }'), 'function'], [main('struct A { A a; }; void main() { }'), ''], [main('void main() { int a = 1 % 2; }'), ''],
  [main('void main() { discard }'), 'syntax'], [main('void main() { float a = (((((1.; }'), 'syntax'], ['\u0001\u0002 void main() { }', ''], [main('float a[0]; void main() { }'), 'length'], [main('float a[-1]; void main() { }'), 'length'],
];
// Made to hurt: they may work or be refused, quickly
const many = (n, f) => Array.from({ length: n }, (_, i) => f(i)).join('');
const HOSTILE = [
  main('void main() { for (int i = 0; i < 10; i--) { } }'),
  '('.repeat(100000), H + 'void main() { float a = ' + '('.repeat(5000) + '1.' + ')'.repeat(5000) + '; }', H + 'void main() ' + '{'.repeat(5000) + '}'.repeat(5000), H + 'void main() { float a = ' + '-'.repeat(1) + '- '.repeat(20000) + '1.; }',
  '#define A B B B B B B B B\n#define B C C C C C C C C\n#define C D D D D D D D D\n#define D E E E E E E E E\n#define E F F F F F F F F\n#define F G G G G G G G G\n#define G 1.+\nvoid main() { float a = A A A A 1.; }',
  '#define A A B\n#define B B A\nvoid main() { float a = A; }', '#define F(x) F(x) F(x)\nvoid main() { F(F(F(1.))) }', '#define F(x\nvoid main() { }', '#define F(x) x\nvoid main() { F(', '#if (((((\nvoid main(){}', '#if 1/0\n#endif\nvoid main() { }',
  many(3000, i => '#if 1\n') + 'void main() { }', H + many(6000, i => `float a${i};`) + 'void main() { }', H + 'uniform float a[100000]; void main() { }', H + many(200, i => `uniform vec4 u${i}[60];`) + 'void main() { }', H + many(70, i => `varying vec4 u${i};`) + 'void main() { }',
  H + 'void main() { ' + many(9, i => `for (int i${i} = 0; i${i} < 1000; i${i}++) `) + 'gl_FragColor += vec4(1.); }',
  H + many(30, i => `float f${i}(float x) { return ${i ? `f${i - 1}(x) + f${i - 1}(x + 1.)` : 'x'}; } `) + 'void main() { gl_FragColor = vec4(f29(1.)); }',
  H + 'varying vec2 v; void main() { float a = v.x; ' + many(9000, i => `a = sin(a + ${i}.);`) + ' gl_FragColor = vec4(a); }',
  H + many(40, i => `struct S${i} { ${i ? `S${i - 1} a, b;` : 'vec4 a;'} }; `) + 'S39 x; void main() { }', H + 'void main() { mat4 a[4096]; mat4 b[4096]; }', H + 'void main() { for (int i = 0; i < 2147483647; i++) { } }', H + 'void main() { for (float i = 0.; i < 1.; i += 1e-9) { gl_FragColor += vec4(i); } }',
  H + 'uniform vec4 a[4]; uniform float k; void main() { gl_FragColor = a[int(k * 1e30)] + a[int(-k)]; }', H + 'void main() { gl_FragColor = vec4(1. / 0., 0. / 0., sqrt(-1.), log(0.)); }', H + 'uniform sampler2D s[4]; uniform int i; void main() { gl_FragColor = texture2D(s[i], vec2(0.)); }',
  H + 'void main() { gl_FragColor = vec4(' + '9'.repeat(5000) + '., 1e999999999, 1e-999999999, .5); }', H + 'void ' + 'x'.repeat(70000) + '() { }', '/*' + ' '.repeat(100), '//', '#', '#define', '#extension', '#line 99999999999999\nvoid main() { }', 'void main() { } \0 garbage', '\\\n'.repeat(30000),
];
module.exports = { SHADERS, BAD, HOSTILE };
