\ source.fth: the system keeps the source of its words. A note for each word says where its text is:
\ a place in the boot text, a file and the place in it, or the log, a copy of what was typed.
\   SOURCE-OF name    its text with comments, and where it is from
\   CHANGES           what was typed or replaced since the start
\   .CHANGES          the same as text that can be loaded; sys/keep.fth has SAVE-CHANGES path
\   RENEW name        what calls the older word of that name now does what the newest does, as with REPLACE:
\                     not where a short old one was copied into machine code. A loaded dump has the newest everywhere
\   PUT-BACK name     writes it into the file of the word it stands for, and changes nothing else there
\ Text that begins with ( tool ) is not kept: for the tools of the computer.
HEX
LATEST @                           \ ONLY hides most from here on
C00 CONSTANT NOTES-MAX
HERE 10FF + -1000 AND CONSTANT NOTE-TABLE      \ whole pages: they stay writable, see guard.fth
NOTE-TABLE 9000 + CONSTANT FILE-TABLE
NOTE-TABLE B000 + CONSTANT LOG
LOG 8000 + DP !
: LEAVE-OPEN S" STAY-OPEN" FIND ?DUP IF 4 + @ NOTE-TABLE HERE OVER - ROT EXECUTE THEN ;  LEAVE-OPEN

\ --- notes: entry, where, base. where: 80000000 + place in the log; number of a file * 400000 +
\ place in it; place in the boot text; 0 nowhere. Places are behind the defining word. In base
\ 100 and 200 are marks of EMIT-NOTE, 400 says PUT-BACK was here. If base is 0, entry replaces
\ the entry where. Forgotten words may stay: a new word at their place has a newer note ---
VARIABLE NOTES#      0 NOTES# !
VARIABLE BOOT-LAST                 \ the newest word of the boot text
: NOTE-AT    ( i -- note ) C * NOTE-TABLE + ;
: LAST-NOTE  ( -- note ) NOTES# @ 1- NOTE-AT ;
FILE-TABLE 400 + CONSTANT LOWEST   \ per MB, the lowest entry newer than the note looked at
: TIDY       ( -- ) \ an entry above a newer one is forgotten. If that is not enough the oldest quarter goes
  LOWEST 100 FOR FF OVER C! 1+ NEXT DROP
  NOTES# @ FOR R@ 1- NOTE-AT DUP @ DUP 14 RSHIFT 3F AND 4 * LOWEST +      ( note entry lowest )
    2DUP @ U< 0= IF 2DROP 0 SWAP ! ELSE ROT 8 + @ IF ! ELSE 2DROP THEN THEN NEXT
  0 NOTES# @ FOR NOTES# @ R@ - NOTE-AT DUP @ IF OVER NOTE-AT C MOVE 1+ ELSE DROP THEN NEXT
  DUP NOTES-MAX 3 * 4 / > IF NOTES-MAX 4 / - DUP NOTES-MAX 4 / NOTE-AT NOTE-TABLE ROT C * MOVE THEN
  NOTES# ! ;
: ADD-NOTE   ( entry where base -- )
  NOTES# @ NOTES-MAX = IF TIDY THEN
  1 NOTES# +!  LAST-NOTE >R  R@ 8 + !  R@ 4 + !  R> ! ;
: NOTE-OF    ( entry -- note | 0 )
  NOTES# @ FOR R@ 1- NOTE-AT 2DUP @ = OVER 8 + @ 0= 0= AND IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;

\ --- the log. Places count from the start of time; what is below LOST has gone ---
VARIABLE LOGGED  0 LOGGED !   VARIABLE LOST  0 LOST !
VARIABLE LOG-SRC 0 LOG-SRC !       \ the text copied last, or 0 if that is no more
VARIABLE LOG-AT                    \ place of its copy
VARIABLE GLUED   0 GLUED !         \ the last one is a comment: it belongs to what comes next
: LOG-TEXT   ( a u -- ) \ and a line end. If it is full the older half goes
  DUP 3F00 U< 0= IF 2DROP EXIT THEN
  DUP LOGGED @ + LOST @ - 7FF0 > IF
    LOG 4000 + BEGIN COUNT A = UNTIL  DUP LOG - LOST +!  LOG LOGGED @ LOST @ - MOVE THEN
  OVER LOG-SRC !  LOGGED @ LOG-AT !
  LOG LOGGED @ + LOST @ - SWAP  DUP 1+ LOGGED +!  2DUP + >R MOVE  A R> C! ;

\ --- files: 0 address while it is read, 4 number, 8 directory, C size, 10 sum, 14 name. 8 being read
\ inside each other, then LOWEST, then from A on one for each file, and for each of its versions, with words here ---
VARIABLE READS   0 READS !    VARIABLE FILES   0 FILES !    VARIABLE REUSED  0 REUSED !
: FILE#      ( i -- a ) 80 * FILE-TABLE + ;
: NOTE-READ  ( a u dir name n -- a u ) \ called by FETCH
  >R >R >R
  BEGIN READS @ DUP IF 1- FILE# @ >R OVER R> SWAP U< 0= THEN WHILE -1 READS +! REPEAT
  READS @ 8 = IF R> R> R> 2DROP DROP EXIT THEN
  READS @ FILE#  1 READS +!
  R> OVER 8 + !  2DUP C + !  0 OVER 4 + !  >R OVER R@ !  R> 14 + R> R> 5E MIN ROT 2DUP C! 1+ SWAP MOVE ;
: SUM-OF     ( a u -- n ) 0 SWAP 2 RSHIFT FOR DUP 5 LSHIFT + OVER @ + SWAP 4 + SWAP NEXT NIP ;
: SAME-FILE? ( file file -- f )
  3 FOR OVER R@ 1+ 4 * + @  OVER R@ 1+ 4 * + @ = 0= IF R> DROP 2DROP 0 EXIT THEN NEXT
  14 + SWAP 14 + DUP C@ 1+ SAME? ;
: FILE-NR    ( file -- i ) \ of one being read
  DUP 4 + @ ?DUP IF NIP EXIT THEN
  DUP @ OVER C + @ SUM-OF OVER 10 + !
  FILES @ FOR DUP R@ 9 + FILE# SAME-FILE? IF R> 9 + DUP ROT 4 + ! EXIT THEN NEXT
  FILES @ 36 < IF 1 FILES +! FILES @ ELSE REUSED @ 36 MOD 1+ DUP REUSED ! THEN 9 +
  2DUP FILE# 80 MOVE  DUP ROT 4 + ! ;

\ --- where SRC is ---
: FROM-BOOT? ( -- f ) SRC @ BOOT-SRC @ - BOOT-SRC# @ U< ;
: FROM-FILE  ( -- file | 0 )
  READS @ FOR R@ 1- FILE# DUP @ SRC @ = OVER C + @ SRC# @ = AND IF R> DROP EXIT THEN DROP NEXT 0 ;
: TYPED?     ( -- f ) FROM-BOOT? FROM-FILE OR 0= ;
: TOOL?      ( -- f ) SRC# @ 8 < IF 0 ELSE SRC @ S" ( tool )" SAME? THEN ;
: COPIED?    ( -- f ) SRC @ LOG-SRC @ = ;
: LOG-SRC!   ( -- ) GLUED @ 0= IF SRC @ 0 LOG-TEXT THEN  SRC @ SRC# @ LOG-TEXT ;    \ an empty line before
: WHERE-IS   ( n -- where ) \ place n of SRC
  FROM-BOOT? IF SRC @ +  LATEST @ BOOT-LAST ! EXIT THEN
  FROM-FILE ?DUP IF FILE-NR 16 LSHIFT OR EXIT THEN
  TOOL? SRC# @ 3F00 U< 0= OR IF DROP 0 EXIT THEN
  COPIED? 0= IF LOG-SRC! THEN  LOG-AT @ + 80000000 OR ;

\ --- what changes in core.fth: HEADER takes the note, EVALUATE knows where a typed text begins ---
: NATIVE-HERE ARCH @ 2 = IF NATIVE-ON THEN ;  NATIVE-HERE     \ as fastfind.fth made HEADER
: NEW-HEADER ( "name" -- )
  >IN @ >R  PARSE-NAME DUP 1- 3F U< 0= IF ERROR-HOOK THEN
  100 NO-ROOM? IF 0 TOO-FULL THEN                       \ see room.fth
  ALIGN HERE >R  LATEST @ , 0 , DUP C,
  FOR COUNT C, NEXT DROP  ALIGN HERE R@ 4 + !  R> LATEST !
  LATEST @ R> WHERE-IS BASE @ ADD-NOTE ;
NATIVE-OFF
' NEW-HEADER ' HEADER REPLACE
: TYPING?    ( -- f ) \ is the newest word from the log?
  LAST-NOTE DUP @ LATEST @ = SWAP 4 + @ 0< AND ;
\ A definition goes on in the next line, and so does what was made with CREATE, as in  5 , 6 ,
: NEW-EVALUATE ( a u -- )
  OVER LOG-SRC @ = IF 0 LOG-SRC ! THEN
  STATE @ IF TYPING? COPIED? 0= AND IF 2DUP LOG-TEXT THEN THEN
  SRC @ >R SRC# @ >R >IN @ >R  SRC# ! SRC ! 0 >IN !
  STATE @ 0= SRC# @ AND IF SRC @ C@ 5C = IF TYPED? IF LOG-SRC! 1 GLUED ! THEN THEN THEN
  HERE >R  INTERPRET
  SRC @ SRC# @  R> HERE U< IF TYPED? ELSE 0 THEN
  R> >IN ! R> SRC# ! R> SRC !                                    ( a u grown )
  STATE @ 0= AND COPIED? 0= AND IF OVER LOG-SRC @ = 0= TYPING? AND IF 2DUP LOG-TEXT THEN THEN
  IF C@ 5C = ELSE DROP 0 THEN 0= IF 0 GLUED ! THEN ;
' NEW-EVALUATE ' EVALUATE REPLACE

\ --- reading a text: from TEXT0 to TEXT1 ---
VARIABLE TEXT0   VARIABLE TEXT1
: TEXT-IS    ( a u -- ) OVER + TEXT1 ! TEXT0 ! ;
: BLANKS>    ( a -- a' ) BEGIN DUP TEXT1 @ U< IF DUP C@ BLANK? ELSE 0 THEN WHILE 1+ REPEAT ;
: LETTERS>   ( a -- a' ) BEGIN DUP TEXT1 @ U< IF DUP C@ BLANK? 0= ELSE 0 THEN WHILE 1+ REPEAT ;
: UP-TO      ( a c -- a' ) >R BEGIN DUP TEXT1 @ U< IF DUP C@ R@ = 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP ;
: NEXT-WORD  ( a -- a' w u ) BLANKS> DUP LETTERS> SWAP 2DUP - ;
: WORD-START ( place -- a ) \ of the defining word
  BEGIN DUP 1- C@ BLANK? WHILE 1- REPEAT
  BEGIN TEXT0 @ OVER U< IF DUP 1- C@ BLANK? 0= ELSE 0 THEN WHILE 1- REPEAT ;
: LINE-START ( a -- a' ) BEGIN TEXT0 @ OVER U< IF DUP 1- C@ A = 0= ELSE 0 THEN WHILE 1- REPEAT ;
: LINES      ( a u -- n ) 0 SWAP FOR SWAP COUNT A = ROT SWAP - NEXT NIP ;
: SAME$      ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: LISTED?    ( w u list n -- w u f ) \ is the word in the list? Each there has a blank behind it
  OVER + >R BEGIN DUP R@ U< WHILE
    >R 2DUP  R@ BEGIN COUNT 20 = UNTIL 1- R@ -  R@ SWAP SAME$ IF R> R> 2DROP -1 EXIT THEN
    R> BEGIN COUNT 20 = UNTIL
  REPEAT R> 2DROP 0 ;
: DEFINER?   ( w u -- w u f ) S" : CODE VARIABLE CONSTANT CREATE BUFFER HEADER PIECE #PIECE " LISTED? ;
: QUOTES?    ( w u -- w u f ) S" ' ['] [COMPILE] COMPILE " LISTED? ;
: CLOSER?    ( w u -- w u f ) \ behind it something new may begin
  2DUP + 1- C@ DUP 2C = SWAP 21 = OR IF -1 ELSE S" ; IMMEDIATE ALLOT ERASE " LISTED? THEN ;
: SKIPPED    ( a w u -- a' f ) \ go behind a comment or a string, if the word begins one
  DUP 0= IF 2DROP 0 EXIT THEN
  S" \ " LISTED? IF 2DROP A UP-TO -1 EXIT THEN
  S" ( " LISTED? IF 2DROP 29 UP-TO 1+ -1 EXIT THEN
  + 1- C@ 22 = IF 1+ 22 UP-TO 1+ -1 ELSE 0 THEN ;
: BEHIND     ( a w u -- a' ) QUOTES? IF 2DROP NEXT-WORD 2DROP ELSE SKIPPED DROP THEN ;

\ --- a definition: from where to where ---
: DEF-END    ( a -- a' ) \ from its name to behind ; and IMMEDIATE
  NEXT-WORD 2DROP
  BEGIN NEXT-WORD DUP WHILE  S" ; " LISTED? IF
      2DROP DUP NEXT-WORD S" IMMEDIATE " LISTED? NIP NIP IF NIP ELSE DROP THEN EXIT THEN
    BEHIND REPEAT 2DROP ;
: KIND?      ( a list n -- f ) >R >R NEXT-WORD R> R> LISTED? NIP NIP NIP ;
: COLON?     ( definer -- f ) S" : CODE " KIND? ;
: START-OF   ( definer -- a ) \ with the numbers before it, as in  2 3 + CONSTANT FIVE
  >R R@ LINE-START BLANKS> DUP                                   ( start a )
  BEGIN BLANKS> DUP R@ U< WHILE NEXT-WORD
    S" : CODE " LISTED? IF 2DROP DEF-END NIP DUP ELSE
    DEFINER? IF 2DROP NEXT-WORD 2DROP NIP DUP ELSE
    CLOSER? IF 2DROP NIP DUP ELSE BEHIND THEN THEN THEN
  REPEAT DROP R> DROP BLANKS> ;
: END-OF     ( a definer -- a' ) \ of a line, or for CREATE up to an empty one
  DUP COLON? IF DROP DEF-END EXIT THEN
  S" CREATE HEADER " KIND? NEGATE >R  NEXT-WORD 2DROP DUP        ( end a )
  BEGIN
    DUP BLANKS> SWAP 2DUP - LINES R@ > IF DROP R> DROP EXIT THEN
    NEXT-WORD DUP 0= >R DEFINER? R> OR IF 2DROP DROP R> DROP EXIT THEN
    CLOSER? IF 2DROP NIP DUP ELSE BEHIND THEN
  AGAIN ;
: EXTENT     ( place -- from to )
  DUP WORD-START  DUP COLON? IF DUP ELSE DUP START-OF THEN >R  END-OF R> SWAP ;
: REMARK>    ( a -- a' ) \ with the comments behind it on the line
  DUP NEXT-WORD S" \ ( " LISTED? >R DROP NIP                     ( a word )
  2DUP OVER - LINES 0= R> AND IF
    NIP DUP C@ 28 = IF 29 UP-TO 1+ RECURSE ELSE A UP-TO THEN ELSE DROP THEN ;
: REMARKS<   ( a -- a' ) \ with the lines of comment above it
  DUP LINE-START DUP BLANKS> ROT 2DUP = 0= IF NIP NIP EXIT THEN 2DROP
  BEGIN TEXT0 @ OVER U< IF DUP 1- LINE-START  2DUP BLANKS> DUP C@ 5C = SWAP ROT U< AND ELSE DUP 0 THEN
  WHILE NIP REPEAT DROP ;
: ALL-OF     ( place -- from to ) EXTENT REMARK> SWAP REMARKS< SWAP ;

\ --- the text of a word ---
: NAME$      ( entry -- a u ) 8 + COUNT 3F AND ;
: NAMED-AS?  ( entry entry -- f ) NAME$ ROT NAME$ SAME$ ;
: BEFORE     ( entry new -- entry' | 0 ) \ the newest of that name that is older than new
  @ BEGIN DUP WHILE 2DUP NAMED-AS? IF NIP EXIT THEN @ REPEAT NIP ;
: OLDER      ( entry -- entry' | 0 ) DUP BEFORE ;
: NAME-HERE? ( entry place -- f ) NEXT-WORD ROT DROP ROT NAME$ SAME$ ;
VARIABLE SKIPS                     \ as many of that name come before it
: SEARCH     ( entry -- place | 0 )
  TEXT0 @ BEGIN NEXT-WORD DUP WHILE  DEFINER? IF
      S" : " LISTED? >R 2DROP
      2DUP NAME-HERE? IF SKIPS @ 0= IF NIP R> DROP EXIT THEN -1 SKIPS +! THEN
      R> IF DEF-END ELSE NEXT-WORD 2DROP THEN
    ELSE BEHIND THEN REPEAT 2DROP 2DROP 0 ;
\ Words older than this file have no note: the third SWAP in the text is the third in the dictionary
: UNNOTED    ( entry -- place | 0 )
  0 SKIPS !  DUP BEGIN OLDER DUP WHILE 1 SKIPS +! REPEAT DROP
  BOOT-SRC @ BOOT-SRC# @ +  ROM OVER - TEXT-IS  DUP SEARCH ?DUP IF NIP EXIT THEN      \ core.fth
  BOOT-SRC @ BOOT-SRC# @ TEXT-IS SEARCH ;
\ What sys/keep.fth fills in, as it takes a disk
VARIABLE 'FILE-TEXT  0 'FILE-TEXT !   \ ( i -- a u -1 | 0 ) reads the file
VARIABLE 'FILE-NAME  0 'FILE-NAME !   \ ( i -- ) prints its path
VARIABLE 'FILE-SAVE                   \ ( a u i -- )
VARIABLE CHANGED?                     \ the file read is not what was loaded
: WHERE-OF   ( entry -- where | 0 ) NOTE-OF DUP IF 4 + @ THEN ;
: FILE-OF    ( entry -- i | 0 ) WHERE-OF DUP 0< IF DROP 0 ELSE 16 RSHIFT THEN ;
: LOG-IS     ( -- ) LOG LOGGED @ LOST @ - TEXT-IS ;
: TEXT-PLACE ( entry -- place | 0 )
  0 CHANGED? !  DUP WHERE-OF
  DUP 0< IF LOG-IS 7FFFFFFF AND LOST @ - DUP 0< IF 2DROP 0 EXIT THEN LOG + ELSE
  DUP 16 RSHIFT ?DUP IF
    'FILE-TEXT @ DUP IF EXECUTE ELSE NIP THEN 0= IF 2DROP 0 EXIT THEN
    OVER >R TEXT-IS 3FFFFF AND R> +
    CHANGED? @ IF DROP 0 SKIPS ! SEARCH EXIT THEN ELSE
  DUP IF BOOT-SRC @ BOOT-SRC# @ TEXT-IS ELSE
    OVER BOOT-LAST @ SWAP U< IF 2DROP 0 ELSE DROP UNNOTED THEN EXIT THEN THEN THEN
  SWAP OVER NAME-HERE? AND ;

\ --- showing it ---
: .TEXT      ( from to -- ) OVER - FOR COUNT DUP A = IF DROP CR ELSE 20 MAX EMIT THEN NEXT DROP ;
: ROM-FILE   ( a -- ) \ the boot text is now only the file with a
  ROM 40 + BEGIN DUP C@ WHILE
    DUP 14 + W@ 10 LSHIFT OVER 1A + W@ OR 7FFFFFFF AND >R        ( a entry | from )
    OVER R@ - OVER 1C + @ U< IF
      DUP 8 FOR COUNT DUP 20 = IF DROP ELSE EMIT THEN NEXT DROP
      R> SWAP 1C + @ TEXT-IS DROP EXIT THEN
    R> DROP 20 + REPEAT 2DROP ;
: .FILE#     ( i -- ) 'FILE-NAME @ ?DUP IF EXECUTE ELSE FILE# 14 + COUNT TYPE THEN ;
: FOUND-WORD ( "name" -- entry ) PARSE-NAME 2DUP FIND DUP IF NIP NIP ELSE DROP ERROR THEN ;
: SOURCE-OF  ( "name" -- )
  FOUND-WORD  CR ." \ "  DUP FILE-OF ?DUP IF .FILE# THEN          \ before its text is read to the same place
  DUP TEXT-PLACE DUP 0= IF DROP
    DUP FILE-OF IF ."  cannot be read or has no " NAME$ TYPE ELSE DROP ." no source text. SEE may show something" THEN CR EXIT THEN
  OVER WHERE-OF 0< IF ." typed" ELSE
    OVER FILE-OF 0= IF DUP ROM-FILE THEN
    ."  line " TEXT0 @ 2DUP - LINES 1+ BASE @ SWAP DECIMAL . BASE !
    CHANGED? @ IF ." , changed since it was loaded:" THEN THEN CR
  NIP ALL-OF .TEXT CR ;

\ --- what has changed ---
: TYPED-WORD? ( entry -- f ) WHERE-OF 0< ;
: CHANGE?    ( note -- f ) \ typed, the newest of its name, and in no file yet
  DUP 4 + @ 0< OVER 8 + @ 400 AND 0= AND IF
    DUP @ DUP NAME$ FIND OVER = SWAP NOTE-OF ROT = AND ELSE DROP 0 THEN ;
: LAST-SWAP  ( old -- note | 0 )
  NOTES# @ FOR R@ 1- NOTE-AT 2DUP 4 + @ = OVER 8 + @ 0= AND IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: SWAP?      ( entry note -- f ) \ does the note say that a word named as entry replaces one that still matters?
  DUP 8 + @ IF 2DROP 0 EXIT THEN
  DUP DUP 4 + @ LAST-SWAP = 0= IF 2DROP 0 EXIT THEN
  2DUP @ NAMED-AS? 0= IF 2DROP 0 EXIT THEN
  DUP 4 + @ NOTE-OF OVER U< 0= IF 2DROP 0 EXIT THEN              \ the old one was forgotten
  4 + @ DUP TYPED-WORD? IF NAMED-AS? 0= ELSE 2DROP -1 THEN ;
: OLD-OF     ( entry -- old | 0 ) \ what it stands for: what it replaced, or an older one of its name
  NOTES# @ FOR DUP R@ 1- NOTE-AT SWAP? IF R@ 1- NOTE-AT 4 + @ DUP TYPED-WORD? IF DROP ELSE NIP R> DROP EXIT THEN THEN NEXT
  BEGIN OLDER DUP WHILE DUP TYPED-WORD? 0= IF EXIT THEN REPEAT ;
: LOOSE-SWAP? ( note -- f ) \ a typed REPLACE whose new word was not typed
  DUP @ OVER SWAP? SWAP @ TYPED-WORD? 0= AND ;
: CHANGES    ( -- )
  CR NOTES# @ FOR NOTES# @ R@ - NOTE-AT
    DUP CHANGE? IF DUP @ DUP .ID  OLD-OF ?DUP IF ." for " DUP .ID FILE-OF ?DUP IF ." in " .FILE# THEN THEN CR THEN
    DUP LOOSE-SWAP? IF DUP @ .ID ." for " DUP 4 + @ .ID CR THEN  DROP NEXT ;

\ --- and as text that can be loaded ---
VARIABLE DUMP>    VARIABLE OUT-BASE   VARIABLE OUT-NATIVE   VARIABLE NEEDED   VARIABLE 'EMIT-NOTE
: OUT$       ( a u -- ) DUMP> @ SWAP DUP DUMP> +! MOVE ;
: OUTC       ( c -- ) DUMP> @ C! 1 DUMP> +! ;
: OUT-LINE   ( a u -- ) OUT$ A OUTC ;
: OUT'       ( entry -- ) S" ' " OUT$ NAME$ OUT$ 20 OUTC ;
: IN-BASE    ( n -- )
  DUP OUT-BASE @ = IF DROP EXIT THEN  DUP OUT-BASE !
  DUP 10 = IF DROP S" HEX" OUT-LINE EXIT THEN  DUP A = IF DROP S" DECIMAL" OUT-LINE EXIT THEN
  S" HEX " OUT$ 10 U/MOD 30 + OUTC DUP 9 > 7 AND + 30 + OUTC  S"  BASE !" OUT-LINE ;
: IN-NATIVE  ( f -- )
  DUP OUT-NATIVE @ = IF DROP EXIT THEN  DUP OUT-NATIVE !
  IF S" NATIVE-ON" ELSE S" NATIVE-OFF" THEN OUT-LINE ;
: OUT-SWAP   ( new old -- )
  DUP NAME$ FIND OVER = 0= IF S" \ there is a newer " OUT$ DUP NAME$ OUT-LINE S" \ " OUT$ THEN
  SWAP OUT' OUT' S" REPLACE" OUT-LINE ;
: CIRCLE?    ( note -- f ) \ write it, if it does not need what we are in the middle of
  DUP 8 + @ 300 AND 100 = IF DROP -1 EXIT THEN
  DUP >R 'EMIT-NOTE @ CATCH DUP 1 = IF 2DROP -100 R@ 8 + +! -1 ELSE THROW 0 THEN R> DROP ;
: NEEDS      ( note entry -- ) \ what the text of the note names has to come first
  NOTE-OF DUP IF DUP 4 + @ 0< ELSE 0 THEN 0= IF 2DROP EXIT THEN                \ not typed
  DUP CIRCLE? 0= IF 2DROP EXIT THEN
  2DUP @ SWAP @ U< IF 1 THROW THEN                               \ one further up takes an older word:
  @ SWAP @ BEFORE ?DUP IF NOTE-OF ?DUP IF DUP 4 + @ 0< IF CIRCLE? IF 1 THROW THEN ELSE DROP THEN THEN THEN ;
: OWN-SWAPS  ( note after? -- ) \ a word with the name of what it replaces needs a line before and one after
  >R @ NOTES# @ FOR DUP R@ 1- NOTE-AT SWAP? IF
    R> R@ SWAP >R  OVER R@ 1- NOTE-AT 4 + @                      ( entry after? entry old )
    2DUP NAMED-AS? IF DROP OUT'  IF S" SWAP REPLACE" OUT$ THEN A OUTC
    ELSE ROT IF OUT-SWAP ELSE 2DROP THEN THEN
  THEN NEXT DROP R> DROP ;
: EMIT-NOTE  ( note -- )
  DUP 8 + @ 300 AND IF DROP EXIT THEN  100 OVER 8 + +!
  DUP 4 + @ 7FFFFFFF AND LOST @ - DUP 0< IF
    DROP S" \ too long ago, its text is gone: " OUT$ DUP @ NAME$ OUT-LINE  200 SWAP 8 + +! EXIT THEN
  LOG +  2DUP  DUP EXTENT NIP >R  NEXT-WORD 2DROP                ( note place note a )
  BEGIN DUP R@ U< WHILE
    NEXT-WORD 2DUP FIND NEEDED !  SKIPPED 0= NEEDED @ AND ?DUP IF >R OVER R> NEEDS THEN REPEAT
  R> DROP 2DROP                                                  ( note place )
  OVER 0 OWN-SWAPS  OVER 8 + @ FF AND IN-BASE
  DUP WORD-START S" : " KIND? IF OVER @ 4 + @ 8 - @ FEEDF00D = IN-NATIVE THEN
  ALL-OF OVER - OUT-LINE  DUP -1 OWN-SWAPS  200 SWAP 8 + +! ;
' EMIT-NOTE 'EMIT-NOTE !
: CHANGED-TEXT ( a -- a u ) \ made at a
  DUP DUMP> !  0 OUT-BASE !  1 OUT-NATIVE !  LOG-IS
  NOTES# @ FOR R@ 1- NOTE-AT 8 + DUP @ FFFFFCFF AND SWAP ! NEXT
  NOTES# @ FOR NOTES# @ R@ - NOTE-AT  DUP CHANGE? IF DUP EMIT-NOTE THEN
    DUP LOOSE-SWAP? IF DUP @ OVER 4 + @ OUT-SWAP THEN  DROP NEXT
  OUT-NATIVE @ 0< IF 0 IN-NATIVE THEN  A IN-BASE  DUMP> @ OVER - ;
: .CHANGES   ( -- ) CR HERE 400 + CHANGED-TEXT OVER + .TEXT ;

\ --- back into the file ---
VARIABLE OLD-WORD   VARIABLE NEW-WORD
VARIABLE OLD-FROM   VARIABLE OLD-TO   VARIABLE FILE-FROM   VARIABLE FILE-TO
VARIABLE NEW-PLACE
: NEW-FILE   ( -- a ) FILE-TO @ 1F + -10 AND ;                   \ made behind the old one
: OUT-PART   ( from to -- ) OVER - OUT$ ;
: DEFINED-BY ( place -- w u ) WORD-START NEXT-WORD ROT DROP ;
: VALUE-IN   ( w u base -- n ) BASE @ >R BASE ! NUMBER AND R> BASE ! ;
: SAME-BASE  ( from to base base' -- ) \ an error if a number would mean something else in base'
  OUT-BASE ! NEEDED ! >R BEGIN DUP R@ U< WHILE NEXT-WORD
    2DUP FIND IF 0 ELSE 2DUP NEEDED @ VALUE-IN >R 2DUP OUT-BASE @ VALUE-IN R> = 0= THEN >R  SKIPPED 0= R> AND
    IF S" THE FILE COUNTS IN ANOTHER BASE" ERROR THEN REPEAT DROP R> DROP ;
: NOTES-MOVE ( -- ) \ the places in the file behind the new text have moved
  OLD-WORD @ FILE-OF  NOTES# @ FOR
    R@ 1- NOTE-AT  DUP 8 + @ IF 4 + ELSE DROP OLD-FROM THEN      \ a place in memory is in no file
    2DUP @ 16 RSHIFT =  OVER @ 3FFFFF AND OLD-TO @ FILE-FROM @ - U< 0= AND
    IF DUMP> @ NEW-FILE -  FILE-TO @ FILE-FROM @ - -  SWAP +! ELSE DROP THEN NEXT
  DUP 16 LSHIFT NEW-PLACE @ OR                                   ( file where )
  DUP OLD-WORD @ NOTE-OF 4 + !
  NEW-WORD @ DUP NOTE-OF SWAP OLD-WORD @ NAMED-AS? IF 4 + ! ELSE 400 SWAP 8 + +! DROP THEN
  FILE#  DUMP> @ NEW-FILE - OVER C + !  NEW-FILE DUMP> @ OVER - SUM-OF SWAP 10 + ! ;
: PUT-BACK   ( "name" -- )
  FOUND-WORD  DUP NEW-WORD !  DUP TYPED-WORD? 0= IF S" NOT TYPED" ERROR THEN
  OLD-OF DUP IF DUP FILE-OF ELSE 0 THEN 0= IF S" NOT FROM A FILE" ERROR THEN  OLD-WORD !
  OLD-WORD @ TEXT-PLACE DUP 0= CHANGED? @ OR IF S" THE FILE HAS CHANGED" ERROR THEN
  DUP DEFINED-BY S" : CODE CONSTANT VARIABLE BUFFER " LISTED? 0= IF S" NOT SUCH A WORD" ERROR THEN
  ROT EXTENT OLD-TO ! OLD-FROM !  TEXT0 @ FILE-FROM !  TEXT1 @ FILE-TO !
  NEW-WORD @ TEXT-PLACE DUP 0= IF S" ITS TEXT IS GONE" ERROR THEN               ( w u place )
  DUP >R DEFINED-BY SAME$ 0= IF S" ANOTHER KIND OF WORD" ERROR THEN
  R@ EXTENT 2DUP NEW-WORD @ NOTE-OF 8 + @ FF AND  OLD-WORD @ NOTE-OF 8 + @ FF AND SAME-BASE
  NEW-FILE DUMP> !  FILE-FROM @ OLD-FROM @ OUT-PART                              ( from to | place )
  SWAP R@ OUT-PART  DUMP> @ NEW-FILE - NEW-PLACE !
  R> DUP BLANKS> 2DUP OUT-PART NIP  OLD-WORD @ NAME$ OUT$  LETTERS> SWAP OUT-PART
  OLD-TO @ FILE-TO @ OUT-PART
  NEW-FILE DUMP> @ OVER -  OLD-WORD @ FILE-OF  'FILE-SAVE @ EXECUTE
  NOTES-MOVE ;

\ --- REPLACE leaves a note, if it was typed ---
: ENTRY-OF   ( xt -- entry | 0 ) LATEST @ BEGIN DUP WHILE 2DUP 4 + @ = IF NIP EXIT THEN @ REPEAT NIP ;
: REPLACE    ( new old -- )
  2DUP REPLACE  ENTRY-OF SWAP ENTRY-OF                           ( old new )
  2DUP AND IF TYPED? TOOL? 0= AND ELSE 0 THEN IF SWAP 0 ADD-NOTE ELSE 2DROP THEN ;
: RENEW      ( "name" -- )
  FOUND-WORD DUP OLDER DUP 0= IF S" THERE IS NO OLDER ONE" ERROR THEN  SWAP 4 + @ SWAP 4 + @ REPLACE ;

\ The rest stays out of the dictionary: FIND need not pass it, and nobody gets such a name by mistake
: ONLY       ( from "names ;" -- ) \ oldest first
  BEGIN PARSE-NAME 2DUP S" ;" SAME$ 0= WHILE 2DUP FIND ?DUP 0= IF ERROR THEN NIP NIP SWAP OVER ! REPEAT
  2DROP LATEST ! ;
ONLY FILE# NOTE-READ SUM-OF 'FILE-TEXT 'FILE-NAME 'FILE-SAVE CHANGED? SOURCE-OF CHANGES DUMP> CHANGED-TEXT .CHANGES
  PUT-BACK REPLACE RENEW ;
