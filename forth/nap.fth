\ nap.fth: NAP turns the light of the display and the GPU's clock off and lets the CPU
\ sleep until power or a volume button is pressed, or the computer sends something.
\ Nothing loses its power or its memory: a job on another core goes on, music too. The
\ CPU stops in WFI between the ticks of the timer; at each it pets the watchdog, looks at
\ the buttons and serves USB. The panel keeps its picture, as it has its own memory.
HEX
CODE WFI D5033F9F D503207F ;         \ dsb sy; wfi
\ --- backlight: the WLED driver of PMI8994, as qpnp-wled.c turns it on and off ---
3D846 CONSTANT WLED                  \ bit 7: on. The brightness is elsewhere, and stays
VARIABLE WAS-LIT                     \ what it was, or -1
: LIGHT-OFF ( -- ) WLED PMIC@ DUP WAS-LIT !  DUP 0< IF DROP ELSE 7F AND WLED PMIC! THEN ;
: LIGHT-ON  ( -- ) WAS-LIT @ DUP 0< IF DROP ELSE WLED PMIC! THEN ;
\ --- the GPU's core clock, if gpu.fth is here and has it on ---
: XT-OF     ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;
S" GPU-SYNC" XT-OF CONSTANT IDLE-GPU \ ( -- ok? ) waits until it has nothing to do
FD8C4028 PHYS CONSTANT GPU-TICKING   \ bit 0: on, 31: stands still
VARIABLE RESTED
: GPU-REST  ( -- )
  0 RESTED !  IDLE-GPU 0= IF EXIT THEN  1FF0F8 @ 1000 AND 0= IF EXIT THEN        \ never on
  IDLE-GPU EXECUTE IF GPU-TICKING @ DUP RESTED !  -2 AND GPU-TICKING ! DSB THEN ;
: GPU-BACK  ( -- )
  RESTED @ ?DUP IF GPU-TICKING ! DSB  64 FOR GPU-TICKING @ 0< IF 1 MS THEN NEXT THEN ;

: HELD-NOW   ( -- bits ) 810 PMIC@ 0 MAX 3 AND  C208 PMIC@ 1 AND 0= 4 AND OR ;
: DOZE      WFI PET! POLL ;
: LET-GO    BEGIN HELD-NOW WHILE DOZE REPEAT ;
: NAP       ( -- )
  ASKING @  1 ASKING !               \ TICK leaves the buttons to us: power would reset
  LET-GO  LIGHT-OFF GPU-REST
  BEGIN DOZE  HELD-NOW  TAKEN @ GOT @ < OR UNTIL
  GPU-BACK LIGHT-ON  LET-GO          \ the press was for us alone
  0 ARMED !  1 STAY !  ASKING ! ;
