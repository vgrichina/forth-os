\ embcode.fth: the machine code of games/embers.fth, in JavaScript. PC and phone have their own.
\ Pictures in memory have 512 bytes a row: 96 spare, 320 shown, 96 spare
HEX
CODE BOXF   a w h c -- { for (; h-- > 0; a += 512) B.fill(c, a, a + w); } ;
CODE STAMP  from to -- { for (let y = 0; y < 16; y++, to += 512) for (let x = 0; x < 16; x++) {
  const c = B[from++]; if (c) B[to + x] = c; } } ;             \ 16 x 16, colour 0 is a hole
\ look up each pixel by its light: map, tables, to, -, rows
CODE LIGHTEN  pb -- { let [map,table,to,,rows] = M.subarray(pb >> 2);
  for (; rows--; map += 320, to += 192) for (let x = 320; x--; to++) B[to] = B[table + B[map++] * 256 + B[to]]; } ;
CODE ROWS320  from to -- { for (let y = 240; y--; from += 512, to += 320) B.copyWithin(to, from, from + 320); } ;
: DOUBLE ( from to -- ) DUP >R ROWS320  R> 140 F0 140 1 VIEW ;
DECIMAL
