\ Read-only Android 8.1 hardware FDE unlock & interactive decrypted userdata browser.
\ Masked local touchscreen/keyboard PIN prompt; Dev Mode USB REPL stays reachable.
\ Strictly read-only: never writes to eMMC UDA, RPMB, or SSD.
HEX

: FDE-LOAD ( -- )
  S" FDE-PROMPT" FIND IF DROP EXIT THEN
  S" /sys/crypto.fth" INCLUDED
  S" /sys/crypto64.fth" INCLUDED
  S" /sys/fdecryp.fth" INCLUDED
  S" /sys/qsee.fth" INCLUDED
  S" /sys/rpmbro.fth" INCLUDED
  S" /sys/armseal.fth" INCLUDED
  S" /sys/fde.fth" INCLUDED
  S" /sys/fdepin.fth" INCLUDED
  S" /sys/hwrng.fth" INCLUDED ;

\ --- Interactive read-only userdata browser (80x25 text screen + touch + keys) ---
200  BUFFER FB-PATH                \ current directory path (e.g. "userdata/media/0")
VARIABLE FB-PATH#
4000 BUFFER FB-CAP                 \ captured FILES output buffer (16 KiB)
VARIABLE FB-CAP#
80   CONSTANT FB-MAX               \ max 128 directory entries per screen list
400  BUFFER FB-IDX                 \ 128 x (off, len) pairs into FB-CAP
VARIABLE FB-CNT                    \ entry count in current directory
VARIABLE FB-TOP                    \ first visible entry index
VARIABLE FB-SEL                    \ selected entry index
VARIABLE FB-QUIT                   \ nonzero to exit browser & lock
10000 BUFFER FB-DATA               \ 64 KiB read-only file preview buffer
VARIABLE FB-DATA#
VARIABLE FB-HEX                    \ 0=text preview, -1=hex preview
VARIABLE FB-VOFF                   \ preview scroll offset (bytes)
12   CONSTANT FB-ROWS              \ 18 visible entry rows (screen rows 3..20)

: FB-WIPE ( -- )
  FB-CAP 4000 WIPE64  FB-DATA 10000 WIPE64  FB-PATH 200 WIPE
  0 FB-CAP# !  0 FB-CNT !  0 FB-DATA# ! ;

: FB-SET-PATH ( a u -- )
  1FE MIN DUP FB-PATH# !  FB-PATH SWAP MOVE ;

: FB-PAD ( a u width -- )
  OVER - >R  TYPE  R> 0 MAX SPACES ;

: FB-HEX2 ( c -- )
  DUP 4 RSHIFT 9 OVER < IF 7 + THEN 30 + EMIT
  F AND 9 OVER < IF 7 + THEN 30 + EMIT ;

: FB-PRINTABLE ( c -- c' )
  DUP 20 7F WITHIN 0= IF DROP 2E THEN ;

\ Capture EMIT stream during FILES into FB-CAP
: FB-TAP ( c -- )
  FB-CAP# @ 3FFF U< IF FB-CAP FB-CAP# @ + C!  1 FB-CAP# +! ELSE DROP THEN ;

\ Return name slice ( a u ) inside a captured FILES line "<size>  <name>[/][ -> tgt]"
: FB-LINE-NAME ( a u -- a' u' )
  BEGIN DUP IF OVER C@ 20 = ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  BEGIN DUP IF OVER C@ 30 3A WITHIN ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  BEGIN DUP IF OVER C@ 20 = ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT ;

: FB-DOT? ( a u -- f )
  DUP 1 = IF DROP C@ 2E = EXIT THEN
  DUP 2 = IF DROP DUP C@ 2E = SWAP 1+ C@ DUP 2E = SWAP 2F = OR AND EXIT THEN
  DUP 3 = IF DROP DUP C@ 2E = OVER 1+ C@ 2E = AND SWAP 2 + C@ 2F = AND EXIT THEN
  2DROP 0 ;

: FB-NONE? ( a u -- f )
  4 = IF S" none" DROP 4 SAME? ELSE DROP 0 THEN ;

: FB-ADD-LINE ( a u -- )
  DUP 0= IF 2DROP EXIT THEN
  2DUP FB-NONE? IF 2DROP EXIT THEN
  2DUP FB-LINE-NAME  DUP 0= IF 2DROP 2DROP EXIT THEN
  FB-DOT? IF 2DROP EXIT THEN
  FB-CNT @ FB-MAX U< 0= IF 2DROP EXIT THEN
  FB-CNT @ 8 * FB-IDX + >R
  SWAP FB-CAP - R@ !  R> 4 + !  1 FB-CNT +! ;

VARIABLE FB-CUR   VARIABLE FB-END
: FB-PARSE ( -- )
  0 FB-CNT !  FB-CAP DUP FB-CUR !  FB-CAP# @ + FB-END !
  BEGIN FB-CUR @ FB-END @ U< WHILE
    FB-CUR @  BEGIN DUP FB-END @ U< IF DUP C@ DUP D = SWAP A = OR 0= ELSE 0 THEN WHILE 1+ REPEAT
    DUP FB-CUR @ -  FB-CUR @ SWAP FB-ADD-LINE
    BEGIN DUP FB-END @ U< IF DUP C@ DUP D = SWAP A = OR ELSE 0 THEN WHILE 1+ REPEAT
    FB-CUR !
  REPEAT ;

: FB-LOAD-DIR ( -- )
  0 FB-CAP# !  0 FB-CNT !  0 FB-TOP !  0 FB-SEL !
  BASE @ >R  DECIMAL
  S" ECHO" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  ['] FB-TAP TAP !
  FB-PATH FB-PATH# @ ['] FILES CATCH IF 2DROP THEN
  0 TAP !
  R> S" ECHO" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  R> BASE !
  FB-PARSE ;

: FB-ENT ( i -- a u ) 8 * FB-IDX + DUP @ FB-CAP + SWAP 4 + @ ;
: FB-NAME ( i -- a u ) FB-ENT FB-LINE-NAME ;
: FB-DIR? ( a u -- f ) DUP IF + 1- C@ 2F = ELSE 2DROP 0 THEN ;
: FB-LINK? ( a u -- f )
  4 < IF DROP 0 EXIT THEN
  BEGIN DUP 3 > WHILE
    OVER S"  -> " DROP 4 EQUAL? IF 2DROP -1 EXIT THEN  1- SWAP 1+ SWAP
  REPEAT 2DROP 0 ;

: FB-DRAW-ROW ( idx row -- )
  0 SWAP AT
  OVER FB-CNT @ U< 0= IF DROP 7 ATTR ! 50 SPACES EXIT THEN
  OVER FB-SEL @ = IF 1F ATTR ! ELSE
    OVER FB-NAME 2DUP FB-DIR? IF 2DROP E ATTR ! ELSE
      FB-LINK? IF B ATTR ! ELSE 7 ATTR ! THEN THEN
  THEN
  SPACE FB-ENT 4E MIN 4F FB-PAD ;

: FB-DRAW ( -- )
  7 ATTR ! PAGE
  0 0 AT  70 ATTR !  ."  FDE "  FB-PATH FB-PATH# @ 28 MIN 28 FB-PAD
  ."  [Up]  [/media/0]  [Lock] "
  0 1 AT  3 ATTR !  ."  Read-only | "
  BASE @ >R DECIMAL FB-CNT @ . R> BASE !
  ." items | Tap row/btn, Up/Dn/Ent, u=Up m=/media/0 l=Lock"
  FB-ROWS 0 BEGIN 2DUP > WHILE
    DUP FB-TOP @ + OVER 3 + FB-DRAW-ROW
  1+ REPEAT 2DROP
  0 16 AT  70 ATTR !
  ."  [ < Prev ]  [ Next > ]  [ Open ]  [ Up ]  [ /media/0 ]  [ Lock ]              "
  7 ATTR ! ;

: FB-CLAMP ( -- )
  FB-CNT @ 0= IF 0 FB-SEL ! 0 FB-TOP ! EXIT THEN
  FB-SEL @ 0 MAX FB-CNT @ 1- MIN FB-SEL !
  FB-SEL @ FB-TOP @ < IF FB-SEL @ FB-TOP ! THEN
  FB-SEL @ FB-TOP @ FB-ROWS + 1- > IF FB-SEL @ FB-ROWS - 1+ 0 MAX FB-TOP ! THEN ;

: FB-GO-UP ( -- )
  FB-PATH# @ 1- BEGIN DUP 0 > IF FB-PATH OVER + C@ 2F = 0= ELSE 0 THEN WHILE 1- REPEAT
  DUP 0 > IF FB-PATH# ! ELSE DROP S" userdata" FB-SET-PATH THEN
  FB-LOAD-DIR ;

: FB-PUSH-PATH ( name u -- )
  2DUP FB-DIR? IF 1- THEN                             \ strip trailing '/'
  DUP 0= IF 2DROP EXIT THEN
  FB-PATH# @ OVER + 1+ 1FE U< 0= IF 2DROP EXIT THEN
  2F FB-PATH FB-PATH# @ + C!  1 FB-PATH# +!
  FB-PATH FB-PATH# @ + SWAP DUP >R MOVE  R> FB-PATH# +! ;

\ --- Read-only text/hex file preview ---
: FB-GUESS-HEX ( -- f )
  FB-DATA# @ 40 MIN DUP 0= IF EXIT THEN
  0 SWAP 0 BEGIN 2DUP > WHILE
    DUP FB-DATA + C@
    DUP 20 7F WITHIN OVER A = OR OVER D = OR OVER 9 = OR NIP 0= IF ROT 1+ ROT ROT THEN
  1+ REPEAT 2DROP  4 > ;

VARIABLE FB-PTR
: FB-DRAW-TEXT ( -- )
  FB-VOFF @ FB-PTR !  3                               ( row )
  BEGIN DUP 16 <  FB-PTR @ FB-DATA# @ U< AND WHILE
    0 OVER AT  7 ATTR !
    0 BEGIN DUP 4E <  FB-PTR @ FB-DATA# @ U< AND WHILE
      FB-DATA FB-PTR @ + C@  1 FB-PTR +!
      DUP A = IF DROP DROP 4E ELSE
      DUP D = IF DROP ELSE
      DUP 9 = IF DROP 20 EMIT 1+ ELSE
        FB-PRINTABLE EMIT 1+
      THEN THEN THEN
    REPEAT DROP  1+
  REPEAT DROP ;

: FB-DRAW-HEX ( -- )
  FB-VOFF @ FB-PTR !  3                               ( row )
  BEGIN DUP 16 <  FB-PTR @ FB-DATA# @ U< AND WHILE
    0 OVER AT  7 ATTR !
    FB-PTR @ 4 U.R 3A EMIT SPACE
    10 0 BEGIN 2DUP > WHILE
      DUP FB-PTR @ + DUP FB-DATA# @ U< IF FB-DATA + C@ FB-HEX2 SPACE ELSE DROP 3 SPACES THEN
    1+ REPEAT 2DROP SPACE
    10 0 BEGIN 2DUP > WHILE
      DUP FB-PTR @ + DUP FB-DATA# @ U< IF FB-DATA + C@ FB-PRINTABLE EMIT ELSE DROP SPACE THEN
    1+ REPEAT 2DROP
    10 FB-PTR +!  1+
  REPEAT DROP ;

: FB-VIEW-DRAW ( -- )
  7 ATTR ! PAGE
  0 0 AT  70 ATTR !  ."  FILE " FB-PATH FB-PATH# @ 30 MIN 30 FB-PAD
  ."  [Hex/Txt]  [Back]  [Lock] "
  0 1 AT  3 ATTR !  ."  Size: " BASE @ >R DECIMAL FB-DATA# @ . R> BASE !
  ." bytes | Offset: 0x" FB-VOFF @ U. ." | h=Hex/Txt Up/Dn/PgDn q=Back l=Lock"
  FB-HEX @ IF FB-DRAW-HEX ELSE FB-DRAW-TEXT THEN
  0 16 AT  70 ATTR !
  ."  [ < Prev ]  [ Next > ]  [ Hex/Txt ]  [ Back ]  [ Lock ]                       "
  7 ATTR ! ;

: FB-VIEW-KEY ( -- done? )
  BEGIN FDE-TICK FDE-OPEN @ 0= IF 1 FB-QUIT ! -1 EXIT THEN INKEY ?DUP UNTIL
  DUP BB = IF DROP TAP-CELL @ 50 U/MOD               ( col row )
    DUP 0= IF DROP
      DUP 37 42 WITHIN IF DROP FB-HEX @ 0= FB-HEX ! 0 EXIT THEN
      DUP 42 4A WITHIN IF DROP -1 EXIT THEN
      4A > IF 1 FB-QUIT ! -1 EXIT THEN 0 EXIT THEN
    16 = IF
      DUP 0 C WITHIN IF DROP FB-VOFF @ 100 - 0 MAX FB-VOFF ! 0 EXIT THEN
      DUP C 18 WITHIN IF DROP FB-VOFF @ 100 + FB-DATA# @ 1- 0 MAX MIN FB-VOFF ! 0 EXIT THEN
      DUP 18 26 WITHIN IF DROP FB-HEX @ 0= FB-HEX ! 0 EXIT THEN
      DUP 26 31 WITHIN IF DROP -1 EXIT THEN
      31 3B WITHIN IF 1 FB-QUIT ! -1 EXIT THEN 0 EXIT THEN
    DROP 0 EXIT THEN
  DUP 1B = OVER 71 = OR OVER 51 = OR OVER 8 = OR OVER 7F = OR IF DROP -1 EXIT THEN
  DUP 6C = OVER 4C = OR IF DROP 1 FB-QUIT ! -1 EXIT THEN
  DUP 68 = OVER 48 = OR OVER 74 = OR OVER 54 = OR IF DROP FB-HEX @ 0= FB-HEX ! 0 EXIT THEN
  DUP C8 = OVER C9 = OR IF DROP FB-VOFF @ 100 - 0 MAX FB-VOFF ! 0 EXIT THEN
  DUP D0 = OVER D1 = OR OVER 20 = OR IF DROP FB-VOFF @ 100 + FB-DATA# @ 1- 0 MAX MIN FB-VOFF ! 0 EXIT THEN
  DROP 0 ;

: FB-OPEN-FILE ( -- )
  FB-PATH FB-PATH# @ FILE-SIZE DUP 0< IF
    DROP PAGE ." Cannot read file (symlink or unsupported): " FB-PATH FB-PATH# @ TYPE CR
    ." Press any key or tap to return..." CR
    BEGIN FDE-TICK FDE-OPEN @ 0= IF 1 FB-QUIT ! EXIT THEN INKEY UNTIL EXIT THEN
  DUP 10000 > IF
    PAGE ." File: " FB-PATH FB-PATH# @ TYPE CR
    ." Size: " BASE @ >R DECIMAL . R> BASE ! ." bytes (> 64 KB preview limit)." CR
    ." Use LOAD-FILE at REPL for larger files. Press any key..." CR
    BEGIN FDE-TICK FDE-OPEN @ 0= IF 1 FB-QUIT ! EXIT THEN INKEY UNTIL EXIT THEN
  DROP  FB-DATA 10000 WIPE64
  FB-PATH FB-PATH# @ FB-DATA 10000 ['] LOAD-FILE CATCH IF 2DROP 2DROP -1 THEN
  DUP 0< IF DROP EXIT THEN
  FB-DATA# !  0 FB-VOFF !  FB-GUESS-HEX FB-HEX !
  BEGIN FB-VIEW-DRAW FB-VIEW-KEY UNTIL
  FB-DATA 10000 WIPE64  0 FB-DATA# ! ;

: FB-OPEN-SEL ( -- )
  FB-CNT @ 0= IF EXIT THEN
  FB-SEL @ FB-NAME  2DUP FB-LINK? IF 2DROP EXIT THEN
  2DUP FB-DIR? IF
    FB-PUSH-PATH FB-LOAD-DIR
  ELSE
    FB-PATH# @ >R  FB-PUSH-PATH  FB-OPEN-FILE  R> FB-PATH# !
  THEN ;

: FB-TOUCH ( cell -- )
  50 U/MOD                                           ( col row )
  DUP 0= IF DROP
    DUP 2E 36 WITHIN IF DROP FB-GO-UP EXIT THEN
    DUP 36 42 WITHIN IF DROP S" userdata/media/0" FB-SET-PATH FB-LOAD-DIR EXIT THEN
    42 > IF 1 FB-QUIT ! THEN EXIT THEN
  DUP 16 = IF DROP
    DUP 0 C WITHIN IF DROP FB-TOP @ FB-ROWS - 0 MAX DUP FB-TOP ! FB-SEL ! EXIT THEN
    DUP C 18 WITHIN IF DROP FB-TOP @ FB-ROWS + FB-CNT @ 1- 0 MAX MIN DUP FB-TOP ! FB-SEL ! EXIT THEN
    DUP 18 22 WITHIN IF DROP FB-OPEN-SEL EXIT THEN
    DUP 22 2A WITHIN IF DROP FB-GO-UP EXIT THEN
    DUP 2A 38 WITHIN IF DROP S" userdata/media/0" FB-SET-PATH FB-LOAD-DIR EXIT THEN
    38 44 WITHIN IF 1 FB-QUIT ! THEN EXIT THEN
  DUP 3 15 WITHIN IF
    NIP 3 - FB-TOP @ + DUP FB-CNT @ U< IF
      DUP FB-SEL @ = IF DROP FB-OPEN-SEL ELSE FB-SEL ! THEN
    ELSE DROP THEN EXIT THEN
  2DROP ;

: FB-STEP ( -- )
  BEGIN FDE-TICK FDE-OPEN @ 0= IF 1 FB-QUIT ! EXIT THEN INKEY ?DUP UNTIL
  DUP BB = IF DROP TAP-CELL @ FB-TOUCH EXIT THEN
  DUP 1B = OVER 71 = OR OVER 51 = OR OVER 6C = OR OVER 4C = OR IF DROP 1 FB-QUIT ! EXIT THEN
  DUP C8 = IF DROP -1 FB-SEL +! FB-CLAMP EXIT THEN
  DUP D0 = IF DROP  1 FB-SEL +! FB-CLAMP EXIT THEN
  DUP C9 = IF DROP FB-ROWS NEGATE FB-SEL +! FB-CLAMP EXIT THEN
  DUP D1 = IF DROP FB-ROWS FB-SEL +! FB-CLAMP EXIT THEN
  DUP D = OVER A = OR IF DROP FB-OPEN-SEL EXIT THEN
  DUP 8 = OVER 7F = OR OVER 75 = OR OVER 55 = OR IF DROP FB-GO-UP EXIT THEN
  DUP 6D = OVER 4D = OR IF DROP S" userdata/media/0" FB-SET-PATH FB-LOAD-DIR EXIT THEN
  DROP ;

: FB-LOOP ( -- )
  BEGIN FB-QUIT @ 0= FDE-OPEN @ AND WHILE FB-DRAW FB-STEP REPEAT ;

: FDE-BROWSE ( -- )
  FDE-OPEN @ 0= IF ." Volume is locked." CR EXIT THEN
  0 FB-QUIT !  S" userdata" FB-SET-PATH  FB-LOAD-DIR
  S" ECHO" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  ['] FB-LOOP CATCH DROP
  R> S" ECHO" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  FB-WIPE  FDE-LOCK  7 ATTR ! PAGE
  ." FDE browser closed; volume locked and keys wiped." CR ;

: FDE-APP ( -- )
  FDE-LOAD  FDE-META  FDE-PROMPT IF FDE-BROWSE THEN ;
FDE-APP
