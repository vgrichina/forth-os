\ boot.fth: the rest of the language, compiled from source at every boot.
\ The CPU's own words follow, then lang.fth.
\ Until console.fth is loaded an error just hangs, as there is no console.

\ --- control flow ---
: [COMPILE] ' , ; IMMEDIATE                      \ call an immediate word
: [']     ' [COMPILE] LITERAL ; IMMEDIATE
: COMPILE ' [COMPILE] LITERAL ['] , , ; IMMEDIATE  \ compile code that compiles
: BEGIN   HERE ; IMMEDIATE
: IF      COMPILE 0BRANCH HERE 0 , ; IMMEDIATE
: THEN    HERE SWAP ! ; IMMEDIATE
: ELSE    COMPILE BRANCH HERE 0 , SWAP HERE SWAP ! ; IMMEDIATE
: UNTIL   COMPILE 0BRANCH , ; IMMEDIATE
: AGAIN   COMPILE BRANCH , ; IMMEDIATE
: WHILE   [COMPILE] IF SWAP ; IMMEDIATE
: REPEAT  [COMPILE] AGAIN [COMPILE] THEN ; IMMEDIATE
: RECURSE LATEST @ 4 + @ , ; IMMEDIATE
: 1-      1 - ;
\ n FOR ... NEXT runs n times, R@ counts n..1
: FOR     COMPILE >R [COMPILE] BEGIN COMPILE R@ [COMPILE] WHILE ; IMMEDIATE
: NEXT    COMPILE R> COMPILE 1- COMPILE >R [COMPILE] REPEAT
          COMPILE R> COMPILE DROP ; IMMEDIATE

\ --- basics ---
: HEX     16 BASE ! ;
: DECIMAL 10 BASE ! ;
HEX
: 0=      0 = ;
: 1+      1 + ;
: 2*      DUP + ;
: NEGATE  0 SWAP - ;
: NIP     SWAP DROP ;
: ROT     >R SWAP R> SWAP ;
: 2DUP    OVER OVER ;
: 2DROP   DROP DROP ;
: ?DUP    DUP IF DUP THEN ;
: COUNT   ( a -- a+1 c ) DUP 1+ SWAP C@ ;
: W@      @ FFFF AND ;
: WITHIN  ( n lo hi -- f ) OVER - >R - R> U< ;
: *       UM* DROP ;
: MOVE    ( from to u -- ) FOR OVER C@ OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
: ERASE   ( a u -- ) FOR 0 OVER C! 1+ NEXT DROP ;

\ --- defining words ---
: ALLOT    ( n -- ) DP +! ;
: CREATE   HEADER COMPILE LIT HERE 8 + , COMPILE EXIT ;
: CONSTANT ( n -- ) HEADER COMPILE LIT , COMPILE EXIT ;
\ Until SEAL makes the words so far read-only, what they write to is set
\ aside at VP. After it, BUFFER and VARIABLE are in the dictionary as usual.
108040 VP !  108040 FC0 ERASE  0 SEALED !
: BUFFER   ( n -- ) VP @ IF VP @ CONSTANT VP +! ELSE CREATE ALLOT THEN ;
: VARIABLE VP @ IF 4 BUFFER ELSE CREATE 0 , THEN ;
\ CODE name hex ; makes a machine code word. It is hidden until it is complete.
\ Each CPU defines CODE with these: MACHINE gives the hex up to ; to xt ( a u -- )
: MACHINE  ( xt -- )
  HEADER COMPILE NATIVE  FLAGS C@ 40 OR FLAGS C!  >R
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE R@ EXECUTE REPEAT 2DROP R> DROP ;
: REVEAL   ALIGN FLAGS C@ BF AND FLAGS C! ;
