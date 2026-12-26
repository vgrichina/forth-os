\ The isolated side of port 7. No device addresses cross the port.
\ Arguments and results follow the page mailbox. Text uses the idle tile.
HEX NATIVE-OFF
6B00040 CONSTANT BG-PACKET
6B00080 CONSTANT WG-ANSWER
VARIABLE BG-COUNT 0 BG-COUNT !
: BG-SEND ( ... in out op -- ... )
  >R >R ?DUP IF FOR R@ 1- 4 * BG-PACKET + ! NEXT THEN
  R> R> 0 SWAP 7 ASK 1 = 0= IF DROP S" WebGL command failed" JS-RANGEERROR THEN
  ?DUP IF DUP FOR DUP R@ - 4 * BG-PACKET + @ SWAP NEXT DROP THEN ;
: BGC ( in out transfer "name" -- )
  DROP SWAP  ['] : EXECUTE WX-LITERAL WX-LITERAL
  1 BG-COUNT +! BG-COUNT @ WX-LITERAL ['] BG-SEND , WA-SEMIS EXECUTE ;
: WG-OPEN 2DROP 0 0 7 ASK 1 = ;
: WG-WEBGL2? 0 ;
: WG-IMAGE DROP 0 ;
: WG-TIDY ;
\ The box always presents via canvas pixels, never a host image pointer.
VARIABLE 'DOM-END
VARIABLE FPS-ENABLED 0 FPS-ENABLED !
: FPS-CANVAS-BOX DROP 0 ;
: FPS-CANVAS DROP ;
