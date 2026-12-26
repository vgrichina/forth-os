\ The isolated side of port 7. No device addresses cross the port.
\ Arguments and results follow the page mailbox. Text uses the idle tile.
HEX NATIVE-OFF
6B00040 CONSTANT BG-PACKET
6B00080 CONSTANT WG-ANSWER
VARIABLE BG-COUNT 0 BG-COUNT !
VARIABLE BG-WANTED 0 BG-WANTED !
6B00500 CONSTANT BG-QUEUE
VARIABLE BG-PENDING 0 BG-PENDING !
: BG-ARGUMENTS ( v1 .. vn n before-first -- )
  OVER 4 * + SWAP ?DUP IF FOR SWAP OVER ! 4 - NEXT THEN DROP ;
: BG-ASK ( op -- )
  BG-PENDING @ 8 LSHIFT OR 0 BG-PENDING !
  BG-WANTED @ SWAP 7 ASK 1 = 0= IF S" WebGL command failed" JS-RANGEERROR THEN ;
: BG-DRAIN ( -- ) BG-PENDING @ IF 0 BG-ASK THEN ;
: BG-SEND ( ... in out op -- ... )
  \ The first three slots in glcalls are create, select and destroy.
  \ A context change first sends any queued state to the old context.
  DUP 2 = IF DROP 2DROP DUP BG-WANTED @ = IF DROP ELSE BG-DRAIN BG-WANTED ! THEN EXIT THEN
  >R >R BG-PACKET 4 - BG-ARGUMENTS
  R> R> DUP BG-ASK
  DUP 1 = IF BG-PACKET @ ?DUP IF BG-WANTED ! THEN THEN
  3 = IF BG-PACKET @ BG-WANTED @ = IF 0 BG-WANTED ! THEN THEN
  ?DUP IF DUP FOR DUP R@ - 4 * BG-PACKET + @ SWAP NEXT DROP THEN ;
: BG-STATE ( ... in out op -- )
  BG-WANTED @ 0= IF BG-SEND EXIT THEN
  SWAP DROP
  BG-PENDING @ 20 = IF BG-DRAIN THEN
  BG-PENDING @ 5 LSHIFT BG-QUEUE + SWAP OVER ! BG-ARGUMENTS 1 BG-PENDING +! ;
: BGC ( in out transfer "name" -- )
  >R SWAP ['] : EXECUTE WX-LITERAL WX-LITERAL
  1 BG-COUNT +! BG-COUNT @ WX-LITERAL
  R> 100 = IF ['] BG-STATE ELSE ['] BG-SEND THEN , WA-SEMIS EXECUTE ;
: WG-OPEN 2DROP BG-DRAIN 0 0 7 ASK 1 = ;
: WG-WEBGL2? 0 ;
: WG-IMAGE DROP 0 ;
: WG-TIDY 0 BG-PENDING ! 0 BG-WANTED ! ;
\ The box always presents via canvas pixels, never a host image pointer.
VARIABLE 'DOM-END
VARIABLE FPS-ENABLED 0 FPS-ENABLED !
: FPS-CANVAS-BOX DROP 0 ;
: FPS-CANVAS DROP ;
