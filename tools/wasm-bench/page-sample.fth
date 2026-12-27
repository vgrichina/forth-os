\ Run in the outer Nexus REPL while an isolated page is on screen.
\ WSP-ON starts a window. WSP-OFF restores the scheduler hook.
\ WSP. reports sample count and elapsed ms. 0 200 WSP-SHOW prints a chunk.
\ All values are hex. Only guest-relative registers leave the phone.
HEX
VARIABLE WSP-BOX   VARIABLE WSP-VIEW   VARIABLE WSP-OLD
VARIABLE WSP-LAST  VARIABLE WSP-COUNT  VARIABLE WSP-START  VARIABLE WSP-MS
2000 CONSTANT WSP-MAX
CREATE WSP-DATA WSP-MAX C * ALLOT
: WSP-NOW ( -- ms ) SINCE-ON 3E8 * + ;
: WSP-RECORD ( -- )
  WSP-COUNT @ WSP-MAX U< 0= IF EXIT THEN
  WSP-BOX @ ?DUP 0= IF EXIT THEN
  DUP WSP-VIEW @ @ = 0= IF DROP 0 WSP-BOX ! EXIT THEN
  DUP I-STATE @ IF DROP EXIT THEN
  \ forth/inside.fth saves reason 1 on a timer exit and ticks at +470.
  \ Ignore repeated pauses on the same exit and all voluntary port calls.
  DUP 140 + @ 1 = 0= IF DROP EXIT THEN
  DUP 470 + @ DUP WSP-LAST @ = IF 2DROP EXIT THEN WSP-LAST !
  WSP-COUNT @ C * WSP-DATA + >R
  DUP A0 + @                       \ x20, guest base
  OVER 100 + @ OVER - R@ !         \ ELR
  OVER F0 + @ OVER - R@ 4 + !      \ x30, link register
  SWAP A8 + @ SWAP - R> 8 + !      \ x21, current word in threaded code
  1 WSP-COUNT +! WSP-NOW WSP-START @ - WSP-MS ! ;
: WSP-PAUSE ( -- ) WSP-RECORD WSP-OLD @ EXECUTE ;
: WSP-OFF ( -- )
  0 WSP-BOX !
  'PAUSE @ ['] WSP-PAUSE = IF WSP-OLD @ 'PAUSE ! 0 WSP-OLD ! THEN ;
: WSP-ON ( -- )
  WSP-OFF WSP-OLD @ IF S" Remove the newer pause hook first" ERROR THEN
  S" VIEW-BOX" WEB-RUN DUP WSP-VIEW ! @ DUP BOX? 0= IF DROP S" No foreground page" ERROR THEN
  DUP 470 + @ WSP-LAST ! WSP-BOX !
  0 WSP-COUNT ! 0 WSP-MS ! WSP-NOW WSP-START !
  'PAUSE @ WSP-OLD ! ['] WSP-PAUSE 'PAUSE ! ;
: WSP. ( -- ) ." N64 " WSP-COUNT @ U. WSP-MS @ U. CR ;
: WSP-SHOW ( start n -- )
  OVER WSP-COUNT @ U< 0= IF 2DROP EXIT THEN
  OVER NEGATE WSP-COUNT @ + MIN 0 MAX DUP 0= IF 2DROP EXIT THEN
  SWAP C * WSP-DATA + SWAP FOR
    ." P64 " DUP @ U. DUP 4 + @ U. DUP 8 + @ U. CR C +
  NEXT DROP ;
