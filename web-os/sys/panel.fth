\ panel.fth: the display of the phone as its programs know it: 1080 x 1920 pixels of 3 bytes at FB, held
\ sideways with the top to the left. See forth/glass.fth and forth/cores.fth for what the words mean.
HEX
VARIABLE FB  A000000 FB !
10B038 CONSTANT SENDS              \ pictures sent; and 4 further how many the page has drawn
A700000 CONSTANT SHOWN             \ the text in the panel
CODE FILLC  a cells n -- { M.fill(n,a>>2,(a>>2)+cells) } ;
: PANEL?   ( -- f ) PIXELS @ FB @ = ;
VARIABLE FELT                      \ who asks in which way it is held wants its picture upright
\ KEY waits at the console: what a program has left on goes off, however it ended
CODE ALL-OFF -- { tell('micOff();camOff();gpuOff()') } ;
S" var micOff = () => {}, camOff = micOff, gpuOff = micOff" TELL
: END-ALL  ( -- ) PANEL? IF 0 PIXELS ! INKS! THEN  0 FELT !  ALL-OFF ;
: CLEAN-UP ( -- ) ['] END-ALL ENDING ! ;
: UPRIGHT  0 MOUSE-AT !  0 MOUSE-AT 4 + ! ;     \ held straight until the mouse moves, see HELD
: PANEL    ( -- ) \ from now on the panel is shown
  PANEL? IF EXIT THEN  UPRIGHT  0 COLOURS !  3 PBYTES !  CC0 STRIDE !  780 HEIGHT !  438 WIDTH !
  FB @ 17E800 0 FILLC  SHOWN 7D0 -1 FILLC  FB @ PIXELS !  CLEAN-UP ;
: FB       ( -- a ) PANEL FB ;     \ who wants its address draws on it
VARIABLE BUSY   VARIABLE SENT   VARIABLE BUTTONS   VARIABLE TALKING
VARIABLE EDGE  7D0 EDGE !
: SENDING? ( -- f ) SENDS @ SENDS 4 + @ = 0= ;
: SEND     ( -- ) TICKS SENT !  1 SENDS +! ;
: PET      ;
\ Cells of text that have changed go to the panel, 24 x 43 pixels each
CODE LETTERS! /* fb shown font -- changed? */  const font = pop(), old = pop() >> 2, fb = pop(); let some = 0;
  for (let i = 0; i < 2000; i++) {
    const c = D.getUint16(0x118000 + i * 2, true); if (c === M[old + i]) continue;
    M[old + i] = c; some = -1;
    const at = fb + i % 80 * 24 * 0xCC0 + (1077 - (i / 80 | 0) * 43) * 3, ink = 0x10B100 + (c >> 8 & 15) * 4, paper = 0x10B100 + (c >> 12) * 4;
    for (let x = 0; x < 24; x++) for (let y = 0, a = at + x * 0xCC0; y < 43; y++, a -= 3) {
      const from = B[font + (c & 255) * 16 + (y * 16 / 43 | 0)] << (x / 3 | 0) & 128 ? ink : paper;
      B[a] = B[from + 2]; B[a + 1] = B[from + 1]; B[a + 2] = B[from]; } }
  push(some) ;
: FRAME    ( -- )
  BUSY @  SENDING? OR  TICKS SENT @ - HZ 1E / U< OR IF EXIT THEN
  FB @ SHOWN FONT LETTERS! IF SEND THEN ;
: ALL-CHANGED ( -- ) SHOWN 7D0 -1 FILLC ;
: INKEY    ( -- c | 0 ) PANEL? IF FRAME THEN INKEY ;

\ --- the vibration motor: phones have one, and Chrome gives it to a page ---
: MOTOR-ON     S" navigator.vibrate?.(2000)" TELL ;
: MOTOR-OFF    S" navigator.vibrate?.(0)" TELL ;
: MOTOR-READY  ;
: MOTOR-TUNES  ( n -- ) DROP ;
: MOTOR!       ( n register -- ) 2DROP ;
: MOTOR-SET    ( bits mask register -- ) 70 = IF AND IF MOTOR-ON THEN ELSE 2DROP THEN ;

\ --- how it is held: the mouse tilts it, from the middle of the picture to the side ---
CREATE READINGS 400 ALLOT  READINGS 400 ERASE
: READING  ( type -- a ) 3F AND 10 * READINGS + ;
: 3@       ( a -- x y z ) DUP @ SWAP 4 + DUP @ SWAP 4 + @ ;
\ 1 is acceleration, 8 the magnetic field: north and 60 degrees down. Upright the mouse turns the
\ phone as a wheel; with the compass left and right are where it looks, up and down its tilt
VARIABLE ASTRONOMY                 \ is it the compass who asks?
CODE HELD  readings compass -- { const put3 = (n, x, y, z) => { const a = readings + n * 16; [x, y, z].forEach((v, i) => put(a + i * 4, Math.round(v))); put(a + 12, at(a + 12) + 1); };
  const w = at(0x10B010) || 1, h = at(0x10B014) || 1, moved = at(0x10B020) || at(0x10B024), across = at(0x10B00C) && at(0x10B01C) === 3;
  const x = moved ? at(0x10B020) / w - .5 : 0, y = moved ? at(0x10B024) / h - .5 : 0;
  if (across) put3(1, y * 1200, x * 1200, 800);
  else if (compass) { const a = x * 6.283, p = (.5 - y) * 1.5, s = Math.sin, c = Math.cos;
    put3(1, 0, 1000 * s(p), 1000 * c(p));
    put3(8, -24000 * s(a), 24000 * c(a) * c(p) - 41600 * s(p), -24000 * c(a) * s(p) - 41600 * c(p)); }
  else { const a = x * 5; put3(1, -1000 * Math.sin(a), 1000 * Math.cos(a), 0); } } ;
: FEEL     ( -- ) READINGS ASTRONOMY @ HELD ;
: ACCEL    ( -- x y z ) 1 FELT !  FEEL 1 READING 3@ ;
: GYRO     ( -- x y z ) 0 0 0 ;    \ the compass then follows the other two alone
177 31 READING !                   \ how strong the field is, so that nobody has to turn the phone first
: COMPASS  ( -- x y z ) 1 ASTRONOMY ! FEEL 8 READING 3@ ;
: SENSE-NEW ( type -- a ) 14 MS FEEL READING ;
: FACING   ( -- n ) 0 ;

\ --- cores: each is a Worker of its own on the same memory, which runs the same words ---
\ Job cells of 10 bytes: what to run or 0, is it up, why the last one died
10B040 CONSTANT CORES
: CORE#    ( core -- a ) 10 * CORES + ;
CODE CLAIM     a -- n { const n=Atomics.add(M,a>>2,1) } ;
CODE JOB!      n a -- { Atomics.store(M,a>>2,n);Atomics.notify(M,a>>2) } ;
CODE JOB-LEFT? a -- f { const f=Atomics.load(M,a>>2);if(f)Atomics.wait(M,a>>2,f,20) } ;
CODE CORE-LOOP /* job core -- */  const core = t, job = at(s) >> 2, s0 = s + 4, r0 = r;
  fault = 0; Atomics.store(M, job + 1, 1); Atomics.notify(M, job + 1);
  for (;;) {
    Atomics.wait(M, job, 0); words.clear(); s = s0; r = r0; t = 0; push(core);
    try { run(M[job]); } catch (e) { tell(`console.log(${JSON.stringify('core ' + core + ': ' + (e.stack || e))})`); M[job + 2] = -1; }
    Atomics.store(M, job, 0); Atomics.notify(M, job); } ;
\ A core knows its number by its stack, as it may come up late: empty, that of core 1 is at E2000
: A-CORE   ( -- ) NOTATION STITCHER FLUSH  SP@ 0C RSHIFT E1 - DUP CORE# SWAP CORE-LOOP ;
S" var cores = []" TELL
CODE START-CORE  xt core -- { tell(`cores[${core}] = go([${xt}, ${0xE1000+core*0x1000}, ${0xF1000+core*0x1000}])`) } ;
CODE CORES-HERE  -- navigator.hardwareConcurrency ;
: RUNS?    ( core -- f ) DUP 1 4 WITHIN IF CORE# 4 + @ 0= 0= ELSE DROP 0 THEN ;
: DONE?    ( core -- f ) CORE# @ 0= ;
: #UP      ( -- n ) 0 3 FOR R@ RUNS? - NEXT ;
: CORE-ON  ( core -- ok? )
  DUP RUNS? IF DROP -1 EXIT THEN  DUP 1 4 WITHIN OVER CORES-HERE < AND 0= IF DROP 0 EXIT THEN
  DUP >R ['] A-CORE SWAP START-CORE
  12C BEGIN R@ RUNS? 0= OVER AND WHILE 1- A MS REPEAT DROP R> RUNS? ;
: WAIT-CORE ( core -- ) CORE# BEGIN DUP JOB-LEFT? 0= UNTIL DROP ;
: ON-CORE  ( xt core -- ) DUP RUNS? IF DUP WAIT-CORE CORE# JOB! ELSE SWAP EXECUTE THEN ;
CODE STOP-CORE core -- { tell(`cores[${core}].terminate()`);const a=0x10B040+core*16;put(a,0);put(a+4,0) } ;
: WAIT-ALL ( -- ) 3 FOR R@ RUNS? IF R@ WAIT-CORE THEN NEXT ;
: EVERYWHERE ( xt -- ) \ after Ctrl-C the others must not go on with words that are forgotten
  3 FOR R@ RUNS? IF DUP R@ ON-CORE THEN NEXT  0 SWAP ['] EXECUTE CATCH ?DUP 0= IF ['] WAIT-ALL CATCH THEN
  ?DUP IF 3 FOR R@ RUNS? IF R@ STOP-CORE THEN NEXT THROW THEN ;

DECIMAL
