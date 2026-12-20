\ raycode.fth: the machine code of sys/ray.fth, in JavaScript. PC and phone have their own.
HEX
\ --- floats: 32 bits, in ordinary cells. F: memory as floats; f and i: a cell to a number and back ---
CODE FINIT  if (!J.F) { const g = new Float32Array(1), b = new Int32Array(g.buffer);
  J.F = new Float32Array(mem); J.f = n => (b[0] = n, g[0]); J.i = x => (g[0] = x, b[0]); } ;  FINIT
CODE S>F    n -- J.i(n) ;
CODE F>S    a -- Math.round(J.f(a)) ;
CODE F+     a b -- J.i(J.f(a)+J.f(b)) ;
CODE F-     a b -- J.i(J.f(a)-J.f(b)) ;
CODE F*     a b -- J.i(J.f(a)*J.f(b)) ;
CODE F/     a b -- J.i(J.f(a)/J.f(b)) ;
CODE FSQRT  a -- J.i(Math.sqrt(J.f(a))) ;
CODE FSIN   a -- J.i(Math.sin(J.f(a))) ;
CODE FCOS   a -- J.i(Math.cos(J.f(a))) ;
CODE FNEG   a -- a^0x80000000 ;

\ --- vectors: addresses of 3 floats ---
CODE DOT    a b -- f { const F = J.F; a >>= 2; b >>= 2; const f = J.i(F[a] * F[b] + F[a + 1] * F[b + 1] + F[a + 2] * F[b + 2]); } ;
CODE V+*    a b f to -- { const F = J.F, k = J.f(f); a >>= 2; b >>= 2; to >>= 2; for (let i = 0; i < 3; i++) F[to + i] = F[a + i] + F[b + i] * k; } ;
CODE V*V    a b to -- { const F = J.F; a >>= 2; b >>= 2; to >>= 2; for (let i = 0; i < 3; i++) F[to + i] = F[a + i] * F[b + i]; } ;
CODE V!     a to -- { a >>= 2; to >>= 2; M[to] = M[a]; M[to + 1] = M[a + 1]; M[to + 2] = M[a + 2]; } ;
CODE UNIT   a -- { const F = J.F; a >>= 2; const k = 1 / Math.sqrt(F[a] ** 2 + F[a + 1] ** 2 + F[a + 2] ** 2);
  F[a] *= k; F[a + 1] *= k; F[a + 2] *= k; } ;

\ --- nearest hit: ( objects count ray -- ), see the PC's file ---
\ l = centre - origin, b = l . direction, at b - root(b*b - l*l + radius*radius), or behind that
CODE BALLS  o count ray -- { const F = J.F, r = ray >> 2, a = F[r], b = F[r + 1], c = F[r + 2], u = F[r + 3], v = F[r + 4], w = F[r + 5];
  for (let q = o >> 2; count-- > 0; q += 16) {
    const x = F[q] - a, y = F[q + 1] - b, z = F[q + 2] - c, m = x * u + y * v + z * w, h = m * m - (x * x + y * y + z * z - F[q + 3]);
    if (!(h >= 0)) continue;
    const k = Math.sqrt(h); let d = m - k;
    if (d < 0.001) d = m + k;
    if (d >= 0.001 && d < F[r + 6]) { F[r + 6] = d; M[r + 7] = q << 2; } } } ;
\ inside between the nearer and the farther side, for all 3 axes
CODE SLABS  o count ray -- { const F = J.F, r = ray >> 2;
  for (let q = o >> 2; count-- > 0; q += 16) {
    let near = 0.001, far = F[r + 6];
    for (let i = 0; i < 3; i++) {
      const p = (F[q + i] - F[r + i]) / F[r + 3 + i], s = (F[q + 4 + i] - F[r + i]) / F[r + 3 + i];
      near = Math.max(near, Math.min(p, s)); far = Math.min(far, Math.max(p, s)); }
    if (near < far && near > 0.001) { F[r + 6] = near; M[r + 7] = q << 2; } } } ;
DECIMAL
