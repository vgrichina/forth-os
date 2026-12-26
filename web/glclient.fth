\ The isolated side of port 7. No device addresses cross the port.
\ Arguments and results follow the page mailbox. Text uses the idle tile.
HEX NATIVE-OFF
6B00040 CONSTANT BG-PACKET
6B00080 CONSTANT WG-ANSWER
VARIABLE BG-COUNT 0 BG-COUNT !
VARIABLE BG-WANTED 0 BG-WANTED !
: BG-SEND ( ... in out op -- ... )
  \ The first three slots in glcalls are create, select and destroy.
  \ Selection is local. Each real request carries the desired context.
  DUP 2 = IF DROP 2DROP BG-WANTED ! EXIT THEN
  >R >R ?DUP IF FOR R@ 1- 4 * BG-PACKET + ! NEXT THEN
  R> R> DUP BG-WANTED @ SWAP 7 ASK 1 = 0= IF 2DROP S" WebGL command failed" JS-RANGEERROR THEN
  DUP 1 = IF BG-PACKET @ ?DUP IF BG-WANTED ! THEN THEN
  3 = IF BG-PACKET @ BG-WANTED @ = IF 0 BG-WANTED ! THEN THEN
  ?DUP IF DUP FOR DUP R@ - 4 * BG-PACKET + @ SWAP NEXT DROP THEN ;
: BGC ( in out transfer "name" -- )
  DROP SWAP  ['] : EXECUTE WX-LITERAL WX-LITERAL
  1 BG-COUNT +! BG-COUNT @ WX-LITERAL ['] BG-SEND , WA-SEMIS EXECUTE ;
: WG-OPEN 2DROP 0 0 7 ASK 1 = ;
: WG-WEBGL2? 0 ;
: WG-IMAGE DROP 0 ;
: WG-TIDY 0 BG-WANTED ! ;
\ The box always presents via canvas pixels, never a host image pointer.
VARIABLE 'DOM-END
VARIABLE FPS-ENABLED 0 FPS-ENABLED !
: FPS-CANVAS-BOX DROP 0 ;
: FPS-CANVAS DROP ;
