\ lang.fth: arithmetic, strings and exceptions, on top of the CPU's words.

F0000  CONSTANT S0
ARCH @ 3 = 10000000 AND 100000 + CONSTANT R0   \ JS VM: its main return stack is above ordinary RAM

\ --- arithmetic ---
: >       SWAP < ;
: 0<      0 < ;
: MIN     2DUP > IF SWAP THEN DROP ;
: MAX     2DUP < IF SWAP THEN DROP ;
: ABS     DUP 0< IF NEGATE THEN ;
: U/MOD   0 SWAP UM/MOD ;
: /MOD    2DUP XOR >R OVER >R ABS SWAP ABS SWAP U/MOD
          R> 0< IF SWAP NEGATE SWAP THEN
          R> 0< IF NEGATE THEN ;
: /       /MOD NIP ;
: MOD     /MOD DROP ;

\ --- strings ---
: PARSE   \ ( char -- a u ) up to char, after one space
  ADV >R  SRC @ >IN @ +  0
  BEGIN MORE? IF PEEK R@ = 0= ELSE 0 THEN WHILE 1+ ADV REPEAT
  ADV R> DROP ;
: S,      ( a u -- ) FOR COUNT C, NEXT DROP ;
: SLIT,   ( a u -- ) \ compile an inline string
  COMPILE BRANCH HERE 0 , ROT ROT  DUP >R S, ALIGN  HERE OVER !
  4 + [COMPILE] LITERAL R> [COMPILE] LITERAL ;
: S"      22 PARSE STATE @ IF SLIT, THEN ; IMMEDIATE

\ --- exceptions: CATCH also restores the text being interpreted ---
VARIABLE HANDLER
: CATCH   ( xt -- 0 | n )
  SRC @ >R SRC# @ >R >IN @ >R SP@ >R HANDLER @ >R  RP@ HANDLER !
  EXECUTE  R> HANDLER !  R> R> R> R> 2DROP 2DROP 0 ;
: THROW   ( n -- )
  ?DUP IF
    HANDLER @ RP!  R> HANDLER !  R> SWAP >R SP! DROP R>
    R> >IN ! R> SRC# ! R> SRC !
  THEN ;
