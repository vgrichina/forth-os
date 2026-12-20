\ tap.fth: fingers in the commander. Tap a file to select it, again to open it. The bottom
\ line works as the F keys.
HEX
: TAP-FILE ( cell -- )
  50 U/MOD  OVER 28 / 28 * X0 @ = 0= IF OTHER THEN   ( x y )
  2 - DUP 12 U< 0= IF 2DROP EXIT THEN
  SWAP 28 MOD 1- 0 MAX D / 2 MIN 12 * +  TOP @ +      ( file )
  DUP N @ < 0= IF DROP EXIT THEN
  DUP CUR @ = IF DROP D K ! ELSE CUR ! THEN ;
: TAP-KEYS ( cell -- ) 50 MOD 8 / BB + K ! ;
: TAPPED   ( -- ) TAP-CELL @ DUP 780 < IF TAP-FILE ELSE TAP-KEYS THEN ;
' TAPPED POINT !
DECIMAL
