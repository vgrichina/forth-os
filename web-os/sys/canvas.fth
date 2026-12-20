\ canvas.fth: the page of the browser in pixels, in a <canvas> of its own, held upright. BROWSE-FB shows the page we
\ have. After view.fth; phone/web/canvas.fth does the same on the phone's panel. Mouse or fingers; a wheel scrolls.
HEX
CREATE CV 20 ALLOT  CV 20 ERASE    \ pictures sent, and drawn; first line of the ring; its height; pointers down; looked at; wheel
CODE CV-HOST  cv ring -- { tell(`
  var flatOn = () => {
    const c = document.createElement('canvas'), at = ${cv} >> 2;
    c.width = 1080; c.height = 1920; canvas.replaceWith(c); face = c; turned = false; fit();
    const b = c.getContext('2d'); gl = { getExtension() {} };                        /* so gpuOff takes it away again */
    const lines = (from, n, y) => { if (n > 0) b.putImageData(new ImageData(new Uint8ClampedArray(U.slice(${ring} + from * 4320, ${ring} + (from + n) * 4320).buffer), 1080, n), 0, y); };
    picture = () => {
      if (I[at] === I[at + 1]) return;
      const first = I[at + 2], h = I[at + 3];
      lines(first, h - first, 0); lines(0, first, h - first); lines(h, 1920 - h, h);
      frames++; Atomics.store(I, at + 1, I[at]); Atomics.notify(I, at + 1); }; }; `) } ;
CV RING CV-HOST
\ Fingers, mouse and wheel of the canvas that is shown, whoever draws it; of no canvas: nobody listens any more
CODE HANDS-HOST  cv touches -- { tell(`
  var hands, handsOn = c => { if (c === hands) return;
    const at = ${cv} >> 2, two = ${touches} >> 2, down = new Map(), events = ['down', 'move', 'up', 'cancel'].map(n => 'onpointer' + n).concat('onwheel');
    if (hands) for (const n of events) hands[n] = null;
    hands = c; I[at + 4] = I[at + 6] = 0; if (!c) return; c.style.touchAction = 'none';
    const tell = () => { [...down.values()].slice(0, 2).forEach(([x, y], i) => { I[two + i * 2] = x; I[two + i * 2 + 1] = y; }); I[at + 4] = down.size; };
    const point = e => { const r = c.getBoundingClientRect(), to = (n, max) => Math.max(0, Math.min(max - 1, Math.floor(n * max)));
      return [to((e.clientX - r.left) / r.width, 1080), to((e.clientY - r.top) / r.height, 1920)]; };
    c.onpointerdown = e => { e.stopPropagation(); c.setPointerCapture(e.pointerId); down.set(e.pointerId, point(e)); tell(); Atomics.store(I, at + 5, 0); };
    c.onpointermove = e => { e.stopPropagation(); if (down.has(e.pointerId)) { down.set(e.pointerId, point(e)); tell(); } };
    const up = (id, tries) => { if (!I[at + 5] && tries) setTimeout(up, 5, id, tries - 1); else { down.delete(id); tell(); } };   /* a short tap is seen too */
    c.onpointerup = c.onpointercancel = e => { e.stopPropagation(); up(e.pointerId, 200); };
    c.onwheel = e => { e.preventDefault(); I[at + 6] += e.deltaY * (e.deltaMode ? 60 : 1920 / c.getBoundingClientRect().height); }; }; `) } ;
CV TOUCHES HANDS-HOST
CODE CV-WAIT  cv -- { Atomics.wait(J.cells ||= new Int32Array(mem), (cv >> 2) + 1, at(cv + 4), 20) } ;
: TO-PAGE   ( -- ) \ and wait until it is drawn
  VIEW-Y @ R-H @ MOD CV 8 + !  R-H @ CV C + !  1 CV +!  BEGIN CV @ CV 4 + @ = 0= WHILE CV CV-WAIT REPEAT ;
\ First "looked at", then the look; the page counts first and then says "not yet". The other way round a short tap gets lost
CODE CV-DOWN  cv -- n { const I = J.cells ||= new Int32Array(mem); Atomics.store(I, (cv >> 2) + 5, 1); const n = Atomics.load(I, (cv >> 2) + 4) } ;
: DOWN#     ( -- n ) CV CV-DOWN ;
: WHEEL     ( -- ) CV 18 + @ ?DUP IF 0 CV 18 + ! 0 SWAP BY THEN ;
\ The page does what it is told in order, so face is what BROWSE-FB or BROWSE-GPU has put there
\ GPU-OPEN lays its canvas on the side for games, so that is undone; the next game says again what it wants
: HANDS-ON  ( xt -- ) S" turned = false; fit(); handsOn(face)" TELL  CATCH  S" handsOn()" TELL  THROW ;
' TO-PAGE 'TO-GLASS !   ' HANDS-ON 'HANDS !   ' DOWN# 'TOUCH !   ' WHEEL 'IDLE !
: BY-CPU    ( -- ) ['] SHOW-CANVAS VIEWER ;
: BROWSE-FB ( -- )
  CLEAN-UP ALL-OFF  CV @ CV 4 + !  S" flatOn()" TELL  ['] BY-CPU CATCH  ALL-OFF THROW ;

\ --- pages of the server that this page itself is from; a browser lets us fetch no others ---
10B0B0 CONSTANT FETCHED            \ bytes, or -1: not there
CODE FETCH-PAGE  a most z n -- { const f = JSON.stringify(String.fromCharCode(...B.slice(z, z + n))); put(0x10B0B0, 0);
  tell(`(new URL(${f}).origin === location.origin ? fetch(${f}) : Promise.reject()).then(f => f.ok ? f.arrayBuffer() : 0).catch(() => 0).then(b => {
    const n = b ? b.byteLength : -1; if (n > 0 && n <= ${most}) U.set(new Uint8Array(b), ${a}); I[0x10B0B0 >> 2] = n > 0 && n <= ${most} ? n : -1; })`) } ;
: PAGE-GET  ( url u -- a u )
  2DUP ADDRESS!  WEB-ROOM 2SWAP FETCH-PAGE  BEGIN FETCHED @ 0= WHILE 14 MS REPEAT
  FETCHED @ 0< IF S" a page in a browser can open only its own server" CANNOT THEN
  WEB-ROOM DROP FETCHED @  2DUP HTML-TEXT? 0= PLAIN ! ;
' PAGE-GET 'GET !
DECIMAL
