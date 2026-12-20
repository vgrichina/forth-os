\ nfc.fth: says if an NFC tag is near and of what kind. An NXP PN548, on an I2C bus
\ whose two wires we move by hand. It speaks NCI, the NFC Forum's protocol.
\     20 NFC        looks for 20 (hex) seconds, or until a key
\ From Linux's pn548.c and msm8992-bullhead.dtsi. Needs touch.fth for PIN.
\ Tags are private: a bank card has its number on it. The chip tells us more than the
\ kind, and NFC-GET drops that unseen. We never send a tag anything ourselves, never act
\ as a card, and never change the chip's settings or its firmware.
HEX

\ --- pins; all access is in these five words ---
33 CONSTANT NFC-SDA   34 CONSTANT NFC-SCL
1D CONSTANT NFC-IRQ                \ high: the chip has something to say
1E CONSTANT NFC-VEN                \ high: the chip is on
27 CONSTANT NFC-LOADER             \ high: it waits for new firmware, so never high
: NFC-FREE ( pin -- ) 0 SWAP PIN ! ;       \ resistors on the board pull it up
: NFC-PULL ( pin -- ) 0 OVER PIN 4 + ! 200 SWAP PIN ! ;
: NFC-WIRE ( pin -- 0 | 1 ) PIN 4 + @ 1 AND ;
: NFC-HIGH ( pin -- ) 2 OVER PIN 4 + ! 200 SWAP PIN ! ;
: NFC-POWER ( f -- )
  NFC-LOADER NFC-PULL  A MS  IF NFC-VEN NFC-HIGH ELSE NFC-VEN NFC-PULL THEN  A MS ;

\ --- I2C ---
: NFC-RISE ( -- ) NFC-SCL NFC-FREE       \ the chip may hold it for a while
  4000 FOR NFC-SCL NFC-WIRE IF R> DROP EXIT THEN NEXT  S" the NFC bus is stuck" ERROR ;
: NFC-BIT! ( f -- ) NFC-SDA SWAP IF NFC-FREE ELSE NFC-PULL THEN NFC-RISE NFC-SCL NFC-PULL ;
: NFC-BIT@ ( -- 0 | 1 ) NFC-SDA NFC-FREE NFC-RISE NFC-SDA NFC-WIRE NFC-SCL NFC-PULL ;
: NFC-BYTE! ( c -- ok? ) 8 FOR DUP 80 AND NFC-BIT! 2* NEXT DROP NFC-BIT@ 0= ;
: NFC-BYTE@ ( last? -- c ) 0 8 FOR 2* NFC-BIT@ + NEXT SWAP NFC-BIT! ;
: NFC-START ( c -- ok? ) NFC-SDA NFC-FREE NFC-RISE NFC-SDA NFC-PULL NFC-SCL NFC-PULL NFC-BYTE! ;
: NFC-STOP ( -- ) NFC-SDA NFC-PULL NFC-RISE NFC-SDA NFC-FREE ;
: NFC-TRY  ( a n -- ok? )
  50 NFC-START 0= IF 2DROP NFC-STOP 0 EXIT THEN
  -1 ROT ROT FOR COUNT NFC-BYTE! ROT AND SWAP NEXT DROP NFC-STOP ;
: NFC-SEND ( a n -- )             \ the first try may only wake it
  A FOR 2DUP NFC-TRY IF R> DROP 2DROP EXIT THEN 5 MS NEXT  S" the NFC chip does not answer" ERROR ;

\ --- packets: kind, number, length, then so many bytes ---
CREATE NFC-HEAD 4 ALLOT   CREATE NFC-KEPT 20 ALLOT
: NFC-KEEP ( -- n ) \ 4 bytes about a tag: no number is in there. None of what a tag says
  NFC-HEAD C@ DUP 60 AND 60 = IF DROP 4 ELSE E0 AND 40 = IF 20 ELSE 0 THEN THEN ;
: NFC-LISTEN ( -- ) \ it may need a moment between two reads
  A FOR 51 NFC-START IF R> DROP EXIT THEN NFC-STOP 1 MS NEXT  S" the NFC chip went silent" ERROR ;
: NFC-GET  ( -- )
  NFC-KEPT 20 ERASE  NFC-LISTEN NFC-HEAD 3 FOR R@ 1 = NFC-BYTE@ OVER C! 1+ NEXT DROP NFC-STOP
  NFC-HEAD 2 + C@ ?DUP 0= IF EXIT THEN  NFC-LISTEN
  NFC-KEPT NFC-KEEP OVER + ROT        ( to end n )
  FOR R@ 1 = NFC-BYTE@  >R 2DUP < IF OVER R> SWAP C! ELSE R> DROP THEN  SWAP 1+ SWAP NEXT
  2DROP NFC-STOP ;
: NFC-WAIT ( ms -- news? ) \ the wire stays high for a moment after the last news was read
  FOR NFC-IRQ NFC-WIRE 1 MS NFC-IRQ NFC-WIRE AND IF R> DROP -1 EXIT THEN NEXT 0 ;
: NFC-ASK  ( packet -- status )   \ 0: done. A packet here starts with its size
  DUP COUNT NFC-SEND 1+
  8 FOR 3E8 NFC-WAIT IF NFC-GET THEN
    DUP C@ 20 + NFC-HEAD C@ =  OVER 1+ C@ NFC-HEAD 1+ C@ =  AND IF DROP NFC-KEPT C@ R> DROP EXIT THEN
  NEXT DROP S" no reply from the NFC chip" ERROR ;

\ All that we ever send. 20 02 would change settings and 2F.. is NXP's own: not here
CREATE NFC-RESET  4 C, 20 C, 0 C, 1 C, 0 C,          \ 0: keep your settings
CREATE NFC-INIT   3 C, 20 C, 1 C, 0 C,
CREATE NFC-RAW    7 C, 21 C, 0 C, 4 C, 1 C, 4 C, 1 C, 1 C,   \ do not open a chat with a smart card
CREATE NFC-SEEK   C C, 21 C, 3 C, 9 C, 4 C, 0 C, 1 C, 1 C, 1 C, 2 C, 1 C, 6 C, 1 C,  \ A, B, F, V; as reader only
CREATE NFC-IDLE   4 C, 21 C, 6 C, 1 C, 0 C,

\ --- tags ---
VARIABLE NFC-TAG                  \ 0 or 10000 + protocol * 100 + technology
VARIABLE NFC-SEEN                 \ when
VARIABLE NFC-TIME
: NFC-AGAIN ( -- )
  NFC-HEAD 4 ERASE  NFC-IDLE NFC-ASK DROP
  5 FOR NFC-HEAD 4 ERASE  NFC-SEEK NFC-ASK 0= IF R> DROP EXIT THEN
    14 MS NEXT S" the NFC chip does not look for tags" ERROR ;
: NFC-LOOK ( -- tag | 0 )
  64 NFC-WAIT 0= IF 0 EXIT THEN  NFC-GET  NFC-HEAD C@ 61 = 0= IF 0 EXIT THEN
  NFC-HEAD 1+ C@ DUP 5 = IF DROP NFC-KEPT 2 + ELSE 3 = IF NFC-KEPT 1+ ELSE 0 EXIT THEN THEN
  COUNT 100 * SWAP C@ + 10000 +  NFC-KEPT 20 ERASE ;
: .NFC-TAG ( tag -- )
  ?DUP 0= IF ." No tag." CR EXIT THEN
  8 RSHIFT FF AND                  \ the protocol
  DUP 1 = IF ." A tag, type 1 (Topaz)" ELSE DUP 2 = IF ." A tag, type 2 (sticker, NTAG, Ultralight)" ELSE
  DUP 3 = IF ." A tag, type 3 (FeliCa)" ELSE DUP 4 = IF ." A smart card (bank card, pass, passport) or a phone" ELSE
  DUP 5 = IF ." Another device (NFC-DEP)" ELSE DUP 6 = IF ." A tag, type 5 (ISO 15693)" ELSE
  DUP 80 = IF ." A MIFARE Classic card" ELSE DUP ." Something of kind " .
  THEN THEN THEN THEN THEN THEN THEN DROP CR ;
: NFC-SHOW ( tag -- ) DUP NFC-TAG @ = IF DROP ELSE DUP NFC-TAG ! .NFC-TAG THEN ;
: NFC-ON  ( -- )
  NFC-IRQ NFC-FREE NFC-SDA NFC-FREE NFC-SCL NFC-FREE  0 NFC-POWER 1 NFC-POWER
  NFC-SDA NFC-WIRE NFC-SCL NFC-WIRE AND 0= IF S" the NFC bus has no power" ERROR THEN
  NFC-HEAD 4 ERASE  NFC-RESET NFC-ASK IF S" the NFC chip does not reset" ERROR THEN
  NFC-HEAD 4 ERASE  NFC-INIT NFC-ASK IF S" the NFC chip does not start" ERROR THEN
  NFC-RAW NFC-ASK ?DUP IF ." (it refuses plain frames: " . ." )" CR THEN ;
: NFC-OFF ( -- ) 0 STALE ! 0 NFC-POWER  NFC-SDA NFC-FREE NFC-SCL NFC-FREE  NFC-KEPT 20 ERASE  0 NFC-TAG ! ;
: NFC-RUN ( -- )
  NFC-ON ." Hold a tag to the back of the phone." CR  -1 NFC-TAG !  NFC-AGAIN  TICKS DUP NFC-SEEN !
  BEGIN NFC-LOOK ?DUP IF NFC-SHOW TICKS NFC-SEEN !  64 MS NFC-AGAIN
    ELSE TICKS NFC-SEEN @ - HZ 2* U< 0= IF 0 NFC-SHOW THEN THEN
    TICKS OVER - HZ NFC-TIME @ * U< 0= INKEY OR UNTIL DROP ;
: NFC     ( seconds -- ) \ 2 minutes at most; off after any error and after Ctrl-C
  1 MAX 78 MIN NFC-TIME !  ['] NFC-RUN CATCH NFC-OFF THROW ;
