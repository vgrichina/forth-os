\ page.fth: what phone/bt.fth shows
HEX
: BT-LIST  ( -- ) \ over the old one, so that nothing flickers
  0 POS !  BLES# U. ." devices; the closer, the longer the bar.     " CR CR
  14 FOR 14 R@ - BLE DUP 7 + C@ IF .BLE ELSE DROP THEN NEXT ;
: BT-PAGE  ( -- )
  DECIMAL  0 ECHO !  0 BT-TALK !  7D0 EDGE !
  BT-UP 0= IF ." no Bluetooth (step " BT-STEP @ . ." )" CR EXIT THEN
  BLE-ON 0= IF ." It does not listen" CR EXIT THEN  PAGE
  BEGIN BT-LIST  TICKS BEGIN 14 BLE-DO DUP MS-SINCE 12C > UNTIL DROP INKEY UNTIL
  0 BLE-LISTEN DROP ;
