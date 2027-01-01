\ jsval.fth: what a script's values can do: text, names, shapes, properties, conversions, calls. See JS.md
HEX
VARIABLE THROWN  0 ,               \ the value of the exception
4A53 CONSTANT JS-THROWS            \ its number for THROW
ROOT EMPTY                         \ a list of values with nothing in it: each object has one
: JS-THROW ( v -- ) THROWN V!  JS-THROWS THROW ;
VARIABLE 'JS-ERROR                 \ ( a u which -- ) makes the error and throws it
: JS-TYPEERROR ( a u -- ) 0 'JS-ERROR @ EXECUTE ;
: JS-RANGEERROR ( a u -- ) 1 'JS-ERROR @ EXECUTE ;
: JS-SYNTAXERROR ( a u -- ) 2 'JS-ERROR @ EXECUTE ;
: JS-REFERENCEERROR ( a u -- ) 3 'JS-ERROR @ EXECUTE ;
: V=      ( v v -- f ) ROT = >R = R> AND ;
: UNDEF?  ( v -- f ) NIP %UNDEF = ;
: NULLISH? ( v -- f ) NIP DUP %UNDEF = SWAP %NULL = OR ;
: OBJECT? ( v -- f ) NIP %OBJ = ;
: O>V     ( a -- v ) %OBJ ;
: S>V     ( a -- v ) %STR ;
: 3DUP    ( a b c -- a b c a b c ) 2PICK 2PICK 2PICK ;

\ --- text ---
: W!      ( n a -- ) 2DUP C!  SWAP 8 RSHIFT SWAP 1+ C! ;
: LEN     ( s -- n ) 4 + @ ;
: CHAR@   ( s i -- c ) OVER C@ %LATIN = IF + C + C@ ELSE 2* + C + W@ THEN ;          \ of a flat one
: CHAR!   ( c s i -- ) OVER C@ %LATIN = IF + C + C! ELSE 2* + C + W! THEN ;
: NEW-TEXT ( n wide? -- s )
  OVER 10000000 > IF S" Invalid string length" JS-RANGEERROR THEN
  IF DUP 2* C + %WIDE ELSE DUP C + %LATIN THEN ALLOC TUCK 4 + ! ;
: WIDE?   ( s -- f ) @ 10000FF AND DUP %WIDE = SWAP 1000003 = OR ;     \ a rope has a bit for it
: WIDEN   ( from to n -- ) FOR OVER C@ OVER W!  2 + SWAP 1+ SWAP NEXT 2DROP ;
: LAY     ( s t at -- ) \ the flat text s into t, from there on
  OVER WIDE? IF 2* + C + OVER C + SWAP ROT DUP LEN SWAP WIDE? IF 2* BYTES ELSE WIDEN THEN
  ELSE + C + OVER C + SWAP ROT LEN BYTES THEN ;
VARIABLE FL-T   VARIABLE FL-TO   VARIABLE FL-B     \ the new text; how far it is free; where our part of the mark stack begins
: FLAT?   ( s -- f ) C@ %ROPE = 0= ;
: FLATTENED ( s -- s' ) DUP FLAT? 0= IF DUP C + @ 0= IF 8 + @ THEN THEN ;
: FLAT    ( s -- s ) \ a rope becomes one piece. On the mark stack: parts on the left, and where they end
  FLATTENED DUP FLAT? IF EXIT THEN
  DUP LEN OVER WIDE? NEW-TEXT FL-T !  DUP LEN FL-TO !  MS> @ FL-B !       ( rope )   \ above what marking in steps keeps there
  DUP BEGIN
    FLATTENED BEGIN DUP FLAT? 0= WHILE                                      ( .. rope, ends at FL-TO )
      DUP C + @ FLATTENED DUP FLAT? IF
        FL-TO @ OVER LEN - DUP FL-TO !  FL-T @ SWAP LAY  8 + @ FLATTENED
      ELSE
        MS> @ 8 + MS-END @ U> IF S" String too long" JS-RANGEERROR THEN
        OVER 8 + @ MS> @ !  FL-TO @ OVER LEN - MS> @ 4 + !  8 MS> +!  NIP THEN
    REPEAT  FL-T @  FL-TO @ 2PICK LEN -  LAY
    MS> @ FL-B @ U> WHILE -8 MS> +!  MS> @ @  MS> @ 4 + @ FL-TO !
  REPEAT  FL-T @ OVER 8 + HP!  0 SWAP C + HP!  FL-T @ ;
\ (CONCAT, MADE: what ALLOC gives may be marked already, made while marking: the head is ORed in, not stored)
: CONCAT  ( s s -- s )
  OVER LEN 0= IF NIP EXIT THEN  DUP LEN 0= IF DROP EXIT THEN
  2DUP LEN SWAP LEN + DUP 10000000 > IF S" Invalid string length" JS-RANGEERROR THEN   ( a b n )
  >R 2DUP WIDE? SWAP WIDE? OR R> SWAP                                      ( a b n wide )
  OVER 20 < IF
    NEW-TEXT >R  OVER FLAT R@ 0 LAY  FLAT SWAP LEN R@ SWAP LAY R>
  ELSE
    10 %ROPE ALLOC >R  IF R@ @ 1000000 OR R@ ! THEN  R@ 4 + !  R@ C + ! R@ 8 + ! R> THEN ;
: A>S     ( a u -- s ) DUP 0 NEW-TEXT >R  R@ C + SWAP BYTES R> ;           \ of characters of one byte
VARIABLE U-AT                       \ where in UTF-8
: U-NEXT  ( -- c ) \ a wrong byte is FFFD, or itself?
  U-AT @ COUNT SWAP U-AT !  DUP 80 < IF EXIT THEN
  DUP C2 F5 WITHIN 0= IF DROP FFFD EXIT THEN
  DUP E0 < IF 1F AND 1 ELSE DUP F0 < IF F AND 2 ELSE 7 AND 3 THEN THEN
  FOR U-AT @ C@ DUP C0 AND 80 = IF 3F AND SWAP 6 LSHIFT OR 1 U-AT +! ELSE 2DROP R> DROP FFFD EXIT THEN NEXT ;
: UTF8>S  ( a u -- s ) \ behind the text there must be some byte that is none of UTF-8's
  0 >R 0 >R  2DUP OVER + SWAP U-AT !                        ( a u end )       \ how long, and how wide
  BEGIN U-AT @ OVER U< WHILE U-NEXT DUP FFFF > IF R> 1+ >R THEN  R> 1+ R> ROT OR >R >R REPEAT
  ROT ROT R> R> FF > NEW-TEXT >R  DROP U-AT !               ( end )
  0 BEGIN OVER U-AT @ U> WHILE
    U-NEXT DUP FFFF > IF 10000 - DUP A RSHIFT D800 + 2PICK R@ SWAP CHAR! SWAP 1+ SWAP 3FF AND DC00 + THEN
    OVER R@ SWAP CHAR! 1+ REPEAT  2DROP R> ;
\ Choose once at compile time. The JS and x86 engines use the portable
\ word. Keep it on ARM too so the two can be checked against each other.
: JS-PREFER ( "fast portable" -- ) PARSE-NAME FIND ' SWAP ?DUP IF NIP 4 + @ THEN , ; IMMEDIATE
: FLAT-SAME? ( s s -- f )  \ same length
  DUP LEN FOR 2DUP R@ 1- CHAR@ SWAP R@ 1- CHAR@ = 0= IF R> DROP 2DROP 0 EXIT THEN NEXT 2DROP -1 ;
: SAME-TEXT? ( s s -- f )
  2DUP = IF 2DROP -1 EXIT THEN  2DUP LEN SWAP LEN = 0= IF 2DROP 0 EXIT THEN
  FLAT SWAP FLAT JS-PREFER JS-SAME FLAT-SAME? ;
: FLAT-HASH ( s -- n )
  DUP 8 + @ ?DUP IF NIP EXIT THEN
  DUP 811C9DC5 OVER LEN 0 BEGIN 2DUP U> WHILE >R >R OVER R> R@ SWAP >R CHAR@ XOR 1000193 * R> R> 1+ REPEAT 2DROP NIP
  DUP 0= IF 1+ THEN  DUP ROT 8 + ! ;
: HASH ( s -- n ) JS-PREFER JS-HASH FLAT-HASH ;

\ --- tables that do not keep what is in them: a block with 4: places, 8: used, then addresses; 1: was one ---
ROOT ATOMS   ROOT SHAPES
: TABLE   ( n -- a ) DUP 4 * 10 + %RAW ALLOC TUCK 4 + ! ;
VARIABLE T-HASH   \ ( thing -- n )
: PUT-IN  ( thing table -- )
  1 OVER 8 + +!  OVER T-HASH @ EXECUTE                    ( thing t h )
  BEGIN OVER 4 + @ 1- AND 2DUP 4 * + 10 + @ WHILE 1+ REPEAT  4 * + 10 + ! ;
: ROOMY   ( table-variable -- ) \ at most 2/3 used
  DUP @ DUP 8 + @ 3 * SWAP 4 + @ 2* > IF
    DUP @ 0 OVER 4 + @ FOR OVER R@ 4 * C + + @ 1 > IF 1+ THEN NEXT NIP    ( var alive )
    100 BEGIN 2DUP SWAP 3 * < WHILE 2* REPEAT NIP TABLE                    ( var new )
    OVER @ DUP 4 + @ FOR DUP R@ 4 * C + + @ DUP 1 > IF 2PICK PUT-IN ELSE DROP THEN NEXT DROP
    SWAP ! ELSE DROP THEN ;
: FORGET-IN-SLOW ( table -- ) \ what was not marked
  ?DUP IF DUP 4 + @ FOR DUP R@ 4 * C + + DUP @ DUP 1 > IF @ 100 AND ELSE DROP -1 THEN IF DROP ELSE 1 SWAP ! THEN NEXT DROP THEN ;
: FORGET-IN ( table -- ) JS-PREFER JS-FORGET-IN FORGET-IN-SLOW ;
: >LATIN  ( s -- s ) \ if it need not be wide
  DUP C@ %WIDE = IF
    DUP LEN FOR DUP R@ 1- CHAR@ FF > IF R> DROP EXIT THEN NEXT
    DUP LEN 0 NEW-TEXT  OVER LEN FOR OVER R@ 1- CHAR@ OVER R@ 1- CHAR! NEXT NIP THEN ;
VARIABLE HIDING                    \ 4000000: the atom is one no script can name, as private names #x
: ATOM    ( s -- s ) \ the one string that names a property with this text
  FLAT DUP @ 1000000 AND IF EXIT THEN  >LATIN  ['] HASH T-HASH !  ATOMS ROOMY
  DUP HASH BEGIN                                          ( s h )
    ATOMS @ 4 + @ 1- AND  DUP 4 * ATOMS @ + 10 + @ DUP WHILE                ( s h x )
    DUP 1 > IF DUP @ 4000000 AND HIDING @ = IF 2PICK OVER SAME-TEXT? IF NIP NIP DUP GREY EXIT THEN THEN THEN DROP 1+ REPEAT 2DROP
  DUP @ 1000000 OR HIDING @ OR OVER !  DUP ATOMS @ PUT-IN ;
: HIDDEN  ( s -- s ) \ a key of its own with this text: s has to be new
  4000000 HIDING ! ['] ATOM CATCH 0 HIDING ! THROW ;

\ --- names: a key is one cell, 2n+1 for the index n, or an even address: an atom, or a symbol ---
: INDEX-OF ( s -- n -1 | 0 ) \ is a flat text the usual way to write a number below 7FFFFFFF?
  DUP LEN DUP 0= SWAP A > OR IF DROP 0 EXIT THEN
  DUP 0 CHAR@ 30 = IF LEN 1 = IF 0 -1 ELSE 0 THEN EXIT THEN
  >R 0  0 BEGIN DUP R@ LEN < WHILE                        ( n i )
    R@ OVER CHAR@ 30 - DUP 9 > SWAP 0< OR IF R> 2DROP DROP 0 EXIT THEN
    OVER CCCCCCC > IF R> 2DROP DROP 0 EXIT THEN
    SWAP A * R@ 2PICK CHAR@ + 30 - SWAP 1+ REPEAT  R> 2DROP
  DUP 0< OVER 7FFFFFFF = OR IF DROP 0 ELSE -1 THEN ;
: S>KEY   ( s -- key ) FLAT DUP INDEX-OF IF NIP 2* 1+ ELSE ATOM THEN ;
: INDEX?  ( key -- f ) 1 AND ;
: KEY>I   ( key -- n ) 1 RSHIFT ;
: DIGITS>S ( v -- s ) V>DIGITS A>S ;
: KEY>S   ( key -- s ) DUP INDEX? IF KEY>I %INT DIGITS>S ELSE DUP C@ %SYMBOL = IF 4 + @ THEN THEN ;
: KEY>V   ( key -- v ) DUP INDEX? IF KEY>S S>V ELSE DUP C@ %SYMBOL = IF %SYM ELSE S>V THEN THEN ;
\ The names that the engine itself asks for:   NAME: $LENGTH length   makes a word for a variable
VARIABLE NAMES   0 NAMES !
: NAME:   ( "word" "text" -- ) CREATE HERE 0 , NAMES @ , NAMES !  PARSE-NAME DUP C, S, ALIGN ;
: SET-NAMES ( -- ) NAMES @ BEGIN ?DUP WHILE DUP 8 + COUNT A>S ATOM OVER !  4 + @ REPEAT ;
: MARK-NAMES ( -- ) NAMES @ BEGIN ?DUP WHILE DUP @ ?MARK 4 + @ REPEAT ;

\ --- shapes: which names an object has, and where ---
\ 4 prototype, 8 the shape before, C the key that is new, 10 its place, and attributes above; for the first of a line C has the
\ places in the object * 2 + 1. 14 how many places, 18 a table or 0, 1C: 1 it belongs to one object, and all is in the table,
\ 2 nothing can be added, 4 it has indexes in the table, 10 jshost.fth is asked first, 20 a Proxy.
\ 40 a cache uses this private shape. Places from F000000 on do not exist
1 CONSTANT %W   2 CONSTANT %E   4 CONSTANT %C   8 CONSTANT %GS   7 CONSTANT %WEC   5 CONSTANT %WC
: PROTO   ( sh -- a ) 4 + ;       : BEFORE  ( sh -- a ) 8 + ;      : NEWKEY  ( sh -- a ) C + ;
: PLACE   ( sh -- a ) 10 + ;      : PLACES  ( sh -- a ) 14 + ;     : KTABLE  ( sh -- a ) 18 + ;
: SFLAGS  ( sh -- a ) 1C + ;
: SCAN-SHAPE ( a -- )
  DUP PROTO @ ?MARK  DUP BEFORE @ ?MARK  DUP NEWKEY @ DUP INDEX? IF DROP ELSE ?MARK THEN  KTABLE @ ?MARK ;
' SCAN-SHAPE %SHAPE SCANS!
\ a table of properties: 4 places, 8 used, C alive; from 10 on key, place. A key of 2 was one
: SCAN-TABLE ( a -- )
  DUP 10 + SWAP 4 + @ FOR DUP @ DUP INDEX? OVER 3 < OR IF DROP ELSE ?MARK THEN 8 + NEXT DROP ;
' SCAN-TABLE %TABLE SCANS!
: KTABLE-NEW ( n -- t ) DUP 8 * 10 + %TABLE ALLOC TUCK 4 + ! ;
: KSPREAD ( key -- h ) DUP 5 RSHIFT XOR 9E3779B1 * DUP F RSHIFT XOR ;
VARIABLE KF
: KEY-PROBE ( key t -- a ) \ where it is, or the empty place behind
  SWAP DUP KF ! KSPREAD BEGIN OVER 4 + @ 1- AND                             ( t h )
    2DUP 8 * + 10 + DUP @ DUP 0= SWAP KF @ = OR IF NIP NIP EXIT THEN DROP 1+ AGAIN ;
: KFIND ( key t -- a ) JS-PREFER JS-KFIND KEY-PROBE ;
: KSET    ( place key t -- ) DUP >R  OVER SWAP KFIND                        ( place key a )
  DUP @ 0= IF 1 R@ 8 + +!  1 R@ C + +! THEN  R> DROP  TUCK !  4 + ! ;
: KGROW   ( t -- t' )
  DUP C + @ 2* 2 +  8 BEGIN 2DUP U> WHILE 2* REPEAT NIP KTABLE-NEW          ( t new )
  OVER 4 + @ FOR OVER R@ 8 * + 8 + DUP @ DUP 0<> SWAP 2 <> AND IF DUP 4 + @ SWAP @ 2PICK KSET ELSE DROP THEN NEXT NIP ;
: KPUT    ( place key t -- t' ) DUP 8 + @ 4 * OVER 4 + @ 3 * U< 0= IF KGROW THEN DUP >R KSET R> ;
: KDEL    ( key t -- ) TUCK KFIND  DUP @ DUP 2 > OVER 1 AND 0= AND IF GREY ELSE DROP THEN  2 SWAP !  -1 SWAP C + +! ;
: BUILD-TABLE ( sh -- )
  8 BEGIN OVER PLACES @ 2* OVER U> WHILE 2* REPEAT KTABLE-NEW  OVER                        ( sh t s )
  BEGIN DUP BEFORE @ WHILE 2DUP DUP PLACE @ SWAP NEWKEY @ ROT KSET  BEFORE @ REPEAT DROP  SWAP KTABLE ! ;
: FIND-IN ( key sh -- place -1 | 0 ) \ with its attributes above
  DUP KTABLE @ 0= IF DUP PLACES @ C > IF DUP BUILD-TABLE THEN THEN
  DUP KTABLE @ ?DUP IF NIP KFIND DUP @ IF 4 + @ -1 ELSE DROP 0 THEN EXIT THEN
  DUP SFLAGS @ 1 AND IF 2DROP 0 EXIT THEN
  BEGIN DUP BEFORE @ WHILE 2DUP NEWKEY @ = IF NIP PLACE @ -1 EXIT THEN BEFORE @ REPEAT 2DROP 0 ;

: SH-MIX  ( before key attr -- h ) ROT 4 RSHIFT XOR 1F * XOR DUP 9 RSHIFT XOR 9E3779B1 * DUP F RSHIFT XOR ;
: SH-HASH ( sh -- h ) DUP BEFORE @ ?DUP 0= IF DUP PROTO @ THEN  OVER NEWKEY @ ROT PLACE @ 18 RSHIFT SH-MIX ;
VARIABLE S-P   VARIABLE S-B   VARIABLE S-K   VARIABLE S-A
: SHAPE-WITH-SLOW ( proto before key attr shapes -- sh -1 | 0 )
  DROP S-A ! S-K ! S-B ! S-P !  S-B @ ?DUP 0= IF S-P @ THEN S-K @ S-A @ SH-MIX
  BEGIN SHAPES @ 4 + @ 1- AND  DUP 4 * SHAPES @ + 10 + @ DUP WHILE          ( h x )
    DUP 1 > IF DUP NEWKEY @ S-K @ =  OVER BEFORE @ S-B @ = AND  OVER PROTO @ S-P @ = AND  OVER PLACE @ 18 RSHIFT S-A @ = AND
      IF NIP -1 EXIT THEN THEN DROP 1+ REPEAT NIP ;
: SHAPE-WITH ( proto before key attr -- sh -1 | 0 )
  2OVER 2OVER SHAPES @ JS-PREFER JS-SHAPE-WITH SHAPE-WITH-SLOW
  IF >R 2DROP 2DROP R> DUP GREY -1 EXIT THEN
  S-A ! S-K ! S-B ! S-P ! 0 ;   \ GREY: SHAPES does not keep it
: NEW-SHAPE ( -- sh ) \ from S-P S-B S-K S-A
  20 %SHAPE ALLOC  S-P @ OVER PROTO !  S-B @ OVER BEFORE !  S-K @ OVER NEWKEY !  S-A @ 18 LSHIFT OVER PLACE ! ;
: KNOW    ( sh -- ) ['] SH-HASH T-HASH !  SHAPES ROOMY  SHAPES @ PUT-IN ;
: FLAG!   ( n a -- ) DUP @ ROT OR SWAP ! ;
: ADD-NAME ( sh key attr -- sh' )
  >R >R DUP PROTO @ OVER R> R> SHAPE-WITH IF NIP EXIT THEN
  NEW-SHAPE                                               ( sh new )
  OVER PLACES @ 2DUP SWAP PLACE +!  1+ OVER PLACES !
  OVER SFLAGS @ 30 AND OVER SFLAGS !
  OVER KTABLE @ ?DUP IF >R 0 ROT KTABLE HP!  DUP PLACE @ OVER NEWKEY @ R> KPUT OVER KTABLE ! ELSE NIP THEN
  DUP KNOW ;

\ --- objects ---
: SHAPE   ( o -- sh ) 4 + @ ;
: ELEMS   ( o -- e ) C + @ ;
: CAP     ( o -- n ) @ 10 RSHIFT FF AND ;
VARIABLE TYPED-LEN-VER   1 TYPED-LEN-VER !
: BUMP    ( -- ) 1 JCTX 8 + +! ;           \ what places in the code know about prototypes is not true any more
: TOUCH   ( o -- ) @ DUP 1000000 AND IF BUMP THEN 8000000 AND IF 1 TYPED-LEN-VER +! THEN ;
: DICT?   ( o -- f ) SHAPE SFLAGS @ 1 AND ;
: UNCACHED? ( ic o -- f )
  DUP SHAPE SFLAGS @ 31 AND DUP 1 <> IF NIP NIP EXIT THEN DROP
  \ A plain object's own table gives it a unique shape. Never cache
  \ indexed storage or objects used as prototypes through this path.
  DUP C@ %PLAIN <> SWAP @ 1000000 AND OR SWAP @ INDEX? OR ;
: CACHED-SHAPE ( o -- sh )
  SHAPE DUP SFLAGS @ 1 AND IF 40 OVER SFLAGS FLAG! THEN ;
: PROXY?  ( o -- f ) SHAPE SFLAGS @ 20 AND ;
VARIABLE PX                        \ the Proxy at which a LOOKUP ended, or 0: jsproxy.fth has to be asked
ROOT OBJECT-PROTO   ROOT ARRAY-PROTO   ROOT FUNCTION-PROTO   ROOT STRING-PROTO   ROOT NUMBER-PROTO   ROOT BOOLEAN-PROTO
ROOT SYMBOL-PROTO   ROOT GLOBAL   ROOT LEXICALS   ROOT ARRAY-SHAPE   ROOT FUNC-SHAPE   ROOT CHARS
ROOT REGEXP-PROTO
\ Prototype reads cache a slot and read its current value. The RegExp
\ shortcuts also depend on the values of exec and the flag getters.
: VALUE-CHANGED ( o -- ) REGEXP-PROTO @ = IF BUMP THEN ;
VARIABLE NEWT  0 ,                 \ new.target for the constructor that is called next
NAME: $LENGTH length   NAME: $NAME name   NAME: $PROTOTYPE prototype   NAME: $CONSTRUCTOR constructor
NAME: $VALUEOF valueOf   NAME: $TOSTRING toString   NAME: $MESSAGE message   ROOT $EMPTY   NAME: $STACK stack
NAME: $BIGINT bigint   NAME: $NUMBER number   NAME: $STRING string   NAME: $BOOLEAN boolean   NAME: $UNDEFINED undefined   NAME: $OBJECT object
NAME: $FUNCTION function   NAME: $SYMBOL symbol   NAME: $NULL null   NAME: $TRUE true   NAME: $FALSE false   NAME: $DEFAULT default
NAME: $GET get   NAME: $SET set   NAME: $VALUE value   NAME: $WRITABLE writable   NAME: $ENUMERABLE enumerable
NAME: $CONFIGURABLE configurable   NAME: $NEXT next   NAME: $DONE done   NAME: $RETURN return   NAME: $INDEX index
ROOT $TOPRIMITIVE   ROOT $ITERATOR   ROOT $HASINSTANCE   ROOT $TAG   ROOT $ASYNCITERATOR   \ symbols

: MADE    ( sh n kind -- o ) \ an object with n places
  OVER 10 LSHIFT OR >R 8 * 10 + R@ FF AND ALLOC  R> OVER FLAG!  TUCK 4 + !  EMPTY @ OVER C + ! ;
: PLACE>A ( place o -- a ) \ its lower 24 bits count
  SWAP FFFFFF AND  2DUP SWAP CAP < IF 8 * + 10 + ELSE OVER CAP - 8 * SWAP 8 + @ + 8 + THEN ;
: NEW-VALUES ( n -- e ) DUP 8 * 8 + %VALUES ALLOC TUCK 4 + ! ;
: ROOM-FOR ( place o -- ) \ in the block behind the object
  TUCK CAP - DUP 0< IF 2DROP EXIT THEN                    ( o i )
  OVER 8 + @ ?DUP IF 4 + @ OVER > IF 2DROP EXIT THEN THEN
  2* 4 MAX NEW-VALUES                                     ( o new )
  OVER 8 + @ ?DUP IF DUP 8 + 2PICK 8 + ROT 4 + @ VCOPY THEN  SWAP 8 + HP! ;
: CHANGE-TABLE ( o -- )
  \ Retire the identity before mutating a cached dictionary. Its key
  \ table still belongs exclusively to this object. A plain value
  \ overwrite keeps the same slot and needs no change here.
  DUP SHAPE DUP SFLAGS @ 40 AND 0= IF 2DROP EXIT THEN
  20 %SHAPE ALLOC >R 4 + R@ 4 + 1C BYTES
  -40 R@ SFLAGS +!  R> SWAP 4 + HP! ;
: OF-ITS-OWN ( o -- ) \ its shape becomes a table that no other object has
  DUP DICT? IF CHANGE-TABLE EXIT THEN  DUP SHAPE          ( o sh )
  DUP KTABLE @ 0= IF DUP BUILD-TABLE THEN
  DUP PROTO @ S-P !  0 S-B !  0 S-A !
  DUP BEGIN DUP BEFORE @ ?DUP WHILE NIP REPEAT NEWKEY @ S-K !
  NEW-SHAPE                                               ( o sh new )
  OVER KTABLE @ KGROW OVER KTABLE !  OVER PLACES @ OVER PLACES !
  SWAP SFLAGS @ 1 OR OVER SFLAGS !  SWAP 4 + HP! ;
: NAMELESS ( o -- n ) SHAPE NEWKEY @ 9 RSHIFT ;           \ of one with its own table: how many places have no name
: MAKE-PROTO ( o -- ) \ others will look into it: changes have to be known. It gets a shape of its own, that no place knows
  DUP @ 1000000 AND IF DROP ELSE 1000000 OVER FLAG! OF-ITS-OWN THEN ;
: ROOT-SHAPE ( proto|0 places used -- sh ) \ places in the object, and how many of them have no name
  8 LSHIFT OR 2* 1+  OVER IF OVER MAKE-PROTO THEN
  0 SWAP 0 SHAPE-WITH 0= IF NEW-SHAPE  S-K @ 9 RSHIFT OVER PLACES !  DUP KNOW THEN ;
: OBJECT-WITH ( proto|0 n -- o ) TUCK 0 ROOT-SHAPE SWAP %PLAIN MADE ;
: NEW-OBJECT ( -- o ) OBJECT-PROTO @ 4 OBJECT-WITH ;
VARIABLE TI-O   VARIABLE TI-L   VARIABLE TI-TO
: TIGHTEN ( o -- ) \ places of deleted properties are used again. For one with its own table
  DUP TI-O !  SHAPE DUP PLACES @ DUP 4 * 10 + %RAW ALLOC TI-L !            ( sh n )     \ which entry has the place
  OVER KTABLE @ DUP 4 + @ FOR DUP R@ 8 * + 8 + DUP @ DUP 0<> SWAP 2 <> AND
    IF DUP 4 + @ FFFFFF AND 4 * TI-L @ + 10 + ! ELSE DROP THEN NEXT DROP
  TI-O @ NAMELESS DUP TI-TO !  BEGIN 2DUP U> WHILE                          ( sh n from )
    DUP 4 * TI-L @ + 10 + @ ?DUP IF
      OVER TI-O @ PLACE>A V@ TI-TO @ TI-O @ PLACE>A V!  4 + DUP @ F000000 AND TI-TO @ OR SWAP !  1 TI-TO +! THEN
    1+ REPEAT 2DROP  TI-TO @ SWAP PLACES ! ;
VARIABLE AP-A
: ADD-PROP ( o key attr -- a ) \ a name that it does not have yet: the place for its value
  AP-A !  OVER TOUCH
  OVER DICT? 0= IF DUP INDEX? 2PICK SHAPE PLACES @ 80 > OR IF OVER OF-ITS-OWN THEN THEN
  OVER DICT? IF
    OVER CHANGE-TABLE
    OVER SHAPE >R  R@ PLACES @ R@ KTABLE @ C + @ 2* 10 + > IF OVER TIGHTEN THEN
    DUP INDEX? IF 4 R@ SFLAGS FLAG! THEN
    R@ PLACES @ SWAP OVER AP-A @ 18 LSHIFT OR SWAP R@ KTABLE @ KPUT R@ KTABLE HP!  1 R> PLACES +!
  ELSE OVER SHAPE SWAP AP-A @ ADD-NAME DUP PLACES @ 1- >R OVER 4 + HP! R> THEN                ( o place )
  2DUP SWAP ROOM-FOR SWAP PLACE>A ;
: SET-ATTR ( attr key o -- ) DUP TOUCH DUP OF-ITS-OWN SHAPE KTABLE @ KFIND 4 + DUP @ FFFFFF AND ROT 18 LSHIFT OR SWAP ! ;

\ --- functions. The code of one is described by an info: all functions made from this place share it ---
\ 0 parameters, 4 locals, 8 most values in between, C flags, 10 start 14 end in the source, 18 its word, 1C the variables outside,
\ 20 name, 24 length, 28 places for a new object, 2C script, 30 first function in it, 34 next one beside it, 38 variables from outside
40 CONSTANT INFO#
1 CONSTANT %ARROW   2 CONSTANT %STRICT   4 CONSTANT %GEN   8 CONSTANT %ASYNC   10 CONSTANT %CLASS   20 CONSTANT %DERIVED
40 CONSTANT %METHOD   80 CONSTANT %NATIVE   100 CONSTANT %NEWT   200 CONSTANT %MAKER          \ a built-in for new
1000 CONSTANT %EMPTY-BODY           \ ordinary call has no parameters and returns undefined
VARIABLE INFO0   VARIABLE INFO>   VARIABLE INFO-END
VARIABLE 'FIRST                    \ the word of a function that was not called yet: it compiles
: NEW-INFO ( -- info )
  INFO> @ DUP INFO# + INFO-END @ U> IF S" too many functions" JS-RANGEERROR THEN  INFO# INFO> +!  DUP INFO# JS-PREFER JS-ZERO ERASE  'FIRST @ OVER 18 + ! ;
: INFO    ( f -- info ) 14 + @ ;
: IFLAGS  ( info -- n ) C + @ ;
: FUNC?   ( v -- f ) %OBJ = IF C@ %FUNC = ELSE DROP 0 THEN ;
: MAKER?  ( info -- f ) IFLAGS DUP %CLASS %MAKER OR AND SWAP %ARROW %GEN OR %ASYNC OR %METHOD OR %NATIVE OR AND 0= OR ;
ROOT GEN-SHAPE   ROOT ASYNC-SHAPE   ROOT AGEN-SHAPE        \ of functions with a * or async: other prototypes
ROOT GEN-PROTO   ROOT AGEN-PROTO                           \ and of the objects they make
: SHAPE-FOR ( flags -- sh )
  DUP %GEN %ASYNC OR AND 0= IF DROP FUNC-SHAPE @ EXIT THEN
  DUP %GEN AND IF %ASYNC AND IF AGEN-SHAPE ELSE GEN-SHAPE THEN ELSE DROP ASYNC-SHAPE THEN @ ;
: NEW-FUNC ( info env -- f )
  OVER IFLAGS SHAPE-FOR 4 %FUNC MADE >R  R@ 18 + !  %MINE R@ 1C + !
  DUP R@ 14 + !  18 + @ R@ 10 + !  0 %UNDEF R@ 20 + V!  0 %UNDEF R@ 28 + V!  R> ;
: PUT     ( v o key attr -- ) ADD-PROP V! ;               \ a new one
: COMPLETE ( f -- ) \ length, name and prototype come when somebody asks for them
  2000000 OVER FLAG!  DUP INFO                            ( f info )
  2DUP 24 + @ %INT ROT $LENGTH @ %C PUT
  2DUP 20 + @ ?DUP 0= IF $EMPTY @ THEN S>V ROT $NAME @ %C PUT
  DUP IFLAGS DUP %GEN AND IF NIP %ASYNC AND IF AGEN-PROTO ELSE GEN-PROTO THEN @ 4 OBJECT-WITH O>V ROT $PROTOTYPE @ %W PUT EXIT THEN DROP
  DUP IFLAGS %NATIVE %CLASS OR AND SWAP MAKER? 0= OR IF DROP EXIT THEN
  NEW-OBJECT >R  DUP O>V R@ $CONSTRUCTOR @ %WC PUT  R> O>V ROT $PROTOTYPE @ %W PUT ;
: COMPLETE? ( key o -- f ) \ were they missing? They are here now
  DUP @ 20000FF AND %FUNC = 0= IF 2DROP 0 EXIT THEN
  SWAP DUP $LENGTH @ = OVER $NAME @ = OR SWAP $PROTOTYPE @ = OR IF COMPLETE -1 ELSE DROP 0 THEN ;

\ --- typed arrays: 10 length, 14 where, 18 kind, 1C the buffer, 20 offset in it ---
1E CONSTANT %TYPED   14 CONSTANT %BOXED                    \ %BOXED: 10 a primitive value, for new Number(1)
15 CONSTANT %PATTERN   16 CONSTANT %BUFFER   17 CONSTANT %VIEW   18 CONSTANT %TABLED   19 CONSTANT %PROMISE   1A CONSTANT %GENERATOR   1B CONSTANT %DATE   \ and these are in the library
CREATE TSHIFTS 0 C, 0 C, 0 C, 1 C, 1 C, 2 C, 2 C, 2 C, 3 C, ALIGN
: TYPED-AT ( i o -- a ) DUP 18 + @ TSHIFTS + C@ ROT SWAP LSHIFT SWAP 14 + @ + ;
: SX      ( n bits -- n ) TUCK LSHIFT SWAP SHR ;
: GET-BITS   ( a kind -- v )
  DUP 0= IF DROP C@ 18 SX %INT EXIT THEN  DUP 3 < IF DROP C@ %INT EXIT THEN
  DUP 3 = IF DROP W@ 10 SX %INT EXIT THEN  DUP 4 = IF DROP W@ %INT EXIT THEN  DUP 5 = IF DROP @ %INT EXIT THEN
  DUP 6 = IF DROP @ DUP 0< IF U>F ELSE %INT THEN EXIT THEN
  \ Sanitize raw NaN payloads before returning a JS value and keep the sign of zero.
  7 = IF @ 32>F ELSE V@ 2DUP NAN? IF 2DROP NAN THEN THEN  F>V ;
: TYPED@  ( i o -- v ) DUP >R TYPED-AT R> 18 + @ GET-BITS ;  \ i is below its length
: CLAMP8  ( d -- n ) \ 0 to 255, halves to the even one
  2DUP 0 0 2SWAP F< 0= IF 2DROP 0 EXIT THEN  2DUP 0 406FE000 F< 0= IF 2DROP FF EXIT THEN
  2DUP 0 3FE00000 F+ FLOOR  2DUP F>N >R  2SWAP F- 0 3FE00000 F= R@ AND 1 AND R> SWAP - ;
: V>BITS  ( v -- n ) DUP %INT = IF DROP ELSE F>BITS THEN ;                 \ of a number
: PUT-BITS   ( v a kind -- ) \ a number
  DUP 8 = IF DROP >R V>F R> V! EXIT THEN  DUP 7 = IF DROP >R V>F F>32 R> ! EXIT THEN
  DUP 2 = IF DROP >R V>F CLAMP8 R> C! EXIT THEN
  >R >R V>BITS R> R> DUP 4 > IF DROP ! ELSE 2 > IF W! ELSE C! THEN THEN ;
: TYPED!  ( v i o -- ) DUP 18 + @ >R TYPED-AT R> PUT-BITS ;  \ i is below its length

\ --- one's own properties ---
VARIABLE TMPV   0 ,                \ where a value lies that is made on demand
: CHAR>S  ( c -- s ) \ those below 100 are made once
  DUP 100 < IF
    CHARS @ 0= IF 100 NEW-VALUES CHARS ! THEN  DUP 8 * CHARS @ + 8 +        ( c a )
    DUP @ ?DUP IF NIP NIP ELSE >R  1 0 NEW-TEXT TUCK C + C!  DUP S>V R> V! THEN
  ELSE 1 1 NEW-TEXT TUCK C + W! THEN ;
: CHAR-OF ( i s -- v -1 | 0 ) FLAT 2DUP LEN U< IF SWAP CHAR@ CHAR>S S>V -1 ELSE 2DROP 0 THEN ;
: OWN-INDEX ( i o -- a attr -1 | 0 )
  2DUP ELEMS 4 + @ U< IF
    2DUP ELEMS SWAP 8 * + 8 + DUP 4 + @ %HOLE = IF DROP ELSE               ( i o a )
      SWAP DUP ELEMS @ 0< IF DROP %E ELSE SHAPE SFLAGS @ 8 AND IF %W %E OR ELSE %WEC THEN THEN  ROT DROP -1 EXIT THEN
  THEN
  DUP C@ DUP %TYPED = IF DROP 2DUP 10 + @ U< IF TYPED@ TMPV V! TMPV %WEC -1 ELSE 2DROP 0 THEN EXIT THEN
  %BOXED = IF DUP 14 + @ %STR = IF 2DUP 10 + @ CHAR-OF IF TMPV V! 2DROP TMPV %E -1 EXIT THEN THEN THEN
  DUP SHAPE DUP SFLAGS @ 4 AND 0= IF 2DROP DROP 0 EXIT THEN                 ( i o sh )
  ROT 2* 1+ SWAP FIND-IN IF DUP ROT PLACE>A SWAP 18 RSHIFT -1 ELSE DROP 0 THEN ;
VARIABLE 'HOST-GET                 \ ( key o -- v -1 | 0 )
VARIABLE 'HOST-SET                 \ ( key o -- f ) value: on the JS stack
: ASKS?   ( o -- f ) SHAPE SFLAGS @ 10 AND ;               \ jshost.fth is asked first
: OWN-RETRY ( key o -- key o 1 ) 1 ;
: OWN-SLOW ( key o -- a attr -1 | 0 )
  DUP ASKS? IF 2DUP 'HOST-GET @ EXECUTE IF TMPV V! 2DROP TMPV %WEC -1 EXIT THEN THEN
  OVER INDEX? IF SWAP KEY>I SWAP OWN-INDEX EXIT THEN
  2DUP SHAPE FIND-IN IF ROT DROP DUP ROT PLACE>A SWAP 18 RSHIFT -1 EXIT THEN
  DUP C@ %BOXED = IF OVER $LENGTH @ = OVER 14 + @ %STR = AND IF NIP 10 + @ LEN %INT TMPV V! TMPV 0 -1 EXIT THEN THEN
  2DUP COMPLETE? IF RECURSE ELSE 2DROP 0 THEN ;
: OWN     ( key o -- a attr -1 | 0 )
  JS-PREFER JS-OWN-FAST OWN-RETRY
  DUP 0< IF EXIT THEN
  0= IF 0 EXIT THEN
  OWN-SLOW ;
VARIABLE HOLDER                    \ who had it
: PRIVATE? ( key -- f ) DUP 1 AND IF DROP 0 EXIT THEN  DUP C@ %SYMBOL = IF DROP 0 ELSE @ 4000000 AND 0<> THEN ;
: NOT-DECLARED ( -- ) S" Cannot read private member from an object whose class did not declare it" JS-TYPEERROR ;
: LOOKUP-RETRY ( key o -- key o 1 ) 1 ;
: LOOKUP  ( key o|0 -- a attr -1 | 0 ) \ it, or its prototype ..
  0 PX !
  JS-PREFER JS-LOOKUP-FAST LOOKUP-RETRY
  DUP 0< IF DROP HOLDER ! -1 EXIT THEN
  0= IF 0 EXIT THEN
  BEGIN DUP WHILE  DUP PROXY? IF OVER PRIVATE? IF NOT-DECLARED THEN PX ! DROP 0 EXIT THEN
    2DUP OWN IF >R >R HOLDER ! DROP R> R> -1 EXIT THEN  SHAPE PROTO @ REPEAT NIP ;

\ --- elements ---
: HOLES   ( a n -- ) 2DUP GREY-VALUES >R >R 0 %HOLE R> R> VFILL ;
: MORE-ELEMS ( n o -- ) \ room for n
  2DUP ELEMS 4 + @ > 0= IF 2DROP EXIT THEN
  >R R@ ELEMS 4 + @ DUP 1 RSHIFT + 4 + MAX NEW-VALUES     ( new )
  R@ ELEMS DUP 8 + 2PICK 8 + ROT 4 + @ VCOPY              ( new )
  R@ ELEMS 4 + @ 2DUP 8 * + 8 + 2PICK 4 + @ ROT - HOLES  R> C + HP! ;
: ARRAY?  ( o -- f ) C@ %ARRAY = ;
: LENGTH  ( o -- n ) 10 + @ ;                              \ of an array: below 2^31 here
: THROW-S ( s which -- ) \ an error with this text
  >R FLAT 0 OUT# !  0 BEGIN 2DUP SWAP LEN 400 MIN < WHILE 2DUP CHAR@ DUP 7E > IF DROP 3F THEN +OUT 1+ REPEAT 2DROP
  OUT OUT# @ R> 'JS-ERROR @ EXECUTE ;
: THROW-TYPEERROR ( s -- ) 0 THROW-S ;
: FIXED?  ( o -- f ) SHAPE SFLAGS @ 2 AND ;                \ nothing can be added
: FAR?    ( i o -- f ) \ so far behind the others that a table is better?
  ELEMS 4 + @ 8 * 400 + > ;
: NEW-INDEX ( v i o -- ) \ an element that it does not have yet
  2DUP FAR? OVER SHAPE SFLAGS @ 4 AND OR IF
    2DUP DUP ARRAY? IF 2DUP LENGTH < 0= IF 10 + SWAP 1+ SWAP ! ELSE 2DROP THEN ELSE 2DROP THEN
    SWAP 2* 1+ %WEC PUT EXIT THEN
  2DUP SWAP 1+ SWAP MORE-ELEMS  DUP TOUCH
  2DUP DUP ARRAY? IF 2DUP LENGTH < 0= IF 10 + SWAP 1+ SWAP ! ELSE 2DROP THEN ELSE 2DROP THEN
  ELEMS SWAP 8 * + 8 + V! ;
: NEW-ARRAY ( n -- o ) \ n holes. The caller fills them, or NEW-INDEX
  ARRAY-SHAPE @ 1 %ARRAY MADE >R  DUP %INT R@ 10 + V!
  DUP 1- 20000 U< IF DUP NEW-VALUES 2DUP 8 + SWAP HOLES NIP R@ C + ! ELSE DROP THEN  R> ;
: APPEND  ( v o -- ) DUP LENGTH SWAP NEW-INDEX ;

\ --- reading and writing by a key. The object is on the JS stack, as a getter may run ---
: CALL    ( n -- ) JCALL ;                                 \ function this arguments -> result
: PICKV   ( n -- ) 1+ 8 * JSP@ SWAP - V@ >JS ;             \ push the n-th from above
: CALLABLE? ( v -- f ) FUNC? ;
: CALL-GETTER ( pair -- ) \ receiver -> value
  8 + V@ 2DUP UNDEF? IF TOP V! ELSE >JS JSWAP 0 CALL THEN ;
: KEY>JS  ( key -- ) KEY>V >JS ;
ROOT PROXY-OPS                     \ an array of functions, in jsproxy.fth
: PROXY-FN ( i -- ) \ -> function undefined
  8 * PROXY-OPS @ ELEMS + 8 + V@ >JS UNDEF >JS ;
: PROXY-GET ( key p -- ) 0 PROXY-FN O>V >JS KEY>JS 4 PICKV 3 CALL JNIP ;    \ receiver -> value
: GET-FROM ( key o|0 -- ) \ receiver -> value; the search begins at o
  OVER >R LOOKUP IF R> DROP %GS AND IF @ CALL-GETTER ELSE V@ TOP V! THEN ELSE R> PX @ ?DUP IF PROXY-GET ELSE DROP UNDEF TOP V! THEN THEN ;
: PRIM-PROTO ( hi -- o|0 )
  DUP %STR = IF DROP STRING-PROTO @ EXIT THEN  DUP NUMBER? IF DROP NUMBER-PROTO @ EXIT THEN
  DUP %BOOL = IF DROP BOOLEAN-PROTO @ EXIT THEN  %SYM = IF SYMBOL-PROTO @ ELSE 0 THEN ;
: S+      ( s a u -- s ) A>S CONCAT ;
: NO-PROPERTIES ( key v set? -- ) \ of undefined or null
  >R R@ IF S" Cannot set properties of " ELSE S" Cannot read properties of " THEN A>S
  SWAP %UNDEF = IF S" undefined" ELSE S" null" THEN S+  R> IF S"  (setting '" ELSE S"  (reading '" THEN S+
  NIP SWAP KEY>S CONCAT S" ')" S+ THROW-TYPEERROR ;
: GETV    ( key -- ) \ object -> value
  TOP V@ DUP %OBJ = IF DROP GET-FROM EXIT THEN
  DUP %STR = IF DROP                                      ( key s )
    OVER $LENGTH @ = IF LEN %INT TOP V! DROP EXIT THEN
    OVER INDEX? IF OVER KEY>I SWAP CHAR-OF IF TOP V! DROP EXIT THEN ELSE DROP THEN  STRING-PROTO @ GET-FROM EXIT THEN
  DUP PRIM-PROTO ?DUP IF NIP NIP GET-FROM ELSE 0 NO-PROPERTIES THEN ;
: STRICT? ( -- f ) FP@ V@ 2DUP FUNC? IF DROP INFO IFLAGS %STRICT %NATIVE OR AND ELSE 2DROP 0 THEN ;
: CANNOT  ( key a u -- ) \ an error in strict functions
  STRICT? IF A>S SWAP KEY>S CONCAT S" '" S+ THROW-TYPEERROR ELSE 2DROP DROP THEN ;
: READ-ONLY ( key -- ) S" Cannot assign to read only property '" CANNOT ;

\ --- conversions ---
: SET-JIN  ARCH @ 2 = IF S" : JIN ;   : JOUT ;" EVALUATE THEN ;   SET-JIN    \ jsjs.fth measures its own stack with these, js64.fth needs none
1F CONSTANT %BIGINT                \ a BigInt: 10 its value as text, hex, - in front if it is below 0. jsbig.fth does all
\ A BigInt has heap storage but is a primitive, including when a conversion
\ hook returns one. An ordinary wrapper object still needs conversion.
: PRIMITIVE? ( v -- f ) %OBJ = IF C@ %BIGINT = ELSE DROP -1 THEN ;
: (TOPRIM) ( hint -- )
  JDUP $TOPRIMITIVE @ GETV TOP V@ NULLISH? IF JDROP ELSE
    TOP V@ CALLABLE? 0= IF S" Symbol.toPrimitive is not a function" JS-TYPEERROR THEN
    JOVER DUP 0= IF $DEFAULT @ ELSE DUP 1 = IF $NUMBER @ ELSE $STRING @ THEN THEN S>V >JS DROP  1 CALL
    TOP V@ PRIMITIVE? IF JNIP EXIT THEN  S" Cannot convert object to primitive value" JS-TYPEERROR THEN
  2 FOR
    JDUP DUP 2 = R@ 1 = = IF $VALUEOF @ ELSE $TOSTRING @ THEN GETV
    TOP V@ CALLABLE? IF JOVER 0 CALL TOP V@ PRIMITIVE? IF JNIP R> 2DROP EXIT THEN THEN  JDROP
  NEXT DROP S" Cannot convert object to primitive value" JS-TYPEERROR ;
ROOT BIG-OP   ROOT BIG-PROTO       \ jsbig.fth's (code, a, b) and BigInt.prototype
: BIG?    ( v -- f ) %OBJ = IF C@ %BIGINT = ELSE DROP 0 THEN ;
: BIG-CALL ( v v code -- ) BIG-OP @ O>V >JS JUNDEF %INT >JS 2SWAP >JS >JS 3 CALL ;   \ -> code(v, v)
: BIG>S   ( v -- s ) UNDEF 0 BIG-CALL JS> DROP ;
: TOPRIM  ( hint -- ) \ object -> what it is as text (2), number (1) or either (0)
  TOP V@ PRIMITIVE? IF DROP ELSE JIN JIN (TOPRIM) JOUT JOUT THEN ;
: PRIM>S  ( v -- s )
  DUP %STR = IF DROP EXIT THEN  2DUP %INT = SWAP A U< AND IF DROP 30 + CHAR>S EXIT THEN
  DUP NUMBER? IF DIGITS>S EXIT THEN  DUP %BOOL = IF DROP IF $TRUE @ ELSE $FALSE @ THEN EXIT THEN
  DUP %UNDEF = IF 2DROP $UNDEFINED @ EXIT THEN  DUP %NULL = IF 2DROP $NULL @ EXIT THEN
  2DUP BIG? IF BIG>S EXIT THEN  %SYM = IF S" Cannot convert a Symbol value to a string" JS-TYPEERROR THEN  DROP S" engine" A>S ;
: TOSTR   ( -- ) \ value -> string
  TOP 4 + @ %STR = IF EXIT THEN  2 TOPRIM TOP V@ PRIM>S S>V TOP V! ;
: SPACE?  ( c -- f )
  DUP 21 < IF DUP 20 = SWAP 9 E WITHIN OR EXIT THEN  DUP A0 < IF DROP 0 EXIT THEN
  DUP A0 = OVER FEFF = OR OVER 2028 2030 WITHIN 2PICK 202A 202F WITHIN 0= AND OR OVER 2000 200B WITHIN OR
  OVER 1680 = OR OVER 205F = OR SWAP 3000 = OR ;
: NARROW  ( s -- a u ) \ as bytes: what does not fit is a space or FF
  FLAT DUP C@ %WIDE = IF DUP LEN DUP 10 + %RAW ALLOC 10 +                   ( s n a )
    OVER FOR 2PICK R@ 1- CHAR@ DUP SPACE? IF DROP 20 ELSE DUP FE > IF DROP FF THEN THEN OVER R@ 1- + C! NEXT ROT DROP SWAP
  ELSE DUP C + SWAP LEN THEN ;
: TRIM    ( a u -- a u ) BEGIN DUP IF OVER C@ SPACE? ELSE 0 THEN WHILE STEP REPEAT
  BEGIN DUP IF 2DUP + 1- C@ SPACE? ELSE 0 THEN WHILE 1- REPEAT ;
: AS-DIGIT ( c -- n ) \ 99 if it is none
  DUP 30 - DUP A U< IF NIP EXIT THEN DROP  20 OR 61 - DUP 1A U< IF A + ELSE DROP 99 THEN ;
VARIABLE RX   VARIABLE RD
: RADIX>D ( a u radix -- d f ) \ all digits? Exact up to 2^53
  RX !  0 0 2SWAP  BEGIN DUP WHILE                        ( d a u )
    OVER C@ AS-DIGIT DUP RD ! RX @ < 0= IF 2DROP 0 EXIT THEN
    STEP 2SWAP RX @ N>F F* RD @ N>F F+ 2SWAP REPEAT 2DROP -1 ;
: BYTES=  ( a u a u -- f )
  ROT OVER = 0= IF 2DROP DROP 0 EXIT THEN
  FOR 2DUP C@ SWAP C@ = 0= IF 2DROP R> DROP 0 EXIT THEN 1+ SWAP 1+ NEXT 2DROP -1 ;
: TEXT>D  ( s -- d ) \ as Number(text)
  NARROW TRIM  DUP 0= IF 2DROP 0 0 EXIT THEN
  DUP 2 > IF OVER C@ 30 = IF OVER 1+ C@ 20 OR  DUP 78 = IF DROP 10 ELSE DUP 6F = IF DROP 8 ELSE 62 = 2 AND THEN THEN
    ?DUP IF >R STEP STEP R> RADIX>D 0= IF 2DROP NAN THEN EXIT THEN THEN THEN
  OVER C@ DUP 2D = SWAP 2B = OVER OR IF >R STEP R> THEN >R
  2DUP S" Infinity" BYTES= IF 2DROP INFINITY ELSE
    OVER + DUP >R PARSE-DECIMAL  T> @ R> = AND 0= IF 2DROP NAN THEN THEN
  R> IF FNEG THEN ;
: PRIM>D  ( v -- d )
  DUP %INT = IF DROP N>F EXIT THEN  DUP DOUBLE? IF EXIT THEN  DUP %STR = IF DROP TEXT>D EXIT THEN
  DUP %SYM = IF S" Cannot convert a Symbol value to a number" JS-TYPEERROR THEN
  2DUP BIG? IF S" Cannot convert a BigInt value to a number" JS-TYPEERROR THEN
  DUP %UNDEF = IF 2DROP NAN EXIT THEN  DROP N>F ;                           \ null and false are 0
: TONUM   ( -- ) \ value -> number
  TOP 4 + @ NUMBER? 0= IF 1 TOPRIM TOP V@ PRIM>D F>V TOP V! THEN ;
: POPNUM  ( -- v ) TONUM JS> ;
: POPINT  ( -- n ) POPNUM DUP %INT = IF DROP ELSE 2DUP NAN? IF 2DROP 0 ELSE F>N THEN THEN ;       \ cut off, at most what fits
: TRUTH   ( v -- f )
  DUP %BOOL = OVER %INT = OR IF DROP 0<> EXIT THEN  DUP DOUBLE? IF 2DUP F0= ROT ROT NAN? OR 0= EXIT THEN
  DUP %STR = IF DROP LEN 0<> EXIT THEN  2DUP BIG? IF DROP 10 + @ FLAT 0 CHAR@ 30 = 0= EXIT THEN  NIP %SYM 1- > ;   \ object, symbol: true; 0n not
: TOP>KEY ( -- key )
  \ Compiled arithmetic can leave an exact array index as a double.
  TOP V@ DUP DOUBLE? IF F>V THEN
  %INT = IF DUP 7FFFFFFF U< IF JDROP 2* 1+ EXIT THEN THEN DROP
  2 TOPRIM  JS> DUP %SYM = IF DROP ELSE PRIM>S S>KEY THEN ;
: >OBJECT ( v -- o ) \ undefined and null are errors
  DUP %OBJ = IF DROP EXIT THEN  2DUP NULLISH? IF S" Cannot convert undefined or null to object" JS-TYPEERROR THEN
  DUP PRIM-PROTO 1 1 ROOT-SHAPE 1 %BOXED MADE >R R@ 10 + V! R> ;

\ --- writing ---
: SETTER  ( a -- f ) \ object value -> value, calls the setter in the pair at a; 0: there is none
  @ 10 + V@ 2DUP UNDEF? IF 2DROP 0 EXIT THEN  >JS 2 PICKV 2 PICKV 1 CALL JDROP JNIP -1 ;
: CUT     ( n o -- ) \ an array gets shorter
  2DUP ELEMS 4 + @ SWAP - DUP 0 > IF >R 2DUP ELEMS SWAP 8 * + 8 + R> HOLES ELSE DROP THEN
  DUP SHAPE SFLAGS @ 4 AND IF SHAPE KTABLE @ SWAP 2* 1+ SWAP                                    ( first table )
    DUP 4 + @ FOR 2DUP R@ 8 * + 8 + DUP @ INDEX? IF DUP @ ROT U< 0= IF 2 OVER ! -1 2PICK C + +! THEN DROP ELSE 2DROP THEN NEXT
  THEN 2DROP ;
: STUCK   ( n o -- n' ) \ elements that cannot be deleted stay, and all before them
  DUP SHAPE SFLAGS @ DUP 8 AND IF DROP LENGTH MAX EXIT THEN  4 AND 0= IF DROP EXIT THEN
  SHAPE KTABLE @ DUP 4 + @ FOR
    DUP R@ 8 * + 8 +  DUP @ INDEX? OVER 4 + @ 4000000 AND 0= AND IF @ KEY>I 1+ ROT MAX SWAP ELSE DROP THEN NEXT DROP ;
: SET-LENGTH ( v o -- )
  >R DUP %INT = 0= IF 2DUP F>INT IF NIP NIP %INT THEN THEN
  %INT = OVER 0< 0= AND 0= IF S" Invalid array length" JS-RANGEERROR THEN
  DUP R@ LENGTH < IF R@ ELEMS @ 0< IF DROP $LENGTH @ READ-ONLY R> DROP EXIT THEN
    DUP R@ STUCK SWAP OVER XOR SWAP DUP R@ CUT DUP R@ 10 + !  SWAP IF $LENGTH @ READ-ONLY R> 2DROP EXIT THEN THEN
  %INT R> 10 + V! ;
: PUT-TYPED ( i -- ) \ object value -> value
  JDUP TONUM JS> ROT 2ND @ 2DUP 10 + @ U< IF TYPED! ELSE 2DROP 2DROP THEN JNIP ;
: INVALID-TYPED-INDEX? ( atom | symbol -- f )
  \ Non-index atoms that are canonical numbers still use integer-indexed
  \ assignment. Coerce the RHS, then ignore the out-of-range write.
  DUP C@ DUP %SYMBOL = SWAP %WIDE = OR IF DROP 0 EXIT THEN
  DUP LEN 1 1B WITHIN 0= IF DROP 0 EXIT THEN
  DUP C + C@ DUP 30 3A WITHIN OVER 2D = OR OVER 49 = OR SWAP 4E = OR 0= IF DROP 0 EXIT THEN
  DUP LEN 2 = IF DUP C + 2 S" -0" BYTES= IF DROP -1 EXIT THEN THEN
  DUP TEXT>D V>DIGITS ROT DUP C + SWAP LEN BYTES= ;
: STORE   ( key o a -- ) \ object value -> value, into a property that is there
  OVER VALUE-CHANGED
  OVER C@ DUP %ARRAY = IF DROP 2PICK $LENGTH @ = IF DROP NIP JDUP TONUM JS> ROT SET-LENGTH JNIP EXIT THEN
  ELSE DROP THEN  NIP NIP TOP V@ ROT V! JNIP ;
: NEW-PROP ( key o -- ) \ object value -> value
  DUP FIXED? IF DROP S" Cannot add to an object that is not extensible: '" CANNOT JNIP EXIT THEN
  OVER INDEX? IF
    DUP ARRAY? IF $LENGTH @ OVER SHAPE FIND-IN DROP 1000000 AND 0= IF DROP READ-ONLY JNIP EXIT THEN THEN
    SWAP KEY>I SWAP TOP V@ 2SWAP NEW-INDEX JNIP EXIT THEN
  SWAP %WEC ADD-PROP TOP V@ ROT V! JNIP ;
: BY-SETTER ( key o a -- )
  SETTER IF 2DROP ELSE DROP S" Cannot set property, it has only a getter: '" CANNOT JNIP THEN ;
: PROXY-SET ( key p -- ) \ object value -> value
  SWAP KEY>JS  2 PROXY-FN O>V >JS 3 PICKV 5 PICKV 7 PICKV 4 CALL  JS> TRUTH
  JS> ROT IF 2DROP ELSE %SYM = 0= IF S>KEY THEN S" 'set' on proxy: trap returned falsish for property '" CANNOT THEN JNIP ;
: SETV    ( key -- ) \ object value -> value
  2ND V@ %OBJ = 0= IF DROP                                ( key )
    2ND V@ NULLISH? IF 2ND V@ -1 NO-PROPERTIES THEN  S" Cannot create property '" CANNOT JNIP EXIT THEN
  DUP C@ %TYPED = IF
    OVER INDEX? IF DROP KEY>I PUT-TYPED EXIT THEN
    OVER INVALID-TYPED-INDEX? IF 2DROP -1 PUT-TYPED EXIT THEN THEN           ( key o )
  DUP ASKS? IF 2DUP 'HOST-SET @ EXECUTE IF 2DROP JNIP EXIT THEN THEN
  DUP PROXY? IF OVER PRIVATE? IF NOT-DECLARED THEN PROXY-SET EXIT THEN
  2DUP OWN IF
    DUP %GS AND IF DROP BY-SETTER EXIT THEN  %W AND IF STORE ELSE 2DROP READ-ONLY JNIP THEN EXIT THEN
  2DUP SHAPE PROTO @ LOOKUP IF
    DUP %GS AND IF DROP BY-SETTER EXIT THEN  SWAP DROP %W AND 0= IF DROP READ-ONLY JNIP EXIT THEN
  ELSE PX @ ?DUP IF NIP PROXY-SET EXIT THEN THEN
  NEW-PROP ;
VARIABLE DF-K   VARIABLE DF-A   VARIABLE DF-O
: IN-ELEMS ( key o -- a | 0 )
  OVER INDEX? 0= IF 2DROP 0 EXIT THEN  ELEMS SWAP KEY>I 2DUP SWAP 4 + @ U< IF 8 * + 8 + DUP 4 + @ %HOLE = IF DROP 0 THEN ELSE 2DROP 0 THEN ;
: DEFINE  ( v key attr o -- ) \ whatever was there before. Runs no script
  DF-O ! DF-A ! DF-K !
  DF-O @ ARRAY? DF-K @ $LENGTH @ = AND IF DF-O @ SET-LENGTH DF-A @ DF-K @ DF-O @ SET-ATTR EXIT THEN
  DF-K @ DF-O @ OWN IF              ( v a attr )
    DF-A @ = IF DF-A @ %GS AND IF DF-O @ TOUCH THEN DF-O @ VALUE-CHANGED V! EXIT THEN DROP
    DF-K @ DF-O @ IN-ELEMS ?DUP IF 0 %HOLE ROT V!  DF-O @ DF-K @ DF-A @ PUT EXIT THEN
    DF-A @ DF-K @ DF-O @ SET-ATTR  DF-K @ DF-O @ OWN IF DROP V! ELSE 2DROP THEN EXIT THEN
  DF-K @ INDEX? DF-A @ %WEC = AND IF DF-K @ KEY>I DF-O @ NEW-INDEX EXIT THEN
  DF-O @ DF-K @ DF-A @ PUT
  DF-K @ INDEX? DF-O @ ARRAY? AND IF DF-K @ KEY>I 1+ DF-O @ LENGTH MAX DF-O @ 10 + ! THEN ;
: REMOVE  ( key o -- f ) \ delete
  2DUP OWN 0= IF 2DROP -1 EXIT THEN  NIP %C AND 0= IF 2DROP 0 EXIT THEN  DUP TOUCH
  OVER INDEX? OVER C@ %TYPED = AND IF 2DROP 0 EXIT THEN
  2DUP IN-ELEMS ?DUP IF 0 %HOLE ROT V! 2DROP -1 EXIT THEN
  DUP OF-ITS-OWN  UNDEF 2OVER OWN IF DROP V! ELSE 2DROP THEN  SHAPE KTABLE @ KDEL -1 ;

\ --- what a place in the code remembers: 0 key, 4 shape, 8 where, C address or new shape, 10 epoch, 14 shape if it is a getter,
\ 18 1: it is in {a: 1}, where it does not matter what prototypes have, 1C the shape if the value is in the object itself.
\ 20 shape, 24 where, 28 address and 2C epoch hold a second data property. It never holds a getter or a shape transition.
\ where: the offset in the object, 10000 + the one in its OVER, 80000000 on a prototype, 40000000 + offset: it is a new one there
30 CONSTANT IC#
VARIABLE IC0   VARIABLE IC>   VARIABLE IC-END
CREATE NOTHING 0 , %UNDEF ,
\ Share by key only within one operation. Prototype reads, shape transitions
\ and global addresses have incompatible meanings in the same cache fields.
VARIABLE NAME-ICS                  \ three banks of 100 cells each
: OWN-IC  ( key -- ic )
  IC> @ DUP IC# + IC-END @ U> IF S" too much code" JS-RANGEERROR THEN  IC# IC> +!  DUP IC# JS-PREFER JS-ZERO ERASE  TUCK ! ;
: NEW-IC  ( key bank -- ic )
  IC> @ IC0 @ - IC-END @ IC0 @ - 1 RSHIFT U< IF DROP OWN-IC EXIT THEN
  OVER 3 RSHIFT FF AND 4 * + NAME-ICS @ + >R  R@ @ ?DUP IF DUP @ 2PICK = OVER 18 + @ 0= AND IF NIP R> DROP EXIT THEN DROP THEN
  OWN-IC DUP R> ! ;
: IC!     ( shape where address ic -- ) >R  R@ C + !  2DUP 10000 U< AND R@ 1C + !  R@ 8 + !  R@ 4 + !  0 R@ 14 + !  JCTX 8 + @ R> 10 + ! ;
: PIC! ( shape where address ic -- )
  >R  2PICK R@ 20 + @ = IF 0 R@ 20 + ! THEN
  2PICK R@ 4 + @ ?DUP IF
    <> R@ 8 + @ 40000000 AND 0= AND IF R@ 4 + R@ 20 + 2 VCOPY THEN
  ELSE DROP THEN
  R> IC! ;
: FROM-PROTO ( a o ic -- ) >R CACHED-SHAPE 80000000 ROT R> PIC! ;
: OFFSET  ( a o -- where -1 | 0 ) \ of a value in it
  2DUP -  OVER CAP 8 * 10 + OVER U> IF NIP NIP -1 EXIT THEN DROP
  8 + @ ?DUP IF - DUP 10000 U< IF 10000 OR -1 EXIT THEN THEN DROP 0 ;
: GUESTS? ( o -- f ) \ is one of its prototypes a host object? What that has can change without anybody knowing
  BEGIN DUP WHILE SHAPE DUP SFLAGS @ 30 AND IF DROP -1 EXIT THEN PROTO @ REPEAT ;
VARIABLE RM-A   VARIABLE RM-T
: REMEMBER ( ic o a attr -- ) \ if that helps
  RM-T ! RM-A !  2DUP UNCACHED? RM-A @ TMPV = OR IF 2DROP EXIT THEN            ( ic o )
  HOLDER @ OVER = IF
    RM-T @ %GS AND IF 2DROP EXIT THEN
    RM-A @ OVER OFFSET IF >R CACHED-SHAPE R> ROT 0 SWAP PIC! ELSE 2DROP THEN EXIT THEN
  DUP GUESTS? IF 2DROP EXIT THEN
  RM-T @ %GS AND IF CACHED-SHAPE SWAP >R 0 0 RM-A @ R@ PIC!  R> 14 + ! EXIT THEN
  RM-A @ SWAP ROT FROM-PROTO ;
: PIC-HIT ( ic o -- a | 0 )
  OVER 20 + @ ?DUP 0= IF 2DROP 0 EXIT THEN  OVER SHAPE <> IF 2DROP 0 EXIT THEN
  OVER 24 + @ DUP 0< IF 2DROP DUP 2C + @ JCTX 8 + @ = IF 28 + @ ELSE DROP 0 THEN EXIT THEN
  DUP 10000 AND IF FFFF AND SWAP 8 + @ THEN + NIP ;
: PRIM-GET ( ic proto shape -- ) \ object -> value; cache prototype hit or miss
  >R >R DUP @ R@ LOOKUP IF
    %GS AND 0= IF DUP V@ TOP V!  R> GUESTS? IF R> 2DROP DROP EXIT THEN
      R> SWAP ROT >R 80000000 SWAP R> PIC! EXIT THEN
    DROP R> R> 2DROP @ GETV EXIT THEN
  PX @ IF R> R> 2DROP @ GETV EXIT THEN
  UNDEF TOP V!  R> GUESTS? IF R> 2DROP ELSE R> SWAP >R 80000000 NOTHING R> PIC! THEN ;
: SLOW-GET ( ic -- ) \ object -> value
  TOP V@ %OBJ = IF                                        ( ic o )
    OVER 14 + @ OVER SHAPE = IF OVER 10 + @ JCTX 8 + @ = IF DROP C + @ @ CALL-GETTER EXIT THEN THEN
    2DUP PIC-HIT ?DUP IF V@ TOP V! 2DROP EXIT THEN
    2DUP SWAP @ SWAP LOOKUP IF
      2OVER 2OVER REMEMBER  %GS AND IF NIP NIP @ CALL-GETTER ELSE V@ TOP V! 2DROP THEN
    ELSE PX @ IF DROP @ GETV EXIT THEN  UNDEF TOP V!  2DUP UNCACHED? OVER GUESTS? OR IF 2DROP ELSE NOTHING SWAP ROT FROM-PROTO THEN THEN EXIT THEN DROP
  TOP 4 + @ DUP NUMBER? IF DROP NUMBER-PROTO @ 1 PRIM-GET EXIT THEN
  DUP %BOOL = IF DROP BOOLEAN-PROTO @ 2 PRIM-GET EXIT THEN
  %STR = IF DUP @ DUP $LENGTH @ <> SWAP INDEX? 0= AND IF STRING-PROTO @ 3 PRIM-GET EXIT THEN THEN
  @ GETV ;
: SLOW-METHOD ( ic -- ) JDUP SLOW-GET JSWAP ;
VARIABLE OLD-SHAPE
: SET-ANY ( ic -- ) DUP 18 + @ IF @ TOP V@ ROT %WEC 2ND @ DEFINE JNIP ELSE @ SETV THEN ;
: STORE-HIT? ( ic o -- f ) \ JSET and RSET also come here while old pointers must be marked.
  2DUP SHAPE SWAP 4 + @ <> IF
    OVER 24 + @ 0< IF 2DROP 0 EXIT THEN
    PIC-HIT ?DUP IF TOP V@ ROT V! -1 ELSE 0 THEN EXIT THEN
  OVER 8 + @ DUP 40000000 AND IF
    \ Object literals define own properties. Assignment must still check the prototype stamp.
    2PICK 10 + @ JCTX 8 + @ <> IF 2PICK 18 + @ 0= IF 2DROP DROP 0 EXIT THEN THEN
    FFFF AND OVER + TOP V@ ROT V!  SWAP C + @ DUP GREY SWAP 4 + HP! -1 EXIT THEN
  DUP 10000 AND IF FFFF AND SWAP 8 + @ THEN +  TOP V@ ROT V! DROP -1 ;
: SLOW-SET ( ic -- ) \ object value -> value
  2ND V@ %OBJ = 0= IF DROP @ SETV EXIT THEN               ( ic o )
  2DUP STORE-HIT? IF 2DROP JNIP EXIT THEN
  2DUP UNCACHED? OVER ARRAY? 2OVER DROP @ $LENGTH @ = AND OR IF DROP SET-ANY EXIT THEN
  2DUP SWAP @ SWAP OWN IF                                 ( ic o a attr )
    %GS %W OR AND %W = 0= IF 2DROP SET-ANY EXIT THEN
    OVER HOLDER !  TOP V@ 2PICK V!  2 REMEMBER JNIP EXIT THEN
  2DUP SHAPE PROTO @ SWAP @ SWAP LOOKUP IF NIP %GS %W OR AND %W = 0= ELSE 0 THEN  PX @ OR  2PICK 18 + @ 0= AND  OVER FIXED? OR IF DROP SET-ANY EXIT THEN
  DUP SHAPE OLD-SHAPE !  2DUP SWAP @ SWAP NEW-PROP        ( ic o )
  DUP DICT? IF 2DROP EXIT THEN  DUP SHAPE PLACES @ 1- 2DUP SWAP CAP < 0= IF 2DROP DROP EXIT THEN
  8 * 10 + 40000000 OR SWAP SHAPE ROT >R OLD-SHAPE @ ROT ROT R> IC! ;
: SLOW-AT ( -- ) \ object key -> value
  2ND V@ NULLISH? IF TOP V@ OBJECT? IF UNDEF TOP V! THEN TOP>KEY TOP V@ 0 NO-PROPERTIES THEN  TOP>KEY GETV ;
: SLOW-AT! ( -- ) \ object key value -> value
  JSWAP TOP>KEY SETV ;
: JATM    ( -- ) \ object key -> its method, object
  JOVER JSWAP JAT JSWAP ;

\ --- global variables ---
: NOT-YET ( key -- ) S" Cannot access '" A>S SWAP KEY>S CONCAT S" ' before initialization" S+ 3 THROW-S ;
: NOT-DEFINED ( key -- ) KEY>S S"  is not defined" S+ 3 THROW-S ;
: JCONST-ERROR ( -- ) S" Assignment to constant variable." JS-TYPEERROR ;
: JHOLE?  ( key -- ) TOP 4 + @ %HOLE = IF NOT-YET THEN DROP ;             \ after reading a variable that may be too early
: FIND-GLOBAL ( key -- a attr -1 | 0 ) DUP LEXICALS @ OWN IF ROT DROP -1 ELSE GLOBAL @ LOOKUP THEN ;
\ Pure read-only property peek for compile-time hints (no allocation, no hooks).
: PEEK-IN ( key sh -- place -1 | 0 )
  DUP KTABLE @ ?DUP IF NIP KFIND DUP @ IF 4 + @ -1 ELSE DROP 0 THEN EXIT THEN
  DUP SFLAGS @ 1 AND IF 2DROP 0 EXIT THEN
  BEGIN DUP BEFORE @ WHILE 2DUP NEWKEY @ = IF NIP PLACE @ -1 EXIT THEN BEFORE @ REPEAT 2DROP 0 ;
: PEEK-SLOT ( place o -- v -1 | 0 )
  SWAP FFFFFF AND 2DUP SWAP CAP < IF 8 * + 10 + V@ -1 EXIT THEN
  OVER CAP - SWAP 8 + @ ?DUP 0= IF DROP 0 EXIT THEN
  2DUP 4 + @ U< IF SWAP 8 * + 8 + V@ -1 ELSE 2DROP 0 THEN ;
: PEEK-PROP ( key o -- v kind | 0 ) \ kind: 1 own, 2 proto
  OVER INDEX? IF 2DROP 0 EXIT THEN
  1 4 FOR
    OVER 0= IF DROP 2DROP R> DROP 0 EXIT THEN
    OVER SHAPE DUP 0= IF 2DROP 2DROP R> DROP 0 EXIT THEN
    DUP SFLAGS @ 30 AND IF 2DROP 2DROP R> DROP 0 EXIT THEN
    >R 2PICK R@ PEEK-IN IF
      DUP 18 RSHIFT %GS AND IF 2DROP 2DROP R> DROP R> DROP 0 EXIT THEN
      R> DROP ROT PEEK-SLOT IF 2SWAP NIP R> DROP EXIT ELSE 2DROP R> DROP 0 EXIT THEN
    THEN
    R> PROTO @ NIP NIP 2
  NEXT DROP 2DROP 0 ;
: PEEK-GLOBAL ( key -- v -1 | 0 )
  DUP LEXICALS @ PEEK-PROP IF ROT DROP -1 EXIT THEN
  GLOBAL @ PEEK-PROP IF -1 ELSE 0 THEN ;
: SLOW-GLOBAL ( ic -- ) \ push it
  DUP @ FIND-GLOBAL 0= IF @ NOT-DEFINED THEN              ( ic a attr )
  %GS AND IF NIP GLOBAL @ O>V >JS @ CALL-GETTER EXIT THEN
  DUP 4 + @ %HOLE = IF DROP @ NOT-YET THEN  DUP V@ >JS  DUP TMPV = IF 2DROP ELSE SWAP >R 0 0 ROT R> IC! THEN ;
: JTYPEOF@ ( ic -- ) DUP @ FIND-GLOBAL IF 2DROP JGLOBAL@ ELSE DROP JUNDEF THEN ;                 \ typeof x is no error
: JGLOBAL! ( ic -- ) \ value -> value
  DUP 8 + @ OVER 10 + @ JCTX 8 + @ = AND IF C + @ TOP V@ ROT V! EXIT THEN
  DUP @ FIND-GLOBAL IF                                    ( ic a attr )
    %GS %W OR AND %W = 0= OVER 4 + @ %HOLE = OR OVER TMPV = OR IF
      DUP 4 + @ %HOLE = IF DROP @ NOT-YET THEN  DROP @ DUP LEXICALS @ OWN IF JCONST-ERROR THEN
    ELSE TOP V@ 2PICK V!  SWAP >R 0 1 ROT R> IC! EXIT THEN
  ELSE @ STRICT? IF NOT-DEFINED THEN THEN  GLOBAL @ O>V >JS JSWAP SETV ;
: JLET!   ( ic -- ) @ LEXICALS @ OWN IF DROP JS> ROT V! ELSE JDROP THEN ;                         \ value -> , its first one
: DECLARE-VAR ( key -- ) DUP GLOBAL @ OWN IF 2DROP DROP ELSE UNDEF ROT %W %E OR GLOBAL @ DEFINE THEN ;
: DECLARE-LET ( key attr -- )
  OVER LEXICALS @ OWN IF 2DROP DROP S" Identifier '" A>S SWAP KEY>S CONCAT S" ' has already been declared" S+ 2 THROW-S THEN
  >R 0 %HOLE ROT R> LEXICALS @ DEFINE ;
: DECLARE-FUNCTION ( key -- ) JS> ROT %W %E OR GLOBAL @ DEFINE ;            \ function ->

\ --- calls ---
: SAY-WHAT ( v -- s ) \ for messages, runs no script
  DUP %OBJ = IF DROP C@ %FUNC = IF S" function" ELSE S" object" THEN A>S ELSE DUP %SYM = IF 2DROP S" symbol" A>S ELSE PRIM>S THEN THEN ;
: NOT-CALLABLE ( n -- ) 2 + 8 * JSP@ SWAP - V@ SAY-WHAT S"  is not a function" S+ THROW-TYPEERROR ;
VARIABLE ARGC#                     \ how many arguments the built-in got that runs
VARIABLE N-UP                      \ the frame that called the last built-in: for where an error comes from
: NATIVE-CALL ( n -- ) \ the word of all built-ins: the info has theirs, ( -- v )
  RP@ JCTX C + @ U< JSP@ JCTX 4 + @ > OR IF S" Maximum call stack size exceeded" JS-RANGEERROR THEN
  N-UP @ >R  FP@ DUP N-UP ! >R  ARGC# @ >R  DUP ARGC# !  2 + 8 * JSP@ SWAP - FP!
  FP@ @ INFO 10 + @ EXECUTE  FP@ V!  FP@ 8 + JSP!  R> ARGC# !  R> FP!  R> N-UP ! ;
: ARG-SLOW ( i -- v ) DUP ARGC# @ U< IF 2 + 8 * FP@ + V@ ELSE DROP UNDEF THEN ;
: ARG     ( i -- v ) JS-PREFER JS-ARG ARG-SLOW ;
: ARGC    ( -- n ) ARGC# @ ;
: THIS    ( -- v ) FP@ 8 + V@ ;
: MY-ENV  ( -- a ) FP@ @ 18 + @ ;
: ARG>JS  ( i -- ) ARG >JS ;
: ARG>N   ( i -- n ) ARG>JS POPINT ;                     \ a number from our own JavaScript: it may be a double
VARIABLE NATIVE-ENTRY ' NATIVE-CALL NATIVE-ENTRY !
: NEW-NATIVE ( xt n key flags -- f )
  NEW-INFO >R  %NATIVE OR R@ C + !  R@ 20 + !  R@ 24 + !  R@ 10 + !  NATIVE-ENTRY @ R@ 18 + !  R> 0 NEW-FUNC ;

: PROTO-FOR ( f -- o|0 ) \ what its new objects inherit from. May run a getter
  O>V >JS $PROTOTYPE @ GETV JS> DUP %OBJ = IF DROP ELSE 2DROP 0 THEN ;
: CONSTRUCT ( n f -- ) \ function hole arguments -> object; f: new.target
  OVER 2 + 8 * JSP@ SWAP -                                ( n f a )
  DUP V@ FUNC? IF DUP @ INFO MAKER? ELSE 0 THEN 0= IF V@ SAY-WHAT S"  is not a constructor" S+ THROW-TYPEERROR THEN
  DUP @ INFO IFLAGS DUP %NATIVE %DERIVED OR AND IF
    DROP DROP O>V NEWT V! CALL EXIT THEN                  ( n f a flags )
  >R  OVER INFO 28 + @ 4 MAX 20 MIN  2PICK PROTO-FOR ?DUP 0= IF OBJECT-PROTO @ THEN  SWAP OBJECT-WITH
  O>V ROT 8 + V!  R> %CLASS %NEWT OR AND IF O>V NEWT V! ELSE DROP THEN  CALL
  TOP V@ OBJECT? 0= IF JSP@ V@ TOP V! THEN ;                               \ this still lies behind the result
: JNEW    ( n -- ) DUP 2 + 8 * JSP@ SWAP - V@ DUP %OBJ = IF DROP ELSE 2DROP 0 THEN CONSTRUCT ;
: JNEWT   ( -- ) NEWT V@ >JS  UNDEF NEWT V! ;                              \ new.target, at the start of a function that uses it

\ --- operators: what the fast words leave to us ---
: J2DROP  ( -- ) -10 JSP+ ;
: PRIMS   ( hint -- ) DUP JSWAP TOPRIM JSWAP TOPRIM ;     \ both, the left one first
: NUMBERS ( -- ) JSWAP TONUM JSWAP TONUM ;
: STRS?   ( -- f ) 2ND 4 + @ %STR = TOP 4 + @ %STR = AND ;
: BIG2    ( code -- ) >R 2ND V@ TOP V@ J2DROP R> BIG-CALL ;            \ a b -> code(a, b)
: BIG1    ( code -- ) >R JS> UNDEF R> BIG-CALL ;
: BIGS?   ( -- f ) 2ND V@ BIG? TOP V@ BIG? OR ;
: BIGOP?  ( code -- f ) 1 PRIMS BIGS? IF BIG2 -1 ELSE DROP 0 THEN ;     \ BigInts do it
: SLOW+   0 PRIMS  2ND 4 + @ %STR = TOP 4 + @ %STR = OR IF
    2ND V@ PRIM>S TOP V@ PRIM>S CONCAT S>V 2ND V! JDROP ELSE BIGS? IF 0B BIG2 ELSE NUMBERS J+ THEN THEN ;
: JCONCAT ( n -- ) \ n values -> one text: templates
  1- FOR JSWAP TOSTR JSWAP TOSTR 2ND @ TOP @ CONCAT S>V 2ND V! JDROP NEXT ;
: SLOW-   1 BIGOP? 0= IF NUMBERS J- THEN ;   : SLOW* 2 BIGOP? 0= IF NUMBERS J* THEN ;   : SLOW/ 3 BIGOP? 0= IF NUMBERS J/ THEN ;
: SLOW%   4 BIGOP? IF EXIT THEN  NUMBERS 2ND V@ V>F TOP V@ V>F FMOD F>V 2ND V! JDROP ;
: BITS    ( -- a b ) NUMBERS 2ND V@ V>BITS TOP V@ V>BITS ;
: BITS!   ( n -- ) %INT 2ND V! JDROP ;
: SLOW&   5 BIGOP? IF EXIT THEN BITS AND BITS! ;   : SLOW| 6 BIGOP? IF EXIT THEN BITS OR BITS! ;   : SLOW^ 7 BIGOP? IF EXIT THEN BITS XOR BITS! ;
: SLOW<<  8 BIGOP? IF EXIT THEN BITS 1F AND LSHIFT BITS! ;   : SLOW>> 9 BIGOP? IF EXIT THEN BITS 1F AND SHR BITS! ;
: SLOW>>> 0A BIGOP? IF EXIT THEN BITS 1F AND RSHIFT DUP 0< IF U>F ELSE %INT THEN 2ND V! JDROP ;
: BIG-TOP? ( -- f ) 1 TOPRIM TOP V@ BIG? ;
: SLOW++  BIG-TOP? IF 0E BIG1 ELSE TONUM 1 JINT J+ THEN ;   : SLOW-- BIG-TOP? IF 0F BIG1 ELSE TONUM 1 JINT J- THEN ;
: J~      TOP V@ DUP %INT = 0= IF 2DROP BIG-TOP? IF 0D BIG1 EXIT THEN TONUM TOP V@ THEN V>BITS -1 XOR %INT TOP V! ;
: JNUMERIC BIG-TOP? 0= IF TONUM THEN ;                     \ for x++: a BigInt stays one
: JNEG    BIG-TOP? IF 0C BIG1 EXIT THEN  TONUM TOP V@ DUP %INT = IF OVER 0= 2PICK 80000000 = OR IF DROP N>F FNEG ELSE SWAP NEGATE SWAP THEN ELSE FNEG F>V THEN TOP V! ;
: JNUM    TONUM ;                                          \ +x
: CHAR-   ( s s i -- n ) DUP >R CHAR@ SWAP R> CHAR@ SWAP - ;
: COMPARE-S ( s s -- n ) \ below 0: the first is less
  FLAT SWAP FLAT SWAP  2DUP LEN SWAP LEN UMIN  0 BEGIN 2DUP U> WHILE        ( a b n i )
    >R >R 2DUP R> R@ SWAP >R CHAR- ?DUP IF R> R> 2DROP NIP NIP EXIT THEN R> R> 1+ REPEAT
  2DROP LEN SWAP LEN SWAP - ;
: RELATE  ( -- f ) \ both are text? Then n on Forth's stack, too
  1 PRIMS STRS? IF 2ND @ TOP @ COMPARE-S J2DROP -1 ELSE BIGS? IF 10 BIG2 0 JINT ELSE NUMBERS THEN 0 THEN ;   \ BigInts: -1 0 1 or NaN, and 0
: SLOW<   RELATE IF 0< ELSE J< THEN ;
: SLOW>   RELATE IF 0 > ELSE J> THEN ;
: SLOW<=  RELATE IF 1 < ELSE J<= THEN ;
: SLOW>=  RELATE IF 0< 0= ELSE J>= THEN ;
: STRICT= ( v v -- f )
  DUP NUMBER? IF 2OVER NIP NUMBER? IF V>F 2SWAP V>F F= ELSE 2DROP 2DROP 0 THEN EXIT THEN
  DUP %STR = IF 2OVER NIP %STR = IF DROP NIP SAME-TEXT? ELSE 2DROP 2DROP 0 THEN EXIT THEN
  2OVER BIG? IF 2DUP BIG? IF DROP 10 + @ NIP SWAP 10 + @ SAME-TEXT? EXIT THEN THEN  V= ;
: SAME-ZERO ( v v -- f ) \ NaN is NaN
  DUP DOUBLE? IF 2DUP NAN? IF 2DROP DUP DOUBLE? IF NAN? ELSE 2DROP 0 THEN EXIT THEN THEN  STRICT= ;
: SAME-VALUE ( v v -- f ) \ and -0 is not 0
  2OVER 2OVER V= IF 2DROP 2DROP -1 EXIT THEN
  2OVER 2OVER SAME-ZERO 0= IF 2DROP 2DROP 0 EXIT THEN
  DUP NUMBER? IF V>F 2DUP F0= IF NIP ROT ROT V>F NIP = EXIT THEN 2DROP 2DROP -1 ELSE 2DROP 2DROP -1 THEN ;
: BOTH    ( -- v v ) 2ND V@ TOP V@ J2DROP ;
: SLOW=== ( -- f ) BOTH STRICT= ;
: SLOW==  ( -- f )
  TOP V@ NULLISH? 2ND V@ NULLISH? 2DUP OR IF AND J2DROP EXIT THEN 2DROP
  TOP V@ OBJECT? 2ND V@ OBJECT? = 0= IF 0 PRIMS THEN  BIGS? IF 11 BIG2 JS> TRUTH EXIT THEN
  TOP 4 + @ 2ND 4 + @ = 0= IF TOP 4 + @ %SYM = 2ND 4 + @ %SYM = OR 0= IF NUMBERS THEN THEN  BOTH STRICT= ;
: SLOW-TRUTH ( -- f ) JS> TRUTH ;
: TYPEOF  ( v -- atom )
  DUP NUMBER? IF 2DROP $NUMBER @ EXIT THEN  DUP %STR = IF 2DROP $STRING @ EXIT THEN  DUP %BOOL = IF 2DROP $BOOLEAN @ EXIT THEN
  DUP %UNDEF = IF 2DROP $UNDEFINED @ EXIT THEN  DUP %SYM = IF 2DROP $SYMBOL @ EXIT THEN  2DUP BIG? IF 2DROP $BIGINT @ EXIT THEN
  FUNC? IF $FUNCTION @ ELSE $OBJECT @ THEN ;
: JTYPEOF ( -- ) TOP V@ TYPEOF S>V TOP V! ;
CREATE TYPEOF-ATOMS $UNDEFINED , $BOOLEAN , $NUMBER , $STRING , $SYMBOL , $FUNCTION , $OBJECT , $BIGINT ,
: JTYPEOF-IS ( which -- f ) JS> TYPEOF SWAP 4 * TYPEOF-ATOMS + @ @ = ;
VARIABLE 'BOUND?                   \ ( f -- f' ) the function behind a bound one
: NEXT-PROTO ( o -- o'|0 ) \ may run a script: something else has to keep o
  DUP PROXY? IF 6 PROXY-FN O>V >JS 1 CALL JS> DUP %OBJ = IF DROP ELSE 2DROP 0 THEN ELSE SHAPE PROTO @ THEN ;
: PLAIN-INSTANCE? ( -- f ) \ value function ->
  TOP @ 'BOUND? @ EXECUTE TOP !
  2ND V@ OBJECT? 0= IF J2DROP 0 EXIT THEN
  $PROTOTYPE @ GETV TOP V@ OBJECT? 0= IF S" Function has non-object prototype in instanceof check" JS-TYPEERROR THEN
  TOP @ 2ND @  BEGIN NEXT-PROTO DUP DUP IF O>V 2ND V! -1 THEN WHILE 2DUP = IF 2DROP J2DROP -1 EXIT THEN REPEAT 2DROP J2DROP 0 ;
ROOT USUAL-HAS                     \ the built-in Symbol.hasInstance
: INSTANCE? ( -- f ) \ value function ->
  TOP V@ OBJECT? IF JDUP $HASINSTANCE @ GETV TOP V@ USUAL-HAS @ O>V V= IF JDROP PLAIN-INSTANCE? EXIT THEN  TOP V@ NULLISH? 0= IF       ( v C h )
    JOVER 3 PICKV 1 CALL JS> TRUTH J2DROP EXIT THEN JDROP THEN
  TOP V@ CALLABLE? 0= IF S" Right-hand side of 'instanceof' is not callable" JS-TYPEERROR THEN  PLAIN-INSTANCE? ;
: HAS?    ( -- f ) \ key object ->
  TOP V@ OBJECT? 0= IF S" Cannot use 'in' operator to search for a key in what is no object" JS-TYPEERROR THEN
  JSWAP TOP>KEY DUP TOP @ LOOKUP IF 2DROP DROP JDROP -1 EXIT THEN
  PX @ ?DUP IF 3 PROXY-FN O>V >JS KEY>JS 2 CALL JS> TRUTH ELSE DROP 0 THEN JDROP ;
: JDELETE ( -- ) \ object key -> value
  TOP>KEY TOP V@ >OBJECT DUP PROXY? IF
    JDROP 4 PROXY-FN DUP O>V >JS OVER KEY>JS  2DROP 2 CALL TOP V@ TRUTH 0= STRICT? AND IF S" 'deleteProperty' on proxy: trap returned falsish" JS-TYPEERROR THEN JS> TRUTH JBOOL EXIT THEN
  2DUP REMOVE DUP IF NIP NIP ELSE DROP DROP S" Cannot delete property '" CANNOT 0 THEN JDROP JBOOL ;
: JNOT    ( -- ) JTRUTH 0= JBOOL ;
: JTHROW  ( -- ) JS> JS-THROW ;

: JTHROWN ( -- ) THROWN V@ >JS  UNDEF THROWN V! ;

\ --- safe points ---
4A54 CONSTANT TOO-LONG             \ for THROW: the time is over. No script can catch it
VARIABLE STOP-IT                   \ somebody wants it to end
VARIABLE MS-LEFT                   \ of its time, or 0: no limit
VARIABLE T-LAST                    \ TICKS when we looked
VARIABLE 'JS-PAUSE                 \ PAUSE, if there are tasks
: WATCH   ( -- ) \ about every 4 ms
  TICKS T-LAST @ - HZ 3E8 / U/MOD NIP DUP 4 < IF DROP EXIT THEN  TICKS T-LAST !
  MS-LEFT @ IF NEGATE MS-LEFT @ + DUP 1 < IF 1 MS-LEFT ! TOO-LONG THROW THEN MS-LEFT ! ELSE DROP THEN
  'JS-PAUSE @ EXECUTE ;
: SAFE    ( -- )
  WANT-GC @ STRESS @ OR IF COLLECT THEN  STRESS @ ?DUP 0= IF 4000 THEN JCTX !
  STOP-IT @ IF 0 STOP-IT ! TOO-LONG THROW THEN  WATCH ;
: TOO-DEEP ( -- ) S" Maximum call stack size exceeded" JS-RANGEERROR ;      \ also in NATIVE-CALL
: MARK-V  ( a -- ) 1 MARK-VALUES ;
VARIABLE 'MARK-CODE                \ what the compiler keeps
VARIABLE 'MARK-HOSTS   VARIABLE 'FORGET-HOSTS
VARIABLE CONST0   VARIABLE CONST>   VARIABLE CONST-END       \ constants of the code
: MARK-ALL ( -- )
  MARK-NAMES  THROWN MARK-V NEWT MARK-V TMPV MARK-V  CONST0 @ CONST> @ OVER - 3 RSHIFT MARK-VALUES
  IC0 @ BEGIN DUP IC> @ U< WHILE DUP @ DUP INDEX? IF DROP ELSE ?MARK THEN IC# + REPEAT DROP
  INFO0 @ BEGIN DUP INFO> @ U< WHILE DUP 20 + @ ?MARK INFO# + REPEAT DROP  'MARK-CODE @ EXECUTE  'MARK-HOSTS @ EXECUTE ;
: GONE?   ( a -- f ) DUP 3 > IF @ 100 AND 0= ELSE DROP 0 THEN ;
: FORGET-ALL ( -- )
  'FORGET-HOSTS @ EXECUTE  ATOMS @ FORGET-IN  SHAPES @ FORGET-IN
  IC0 @ BEGIN DUP IC> @ U< WHILE
    DUP 4 + @ GONE? OVER 14 + @ GONE? OR OVER 8 + @ 40000000 AND IF OVER C + @ GONE? OR THEN
    IF 0 OVER 4 + ! 0 OVER 14 + ! 0 OVER 10 + ! 0 OVER 1C + ! THEN
    DUP 20 + @ GONE? IF 0 OVER 20 + ! THEN  IC# + REPEAT DROP ;
' MARK-ALL 'MARK-MORE !   ' FORGET-ALL 'FORGET-DEAD !   ' DROP 'MARK-CODE !   : NO-WAIT ;   ' NO-WAIT 'JS-PAUSE !
: NEW-CONST ( v -- a ) CONST> @ DUP 8 + CONST-END @ U> IF S" too much code" JS-RANGEERROR THEN  8 CONST> +!  DUP >R V! R> ;
: CONST-CELL? ( a -- f ) DUP 7 AND 0= SWAP CONST0 @ CONST> @ WITHIN AND ;      \ one of those? Modules keep their variables there
VARIABLE NAME-CONSTS               \ 100 cells: constants with names in them, so that a name used 30000 times takes one
: KEEP-NAME ( name -- name ) \ the code holds it, so it has to stay
  DUP 3 RSHIFT FF AND 4 * NAME-CONSTS @ + >R  R@ @ DUP CONST-CELL? IF DUP @ 2PICK = SWAP 4 + @ %STR = AND IF R> DROP EXIT THEN ELSE DROP THEN
  DUP S>V NEW-CONST R> ! ;

: SET-SLOW ( -- ) \ in the order of js64.fth
  ['] SLOW+ 0 SLOW!  ['] SLOW- 1 SLOW!  ['] SLOW* 2 SLOW!  ['] SLOW/ 3 SLOW!  ['] SLOW% 4 SLOW!  ['] SLOW& 5 SLOW!
  ['] SLOW| 6 SLOW!  ['] SLOW^ 7 SLOW!  ['] SLOW<< 8 SLOW!  ['] SLOW>> 9 SLOW!  ['] SLOW>>> A SLOW!  ['] SLOW++ B SLOW!
  ['] SLOW-- C SLOW!  ['] SLOW< D SLOW!  ['] SLOW> E SLOW!  ['] SLOW<= F SLOW!  ['] SLOW>= 10 SLOW!  ['] SLOW=== 11 SLOW!
  ['] SLOW== 12 SLOW!  ['] SLOW-TRUTH 13 SLOW!  ['] SLOW-GET 14 SLOW!  ['] SLOW-METHOD 15 SLOW!  ['] SLOW-SET 16 SLOW!
  ['] SLOW-GLOBAL 17 SLOW!  ['] SLOW-AT 18 SLOW!  ['] SLOW-AT! 19 SLOW!  ['] NOT-CALLABLE 1A SLOW!  ['] TOO-DEEP 1B SLOW!
  ['] SAFE 1C SLOW!
  \ The ARM native entry uses the same per-engine argument and frame cells.
  ARCH @ 2 = IF ARGC# JCTX 14 + !  N-UP JCTX 18 + !  ['] NATIVE-CALL 4 + JCTX 1C + ! THEN ;
