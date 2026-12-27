\ jsmath.fth: JavaScript's Math and Number, parseInt and parseFloat. See JS.md
HEX
\ --- sine and cosine, the way of fdlibm. The angle becomes R-X + R-Y, which is below pi/4, and which quarter it was ---
8 BUFFER R-X   8 BUFFER R-Y   8 BUFFER R-Z   8 BUFFER R-T   8 BUFFER R-N
: D,      ( high low -- ) , , ;
CREATE SINS 3DE5D93A 5ACFD57C D, BE5AE5E6 8A2B9CEB D, 3EC71DE3 57B1FE7D D, BF2A01A0 19C161D5 D, 3F811111 1110F8A6 D, BFC55555 55555549 D,
CREATE COSS BDA8FAE9 BE8838D4 D, 3E21EE9E BDB4B1C4 D, BE927E4F 809C52AD D, 3EFA01A0 19CB1590 D, BF56C16C 16C15177 D, 3FA55555 5555554C D,
: POLY    ( z a n -- d ) \ ((a0 * z + a1) * z + a2) ..
  2SWAP R-N V!  >R DUP V@ R> 1- FOR ROT 8 + DUP >R ROT ROT R-N V@ F* R> V@ F+ NEXT ROT DROP ;
: K-SIN   ( -- d )
  R-X V@ 2DUP F* 2DUP R-Z V!  R-X V@ F*  R-Z V@ SINS 5 POLY                 ( v r )
  R-Y V@ F0= IF R-Z V@ F*  SINS 28 + V@ F+ F*  R-X V@ F+ EXIT THEN
  2OVER F*  R-Y V@ 0 3FE00000 F* 2SWAP F-  R-Z V@ F*  R-Y V@ F-  2SWAP SINS 28 + V@ F* F-  R-X V@ 2SWAP F- ;
: K-COS   ( -- d )
  R-X V@ 2DUP F* 2DUP R-Z V! 2DUP COSS 6 POLY F*  R-Z V@ F*  R-X V@ R-Y V@ F* F-  R-T V!              \ z*r - x*y
  0 3FF00000  R-X V@ FABS 2DUP 33333333 3FD33333 F< IF 2DROP R-Z V@ 0 3FE00000 F* R-T V@ F- F- EXIT THEN
  0 3FE90000 2OVER F< IF 2DROP 0 3FD20000 ELSE NIP 200000 - 0 SWAP THEN     ( 1 q )
  2SWAP 2OVER F- 2SWAP  R-Z V@ 0 3FE00000 F* 2SWAP F-  R-T V@ F- F- ;
CREATE HALF-PIS 3FF921FB 54400000 D, 3DD0B461 1A626331 D, 3DD0B461 1A600000 D, 3BA3198A 2E037073 D, 3BA3198A 2E000000 D, 397B839A 252049C1 D,
VARIABLE H-AT
: EXPONENT ( d -- n ) NIP 14 RSHIFT 7FF AND ;
: MEDIUM  ( d -- n ) \ below 2^19 * pi/2: pi/2 in up to three pieces, as many as it takes
  2DUP R-X V!  2DUP R-T V!  6DC9C883 3FE45F30 F* 0 3FE00000 F+ FLOOR R-N V!
  HALF-PIS H-AT !  3 FOR
    H-AT @ V@ R-N V@ F* R-Z V!  R-T V@ R-Z V@ F-          ( r )
    R-T V@ 2OVER F- R-Z V@ F-  H-AT @ 8 + V@ R-N V@ F* 2SWAP F- ( r w )
    2OVER 2OVER F- 2DUP R-Y V!  EXPONENT R-X V@ EXPONENT SWAP -  R@ 3 = IF 11 ELSE 32 THEN <  R@ 1 = OR IF
      2SWAP R-Y V@ F- 2SWAP F-  R-Y V@ R-X V! R-Y V!  R> DROP R-N V@ F>N EXIT THEN
    2DROP R-T V!  10 H-AT +! NEXT 0 ;
CREATE 2/PI A2F9836E , 4E441529 , FC2757D1 , F534DDC0 , DB629599 , 3C439041 , FE5163AB , DEBBC561 , B7246E3A , 424DD2E0 , 6492EEA , 9D1921C ,
  FE1DEB1C , B129A73E , E88235F5 , 2EBB4484 , E99C7026 , B45F7E41 , 3991D639 , 835339F4 , 9C845F8B , BDF9283B , 1FF897FF , DE05980F ,
  EF2F118B , 5A0A6D1F , 6D367ECF , 27CB09B7 , 4F463F66 , 9E5FEA2D , 7527BAC7 , EBE5F17B , 3D0739F7 , 8A5292EA , 6BFB5FB1 , 1F8D5D08 ,
  56033046 , FC7B6BAB , F0CFBC20 , 9AF4361D ,
VARIABLE C-#                       \ cells behind the point
: LARGE-ANGLE ( d -- n ) \ times those bits of 2/pi that matter: 7 cells of them, as a long integer
  TAKE-APART  F-E @ 2 - 0 MAX 5 RSHIFT                    ( first )
  7 BIG-R !  7 FOR DUP 7 + R@ - 4 * 2/PI + @ BIG-R R@ 4 * + ! NEXT  BIG-R BIG-S BCOPY
  BIG-R F-LO @ 0 B*+  BIG-S F-HI @ 0 B*+  BIG-S 20 B<<  BIG-R BIG-S BIG+
  7 + 5 LSHIFT F-E @ -  DUP NEGATE 1F AND BIG-R OVER B<<  + 5 RSHIFT C-# !
  BIG-R C-# @ B-CELL 0< H-AT !                            \ nearer to the next one?
  0 0 4 FOR BIG-R C-# @ 1+ R@ - B-CELL H-AT @ XOR U>F F+ 0 3DF00000 F* NEXT
  54442D18 3FF921FB F* H-AT @ IF FNEG THEN R-X V!  0 0 R-Y V!  BIG-R C-# @ 1+ B-CELL H-AT @ - ;
: TRIG    ( d n -- d ) \ n 0 sine, 1 cosine
  >R 2DUP 2DUP F- F0= 0= IF R> DROP 2DROP NAN EXIT THEN
  DUP 80000000 AND R@ 1 AND IF DROP 0 THEN >R FABS        ( d   R: n sign )
  2DUP 54442D18 3FE921FB F< IF R-X V! 0 0 R-Y V! 0 ELSE 2DUP 0 413921FB F< IF MEDIUM ELSE LARGE-ANGLE THEN THEN
  R> SWAP R> +  DUP >R 1 AND IF K-COS ELSE K-SIN THEN  ROT XOR R> 2 AND IF FNEG THEN ;

\ --- Math: the rest is in JavaScript, and comes when it is used ---
LIB: MATH2-LIB
: H-SIN   0 ARG>D 2DUP F0= IF F>V EXIT THEN 0 TRIG F>V ;   1 M: sin
: H-COS   0 ARG>D 1 TRIG F>V ;   1 M: cos
: H-TAN   0 ARG>D 2DUP F0= 0= IF 2DUP 0 TRIG 2SWAP 1 TRIG F/ THEN F>V ;   1 M: tan
\ hypot: each argument a number first, in order, and kept so; infinity before NaN; then as the JavaScript one was:
\ divided by the largest, the squares summed with Kahan's correction
VARIABLE HY-M 4 ALLOT   VARIABLE HY-S 4 ALLOT   VARIABLE HY-C 4 ALLOT   VARIABLE HY-NAN
: HY@     ( a -- d ) DUP @ SWAP 4 + @ ;   : HY!   ( d a -- ) TUCK 4 + ! ! ;
: HY-AT   ( i -- a ) 2 + 8 * FP@ + ;
: HY-ONE  ( i -- ) \ the next: the largest, infinity, NaN?
  HY-AT V@ V>F FABS 2DUP NAN? IF 2DROP -1 HY-NAN ! EXIT THEN  2DUP HY-M HY@ F< IF 2DROP ELSE HY-M HY! THEN ;
: HY-SUM  ( i -- ) HY-AT V@ V>F FABS HY-M HY@ F/ 2DUP F* HY-C HY@ F-  2DUP HY-S HY@ F+   ( y t )
  2SWAP 2OVER HY-S HY@ F- 2SWAP F- HY-C HY!  HY-S HY! ;
: H-HYPOT ( -- v )
  0 BEGIN DUP ARGC < WHILE >R R@ ARG>D F>V R@ HY-AT V! R> 1+ REPEAT DROP       \ a valueOf may call it again: no variable yet
  0 0 HY-M HY!  0 HY-NAN !  ARGC 0 BEGIN 2DUP > WHILE DUP HY-ONE 1+ REPEAT 2DROP
  HY-M HY@ 0 7FF00000 F< 0= IF HY-M HY@ F>V EXIT THEN  HY-NAN @ IF NAN F>V EXIT THEN  HY-M HY@ F0= IF 0 %INT EXIT THEN
  0 0 HY-S HY!  0 0 HY-C HY!  ARGC 0 BEGIN 2DUP > WHILE DUP HY-SUM 1+ REPEAT 2DROP  HY-S HY@ FSQRT HY-M HY@ F* F>V ;   2 M: hypot
: H-FROUND 0 ARG>D F>32 32>F F>V ;   1 M: fround
: H-CLZ32 0 ARG>JS POPNUM V>BITS BITS-OF 20 SWAP - %INT ;   1 M: clz32
: H-TAG   S" Math" A>S S>V ;   G: @@toStringTag
LIB: BITS-LIB                      \ for the JavaScript
: P-HI    0 ARG>D NIP %INT ;   1 M: hi
: P-SETHI 0 ARG>D DROP 1 ARG>JS POPINT F>V ;   2 M: setHi
: P-HIGH  0 ARG>D NIP 0 SWAP F>V ;   1 M: high
: 2^      ( k -- d ) 3FF + 14 LSHIFT 0 SWAP ;              \ -3FE to 3FF
: SCALE   ( d k -- d ) \ * 2^k
  DUP 3FF > IF 1- >R 0 40000000 F* R> THEN  DUP -3FE < IF 3E8 + 2^ F* -3E8 THEN 2^ F* ;
: P-SCALE 0 ARG>D 1 ARG>JS POPINT -7D0 MAX 400 MIN SCALE F>V ;   2 M: scale
TEXT{ MATHS
(function ($) { "use strict"; // from fdlibm, freely usable: Copyright (C) 1993 by Sun Microsystems, Inc.
const { hi, setHi, high, scale } = $, NaN = 0 / 0, inf = 1 / 0, sqrt = Math.sqrt, abs = Math.abs;
const ln2hi = 6.93147180369123816490e-01, ln2lo = 1.90821492927058770002e-10, ln2 = 0.6931471805599453, invln2 = 1.44269504088896338700;
const lgR = z => { const w = z * z;
  return z * (6.666666666666735130e-01 + w * (2.857142874366239149e-01 + w * (1.818357216161805012e-01 + w * 1.479819860511658591e-01)))
    + w * (3.999999999940941908e-01 + w * (2.222219843214978396e-01 + w * 1.531383769920937332e-01)); };
const log = x => {
  let k = 0;
  if (!(x > 0)) return x === 0 ? -inf : NaN;
  if (x === inf) return x;
  if (x < 2.2250738585072014e-308) { k = -54; x *= 18014398509481984; }
  let h = hi(x); k += (h >> 20) - 1023; h &= 0xfffff; const i = h + 0x95f64 & 0x100000; x = setHi(x, h | i ^ 0x3ff00000); k += i >> 20;
  const f = x - 1;
  if ((0xfffff & 2 + h) < 3) { if (f === 0) return k * ln2hi + k * ln2lo; const R = f * f * (0.5 - 0.33333333333333333 * f); return k === 0 ? f - R : k * ln2hi - (R - k * ln2lo - f); }
  const s = f / (2 + f), R = lgR(s * s);
  if ((h - 0x6147a | 0x6b851 - h) > 0) { const q = 0.5 * f * f; return k === 0 ? f - (q - s * (q + R)) : k * ln2hi - (q - (s * (q + R) + k * ln2lo) - f); }
  return k === 0 ? f - s * (f - R) : k * ln2hi - (s * (f - R) - k * ln2lo - f); };
const log1p = x => {
  if (!(x > -1)) return x === -1 ? -inf : NaN;
  if (x === inf || abs(x) < 5.551115123125783e-17) return x;
  let k = 1, f = 0, c = 0, h = 1;
  if (x < 0.41421356237309515 && x > -0.2928932188134524) { if (abs(x) < 1.862645149230957e-9) return x - x * x * 0.5; k = 0; f = x; }
  if (k) { let u = 1 + x; h = hi(u); k = (h >> 20) - 1023; c = (k > 0 ? 1 - (u - x) : x - (u - 1)) / u; h &= 0xfffff;
    if (h < 0x6a09e) u = setHi(u, h | 0x3ff00000); else { k++; u = setHi(u, h | 0x3fe00000); h = 0x100000 - h >> 2; } f = u - 1; }
  const q = 0.5 * f * f;
  if (h === 0) { if (f === 0) return k * ln2hi + (c + k * ln2lo); const R = q * (1 - 0.66666666666666666 * f); return k * ln2hi - (R - (k * ln2lo + c) - f); }
  const s = f / (2 + f), R = lgR(s * s);
  return k === 0 ? f - (q - s * (q + R)) : k * ln2hi - (q - (s * (q + R) + (k * ln2lo + c)) - f); };
const log2 = x => {
  if (!(x > 0) || x === inf) return log(x);
  let k = 0; if (x < 2.2250738585072014e-308) { k = -54; x *= 18014398509481984; }
  let h = hi(x); k += (h >> 20) - 1023; h &= 0xfffff; const i = h + 0x95f64 & 0x100000; x = setHi(x, h | i ^ 0x3ff00000); k += i >> 20;
  const f = x - 1; if (f === 0) return k;
  const q = 0.5 * f * f, s = f / (2 + f), r = s * (q + lgR(s * s)), a = high(f - q), b = f - a - q + r, v = a * 1.44269504072144627571, w = k + v;
  return (b + a) * 1.67517131648865118353e-10 + b * 1.44269504072144627571 + (k - w + v) + w; };
const log10 = x => {
  if (!(x > 0) || x === inf) return log(x);
  let k = 0; if (x < 2.2250738585072014e-308) { k = -54; x *= 18014398509481984; }
  const h = hi(x); k += (h >> 20) - 1023; const i = k < 0 ? 1 : 0; x = setHi(x, h & 0xfffff | 0x3ff - i << 20); k += i;
  return k * 3.69423907715893078616e-13 + 4.34294481903251816668e-01 * log(x) + k * 3.01029995663611771306e-01; };
const expP = t => t * (1.66666666666666019037e-01 + t * (-2.77777777770155933842e-03 + t * (6.61375632143793436117e-05 + t * (-1.65339022054652515390e-06 + t * 4.13813679705723846039e-08))));
const exp = x => {
  if (x !== x) return x; if (x > 7.09782712893383973096e+02) return inf; if (x < -7.45133219101941108420e+02) return 0;
  let a = x, b = 0, k = 0; const y = abs(x);
  if (y > 0.34657359027997264) { if (x === 1) return Math.E; k = y < 1.0397207708399179 ? x < 0 ? -1 : 1 : invln2 * x + (x < 0 ? -0.5 : 0.5) | 0; a = x - k * ln2hi; b = k * ln2lo; x = a - b; }
  else if (y < 3.725290298461914e-9) return 1 + x;
  const c = x - expP(x * x);
  if (k === 0) return 1 - (x * c / (c - 2) - x);
  return scale(1 - (b - x * c / (2 - c) - a), k); };
const expm1 = x => {
  if (x !== x || x === 0) return x; if (x > 7.09782712893383973096e+02) return inf; if (x < -38.816242111356935) return -1;
  let k = 0, c = 0; const y = abs(x);
  if (y > 0.34657359027997264) { k = y < 1.0397207708399179 ? x < 0 ? -1 : 1 : invln2 * x + (x < 0 ? -0.5 : 0.5) | 0; const a = x - k * ln2hi, b = k * ln2lo; x = a - b; c = a - x - b; }
  else if (y < 5.551115123125783e-17) return x;
  const h = 0.5 * x, z = x * h, r = 1 + z * (-3.33333333333331316428e-02 + z * (1.58730158725481460165e-03 + z * (-7.93650757867487942473e-05 + z * (4.00821782732936239552e-06 + z * -2.01099218183624371326e-07))));
  let t = 3 - r * h, e = z * ((r - t) / (6 - x * t));
  if (k === 0) return x - (x * e - z);
  e = x * (e - c) - c - z;
  if (k === -1) return 0.5 * (x - e) - 0.5;
  if (k === 1) return x < -0.25 ? -2 * (e - (x + 0.5)) : 1 + 2 * (x - e);
  if (k <= -2 || k > 56) return scale(1 - (e - x), k) - 1;
  t = scale(1, -k);
  return k < 20 ? scale(1 - t - (e - x), k) : scale(x - (e + t) + 1, k); };
const at = [4.63647609000806093515e-01, 2.26987774529616870924e-17, 7.85398163397448278999e-01, 3.06161699786838301793e-17, 9.82793723247329054082e-01, 1.39033110312309984516e-17, 1.57079632679489655800, 6.12323399573676603587e-17];
const atan = x => {
  if (x !== x) return x; const y = abs(x); let i = -1, u = y;
  if (y >= 73786976294838206464) return x > 0 ? at[6] : -at[6];
  if (y < 0.4375) { if (y < 7.450580596923828e-9) return x; }
  else if (y < 1.1875) { if (y < 0.6875) { i = 0; u = (2 * y - 1) / (2 + y); } else { i = 2; u = (y - 1) / (y + 1); } }
  else if (y < 2.4375) { i = 4; u = (y - 1.5) / (1 + 1.5 * y); } else { i = 6; u = -1 / y; }
  const z = u * u, w = z * z;
  const s1 = z * (3.33333333333329318027e-01 + w * (1.42857142725034663711e-01 + w * (9.09088713343650656196e-02 + w * (6.66107313738753120669e-02 + w * (4.97687799461593236017e-02 + w * 1.62858201153657823623e-02)))));
  const s2 = w * (-1.99999999998764832476e-01 + w * (-1.11111104054623557880e-01 + w * (-7.69187620504482999495e-02 + w * (-5.83357013379057348645e-02 + w * -3.65315727442169155270e-02))));
  const r = i < 0 ? u - u * (s1 + s2) : at[i] - (u * (s1 + s2) - at[i + 1] - u);
  return x < 0 ? -r : r; };
const pi = Math.PI, piLo = 1.2246467991473531772e-16;
const neg = x => x < 0 || x === 0 && 1 / x < 0;
const atan2 = (y, x) => {
  if (x !== x || y !== y) return NaN;
  const sy = neg(y), sx = neg(x), a = abs(y), b = abs(x); let r;
  if (a === 0) r = sx ? pi : 0; else if (b === 0) r = pi / 2;
  else if (b === inf) r = a === inf ? sx ? 3 * (pi / 4) : pi / 4 : sx ? pi : 0; else if (a === inf) r = pi / 2;
  else { const k = (hi(a) >> 20) - (hi(b) >> 20); r = k > 60 ? pi / 2 + 0.5 * piLo : sx && k < -60 ? 0 : atan(a / b); if (sx) r = pi - (r - piLo); }
  return sy ? -r : r; };
const pq = t => t * (1.66666666666666657415e-01 + t * (-3.25565818622400915405e-01 + t * (2.01212532134862925881e-01 + t * (-4.00555345006794114027e-02 + t * (7.91534994289814532176e-04 + t * 3.47933107596021167570e-05)))))
  / (1 + t * (-2.40339491173441421878 + t * (2.02094576023350569471 + t * (-6.88283971605453293030e-01 + t * 7.70381505559019352791e-02))));
const p2 = 1.57079632679489655800, p2lo = 6.12323399573676603587e-17;
const asin = x => {
  const y = abs(x); if (!(y <= 1)) return NaN; if (y === 1) return x * p2 + x * p2lo;
  if (y < 0.5) return y < 1.4901161193847656e-8 ? x : x + x * pq(x * x);
  const t = (1 - y) * 0.5, r = pq(t), s = sqrt(t); let z;
  if (y >= 0.975) z = p2 - (2 * (s + s * r) - p2lo); else { const w = high(s), c = (t - w * w) / (s + w); z = pi / 4 - (2 * s * r - (p2lo - 2 * c) - (pi / 4 - 2 * w)); }
  return x > 0 ? z : -z; };
const acos = x => {
  if (!(abs(x) <= 1)) return NaN; if (x === 1) return 0; if (x === -1) return pi;
  if (abs(x) < 0.5) return abs(x) < 6.938893903907228e-18 ? p2 : p2 - (x - (p2lo - x * pq(x * x)));
  if (x < 0) { const z = (1 + x) * 0.5, s = sqrt(z), w = pq(z) * s - p2lo; return pi - 2 * (s + w); }
  const z = (1 - x) * 0.5, s = sqrt(z), d = high(s), c = (z - d * d) / (s + d), w = pq(z) * s + c; return 2 * (d + w); };
const sinh = x => { const h = x < 0 ? -0.5 : 0.5, a = abs(x); if (!(a < inf) || a < 3.725290298461914e-9) return x;
  if (a < 22) { const t = expm1(a); return a < 1 ? h * (2 * t - t * t / (t + 1)) : h * (t + t / (t + 1)); }
  if (a < 709.782712893384) return h * exp(a); const w = exp(0.5 * a); return h * w * w; };
const cosh = x => { const a = abs(x); if (!(a < inf)) return a;
  if (a < 0.34657359027997264) { const t = expm1(a), w = 1 + t; return 1 + t * t / (w + w); }
  if (a < 22) { const t = exp(a); return 0.5 * t + 0.5 / t; }
  if (a < 709.782712893384) return 0.5 * exp(a); const w = exp(0.5 * a); return 0.5 * w * w; };
const tanh = x => { const a = abs(x); if (x !== x || a < 1.3877787807814457e-17) return x; let z = 1;
  if (a < 22) { if (a >= 1) z = 1 - 2 / (expm1(2 * a) + 2); else { const t = expm1(-2 * a); z = -t / (t + 2); } } return x < 0 ? -z : z; };
const asinh = x => { const a = abs(x); if (!(a < inf) || a < 3.725290298461914e-9) return x;
  const w = a > 268435456 ? log(a) + ln2 : a > 2 ? log(2 * a + 1 / (sqrt(x * x + 1) + a)) : log1p(a + x * x / (1 + sqrt(1 + x * x))); return x < 0 ? -w : w; };
const acosh = x => { if (!(x >= 1)) return NaN; if (x === inf) return x; if (x > 268435456) return log(x) + ln2;
  if (x > 2) return log(2 * x - 1 / (x + sqrt(x * x - 1))); const t = x - 1; return log1p(t + sqrt(2 * t + t * t)); };
const atanh = x => { const a = abs(x); if (!(a <= 1)) return NaN; if (a === 1) return x * inf; if (a < 3.725290298461914e-9) return x;
  const t = 0.5 * (a < 0.5 ? log1p(2 * a + 2 * a * a / (1 - a)) : log1p(2 * a / (1 - a))); return x < 0 ? -t : t; };
const cbrt = x => { const a = abs(x); if (!(a < inf) || a === 0) return x;
  let t = a < 2.2250738585072014e-308 ? setHi(0, (hi(a * 18014398509481984) / 3 | 0) + 696219795) : setHi(0, (hi(a) / 3 | 0) + 715094163);
  let r = t * t * (t / a); t *= 1.87595182427177009643 + r * (-1.88497979543377169875 + r * 1.621429720105354466140) + r * r * r * (-0.758397934778766047437 + r * 0.145996192886612446982);
  t = high(t + t * 2e-10); const s = t * t; r = a / s; t += t * ((r - t) / (t + t + r)); return x < 0 ? -t : t; };
const L = r => 5.99999999999994648725e-01 + r * (4.28571428578550184252e-01 + r * (3.33333329818377432918e-01 + r * (2.72728123808534006489e-01 + r * (2.30660745775561754067e-01 + r * 2.06975017800338417784e-01))));
const pow = (x, y) => {
  if (y === 0) return 1; if (x !== x || y !== y) return NaN;
  const a0 = abs(x), half = y % 2, sign = neg(x) && (half === 1 || half === -1) ? -1 : 1;
  if (y === inf || y === -inf) return a0 === 1 ? NaN : a0 > 1 === y > 0 ? inf : 0;
  if (a0 === 0 || a0 === inf) return sign * (a0 === 0 === y < 0 ? inf : 0);
  if (x < 0 && y % 1 !== 0) return NaN;
  if (a0 === 1) return sign; if (y === 0.5) return sqrt(x); if (y === -1) return 1 / x;
  let a = a0, t1, t2, n = 0;
  if (abs(y) > 2147483648) {
    if (a < 0.9999990463256836) return y < 0 ? sign * inf : sign * 0; if (a > 1.0000009536743164) return y > 0 ? sign * inf : sign * 0;
    const t = a - 1, w = t * t * (0.5 - t * (0.3333333333333333333333 - t * 0.25)), u = 1.44269502162933349609 * t, v = t * 1.92596299112661746887e-08 - w * invln2; t1 = high(u + v); t2 = v - (t1 - u); }
  else {
    if (a < 2.2250738585072014e-308) { a *= 9007199254740992; n = -53; }
    let h = hi(a); n += (h >> 20) - 1023; const j = h & 0xfffff; h = j | 0x3ff00000; let k = 0; if (j > 0x3988e) if (j < 0xbb67a) k = 1; else { n++; h -= 0x100000; }
    a = setHi(a, h); const b = k ? 1.5 : 1, dh = k ? 5.84962487220764160156e-01 : 0, dl = k ? 1.35003920212974897128e-08 : 0;
    let u = a - b, v = 1 / (a + b); const s = u * v, sh = high(s); let th = high(a + b), tl = a - (th - b); const sl = v * (u - sh * th - sh * tl);
    let s2 = s * s, r = s2 * s2 * L(s2) + sl * (sh + s); s2 = sh * sh; th = high(3 + s2 + r); tl = r - (th - 3 - s2);
    u = sh * th; v = sl * th + tl * s; const ph = high(u + v), pl = v - (ph - u), zh = 9.61796700954437255859e-01 * ph, zl = -7.02846165095275826516e-09 * ph + pl * 9.61796693925975554329e-01 + dl;
    t1 = high(zh + zl + dh + n); t2 = zl - (t1 - n - dh - zh); }
  const y1 = high(y), pl = (y - y1) * t1 + y * t2; let ph = y1 * t1, z = pl + ph;
  if (z >= 1024 && (z > 1024 || pl + 8.0085662595372944372e-17 > z - ph)) return sign * inf;
  if (z <= -1075 && (z < -1075 || pl <= z - ph)) return sign * 0;
  n = 0; if (z > 0.5 || z < -0.5) { n = z < 0 ? -Math.floor(0.5 - z) : Math.floor(z + 0.5); ph -= n; }
  const t = high(pl + ph), u = t * 6.93147182464599609375e-01, v = (pl - (t - ph)) * ln2 + t * -1.90465429995776804525e-09;
  z = u + v; const w = v - (z - u), c = z - expP(z * z);
  return sign * scale(1 - (z * c / (c - 2) - (w + z * w) - z), n); };
$.power(pow);
$.methods(Math, { log, log1p, log2, log10, exp, expm1, atan, atan2, asin, acos, sinh, cosh, tanh, asinh, acosh, atanh, cbrt });
})
}TEXT
: LOAD-MATHS ( -- ) BITS-LIB HELPER MATHS OURS ;
' LOAD-MATHS 'MATHS !
' LOAD-MATHS MATH LAZY: log log1p log2 log10 exp expm1 atan atan2 asin acos sinh cosh tanh asinh acosh atanh cbrt ;

\ --- numbers as text ---
: +DIGIT-CHAR ( c -- ) DIGITS #DIG @ + C! 1 #DIG +! ;
: ROUND-UP ( -- ) \ one more in the last place
  #DIG @ BEGIN DUP WHILE 1- DUP DIGITS + DUP C@ 39 = 0= IF 1 OVER C@ + SWAP C! DROP EXIT THEN 30 SWAP C! REPEAT DROP
  30 +DIGIT-CHAR 31 DIGITS C!  1 POINT +! ;
: EXACT   ( d n f -- ) \ the first n digits of a positive number, or with f all up to n behind the point. The last one is rounded
  >R >R 0 #DIG !  2DUP F0= IF 2DROP 0 POINT ! R> R> 2DROP EXIT THEN
  TAKE-APART  BIG-R BF!  1 BIG-S B!  F-E @ DUP 0< IF NEGATE BIG-S ELSE BIG-R THEN SWAP B<<
  ESTIMATE DUP POINT !  DUP 0< IF NEGATE BIG-R ELSE BIG-S THEN SWAP B10*
  BIG-R BIG-S B-CMP 0< IF BIG-R 1 B10* ELSE 1 POINT +! THEN                 \ 1 <= R/S < 10
  R> R> IF POINT @ + THEN  DUP 0< IF DROP EXIT THEN
  FOR NEXT-DIGIT +DIGIT BIG-R 1 B10* NEXT                 \ now what is left: a half?
  BIG-S 5 0 B*+  BIG-R BIG-S B-CMP 0< 0= IF ROUND-UP THEN ;
: HEX32-TEXT ( u negative? -- a u )
  OVER 0<> AND >R OUT 9 + SWAP
  BEGIN OVER 1- >R DUP F AND DUP 9 > 27 AND + 30 + R@ C!
    4 RSHIFT NIP R> SWAP DUP 0= UNTIL DROP
  R> IF 1- 2D OVER C! THEN DUP OUT 9 + SWAP - ;
LIB: DIGIT-LIB
: P-SHORT 0 ARG>D 0 POINT ! SHORTEST DIGITS #DIG @ A>S S>V ;   1 M: short             \ the digits; then where the point is
: P-EXACT 0 ARG>D 1 ARG>N 0 MAX 80 MIN 2 ARG>N EXACT DIGITS #DIG @ A>S S>V ;   3 M: exact
: P-POINT POINT @ %INT ;   0 M: point
: P-THISNUM 0 ARG 2DUP NIP NUMBER? IF EXIT THEN DUP %OBJ = IF OVER C@ %BOXED = IF DROP 10 + V@ DUP NUMBER? IF EXIT THEN THEN THEN
  S" this is no number" JS-TYPEERROR ;   1 M: num
: P-HEX32
  0 ARG DUP %INT = IF DROP DUP ABS SWAP 0< ELSE
    DUP 0< >R FABS 2DUP 0 41F00000 F< 0= IF 2DROP R> DROP UNDEF EXIT THEN
    2DUP F>L DROP DUP >R U>F F= R> SWAP 0= IF DROP R> DROP UNDEF EXIT THEN R>
  THEN HEX32-TEXT A>S S>V ;   1 M: hex32
TEXT{ NUMBERS
(function ($) { "use strict";
const { num, short, exact, point, toInt, fn, hex32 } = $, zeros = n => "0".repeat(n);
const within = (n, a, b, what) => { n = toInt(n); if (n < a || n > b) throw new RangeError(what + "() argument must be between " + a + " and " + b); return n; };
const plain = (d, p, f) => (p > 0 ? d.length < p ? d + zeros(p - d.length) : d.slice(0, p) : "0") + (f > 0 ? "." + ((p < 0 ? zeros(p < -f ? f : -p) : "") + (p < d.length ? d.slice(p > 0 ? p : 0) : "")).padEnd(f, "0").slice(0, f) : "");
const sci = (d, p) => d[0] + (d.length > 1 ? "." + d.slice(1) : "") + (p > 0 ? "e+" : "e-") + Math.abs(p - 1);
const odd = x => x - x !== 0;
$.fixedText = (x, f) => { const a = x < 0 ? -x : x, d = exact(a, f, 1), p = point(); return (x < 0 ? "-" : "") + plain(d, p, f); };
$.methods(Number.prototype, {
  toString(radix) { let x = num(this); radix = radix === undefined ? 10 : toInt(radix);
    if (radix < 2 || radix > 36) throw new RangeError("toString() radix must be between 2 and 36");
    if (radix === 16) { const h = hex32(x); if (h !== undefined) return h; }
    if (radix === 10 || odd(x)) return "" + x;
    const sign = x < 0 ? "-" : ""; if (x < 0) x = -x;
    let w = Math.floor(x), f = x - w, d = w < 4503599627370496 ? 0 : 1, r = "", tail = "";
    const digit = n => "0123456789abcdefghijklmnopqrstuvwxyz"[n | 0];
    if (f) { let up = $.next(x); d = Math.max(0.5 * (up - x), 5e-324);
      if (f >= d) { const list = []; do { f *= radix; d *= radix; const n = Math.floor(f); list.push(n); f -= n;
          if (f > 0.5 || f === 0.5 && n & 1) if (f + d > 1) { for (;;) { if (!list.length) { w++; break; } const n = list.pop(); if (n + 1 < radix) { list.push(n + 1); break; } } break; }
        } while (f >= d); if (list.length) { tail = "."; for (const n of list) tail += digit(n); } } }
    while (w >= 9007199254740992) { w /= radix; r = "0" + r; }
    do { const n = w % radix; r = digit(n) + r; w = (w - n) / radix; } while (w > 0);
    return sign + r + tail; },
  toFixed(f) { const x = num(this); f = within(f, 0, 100, "toFixed"); return odd(x) || Math.abs(x) >= 1e21 ? "" + x : $.fixedText(x, f); },
  toExponential(f) { const x = num(this), n = toInt(f); if (odd(x)) return "" + x; within(n, 0, 100, "toExponential");
    const a = x < 0 ? -x : x, sign = x < 0 ? "-" : ""; if (a === 0) return sci("0" + zeros(n), 1);
    const d = f === undefined ? short(a) : exact(a, n + 1, 0); return sign + sci(d.slice(0, f === undefined ? d.length : n + 1), point()); },
  toPrecision(p) { const x = num(this); if (p === undefined) return "" + x; p = toInt(p); if (odd(x)) return "" + x; within(p, 1, 100, "toPrecision");
    const a = x < 0 ? -x : x, sign = x < 0 ? "-" : ""; if (a === 0) return plain(zeros(p), 1, p - 1);
    const d = exact(a, p, 0).slice(0, p), at = point(); return sign + (at < -5 || at > p ? sci(d, at) : plain(d, at, p - at)); },
  toLocaleString(where, how) { return $.localeNumber(num(this), how || {}); }
});
$.localeNumber = (x, how) => {
  if (x !== x) return "NaN"; const pc = how.style === "percent"; if (pc) x *= 100;
  let least = how.minimumFractionDigits, most = how.maximumFractionDigits; if (least === undefined) least = how.style === "currency" ? 2 : 0;
  if (most === undefined) most = Math.max(least, how.style === "currency" ? 2 : pc ? 0 : 3);
  const a = Math.abs(x); let t = a === Infinity ? "\u221e" : $.fixedText(a, most), at = t.indexOf("."), f = at < 0 ? "" : t.slice(at + 1), w = at < 0 ? t : t.slice(0, at);
  while (f.length > least && f.endsWith("0")) f = f.slice(0, -1);
  if (how.minimumIntegerDigits) w = w.padStart(how.minimumIntegerDigits, "0");
  if (how.useGrouping !== false) for (let i = w.length - 3; i > 0; i -= 3) w = w.slice(0, i) + "," + w.slice(i);
  t = w + (f && "." + f) + (pc ? "%" : "");
  if (how.style === "currency") t = ({ USD: "$", EUR: "\u20ac", GBP: "\u00a3", JPY: "\u00a5" }[how.currency] || how.currency + "\u00a0") + t;
  return (x < 0 || x === 0 && 1 / x < 0 ? "-" : "") + t; };
})
}TEXT
: P-NEXT  0 ARG>D SWAP 1+ TUCK 0= - F>V ;   1 M: next       \ the next larger double
: LOAD-NUMBERS ( -- ) DIGIT-LIB HELPER NUMBERS OURS ;
' LOAD-NUMBERS NUMBER-PROTO LAZY: toString toFixed toExponential toPrecision toLocaleString ;

LIB: NUMBER-FUNCTIONS
: WHOLE?  ( v -- f ) DUP %INT = IF 2DROP -1 EXIT THEN DUP NUMBER? 0= IF 2DROP 0 EXIT THEN 2DUP FINITE? IF 2DUP FLOOR F= ELSE 2DROP 0 THEN ;
: N-WHOLE 0 ARG WHOLE? BOOL>V ;   1 M: isInteger
: N-SAFE  0 ARG 2DUP WHOLE? IF V>F FABS 0 43400000 F< ELSE 2DROP 0 THEN BOOL>V ;   1 M: isSafeInteger
\ All non-number tags have the exponent bits set, including the tagged integer.
: N-FINITE 0 ARG NIP DUP %INT = SWAP 7FF00000 AND 7FF00000 <> OR BOOL>V ;   1 M: isFinite
: N-NAN   0 ARG DUP DOUBLE? IF NAN? ELSE 2DROP 0 THEN BOOL>V ;   1 M: isNaN
LIB: PARSE-LIB
: TRIM-LEFT ( a u -- a u ) BEGIN DUP IF OVER C@ SPACE? ELSE 0 THEN WHILE STEP REPEAT ;
: SIGNED  ( a u -- a u neg? ) DUP IF OVER C@ DUP 2D = SWAP 2B = OVER OR IF >R STEP R> THEN ELSE 0 THEN ;
: G-PARSEFLOAT
  0 ARG>JS TOSTR JS> DROP NARROW TRIM-LEFT SIGNED >R      ( a u )
  DUP 8 U< 0= IF OVER 8 S" Infinity" BYTES= ELSE 0 THEN IF 2DROP INFINITY ELSE OVER + PARSE-DECIMAL 0= IF 2DROP NAN THEN THEN
  R> IF FNEG THEN F>V ;   1 M: parseFloat
VARIABLE PI-R
: PARSED  ( a u radix -- d ) \ the digits there are
  PI-R !  2DUP BEGIN DUP IF OVER C@ AS-DIGIT PI-R @ < ELSE 0 THEN WHILE STEP REPEAT NIP -     ( a n )
  DUP 0= IF 2DROP NAN EXIT THEN  PI-R @ A = IF OVER + PARSE-DECIMAL ELSE PI-R @ RADIX>D THEN DROP ;
: 0X?     ( a u -- f ) 2 < IF DROP 0 ELSE DUP C@ 30 = SWAP 1+ C@ 20 OR 78 = AND THEN ;
: G-PARSEINT
  0 ARG>JS TOSTR JS> DROP NARROW TRIM-LEFT SIGNED >R      ( a u )
  1 ARG>JS POPNUM V>BITS                                  ( a u radix )
  DUP IF DUP 2 25 WITHIN 0= IF R> 2DROP 2DROP NAN F>V EXIT THEN THEN
  DUP 0= OVER 10 = OR IF >R 2DUP 0X? IF STEP STEP R> DROP 10 ELSE R> THEN THEN
  ?DUP 0= IF A THEN PARSED  R> IF FNEG THEN F>V ;   2 M: parseInt
: SAME-IN ( a u o -- ) \ Number.parseFloat is parseFloat
  >R A>S ATOM DUP GLOBAL @ OWN IF DROP V@ ROT %WC R> DEFINE ELSE R> 2DROP THEN ;
: NUM-CONST ( d a u o -- ) >R A>S ATOM >R F>V R> 0 R> DEFINE ;
: LIB-MATH ( -- )
  MATH2-LIB MATH @ INSTALL
  8B145769 4005BF0A S" E" MATH @ NUM-CONST  BBB55516 40026BB1 S" LN10" MATH @ NUM-CONST  FEFA39EF 3FE62E42 S" LN2" MATH @ NUM-CONST
  1526E50E 3FDBCB7B S" LOG10E" MATH @ NUM-CONST  652B82FE 3FF71547 S" LOG2E" MATH @ NUM-CONST  54442D18 400921FB S" PI" MATH @ NUM-CONST
  667F3BCD 3FE6A09E S" SQRT1_2" MATH @ NUM-CONST  667F3BCD 3FF6A09E S" SQRT2" MATH @ NUM-CONST
  PARSE-LIB GLOBAL @ INSTALL  S" Number" A>S ATOM GLOBAL @ OWN IF DROP @ >R  NUMBER-FUNCTIONS R@ INSTALL
    S" parseFloat" R@ SAME-IN  S" parseInt" R@ SAME-IN  -1 433FFFFF S" MAX_SAFE_INTEGER" R@ NUM-CONST  -1 C33FFFFF S" MIN_SAFE_INTEGER" R@ NUM-CONST
    -1 7FEFFFFF S" MAX_VALUE" R@ NUM-CONST  1 0 S" MIN_VALUE" R@ NUM-CONST  0 3CB00000 S" EPSILON" R@ NUM-CONST
    INFINITY S" POSITIVE_INFINITY" R@ NUM-CONST  INFINITY FNEG S" NEGATIVE_INFINITY" R@ NUM-CONST  NAN S" NaN" R> NUM-CONST THEN ;
' LIB-MATH +LIB
