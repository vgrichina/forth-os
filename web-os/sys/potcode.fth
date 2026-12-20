\ potcode.fth: the machine code of teapot.fth, in JavaScript. PC and phone have their own.
HEX
CODE SAR10  n -- n>>10 ;
CODE SAR12  n -- n>>12 ;
CODE W!     n a -- { D.setInt16(a,n,true) } ;
\ Draws every point into BUF. At mx: 5 rows of 3 (right, up, depth, light, highlight) and BUF, which is 200000 too high, for the PC. A point
\ is a place and a normal, 3 cells each. A cell of BUF: depth * 256 + shade
CODE CLOUD  points count mx -- { const m = M.slice(mx >> 2, (mx >> 2) + 16), buf = m[15] - 0x200000 >> 2;
  const dot = (p, r) => M[p] * m[r] + M[p + 1] * m[r + 1] + M[p + 2] * m[r + 2] >> 12;
  for (let p = points >> 2; count--; p += 6) {
    if (dot(p + 3, 6) > 250) continue;                                    /* faces away */
    const d = dot(p, 6) + 11000, x = (dot(p, 0) * 484 + d * 160) / d | 0, y = (dot(p, 3) * -484 + d * 96) / d | 0;
    if (x >>> 0 >= 319 || y >>> 0 >= 199) continue;
    const a = buf + y * 320 + x, z = d << 8;
    if (!(z < M[a] || z < M[a + 1] || z < M[a + 320] || z < M[a + 321])) continue;
    const high = Math.max(0, dot(p + 3, 12) - 820);
    const n = z + Math.min(255, (Math.max(0, dot(p + 3, 9)) * 169 >> 10) + 22 + (high * high * 152 >> 16));
    if (n < M[a]) M[a] = n; if (n < M[a + 1]) M[a + 1] = n;
    if (n < M[a + 320]) M[a + 320] = n; if (n < M[a + 321]) M[a + 321] = n; } } ;
: SHOW-BUF ( buf -- ) LFB @ FA00 CPY  LFB @ 140 C8 500 4 VIEW ;       \ of each cell the low byte
DECIMAL
