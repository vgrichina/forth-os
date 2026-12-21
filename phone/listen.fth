\ listen.fth: say something in English, read what the phone has heard, and let it say that. A tap or the space bar
\ begins and ends a recording, 30 seconds at most; S says the text, any key stops that; LEAVE, a volume key, Esc or Q
\ end it. The microphone is on only while the top line is red. Recording and text are only in memory and are erased
\ at the end. The network lies in the store: node tools/put.js build/speech/eco.fwts=tiny-eco, see SPEECH.md.
NATIVE-ON
INCLUDE /sys/voice.fth
INCLUDE /sys/say.fth
INCLUDE /sys/matmul.fth
INCLUDE /sys/nn.fth
NATIVE-ON
HEX
\ The last 62 MB of the store's place, physical 3C000000 to 3FE00000: it is mapped, and the store fills it from below.
\ The network takes 10 MB there, and 33 more for 30 s of sound
DISK C000000 + CONSTANT NET-AT
DISK FD00000 + CONSTANT TAKE       \ the recording
75300 CONSTANT TAKE#               \ samples: 30 s
VARIABLE HAVE                      \ so many are there
VARIABLE TEXT-AT   VARIABLE TEXT#  \ what was heard
VARIABLE TOOK                      \ ms for that, 0: nothing was heard yet
VARIABLE DOING                     \ 0 nothing, 1 recording, 2 finding the words
VARIABLE SECOND                    \ the one that is shown

\ --- the screen ---
: INKED    ( color col line -- ) AT ATTR ! ;
: WORD-LONG ( a u -- n ) 0 BEGIN 2DUP > WHILE >R OVER R@ + C@ 20 = IF 2DROP R> EXIT THEN R> 1+ REPEAT NIP NIP ;
: WRAPPED  ( a u -- ) \ no word over the edge
  BEGIN DUP WHILE  2DUP WORD-LONG 1+ OVER MIN  POS @ 50 MOD OVER + 4F > IF CR THEN
    >R OVER R@ TYPE  R@ - SWAP R> + SWAP REPEAT 2DROP ;
: .TENTHS  ( ms -- ) 64 / A /MOD 0 U.R 2E EMIT 0 U.R ."  s" ;
VARIABLE B-COL
: BUTTON   ( a u color col -- ) B-COL ! ATTR !  3 FOR B-COL @ 15 R@ - AT 18 SPACES NEXT  B-COL @ 2 + 13 AT TYPE ;
: TOP-LINE ( -- )
  DOING @ 1 = IF 4F ELSE 70 THEN 0 0 INKED 50 SPACES  2 0 AT
  DOING @ 1 = IF ." THE MICROPHONE IS ON. Speak, then tap" ELSE DOING @ IF ." One moment" ELSE ." LISTEN" THEN THEN ;
: ALL-TEXT ( -- )
  PAGE TOP-LINE  F 0 2 INKED
  DOING @ 0= IF TEXT# @ IF TEXT-AT @ TEXT# @ WRAPPED ELSE TOOK @ IF ." No words." ELSE ." Tap, speak English, tap again." THEN THEN THEN
  7 2 10 INKED  DOING @ 0= TOOK @ AND IF HAVE @ 10 / .TENTHS ."  of sound, read in " TOOK @ .TENTHS THEN
  DOING @ 1 = IF S" STOP" 4F ELSE S" SPEAK" 2F THEN 1 BUTTON  S" SAY IT" TEXT# @ DOING @ 0= AND IF 1F ELSE 8 THEN 1B BUTTON  S" LEAVE" 70 35 BUTTON
  7 0 16 INKED ." space: speak, stop   S: say it   Q: leave.  Nothing is kept." ;
: SHOW-ALL ( -- ) ALL-TEXT TEXT-SHOWN ;
: .SECOND  ( -- ) HAVE @ 3E80 / DUP SECOND @ = IF DROP EXIT THEN  DUP SECOND !  4F 48 0 INKED 1E SWAP - 2 U.R ."  s" ;

\ --- hearing ---
: KEEP-IT  ( a n -- ) \ what VOICE-ON calls
  TAKE# HAVE @ - MIN  DUP IF 2DUP 2* HAVE @ 2* TAKE + SWAP CARRY  DUP HAVE +! THEN 2DROP ;
: READ-IT  ( -- ) \ the samples at TAKE. To try it without a microphone: put some there, their number into HAVE
  2 DOING !  0 TEXT# !  SHOW-ALL  TICKS >R  TAKE HAVE @ HEAR  TEXT# ! TEXT-AT !
  TICKS R> - HZ 3E8 / U/MOD NIP 1 MAX TOOK !  0 DOING !  SHOW-ALL ;
: BEGINS   ( -- )
  0 HAVE !  0 TEXT# !  0 TOOK !  -1 SECOND !  2 DOING !  SHOW-ALL
  ['] KEEP-IT VOICE-ON IF 1 DOING ! SHOW-ALL ELSE 0 DOING ! S" no microphone" ERROR THEN ;
: ENDS     ( -- ) VOICE-OFF READ-IT ;
: SAY-IT   ( -- ) DOING @ 0= TEXT# @ AND IF TEXT-AT @ TEXT# @ SAY -1 TAP-CELL ! THEN ;
: ACT      ( button -- leave? ) DUP 2 = IF 0< 0= EXIT THEN  IF SAY-IT ELSE DOING @ IF ENDS ELSE BEGINS THEN THEN 0 ;
: PRESSED  ( key -- leave? )
  DUP BB = IF DROP TAP-CELL @ -1 TAP-CELL !  DUP 0< IF EXIT THEN            \ no finger: a volume key
    50 U/MOD 10 > IF 1A / 2 MIN ELSE DROP 0 THEN ACT EXIT THEN
  DUP 20 = IF DROP 0 ACT EXIT THEN  DUP 1B = SWAP 20 OR  DUP 73 = IF 2DROP 1 ACT EXIT THEN  71 = OR ;
: STEPS    ( -- ) DOING @ 1 = IF VOICE-DO .SECOND  HAVE @ TAKE# < 0= IF ENDS THEN THEN ;
: SESSION  ( -- )
  S" tiny-eco" MODEL 0= IF S" no tiny-eco in the store. On the computer: node tools/put.js build/speech/eco.fwts=tiny-eco" ERROR THEN
  DECIMAL  0 DOING !  0 HAVE !  0 TEXT# !  0 TOOK !  -1 TAP-CELL !
  NET-AT NET-MEMORY !  LOAD-NET  3 FOR R@ CORE-ON DROP NEXT  SHOW-ALL
  BEGIN STEPS INKEY PRESSED UNTIL ;
: FINISH   ( -- error ) \ whatever happens: the microphone off, then all that was heard erased
  ['] VOICE-END CATCH  0 DOING !  TEXT-AT @ ?DUP IF 400 ERASE THEN  0 TEXT# !  NET-AT 3E00000 ERASE ;
: LISTEN-TO-ME ( -- )
  0 ECHO !  0 TEXT-AT !  ['] SESSION CATCH  ['] FINISH SAFELY  7 ATTR !  OVER 0= IF PAGE THEN
  IF CR ." THE MICROPHONE MAY STILL BE ON. Turn the phone off: hold the power key." CR THEN  THROW ;
NATIVE-OFF
LISTEN-TO-ME
