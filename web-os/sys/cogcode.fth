\ cogcode.fth: the machine code of games/cogward.fth, in JavaScript. PC and phone have their own.
HEX
\ wall column: texture, light, v, step, count, to. SCOL2 skips holes
CODE VCOL   pb -- { let [from,light,v,step,count,to] = M.subarray(pb >> 2);
  for (; count-- > 0; to += 320, v += step) B[to] = B[light + B[from + (v >>> 16)]]; } ;
CODE SCOL2  pb -- { let [from,light,v,step,count,to] = M.subarray(pb >> 2);
  for (; count-- > 0; to += 320, v += step) { const c = B[from + (v >>> 16)]; if (c) B[to] = B[light + c]; } } ;
\ floor row: texture, light, u, v, du, dv, to
CODE FROW   pb -- { let [from,light,u,v,du,dv,to] = M.subarray(pb >> 2);
  for (let n = 320; n--; u += du, v += dv) B[to++] = B[light + B[from + (u >>> 26 << 6 | v >>> 26)]]; } ;
\ walk a ray to a wall: sdx sdy ddx ddy cell stx sty side
CODE DDA    pb -- { const p = pb >> 2; let [x,y,dx,dy,cell,stx,sty] = M.subarray(p), side;
  do if (x < y) { x += dx; cell += stx; side = 0; } else { y += dy; cell += sty; side = -1; } while (B[cell] === 46);
  M[p] = x; M[p + 1] = y; M[p + 4] = cell; M[p + 7] = side; } ;

\ --- for text mode ---
\ r g b list count; leaves error and cell after them
CODE NEAREST  pb -- { let [r,g,b,list,count] = M.subarray(pb >> 2), best = 0x7FFFFFFF, cell; list >>= 2;
  for (; count--; list += 5) {
    const x = M[list] - r, y = M[list + 1] - g, z = M[list + 2] - b, e = x * x + y * y + z * z + M[list + 3];
    if (e < best) { best = e; cell = M[list + 4]; } }
  put(pb + 20, best); put(pb + 24, cell); } ;
\ add up 2 x 4 pixels: from, colours, to, rows
CODE QUADS  pb -- { let [from,pack,to,rows] = M.subarray(pb >> 2); pack >>= 2; to >>= 2;
  for (; rows--; from += 960) for (let n = 160; n--; from += 2) {
    let sum = 0;
    for (let y = 0; y < 1280; y += 320) sum += M[pack + B[from + y]] + M[pack + B[from + y + 1]];
    M[to++] = sum; } } ;
\ sums, 2 unused, to, rows, columns. The best of a mixed colour (from MIX), upper and lower half,
\ and left and right half
CODE CELLS!  pb -- { let [from,,,to,rows] = M.subarray(pb >> 2); from >>= 2;
  const index = s => s >>> 5 & 31 | (s >>> 15 & 31) << 5 | (s >>> 25 & 31) << 10, best = s => M[0x320000 + index(s)];
  const apart = (a, b) => { let e = 0;
    for (const k of [0, 10, 20]) { const d = (a >>> k & 1023) - (b >>> k & 1023) >> 4; e += d * d; } return e >>> 2; };
  for (; rows--; from += 160) for (let n = 80; n--; from += 2, to += 2) {
    const a = M[from], b = M[from + 1], c = M[from + 160], d = M[from + 161], up = a + b, low = c + d, left = a + c, right = b + d;
    const tall = apart(up, low), wide = apart(left, right), half = s => s >>> 1 & 0xFFF7FDFF;
    const mix = M[0x328000 + index(half(up) + half(low))];
    let error = tall + wide + (mix >>> 16), cell = mix & 0xFFFF;
    const two = (a, b, more, shape) => { const p = best(a), q = best(b), e = more + (p + q >>> 9);
      if (e < error) { error = e; cell = shape | (p & 15 | (q & 15) << 4) << 8; } };
    two(up, low, wide, 0xDF); two(left, right, tall, 0xDD);
    D.setUint16(to, cell, true); } } ;
DECIMAL
