\ In the page only. The host supplies 128 records of 32 bytes and a private copy
\ of decoded pixels. No host address or image handle goes through the DOM.
HEX NATIVE-ON
: IMAGE-RECORD ( node -- entry | 0 )
  DUP 0< IF DROP 0 EXIT THEN
  DUP TAG-OF T img = 0= IF DROP 0 EXIT THEN
  DUP S" srcset" ATTR-OF IF ROT DROP ELSE S" src" ATTR-OF 0= IF 0 EXIT THEN THEN
  NAME-HASH 80 FOR R@ 1- 20 * 7500000 + 2DUP @ = IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: IMAGE-SIZE ( node -- w h )
  IMAGE-RECORD DUP IF DUP 10 + @ SWAP 14 + @ ELSE 0 THEN ;
: IMAGE-PIXELS ( node -- a w h | 0 )
  IMAGE-RECORD DUP IF DUP 4 + @ SWAP DUP 8 + @ SWAP C + @ THEN ;
' IMAGE-SIZE 'PICTURE !  ' IMAGE-PIXELS 'PIXELS !
NATIVE-OFF
