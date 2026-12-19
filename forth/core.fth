\ core.fth: just enough Forth to compile source text from memory.
\ Cross-compiled by tools/cross.js. The output holds only opcodes and
\ offsets, so the same image runs on any port. No I/O here: BOOT
\ evaluates boot.fth, which brings its own drivers.

\ Opcode numbers follow this order and must match the VM slots.
OPCODES
  EXIT LIT BRANCH 0BRANCH EXECUTE NATIVE
  DUP DROP SWAP OVER >R R> R@
  + - UM* AND OR = U<
  @ ! C@ C!
END-OPCODES

\ System variables. The image header starts them off, see tools/cross.js, but
\ BOOT copies it to 108000 hex, as the image itself becomes read-only.
1081344 CONSTANT SYS
1081344 CONSTANT VP   \ where the next variable goes, 0 once sealed
1081348 CONSTANT SEALED \ the image is read-only up to here
1081352 CONSTANT DP        \ next free byte
1081356 CONSTANT LATEST    \ newest dictionary entry
1081360 CONSTANT SRC       \ text being interpreted
1081364 CONSTANT SRC#
1081368 CONSTANT ARCH      \ set by the VM: 1 = x86-32, 2 = AArch64
1081372 CONSTANT RAM-KB    \ set by the VM: RAM above 1 MB
1081376 CONSTANT >IN       \ position in SRC
1081380 CONSTANT STATE     \ nonzero = compiling
1081384 CONSTANT BASE
1081388 CONSTANT 'ERR      \ error handler ( a u -- )
1081392 CONSTANT BOOT-SRC
1081396 CONSTANT BOOT-SRC#
1081400 CONSTANT TMP       \ name being searched for
1081404 CONSTANT TMP#

: +!      ( n a -- ) DUP >R @ + R> ! ;

\ --- parsing ---
: MORE?   ( -- f ) >IN @ SRC# @ U< ;
: PEEK    ( -- c ) SRC @ >IN @ + C@ ;
: ADV     1 >IN +! ;
: BLANK?  ( c -- f ) 33 U< ;
: PARSE-NAME ( -- a u ) \ u = 0 at the end of the text
  BEGIN MORE? IF PEEK BLANK? ELSE 0 THEN WHILE ADV REPEAT
  >IN @ >R
  BEGIN MORE? IF PEEK BLANK? 0 = ELSE 0 THEN WHILE ADV REPEAT
  SRC @ R@ +  >IN @ R> - ;
: \       BEGIN MORE? IF PEEK 10 = 0 = ELSE 0 THEN WHILE ADV REPEAT ; IMMEDIATE
: (       BEGIN MORE? IF PEEK 41 = 0 = ELSE 0 THEN WHILE ADV REPEAT ADV ; IMMEDIATE

\ --- dictionary: link, xt, flags+length byte, name, padding, body ---
\ flags: 128 immediate, 64 hidden
: UPC     ( c -- c ) DUP 97 - 26 U< IF 32 - THEN ;
: STEP    ( a u -- a+1 u-1 ) 1 - SWAP 1 + SWAP ;
: SAME?   ( a1 a2 u -- f )
  BEGIN DUP WHILE
    1 - >R
    OVER C@ UPC OVER C@ UPC = 0 = IF R> DROP DROP DROP 0 EXIT THEN
    1 + SWAP 1 + SWAP R>
  REPEAT DROP DROP DROP -1 ;
: FIND    ( a u -- entry | 0 )
  TMP# ! TMP !  LATEST @
  BEGIN DUP WHILE
    DUP 8 + C@ 127 AND TMP# @ = IF
      DUP 9 + TMP @ TMP# @ SAME? IF EXIT THEN
    THEN @
  REPEAT ;

\ --- numbers ---
: DIGIT   ( c -- n ) \ a bad digit gives a huge n
  UPC 48 - DUP 10 U< IF EXIT THEN
  7 - DUP 10 U< IF DROP -1 THEN ;
: UNUMBER ( a u -- n f )
  0 >R
  BEGIN DUP WHILE
    OVER C@ DIGIT DUP BASE @ U< 0 = IF
      DROP DROP DROP R> DROP 0 0 EXIT
    THEN
    R> BASE @ UM* DROP + >R  STEP
  REPEAT DROP DROP R> -1 ;
: NUMBER  ( a u -- n f )
  OVER C@ 45 = IF STEP UNUMBER SWAP 0 SWAP - SWAP ELSE UNUMBER THEN ;

\ --- compiling ---
: ERROR-HOOK ( a u -- ) 'ERR @ EXECUTE ;   \ does not return
: HERE    DP @ ;
: ,       HERE ! 4 DP +! ;
: C,      HERE C! 1 DP +! ;
: ALIGN   HERE 3 + -4 AND DP ! ;
: HEADER  \ parse a name and start a dictionary entry
  PARSE-NAME DUP 1 - 63 U< 0 = IF ERROR-HOOK THEN
  ALIGN HERE >R  LATEST @ , 0 , DUP C,
  BEGIN DUP WHILE OVER C@ C, STEP REPEAT DROP DROP
  ALIGN HERE R@ 4 + !  R> LATEST ! ;
: FLAGS   LATEST @ 8 + ;
: IMMEDIATE FLAGS C@ 128 OR FLAGS C! ;
: [       0 STATE ! ; IMMEDIATE
: ]       1 STATE ! ;
: :       HEADER FLAGS C@ 64 OR FLAGS C! ] ;   \ hidden until ;
: ;       ['] EXIT , FLAGS C@ 191 AND FLAGS C! [ ; IMMEDIATE
: LITERAL ['] LIT , , ; IMMEDIATE
: '       ( -- xt )
  PARSE-NAME OVER OVER FIND DUP IF
    SWAP DROP SWAP DROP 4 + @
  ELSE DROP ERROR-HOOK THEN ;

\ --- interpreting ---
: HANG    BEGIN AGAIN ;   \ first 'ERR: no console yet, inspect SRC and >IN
: INTERPRET
  BEGIN PARSE-NAME DUP WHILE
    OVER OVER FIND DUP IF
      SWAP DROP SWAP DROP
      DUP 4 + @ SWAP 8 + C@ 128 AND
      STATE @ 0 = OR IF EXECUTE ELSE , THEN
    ELSE
      DROP OVER OVER NUMBER IF
        SWAP DROP SWAP DROP
        STATE @ IF LITERAL THEN
      ELSE DROP ERROR-HOOK THEN
    THEN
  REPEAT DROP DROP ;
: EVALUATE ( a u -- )
  SRC @ >R SRC# @ >R >IN @ >R
  SRC# ! SRC ! 0 >IN !  INTERPRET
  R> >IN ! R> SRC# ! R> SRC ! ;
: BOOT
  60 BEGIN DUP @ OVER SYS + ! DUP WHILE 4 - REPEAT DROP
  BOOT-SRC @ BOOT-SRC# @ EVALUATE HANG ;
