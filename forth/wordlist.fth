\ Phone wordlists. A wid holds the newest entry, slot count, indexed head,
\ address bounds, an optional validity check and an open-addressed table.
\ Only the main task compiles. No lookup yields or changes LATEST.
HEX
NATIVE-ON
: NEW-WID ( slots -- wid )
  ALIGN HERE SWAP DUP 4 * 18 + DUP ALLOT >R OVER R> ERASE
  OVER 4 + ! -1 OVER 10 + ! ;
: WORDLIST ( -- wid ) 100 NEW-WID ;
VARIABLE WL-TABLE
: WL-SLOT ( a u wid -- slot | 0 )
  DUP WL-TABLE ! >R 2DUP TMP# ! TMP ! NAME-SUM R> 4 + @
  FOR WL-TABLE @ 4 + @ 1- AND DUP 4 * WL-TABLE @ + 18 +
    DUP @ DUP IF NAMED? ELSE 0= THEN IF NIP R> DROP EXIT THEN DROP 1+
  NEXT DROP 0 ;
: WL-ENTRY? ( entry wid -- f )
  OVER 0= IF 2DROP 0 EXIT THEN DUP C + @ SWAP 10 + @ WITHIN ;
: WL-BUILD ( head wid -- )
  >R R@ 18 + R@ 4 + @ 4 * ERASE DUP R@ 8 + !
  BEGIN DUP R@ WL-ENTRY? WHILE
    DUP HIDDEN? 0= IF DUP 8 + COUNT 3F AND R@ WL-SLOT ?DUP IF
      DUP @ IF DROP ELSE OVER SWAP ! THEN
    ELSE -1 R@ 8 + ! DROP R> DROP EXIT THEN THEN @
  REPEAT DROP R> DROP ;
: FIXED-WID ( head low high guard-xt slots -- wid )
  NEW-WID >R R@ 14 + ! R@ 10 + ! R@ C + ! DUP R@ ! R@ WL-BUILD R> ;
: WL-LINEAR ( head wid -- entry | 0 )
  >R BEGIN DUP R@ WL-ENTRY? WHILE
    DUP HIDDEN? 0= IF DUP NAMED? IF R> DROP EXIT THEN THEN @
  REPEAT DROP R> DROP 0 ;
: WL-UPDATE ( head wid -- )
  \ Append one new header in the usual case. Rebuild after a rewind or
  \ several unobserved changes. A full index falls back to the linked list.
  OVER IF OVER @ OVER 8 + @ = IF
    >R DUP 8 + COUNT 3F AND R@ WL-SLOT ?DUP IF OVER SWAP !
    ELSE DROP -1 THEN R> 8 + ! EXIT
  THEN THEN WL-BUILD ;
: WL-FIND ( a u head wid -- entry | 0 )
  DUP 14 + @ ?DUP IF EXECUTE 0= IF 2DROP 2DROP 0 EXIT THEN THEN
  OVER IF OVER HIDDEN? IF SWAP @ SWAP THEN THEN
  DUP 8 + @ DUP -1 = IF DROP ELSE >R OVER R> = 0= IF 2DUP WL-UPDATE THEN THEN
  >R ROT ROT R@ WL-SLOT R@ 8 + @ -1 = IF DROP R> WL-LINEAR EXIT THEN
  NIP R> DROP DUP IF @ THEN ;

\ The compiler alone owns LATEST. Save the previous chain when changing
\ compilation destination. An ordinary lookup never has to switch chains.
VARIABLE FORTH-HEAD
FORTH-HEAD CONSTANT FORTH-WORDLIST
VARIABLE CURRENT-WID  FORTH-WORDLIST CURRENT-WID !
: GET-CURRENT CURRENT-WID @ ;
: SET-CURRENT ( wid -- )
  TASK# @ STATE @ OR IF DROP -E THROW THEN
  DUP FORTH-WORDLIST = 0= IF DUP 14 + @ IF DROP -14 THROW THEN THEN
  LATEST @ GET-CURRENT ! DUP CURRENT-WID ! @ LATEST ! ;
: WID-FIND ( a u wid -- entry | 0 )
  DUP GET-CURRENT = IF LATEST @ ELSE DUP @ THEN
  OVER FORTH-WORDLIST = IF NIP ROOT-FIND ELSE SWAP WL-FIND THEN ;
: SEARCH-WORDLIST ( a u wid -- 0 | xt flag )
  WID-FIND DUP IF DUP 4 + @ SWAP 8 + C@ 80 AND IF 1 ELSE -1 THEN THEN ;

\ Search order lives in the task record. The first searched wid is at +4.
: WL-ORDER RUNNING @ 60 + ;
: WL-AT ( i -- a ) 4 * WL-ORDER + ;
: SET-ORDER ( wid-n .. wid-1 n -- )
  DUP -1 = IF DROP FORTH-WORDLIST 1 THEN
  DUP 9 U< 0= IF DROP -31 THROW THEN
  DUP WL-ORDER ! FOR WL-ORDER @ R@ - 1+ WL-AT ! NEXT ;
: GET-ORDER ( -- wid-n .. wid-1 n )
  WL-ORDER @ FOR R@ WL-AT @ NEXT WL-ORDER @ ;
: FIRST-WID WL-ORDER @ 0= IF -32 THROW THEN 1 WL-AT ;
: DEFINITIONS FIRST-WID @ SET-CURRENT ;
: ALSO GET-ORDER DUP 0= IF -32 THROW THEN DUP 8 = IF -31 THROW THEN
  >R DUP R> 1+ SET-ORDER ;
: PREVIOUS GET-ORDER DUP 0= IF -32 THROW THEN NIP 1- SET-ORDER ;
: ONLY -1 SET-ORDER ;
: FORTH FORTH-WORDLIST FIRST-WID ! ;
: ORDERED-FIND ( a u -- entry | 0 )
  WL-ORDER @ 1 = IF 1 WL-AT @ WID-FIND EXIT THEN
  WL-ORDER @ FOR 2DUP WL-ORDER @ R@ - 1+ WL-AT @ WID-FIND
    ?DUP IF NIP NIP R> DROP EXIT THEN NEXT 2DROP 0 ;
NATIVE-OFF
ONLY
' ORDERED-FIND 'ORDERED-FIND !
