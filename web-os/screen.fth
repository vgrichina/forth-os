\ screen.fth: the page draws the text screen or a picture, 60 times a second, from shared memory.
\ And the console. Loaded after text.fth and font.fth.
HEX
CREATE INKS0                       \ the 16 colours of the text, as bytes r g b FF
FF000000 , FFAA0000 , FF00AA00 , FFAAAA00 , FF0000AA , FFAA00AA , FF0055AA , FFAAAAAA ,
FF555555 , FFFF5555 , FF55FF55 , FFFFFF55 , FF5555FF , FFFF55FF , FF55FFFF , FFFFFFFF ,
: INKS!    INKS0 PALETTE 40 MOVE ;  INKS!

\ A picture: 1, 3 or 4 bytes a pixel; with COLOURS the first byte counts. One that is higher than wide is
\ the phone's panel, whose top is to the left, see sys/panel.fth. Only what has changed is drawn
CODE DRAWING  font theme -- { if (typeof process !== 'object') tell(`
  var canvas = document.querySelector('canvas'), face = canvas, brush = canvas.getContext('2d'), W = 0, H = 0, dots, dot, seen, frames = 0;
  var I = new Int32Array(mem), U = new Uint8Array(mem), turned = false, tall = 100;
  var fit = () => {
    const high = face.height * tall / 100, [w, h] = turned ? [high, face.width] : [face.width, high], s = Math.min(innerWidth / w, innerHeight / h) * devicePixelRatio;
    face.style.width = face.width * (s > 2 ? Math.floor(s) : s) / devicePixelRatio + 'px';      /* whole pixels if they are large */
    face.style.aspectRatio = face.width + '/' + high;
    face.style.transform = 'translate(-50%, -50%)' + (turned ? 'rotate(-90deg)' : '');
    face.style.imageRendering = s > 2 ? 'pixelated' : 'auto'; };
  var draw = () => {
    requestAnimationFrame(draw);
    if (face !== canvas) return picture?.();
    if (tall !== (I[0x10B0B4 >> 2] || 100)) { tall = I[0x10B0B4 >> 2] || 100; fit(); }
    const at = a => I[a >> 2], from = at(0x10B00C), w = from ? at(0x10B010) : 640, h = from ? at(0x10B014) : 400;
    const rows = at(0x10B018), bytes = at(0x10B01C), pal = at(0x10B034) >> 2;
    const cursor = performance.now() % 1000 < 500 ? at(0x10B008) : -1;
    const paperTheme = at(${theme});
    let sum = cursor ^ from ^ (paperTheme << 20);
    const note = (a, n) => { for (a >>= 2, n += a; a < n; a++) sum = Math.imul(sum ^ I[a], 0x01000193) ^ sum >>> 15; };
    if (bytes === 3 && from) sum ^= ~at(0x10B038);                    /* the panel: sent when it is ready */
    else if (from) { note(0x10B400, 256); for (let y = 0; y < h; y++) note(from + y * rows, w * bytes >> 2); }
    else { note(0x118000, 1000); note(0x10B100, 16); }
    if (sum === seen && w === W && h === H) return;
    seen = sum; frames++;
    const sends = at(0x10B038);
    if (w !== W || h !== H) {
      canvas.width = W = w; canvas.height = H = h; turned = w < h; fit();
      dots = brush.createImageData(w, h); dot = new Int32Array(dots.data.buffer); }
    if (from) for (let y = 0, o = 0; y < h; y++)
      for (let x = 0, a = from + y * rows; x < w; x++, a += bytes) if (pal) dot[o++] = I[pal + U[a]];
        else if (bytes === 3) dot[o++] = 255 << 24 | U[a] << 16 | U[a + 1] << 8 | U[a + 2];
        else { const c = I[a >> 2]; dot[o++] = 255 << 24 | (c & 255) << 16 | c & 0xFF00 | c >> 16 & 255; }
    else for (let i = 0; i < 2000; i++) {
      const c = U[0x118000 + i * 2], a = U[0x118001 + i * 2], inverted = (a >> 4 === 3) !== (i === cursor);
      const ink = paperTheme ? inverted ? -1 : 0xFF000000 : I[0x42C40 + (a & 15)];
      const paper = paperTheme ? inverted ? 0xFF000000 : -1 : I[0x42C40 + (a >> 4)];
      for (let y = 0, o = (i / 80 | 0) * 10240 + i % 80 * 8; y < 16; y++, o += 640) {
        const row = !paperTheme && i === cursor && y > 13 ? 255 : U[${font} + c * 16 + y];
        for (let x = 0; x < 8; x++) dot[o + x] = row << x & 128 ? ink : paper; } }
    brush.putImageData(dots, 0, 0);
    I[0x10B03C >> 2] = sends; };
  onresize = fit;
  document.querySelector('pre').remove();
  draw();

  var pointer = e => {
    const r = face.getBoundingClientRect(), set = (i, n) => I[0x10B020 + i * 4 >> 2] = n;
    const inside = (n, max) => Math.max(0, Math.min(max - 1, Math.floor(n * max)));
    const x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
    set(0, inside(x, I[0x10B010 >> 2])); set(1, inside(y, I[0x10B014 >> 2])); set(2, e.buttons);
    if (e.type === 'pointerdown' && (!I[0x10B00C >> 2] || I[0x10B01C >> 2] === 3)) { set(3, inside(y, 25) * 80 + inside(x, 80)); more([0x3B, 0xBB]); } };
  onpointerdown = onpointermove = onpointerup = pointer;
  oncontextmenu = e => e.preventDefault(); `) } ;
FONT PAPER-THEME DRAWING

\ --- the console. In Node it is one serial line: output goes out by lines, or when somebody waits ---
: CRTC     ( n register -- ) \ the cursor, as programs for the PC move it
  DUP F = IF DROP CURSOR-AT C! ELSE DUP E = IF DROP CURSOR-AT 1+ C! ELSE A = IF DROP 7FFF CURSOR-AT ! ELSE DROP THEN THEN THEN ;
VARIABLE ENDING  0 ENDING !        \ a word that KEY runs once: a program that did not end well has left something on
: CURSOR   ENDING @ ?DUP IF 0 ENDING ! EXECUTE THEN  ?SCROLL POS @ CURSOR-AT ! ;
CODE SERIAL  c -- { if (typeof process === 'object') {
  J.out = (J.out || '') + String.fromCharCode(c); if (c === 10) J.flush(); } } ;
CODE FLUSH  J.flush = () => { if (J.out) tell(`process.stdout.write(${JSON.stringify(J.out)})`); J.out = ''; } ;  FLUSH
\ Sleeps 1 ms if there is no event, so that a prompt does not keep a core busy
CODE DEVICE  -- e { let e = 0; const n = at(0x10B004); J.flush();
  if (n === at(0x10B000)) Atomics.wait(J.cells ||= new Int32Array(mem), 0x10B000 / 4, n, 1);
  else { e = D.getUint16(0x10B800 + (n & 1023) * 2, true); put(0x10B004, n + 1); } } ;
: BYE      S" if (node) process.stdout.write(String(), () => process.exit()); else box.terminate()" TELL BEGIN AGAIN ;   \ on a Mac a pipe takes its time: all of it out first

\ --- time ---
CODE TICKS  -- performance.now()*1000 ;          \ microseconds, rising
F4240 CONSTANT HZ
CODE PIT    -- performance.now()*-1193.182&65535 ;       \ as on the PC
CODE NAP    n -- { Atomics.wait(J.cells ||= new Int32Array(mem), 15, at(60), Math.min(n,20)) } ;    \ ms, or less
: MS       ( n -- ) TICKS SWAP 3E8 * + BEGIN DUP TICKS - DUP 0 > WHILE 3E7 + 3E8 / NAP REPEAT 2DROP ;
