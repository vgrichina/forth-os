\ page.fth: what phone/bt.fth shows
HEX
VARIABLE ROUND
: BT-LIST  ( -- ) \ over the old one, so that nothing flickers
  0 POS !  BLES# @ U. ." devices; the closer, the longer the bar"
  BLES# @ 16 > IF ." ; the 22 strongest" THEN  ." . A tap ends it" .REST .REST
  16 FOR 16 R@ - DUP BLES# @ < IF BLE .BLE ELSE DROP .REST THEN NEXT ;
\ It asks for keys after each event: INKEY is what takes the letters from USB, one or two at a time,
\ and send.js types 200 a second
: BT-WHILE ( ms -- key | 0 )
  TICKS BEGIN 0 BLE-DO  INKEY ?DUP IF NIP NIP EXIT THEN  2DUP MS-SINCE < UNTIL 2DROP 0 ;
: BT-SHOW  ( -- )
  PAGE  0 ROUND !  BEGIN
    BLE-AGE  ROUND @ 7 AND 0= IF BLE-SORT THEN              \ not each time: one wants to read it
    ROUND @ 1F AND 0= IF SEEK THEN  1 ROUND +!
  BT-LIST  12C BT-WHILE UNTIL ;
: BT-PAGE  ( -- )
  DECIMAL  0 ECHO !  0 BT-TALK !  7D0 EDGE !
  BT-UP 0= IF ." no Bluetooth (step " BT-STEP @ . ." )" CR EXIT THEN
  BLE-ON 0= IF ." It does not listen" CR EXIT THEN
  ['] BT-SHOW CATCH BLE-OFF THROW ;                         \ it sends, so never leave it on
