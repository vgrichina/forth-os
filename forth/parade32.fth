\ Parade PIP1 defaults. Call on demand after a falling edge on GPIO0.
\ No power or reset sequence. RESULT is shared with I2C-READ.
24 CONSTANT PARADE
: PT-HID ( -- status ) PARADE 1 2 20 I2C-READ ;
: PT-RX ( n -- status ) >R PARADE 0 0 R> I2C-READ ;
: PT-PACKET ( -- length | 0 | error )
  2 PT-RX ?DUP IF EXIT THEN RESULT W@
  DUP 0= OVER 2 = OR OVER FF00 U< 0= OR IF DROP 0 EXIT THEN
  DUP 3 201 WITHIN 0= IF DROP -4 EXIT THEN
  DUP PT-RX ?DUP IF NIP EXIT THEN
  DUP RESULT W@ = 0= IF DROP -4 THEN ;
VARIABLE CONTACTS
DMA 1400 + CONSTANT FRAME-PT   \ preserved across unrelated bus reads
: TOUCHES ( -- count | error )
  0 CONTACTS ! PT-PACKET DUP 1 < IF EXIT THEN
  RESULT 2 + C@ 1 = 0= IF DROP -5 EXIT THEN
  DUP 7 < IF DROP -4 EXIT THEN
  RESULT 5 + C@ 1F AND DUP A * 7 + ROT = IF DUP CONTACTS ! DUP A * RESULT 7 + FRAME-PT ROT MOVE ELSE DROP -4 THEN ;
: CONTACT ( index -- x y id event pressure true | false )
  \ DT flags 18: swap axes, then invert X. Events 1 down, 2 move, 3 up.
  DUP CONTACTS @ U< 0= IF DROP 0 EXIT THEN
  A * FRAME-PT + >R 4D3 R@ 4 + W@ - R@ 2 + W@
  OVER 4D4 U< OVER 670 U< AND 0= IF R> DROP 2DROP 0 EXIT THEN
  R@ 1+ C@ DUP 1F AND SWAP 5 RSHIFT 3 AND R> 6 + C@ -1 ;
