// A 32-bit Linux evdev stream; the guest uses a regular file for the descriptor.
const events=[];
function ev(type, code, value) {
  const b=Buffer.alloc(16);
  b.writeUInt16LE(type,8); b.writeUInt16LE(code,10); b.writeInt32LE(value,12);
  events.push(b);
}
const syn=()=>ev(0,0,0);
ev(2,0,30); ev(2,1,20); syn();
ev(1,272,1); syn();
ev(2,0,60); ev(2,1,46); syn();
ev(1,272,0); syn();
ev(2,8,-1); syn();
ev(2,8,1); syn();
ev(2,0,-160); ev(2,1,-146); syn();
module.exports={events:Buffer.concat(events),lines:`DECIMAL
VARIABLE KMOUSE-TESTS
: KMOUSE-TEST 1 KMOUSE-TESTS +! 0= IF KMOUSE-TESTS @ . S" KMOUSE test" ERROR THEN SP@ S0 = 0= IF S" KMOUSE stack" ERROR THEN ;
: KMOUSE-RUN
  7 ATTR ! PAGE THEME-PAPER 2000 POS ! FRAME
  1 PAPER-TOUCH-MODE ! 1 PAPER-BAR-ACTIVE !
  100 PAPER-POINTER-X ! 100 PAPER-POINTER-Y !
  PAPER-MOUSE-READ 0= PAPER-POINTER-X @ 130 = AND PAPER-POINTER-Y @ 120 = AND KMOUSE-TEST
  FRAME 130 120 KKEY-PIXEL 0= KMOUSE-TEST
  PAPER-MOUSE-READ 480 = DOWN @ 0= 0= AND KMOUSE-TEST
  PAPER-MOUSE-READ 481 = TX @ 190 = AND TY @ 166 = AND KMOUSE-TEST
  FRAME 130 120 KKEY-PIXEL 255 = 190 166 KKEY-PIXEL 0= AND KMOUSE-TEST
  PAPER-MOUSE-READ 482 = DOWN @ 0= AND KMOUSE-TEST
  PAPER-MOUSE-READ 484 = KMOUSE-TEST
  PAPER-MOUSE-READ 483 = KMOUSE-TEST
  PAPER-MOUSE-READ 0= FRAME 190 166 KKEY-PIXEL 255 = AND KMOUSE-TEST
  30 20 KKEY-PIXEL 0= KMOUSE-TEST
  0 PAPER-POINTER ! FRAME 30 20 KKEY-PIXEL 255 = KMOUSE-TEST
  1 ECHO ! KMOUSE-TESTS @ . ." KMOUSE tests passed" CR ;
KMOUSE-RUN
`};
