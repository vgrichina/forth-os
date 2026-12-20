\ host.fth: drivers for Node and for a web page. The VM's Worker cannot reach screen and
\ keys; the main thread can, and runs what TELL sends it. Loaded after lang.fth, before text.fth.
HEX
\ The search for a word, where most of the time goes when sources load. FIND is a name of core.fth
CODE NAMED  a u entry -- entry { const up = c => c > 96 && c < 123 ? c - 32 : c, first = up(B[a]);
  for (; entry; entry = at(entry)) if ((B[entry + 8] & 127) === u && up(B[entry + 9]) === first) {
    let i = 1; while (i < u && up(B[entry + 9 + i]) === up(B[a + i])) i++;
    if (i >= u) break; } } ;
: QUICK-FIND ( a u -- entry | 0 ) LATEST @ NAMED ;
' QUICK-FIND ' FIND REPLACE
: PLATFORM S" forth-os js" ;
CODE TELL  a u -- { tell(String.fromCharCode(...B.slice(a,a+u))) } ;
118000 CONSTANT VGA                \ the text screen, for text.fth

\ --- memory that both threads use, from 10B000 on ---
\ 0 events written, 4 events read, both only rise. 800: the ring, 400 half cells. An event is
\ a PC's scancode, or 100 + a character: from Node, pasted, or from a key without a scancode
10B008 CONSTANT CURSOR-AT          \ cell of the text screen; 7FFF hides it
10B00C CONSTANT PIXELS             \ the picture that is shown, or 0 for text; then its
10B010 CONSTANT WIDTH   10B014 CONSTANT HEIGHT   10B018 CONSTANT STRIDE   10B01C CONSTANT PBYTES
10B020 CONSTANT MOUSE-AT          \ x, y, buttons: the mouse, or a finger
10B02C CONSTANT TAP-CELL           \ of the text screen: the last click
10B030 CONSTANT DISK-STATE         \ 0 loading, 1 it is there, 2 there is none, 3 changes will be lost
10B034 CONSTANT COLOURS            \ 256 of r g b FF for the picture, or 0: it has cells of 00rrggbb
10B0B4 CONSTANT TALL               \ pixels are this many percent as high as wide, or 0: square. 320 x 200 does
                                   \ not tell: the PC's window has them square too, and our programs count on it
10B100 CONSTANT PALETTE            \ the same for the 16 of the text
10B400 CONSTANT PAL                \ and for pictures

CODE HOST  tell(`
  var node = typeof process === 'object', M = new DataView(mem), queue = [];
  var more = events => {
    queue.push(...events);
    let n = M.getInt32(0x10B000, true);
    while (queue.length && n - M.getInt32(0x10B004, true) < 1024)
      M.setUint16(0x10B800 + (n++ & 1023) * 2, queue.shift(), true);
    M.setInt32(0x10B000, n, true);
    Atomics.notify(new Int32Array(mem), 0x10B000 / 4); };
  var chars = text => [...text].map(c => 256 + (c.charCodeAt() & 255));
  if (node) {
    if (process.stdin.isTTY) process.stdin.setRawMode(true);
    process.stdin.on('data', d => more(chars(d.toString('latin1')))).on('end', () => more(chars('BYE\\r')));
  } else {
    const keys = text => [...text].map(c => 'Key' + c);
    const codes = { NumpadEnter: 28, ControlRight: 29, F11: 87, F12: 88, Home: 71, ArrowUp: 72, PageUp: 73,
      ArrowLeft: 75, ArrowRight: 77, End: 79, ArrowDown: 80, PageDown: 81, Insert: 82, Delete: 83 }, held = new Set();
    ['Escape', ...[...'1234567890'].map(d => 'Digit' + d), 'Minus', 'Equal', 'Backspace', 'Tab', ...keys('QWERTYUIOP'), 'BracketLeft', 'BracketRight',
      'Enter', 'ControlLeft', ...keys('ASDFGHJKL'), 'Semicolon', 'Quote', 'Backquote', 'ShiftLeft', 'Backslash', ...keys('ZXCVBNM'),
      'Comma', 'Period', 'Slash', 'ShiftRight', 'NumpadMultiply', 'AltLeft', 'Space', 'CapsLock', ...'F1 F2 F3 F4 F5 F6 F7 F8 F9 F10'.split(' ')]
      .forEach((c, i) => codes[c] = i + 1);
    onkeydown = e => {
      const k = codes[e.code];
      if (e.metaKey || !k && e.key.length > 1) return;
      e.preventDefault();
      if (k) held.add(k);
      more(k ? [k] : chars(e.key)); };
    onkeyup = e => { const k = codes[e.code]; if (held.delete(k)) more([k + 128]); };
    onblur = () => { more([...held].map(k => k + 128)); held.clear(); };
    onpaste = e => more(chars(e.clipboardData.getData('text').replace(/\\r?\\n/g, '\\r').replace(/[^\\r -~]/g, ' '))); } `) ;
HOST
