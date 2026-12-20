\ js.fth: the machine code words of Quake in JavaScript. The comments of quake/*.fth tell what they do; their
\ own CODE, for AArch64, is skipped because these are here, see sys/phocode.fth. J.F is the memory as floats,
\ J.f makes a number of a cell with a float, J.i the cell.
HEX
: FPU-ON ;
CODE F+     a b -- J.i(J.f(a)+J.f(b)) ;
CODE F-     a b -- J.i(J.f(a)-J.f(b)) ;
CODE F*     a b -- J.i(J.f(a)*J.f(b)) ;
CODE F/     a b -- J.i(J.f(a)/J.f(b)) ;
CODE F<     a b -- -(J.f(a)<J.f(b)) ;
CODE F=     a b -- -(J.f(a)===J.f(b)) ;
CODE FMIN   a b -- J.i(Math.min(J.f(a),J.f(b))) ;
CODE FMAX   a b -- J.i(Math.max(J.f(a),J.f(b))) ;
CODE FSQRT  a -- J.i(Math.sqrt(J.f(a))) ;
CODE S>F    n -- J.i(n) ;
CODE WHOLE  J.n = x => x >= 2147483647 ? 2147483647 : x <= -2147483648 ? -2147483648 : x | 0 ;  WHOLE
CODE F>S    a -- J.n(J.f(a)) ;
CODE FLOOR  a -- J.n(Math.floor(J.f(a))) ;
CODE CEIL   a -- J.n(Math.ceil(J.f(a))) ;
CODE SINCOS a -- J.i(Math.sin(x)) J.i(Math.cos(x)) { const x = J.f(a) } ;
CODE FATAN2 y x -- J.i(Math.atan2(J.f(y),J.f(x))) ;
\ --- vectors ---
CODE V@     a -- M[a>>2] M[a+4>>2] M[a+8>>2] ;
CODE V!     x y z a -- { a >>= 2; M[a] = x; M[a + 1] = y; M[a + 2] = z; } ;
CODE V>V    a to -- { a >>= 2; to >>= 2; const x = M[a], y = M[a + 1], z = M[a + 2]; M[to] = x; M[to + 1] = y; M[to + 2] = z; } ;
CODE V+     a b to -- { const F = J.F; a >>= 2; b >>= 2; to >>= 2; const x = F[a] + F[b], y = F[a + 1] + F[b + 1], z = F[a + 2] + F[b + 2]; F[to] = x; F[to + 1] = y; F[to + 2] = z; } ;
CODE V-     a b to -- { const F = J.F; a >>= 2; b >>= 2; to >>= 2; const x = F[a] - F[b], y = F[a + 1] - F[b + 1], z = F[a + 2] - F[b + 2]; F[to] = x; F[to + 1] = y; F[to + 2] = z; } ;
CODE V*+    a f b to -- { const F = J.F, k = J.f(f); a >>= 2; b >>= 2; to >>= 2; const x = F[a] * k + F[b], y = F[a + 1] * k + F[b + 1], z = F[a + 2] * k + F[b + 2]; F[to] = x; F[to + 1] = y; F[to + 2] = z; } ;
CODE V*     a f to -- { const F = J.F, k = J.f(f); a >>= 2; to >>= 2; const x = F[a] * k, y = F[a + 1] * k, z = F[a + 2] * k; F[to] = x; F[to + 1] = y; F[to + 2] = z; } ;
CODE V.     a b -- J.i(F[a]*F[b]+F[a+1]*F[b+1]+F[a+2]*F[b+2]) { const F = J.F; a >>= 2; b >>= 2; } ;
CODE VX     a b to -- { const F = J.F; a >>= 2; b >>= 2; to >>= 2; const x = F[a + 1] * F[b + 2] - F[a + 2] * F[b + 1], y = F[a + 2] * F[b] - F[a] * F[b + 2], z = F[a] * F[b + 1] - F[a + 1] * F[b];
  F[to] = x; F[to + 1] = y; F[to + 2] = z; } ;
CODE ABOVE  p b -- J.i(F[p]*F[b]+F[p+1]*F[b+1]+F[p+2]*F[b+2]-F[b+3]) { const F = J.F; p >>= 2; b >>= 2; } ;
CODE M*M    a b to -- { const F = J.F, A = F.slice(a >> 2, (a >> 2) + 16), C = F.slice(b >> 2, (b >> 2) + 16); to >>= 2;
  for (let c = 0; c < 16; c += 4) for (let r = 0; r < 4; r++) F[to + c + r] = A[r] * C[c] + A[r + 4] * C[c + 1] + A[r + 8] * C[c + 2] + A[r + 12] * C[c + 3]; } ;
\ --- whole numbers ---
CODE PICK   t = at(s + t * 4) ;
CODE *      a b -- Math.imul(a,b) ;
CODE S/     a b -- b&&a/b ;
CODE >>     a n -- a>>n ;
CODE W@     a -- D.getUint16(a,true) ;
CODE SW@    a -- D.getInt16(a,true) ;
CODE W!     n a -- { D.setInt16(a,n,true) } ;
CODE FILL   a n c -- { if (n > 0) B.fill(c, a, a + n); } ;
CODE COPIED from to n -- { if (n > 0) if (to <= from || to >= from + n) B.copyWithin(to, from, from + n); else for (; n-- > 0;) B[to++] = B[from++]; } ;
\ --- bsp.fth ---
CODE LIGHTEN  from to n k -- { for (to >>= 2; n--; to++) M[to] += B[from++] * k; } ;
CODE LIGHT! from to w h line -- { from >>= 2; for (; h--; to += line) for (let i = 0; i < w; i++) B[to + i] = Math.min(255, M[from++] >>> 8); } ;
CODE SPOTTED  x y strength least to w h -- { to >>= 2; for (; h--; y -= 16) for (let i = w, u = x; i--; u -= 16, to++) {
  const a = Math.abs(u), b = Math.abs(y), v = strength - (a > b ? a + (b >> 1) : b + (a >> 1)); if (v > least) M[to] += v << 8; } } ;
CODE VERTEX!  x y z u v p q c a -- a+32 { const i = a >> 2; M[i] = x; M[i + 1] = y; M[i + 2] = z; M[i + 3] = u; M[i + 4] = v; M[i + 5] = p; M[i + 6] = q; M[i + 7] = c; } ;
CODE FAN    first n to -- to { for (let i = first + 1; n-- > 2; i++, to += 12) { M[to >> 2] = first; M[to + 4 >> 2] = i; M[to + 8 >> 2] = i + 1; } } ;
\ --- world.fth ---
CODE OUTSIDE? box p n -- f { const F = J.F; let f = 0; box >>= 2; p >>= 2; for (; n-- && !f; p += 4) { let d = 0;
  for (let i = 0; i < 3; i++) d += Math.max(F[box + i] * F[p + i], F[box + 3 + i] * F[p + i]); if (d < F[p + 3]) f = -1; } } ;
CODE UNPACK a to -- { to >>= 2; for (let i = 0; i < 6; i++) J.F[to + i] = D.getInt16(a + i * 2, true); } ;
CODE SIDES  box p -- (high>=F[p+3]?1:0)|(low<F[p+3]?2:0) { const F = J.F; let high = 0, low = 0; box >>= 2; p >>= 2;
  for (let i = 0; i < 3; i++) { const a = F[box + i] * F[p + i], b = F[box + 3 + i] * F[p + i]; high += Math.max(a, b); low += Math.min(a, b); } } ;
CODE WARP   from colors line to waves -- { colors >>= 2; for (let y = 0; y < 128; y++, to += line) for (let x = 0; x < 128; x++)
  M[to + x * 4 >> 2] = M[colors + B[from + ((B[waves + x] + y & 63) << 6 | x + B[waves + y] & 63)]]; } ;
\ --- model.fth ---
CODE TONES  from light to -- { from >>= 2; to >>= 2; for (let i = 0; i < 0xA2; i++) M[to + i] = Math.min(255, Math.imul(M[from + i], light) >>> 8) * 0x10101 | 255 << 24; } ;
CODE POSE   from corners n tones to -- { from >>= 2; to >>= 2; tones >>= 2; const F = J.F; for (; n--; from += 3, to += 8) { const a = corners + M[from] * 4;
  F[to] = B[a]; F[to + 1] = B[a + 1]; F[to + 2] = B[a + 2]; M[to + 3] = M[from + 1]; M[to + 4] = M[from + 2]; M[to + 5] = M[to + 6] = 0; M[to + 7] = M[tones + B[a + 3]]; } } ;
CODE DOT-MESH  from n v to -- { const F = J.F, colors = M[v + 64 >> 2] >> 2; v >>= 2; from >>= 2; to >>= 2;
  for (; n--; from += 10) { const x = F[from], y = F[from + 1], z = F[from + 2], c = M[colors + M[from + 8]];
    const far = (x - F[v]) * F[v + 4] + (y - F[v + 1]) * F[v + 5] + (z - F[v + 2]) * F[v + 6], k = far < 32 ? 1 : 1 + far * .004;
    for (let i = 0; i < 3; i++, to += 8) { const q = v + 4 + i * 4; F[to] = i ? x + F[q] * k : x; F[to + 1] = i ? y + F[q + 1] * k : y; F[to + 2] = i ? z + F[q + 2] * k : z;
      F[to + 3] = i === 1 ? 1 : 0; F[to + 4] = i === 2 ? 1 : 0; M[to + 5] = M[to + 6] = 0; M[to + 7] = c; } } } ;
\ --- space.fth ---
CODE DOWN   f1 f2 node hull -- node J.i(a) J.i(b) { const F = J.F, h = hull >> 2, nodes = M[h], planes = M[h + 1], p1 = J.f(f1), p2 = J.f(f2); let a = 0, b = 0;
  while (node >= 0) { const at = nodes + node * 8, p = planes + M[at >> 2] * 20 >> 2;
    const base = F[h + 2] * F[p] + F[h + 3] * F[p + 1] + F[h + 4] * F[p + 2] - F[p + 3], way = F[h + 5] * F[p] + F[h + 6] * F[p + 1] + F[h + 7] * F[p + 2];
    a = way * p1 + base; b = way * p2 + base; if (a < 0 !== b < 0) break;
    node = D.getInt16(at + (a < 0 ? 6 : 4), true); } } ;
CODE NEXT-NEAR  ent near -- ent { const F = J.F, n = near >> 2, from = M[n], size = M[n + 1], end = M[n + 2];
  for (;;) { ent += size; if (ent >>> 0 >= end >>> 0) { ent = 0; break; }
    const e = from + ent >> 2; if (!M[e + 9]) continue;
    if (F[e + 4] >= F[n + 3] && F[e + 5] >= F[n + 4] && F[e + 6] >= F[n + 5] && F[n + 6] >= F[e + 1] && F[n + 7] >= F[e + 2] && F[n + 8] >= F[e + 3]) break; } } ;
\ --- vm.fth ---
CODE =Z     a b -- -(B[a]===B[b]) { while (B[a] && B[a] === B[b]) { a++; b++; } } ;
CODE ARGS   s1 g -- s1 x y { const x = M[g + D.getInt16(s1 + 2, true) * 4 >> 2], y = M[g + D.getInt16(s1 + 4, true) * 4 >> 2] } ;
CODE >C     s1 x g -- s1+8 { M[g + D.getInt16(s1 + 6, true) * 4 >> 2] = x; } ;
HERE OURS !
\ --- what the phone's drivers have ---
: RAW      BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE NUMBER DROP C, REPEAT 2DROP ;
VARIABLE STAY   VARIABLE TAPS
\ --- a finger: the mouse. The left half of the picture is a stick, the right one turns, see main.fth ---
CREATE FINGERS 10 ALLOT  FINGERS 10 ERASE   VARIABLE LOOKING
CODE FINGERED  to -- f { const x = at(0x10B020) * 1920 / at(0x10B010), y = 1079 - at(0x10B024) * 1080 / at(0x10B014);
  B[to] = at(0x10B028) ? 1 : 0; D.setInt16(to + 1, y, true); D.setInt16(to + 3, x, true); const f = -1 } ;
: LOOKS    ( -- f ) FINGERS FINGERED ;
' LOOKS LOOKING !
