\ canvas.fth: the page of the browser in pixels, in a <canvas> of its own, held upright. BROWSE-FB shows the page we
\ have. After view.fth; phone/web/canvas.fth does the same on the phone's panel. Mouse or fingers; a wheel scrolls.
HEX
CREATE CV 20 ALLOT  CV 20 ERASE    \ pictures sent, and drawn; first line of the ring; its height; pointer generation and count; generation seen; wheel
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
  var hands, fingerSerial = 0, handsOn = c => { if (c === hands) return;
    const at = ${cv} >> 2, two = ${touches} >> 2, down = new Map(), events = ['down', 'move', 'up', 'cancel'].map(n => 'onpointer' + n).concat('onwheel');
    if (hands) for (const n of events) hands[n] = null;
    hands = c; fingerSerial = (fingerSerial + 1) & 0x3FFFFFFF; Atomics.store(I, at + 4, fingerSerial << 2); I[at + 6] = 0; if (!c) return; c.style.touchAction = 'none';
    const tell = () => { [...down.values()].slice(0, 2).forEach(({ xy: [x, y] }, i) => { I[two + i * 2] = x; I[two + i * 2 + 1] = y; }); Atomics.store(I, at + 4, (fingerSerial << 2) | Math.min(2, down.size)); };
    const point = e => { const r = c.getBoundingClientRect(), to = (n, max) => Math.max(0, Math.min(max - 1, Math.floor(n * max)));
      return [to((e.clientX - r.left) / r.width, 1080), to((e.clientY - r.top) / r.height, 1920)]; };
    c.onpointerdown = e => { e.stopPropagation(); c.setPointerCapture(e.pointerId); fingerSerial = (fingerSerial + 1) & 0x3FFFFFFF; down.set(e.pointerId, { xy: point(e) }); tell(); };
    c.onpointermove = e => { e.stopPropagation(); const p = down.get(e.pointerId); if (p) { p.xy = point(e); tell(); } };
    const up = (id, p, tries) => {
      if (c.onpointerup !== lift || down.get(id) !== p) return;
      if (Atomics.load(I, at + 5) !== fingerSerial && tries) setTimeout(up, 5, id, p, tries - 1);
      else { down.delete(id); tell(); }
    };
    const lift = e => { e.stopPropagation(); const p = down.get(e.pointerId); if (p) up(e.pointerId, p, 200); };
    c.onpointerup = c.onpointercancel = lift;
    c.onwheel = e => { e.preventDefault(); I[at + 6] += e.deltaY * (e.deltaMode ? 60 : 1920 / c.getBoundingClientRect().height); }; }; `) } ;
CV TOUCHES HANDS-HOST
CODE CV-WAIT  cv -- { Atomics.wait(J.cells ||= new Int32Array(mem), (cv >> 2) + 1, at(cv + 4), 20) } ;
: TO-PAGE   ( -- ) \ and wait until it is drawn
  VIEW-Y @ R-H @ MOD CV 8 + !  R-H @ CV C + !  1 CV +!  BEGIN CV @ CV 4 + @ = 0= WHILE CV CV-WAIT REPEAT ;
\ Read the count and its generation together, then acknowledge precisely the generation read.
CODE CV-DOWN  cv -- n { const I = J.cells ||= new Int32Array(mem), at = (cv >> 2), state = Atomics.load(I, at + 4); Atomics.store(I, at + 5, state >>> 2); const n = state & 3 } ;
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
\ FETCHED: bytes, -1: not there; till then the number of the question, below -2, and -2 while the page writes.
\ A question that nobody waits for any more has another number there, and what comes for it is thrown away
10B0B0 CONSTANT FETCHED   VARIABLE ASKED#   -100 ASKED# !
CODE FETCH-PAGE  a most z n q -- { const f = JSON.stringify(String.fromCharCode(...B.slice(z, z + n))); put(0x10B0B0, q);
  tell(`(new URL(${f}).origin === location.origin ? fetch(${f}) : Promise.reject()).then(f => f.ok ? f.arrayBuffer() : 0).catch(() => 0).then(b => {
    if (Atomics.compareExchange(I, 0x10B0B0 >> 2, ${q | 0}, -2) !== ${q | 0}) return;
    const n = b ? b.byteLength : -1; if (n > 0 && n <= ${most}) U.set(new Uint8Array(b), ${a}); Atomics.store(I, 0x10B0B0 >> 2, n > 0 && n <= ${most} ? n : -1); })`) } ;
CODE FETCH-OFF  q -- { const I = J.cells ||= new Int32Array(mem), at = 0x10B0B0 >> 2; Atomics.compareExchange(I, at, q | 0, -1); while (Atomics.load(I, at) === -2); } ;
CODE GOT-IT  -- n { const n = Atomics.load(J.cells ||= new Int32Array(mem), 0x10B0B0 >> 2) } ;
: WAIT-FOR  ( -- ) BEGIN GOT-IT -1 < WHILE PAUSE 2 MS REPEAT ;
: PAGE-GET  ( url u -- a u )
  -1 ASKED# +!  ASKED# @ -40000000 < IF -100 ASKED# ! THEN
  2DUP >R >R  WEB-ROOM 2SWAP ASKED# @ FETCH-PAGE  ['] WAIT-FOR CATCH ?DUP IF ASKED# @ FETCH-OFF THROW THEN
  R> R> ADDRESS!  GOT-IT 0< IF S" a page in a browser can open only its own server" CANNOT THEN
  WEB-ROOM DROP GOT-IT  2DUP HTML-TEXT? 0= PLAIN ! ;
' PAGE-GET 'GET !
DECIMAL
