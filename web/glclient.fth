\ The isolated side of port 7. No device addresses cross the port.
\ Arguments and results follow the page mailbox. Text uses the idle tile.
HEX NATIVE-OFF
6B00040 CONSTANT BG-PACKET
6B00080 CONSTANT WG-ANSWER
VARIABLE BG-COUNT 0 BG-COUNT !
VARIABLE BG-WANTED 0 BG-WANTED !
6B00500 CONSTANT BG-QUEUE
VARIABLE BG-PENDING 0 BG-PENDING !
VARIABLE BG-ALIVE-ID 0 BG-ALIVE-ID !
VARIABLE BG-QUIET-ID 0 BG-QUIET-ID ! VARIABLE BG-QUIET
: BG-ARGUMENTS ( v1 .. vn n before-first -- )
  OVER 4 * + SWAP ?DUP IF FOR SWAP OVER ! 4 - NEXT THEN DROP ;
: BG-ASK ( op -- )
  BG-PENDING @ 8 LSHIFT OR 0 BG-PENDING ! 0 BG-QUIET-ID !
  BG-WANTED @ SWAP 7 ASK
  DUP 4 AND IF BG-WANTED @ ELSE 0 THEN BG-ALIVE-ID !
  1 AND 0= IF S" WebGL command failed" JS-RANGEERROR THEN ;
: BG-DRAIN ( -- ) BG-PENDING @ IF 0 BG-ASK THEN ;
: BG-SEND ( ... in out op -- ... )
  \ The first three slots in glcalls are create, select and destroy.
  \ A context change first sends any queued state to the old context.
  DUP 2 = IF DROP 2DROP DUP BG-WANTED @ = IF DROP ELSE BG-DRAIN 0 BG-QUIET-ID ! BG-WANTED ! THEN EXIT THEN
  >R >R BG-PACKET 4 - BG-ARGUMENTS
  R> R> DUP BG-ASK
  DUP 1 = IF 0 BG-ALIVE-ID ! BG-PACKET @ ?DUP IF BG-WANTED ! THEN THEN
  3 = IF 0 BG-ALIVE-ID ! BG-PACKET @ BG-WANTED @ = IF 0 BG-WANTED ! THEN THEN
  ?DUP IF DUP FOR DUP R@ - 4 * BG-PACKET + @ SWAP NEXT DROP THEN ;
: BG-STATE ( ... in out op -- )
  BG-WANTED @ 0= IF BG-SEND EXIT THEN
  SWAP DROP
  BG-PENDING @ 20 = IF BG-DRAIN THEN
  BG-PENDING @ 5 LSHIFT BG-QUEUE + SWAP OVER ! BG-ARGUMENTS 1 BG-PENDING +! ;
: BG-WAIT-STATE ( ... in out op -- ) BG-STATE 0 BG-ALIVE-ID ! ;
: BG-LOSS? ( in out op -- lost? )
  \ State operations that may wait for the GPU invalidate the sample.
  \ Spend each healthy reply at most once so idle polling checks again.
  BG-WANTED @ DUP BG-ALIVE-ID @ = AND IF 0 BG-ALIVE-ID ! 2DROP DROP 0 EXIT THEN
  BG-SEND ;
: BGC ( in out transfer "name" -- )
  >R SWAP ['] : EXECUTE WX-LITERAL WX-LITERAL
  1 BG-COUNT +! BG-COUNT @ WX-LITERAL
  R> DUP 100 = IF DROP ['] BG-STATE ELSE DUP 200 = IF DROP ['] BG-WAIT-STATE ELSE
  13 = IF ['] BG-LOSS? ELSE ['] BG-SEND THEN THEN THEN , WA-SEMIS EXECUTE ;
\ The unused context argument on open advertises status-bit support.
: WG-OPEN 2DROP BG-DRAIN 0 BG-ALIVE-ID ! 0 BG-QUIET-ID ! 4 0 7 ASK 1 = ;
\ A successful automatic flush covers the commands already submitted.
\ At most three subsequent idle browser turns can reuse it. A request
\ or any queued state makes the next automatic flush observable again.
: WG-IDLE-ACTION ( -- action ) \ 0 first check, 1 skip, -1 refresh
  BG-QUIET-ID @ DUP BG-WANTED @ = AND BG-PENDING @ 0= AND IF
    BG-QUIET @ IF -1 BG-QUIET +! 1 ELSE -1 THEN EXIT THEN 0 ;
: WG-REMEMBER-FLUSH ( -- healthy? )
  BG-ALIVE-ID @ DUP IF DUP BG-QUIET-ID ! 3 BG-QUIET ! THEN 0= 0= ;
: WG-WEBGL2? 0 ;
: WG-IMAGE DROP 0 ;
: WG-TIDY 0 BG-PENDING ! 0 BG-WANTED ! 0 BG-ALIVE-ID ! 0 BG-QUIET-ID ! ;
\ The box always presents via canvas pixels, never a host image pointer.
VARIABLE 'DOM-END
VARIABLE FPS-ENABLED 0 FPS-ENABLED !
: FPS-CANVAS-BOX DROP 0 ;
: FPS-CANVAS DROP ;
