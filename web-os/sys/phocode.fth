\ phocode.fth: the machine code in programs of the phone, in JavaScript. Their files stay as they are:
\ their CODE words are skipped if the same word is already here.
HEX
\ --- cores.fth, race.fth ---
\ z = zz + c until |z| > 2 or n times; numbers have 28 binary places
CODE ITERATE  cx cy n -- n { const x = cx / 268435456, y = cy / 268435456; let a = 0, b = 0, p = 0, q = 0;
  for (; n && p + q < 4; n--) { b = 2 * a * b + y; a = p - q + x; p = a * a; q = b * b; } } ;
CODE PUT-LINE  from to u -- { B.copyWithin(to,from,from+u) } ;

\ --- ray.fth, whose comments tell what all this is ---
CODE FP-ON  if (!J.F) { const g = new Float32Array(1), b = new Int32Array(g.buffer);
  J.F = new Float32Array(mem); J.f = n => (b[0] = n, g[0]); J.i = x => (g[0] = x, b[0]); } ;
FP-ON
CODE TENK   n -- J.i(n/10000) ;
CODE WHIRL  n a -- { const F = J.F; a >>= 2; for (; n-- > 0;) { F[a] += F[a + 8] / 128; F[a + 8] -= F[a] / 128; } } ;
CODE AIM    dy ray world -- { const F = J.F, r = ray >> 2, w = world >> 2;
  const x = M[r + 0x7C], y = M[r + 0x7D] + dy, z = 2600, k = 1 / Math.sqrt(x * x + y * y + z * z);
  for (let i = 0; i < 4; i++) { F[r + i] = F[w + 0x2C + i]; F[r + 12 + i] = F[w + 0x30 + i]; F[r + 24 + i] = 0; F[r + 28 + i] = 1; }
  F[r + 4] = x * k; F[r + 5] = y * k; F[r + 6] = z * k; F[r + 7] = 0; } ;
CODE NEAREST  ray world -- hit { const F = J.F, r = ray >> 2, w = world >> 2; let hit = 0, far = 512;
  const ox = F[r], oy = F[r + 1], oz = F[r + 2], u = F[r + 4], v = F[r + 5], q = F[r + 6];
  for (let i = 0; i < 4; i++) {
    const x = F[w + i] - ox, y = F[w + 4 + i] - oy, z = F[w + 8 + i] - oz, b = x * u + y * v + z * q;
    const h = b * b - x * x - y * y - z * z - F[w + 16 + i], d = h < 0 ? -1 : b - Math.sqrt(h);
    if (d > 0 && d < far) { far = d; hit = i + 1; } }
  const d = -oy / v; if (d > 0 && d < far) { far = d; hit = 5; }
  F[r + 3] = far; } ;
CODE SURFACE  n ray world -- { const F = J.F, r = ray >> 2, w = world >> 2, d = F[r + 3];
  const p = F[r] + F[r + 4] * d, o = F[r + 1] + F[r + 5] * d, q = F[r + 2] + F[r + 6] * d;
  F[r + 8] = p; F[r + 9] = n === 5 ? 0 : o; F[r + 10] = q; F[r + 11] = d;
  for (let i = 0; i < 4; i++) F[r + 20 + i] = F[w + 16 + n * 4 + i];
  if (n < 5) { const k = F[w + 11 + n]; F[r + 16] = (p - F[w + n - 1]) * k; F[r + 17] = (o - F[w + n + 3]) * k; F[r + 18] = (q - F[w + n + 7]) * k; F[r + 19] = 0; }
  else { F[r + 16] = F[r + 18] = F[r + 19] = 0; F[r + 17] = 1;
    const e = 256 / (d * d + 256) * ((Math.floor(p) ^ Math.floor(q)) & 1 ? 1 : -1); for (let i = 0; i < 4; i++) F[r + 20 + i] += F[w + 0x28 + i] * e; } } ;
CODE SHADE  sunny ray world -- { const F = J.F, r = ray >> 2, w = world >> 2;
  const c = F[r + 4] * F[r + 16] + F[r + 5] * F[r + 17] + F[r + 6] * F[r + 18];
  const s = sunny ? Math.max(0, F[r + 12] * F[r + 16] + F[r + 13] * F[r + 17] + F[r + 14] * F[r + 18]) : 0, up = 1 + F[r + 17] / 2;
  const g = F[r + 23], k = (1 + c) ** 4 * (1 - g) + g;
  for (let i = 0; i < 3; i++) {
    F[r + 24 + i] += F[r + 20 + i] * (F[w + 0x38 + i] * up + F[w + 0x34 + i] * s) * F[r + 28 + i] * (1 - k);
    F[r + 28 + i] *= k; F[r + i] = F[r + 8 + i]; F[r + 4 + i] -= 2 * c * F[r + 16 + i]; } } ;
CODE SKY    ray world -- { const F = J.F, r = ray >> 2, w = world >> 2;
  const s = Math.max(0, F[r + 12] * F[r + 4] + F[r + 13] * F[r + 5] + F[r + 14] * F[r + 6]) ** 32, up = Math.sqrt(Math.max(0, F[r + 5])), g = s / 4 + 8 * s ** 16;
  for (let i = 0; i < 3; i++) F[r + 24 + i] += F[r + 28 + i] * (F[w + 0x40 + i] + F[w + 0x3C + i] * up + F[w + 0x34 + i] * g); } ;
CODE COLOUR ray -- c { const F = J.F, r = ray >> 2, g = i => Math.round(Math.sqrt(Math.min(1, Math.max(0, F[r + 24 + i]))) * 255), c = g(0) | g(1) << 8 | g(2) << 16; } ;
CODE DOTS   c a n -- { for (; n-- > 0; a += 3) { B[a] = c; B[a + 1] = c >> 8; B[a + 2] = c >> 16; } } ;

\ --- the CODE that skips. ARM words are 8 digits long ---
VARIABLE OURS  HERE OURS !
: ARM?     ( a u -- f ) 8 = SWAP C@ DUP 30 3A WITHIN SWAP 41 47 WITHIN OR AND ;
: CODE     ( "name ... ;" -- )
  >IN @  PARSE-NAME FIND  PARSE-NAME ARM? 0= IF DROP >IN ! CODE EXIT THEN  NIP
  DUP IF DUP 4 + @ @ 5 = SWAP OURS @ U< AND THEN 0= IF S" no JavaScript for this machine code" ERROR THEN
  BEGIN PARSE-NAME 1 = SWAP C@ 3B = AND UNTIL ;
DECIMAL
