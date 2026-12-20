\ host.fth: drivers for Node and for a web page. The VM's Worker cannot reach screen and
\ keys; the main thread can, and runs what TELL sends it. Loaded after lang.fth.

: PLATFORM S" forth-os js" ;
CODE TELL  a u -- { tell(String.fromCharCode(...B.slice(a,a+u))) } ;

\ --- in the main thread: keys go to a ring of 800 characters at 10B800, as many as there is room
\ for; at 10B000 how many were written, at 10B004 how many read ---
CODE HOST  tell(`
  var node = typeof process === 'object', M = new DataView(mem), typed = '', screen;
  var more = text => {
    typed += text;
    let n = M.getInt32(0x10B000, true);
    while (typed && n - M.getInt32(0x10B004, true) < 2048) {
      M.setUint8(0x10B800 + (n++ & 2047), typed.charCodeAt()); typed = typed.slice(1); }
    M.setInt32(0x10B000, n, true);
    Atomics.notify(new Int32Array(mem), 0x10B000 / 4); };
  if (node) {
    if (process.stdin.isTTY) process.stdin.setRawMode(true);
    process.stdin.on('data', d => more(d.toString('latin1'))).on('end', () => more('BYE\\r'));
  } else {
    screen = document.querySelector('pre'); screen.textContent = '';
    onkeydown = e => {
      const k = { Enter: '\\r', Backspace: '\\b', Escape: '\\x1b', Tab: '\\t' }[e.key] || (e.key.length === 1 ? e.key : '');
      if (!k || e.metaKey || e.altKey) return;
      e.preventDefault();
      more(e.ctrlKey ? String.fromCharCode(k.charCodeAt() & 31) : k); };
    onpaste = e => more(e.clipboardData.getData('text').replace(/\\n/g, '\\r')); }
  var show = text => {
    if (node) return process.stdout.write(text);
    for (const c of text) if (c === '\\b') screen.textContent = screen.textContent.slice(0, -1);
      else if (c !== '\\r') screen.append(c);
    scrollTo(0, 1e9); }; `) ;
HOST

\ --- the console: one serial line. Output goes out by lines, or when somebody waits ---
: SCREEN   DROP ;
: PAGE     ;
: CURSOR   ;
CODE SERIAL  c -- { J.out = (J.out || '') + String.fromCharCode(c); if (c === 10) J.flush() } ;
CODE FLUSH  J.flush = () => { if (J.out) tell(`show(${JSON.stringify(J.out)})`); J.out = ''; } ;  FLUSH
\ Sleeps 1 ms if there is no key, so that a prompt does not keep a core busy
CODE DEVICE  -- e { let e = 0; const n = at(0x10B004); J.flush();
  if (n === at(0x10B000)) Atomics.wait(J.cells ||= new Int32Array(mem), 0x10B000 / 4, n, 1);
  else { e = 256 + D.getUint8(0x10B800 + (n & 2047)); put(0x10B004, n + 1); } } ;
: BYE      S" if (node) process.exit(); else box.terminate()" TELL BEGIN AGAIN ;

\ --- time ---
CODE TICKS  -- performance.now()*1000 ;          \ microseconds, rising
F4240 CONSTANT HZ
CODE NAP   n -- { Atomics.wait(J.cells ||= new Int32Array(mem), 15, at(60), Math.min(n,20)) } ;    \ ms, or less
: MS       ( n -- ) TICKS SWAP 3E8 * + BEGIN DUP TICKS - DUP 0 > WHILE 3E7 + 3E8 / NAP REPEAT 2DROP ;
