\ astcode.fth: the machine code and the display of games/asteroids.fth, in JavaScript. PC and phone
\ have their own.
HEX
CODE SAR4   n -- n>>4 ;
CODE SAR7   n -- n>>7 ;
CODE SAR10  n -- n>>10 ;
CODE SAR12  n -- n>>12 ;
\ draw a line, wrapping at the edges: x y dx dy (16.16) count hue
CODE DOTS  pb -- { let [x,y,dx,dy,count,hue] = M.subarray(pb >> 2);
  for (; count--; x += dx, y += dy) {
    const i = ((x >> 16) + 640) % 640, j = ((y >> 16) + 400) % 400, cell = (j >> 4) * 80 + (i >> 3);
    B[0xC08000 + cell] = hue; B[0xC00000 + cell * 16 + (j & 15)] |= 128 >> (i & 7); } } ;
\ 80 x 25 cells of 8 x 16 dots with a colour each, to 640 x 400 pixels
CODE EXPAND  to bitmap hues -- { for (let i = 0; i < 2000; i++) for (let y = 0; y < 16; y++) {
  const o = to + ((i / 80 | 0) * 16 + y) * 640 + i % 80 * 8, row = B[bitmap + i * 16 + y], hue = B[hues + i];
  for (let x = 0; x < 8; x++) B[o + x] = row << x & 128 ? hue : 0; } } ;
: INK        ( n -- ) DAC ;             \ the picture's colours, not the text's
: SHOW-FRAME ( -- ) LFB @ BITMAP HUES EXPAND ;
: VECTORS    ( -- ) SHOW-FRAME  PAL PICTURE  LFB @ 280 190 280 1 VIEW ;     \ with an empty BITMAP
DECIMAL
