\ Supervisor process descriptors. A positive fd holds a generation and a slot.
\ Each slot is retired permanently when its final generation has been closed.
HEX NATIVE-OFF
1 CONSTANT PF-OBSERVE
2 CONSTANT PF-WAIT
4 CONSTANT PF-TERMINATE
7 CONSTANT PF-ALL

10 CONSTANT PF-SLOTS
7FFFFFF CONSTANT PF-GEN-MAX
\ A row holds pid (zero when empty), rights, generation, exit status and exit reason.
CREATE PF-TABLE PF-SLOTS 14 * ALLOT  PF-TABLE PF-SLOTS 14 * ERASE

: PF-ROW ( slot -- row ) 14 * PF-TABLE + ;
: PF-RIGHTS? ( rights -- f ) PF-ALL 1+ U< ;
: PF-LIVE ( fd -- row | 0 )
  DUP 0 > 0= IF DROP 0 EXIT THEN
  DUP F AND PF-ROW SWAP 4 RSHIFT OVER 8 + @ =
  OVER @ 0= 0= AND IF EXIT THEN DROP 0 ;
: PF-ISSUE ( pid rights row -- generation )
  DUP >R 4 + ! R@ !
  0 R@ C + ! 0 R@ 10 + !
  R> DUP 8 + @ 1+ DUP ROT 8 + ! ;

: PF-NEW ( pid rights -- fd | 0 )
  OVER 0 > OVER PF-RIGHTS? AND 0= IF 2DROP 0 EXIT THEN
  PF-SLOTS FOR
    PF-SLOTS R@ - PF-ROW DUP @ 0= OVER 8 + @ PF-GEN-MAX U< AND IF
      PF-ISSUE 4 LSHIFT PF-SLOTS R@ - OR R> DROP EXIT
    THEN DROP
  NEXT 2DROP 0 ;
: PF-GET ( fd required-rights -- pid | 0 )
  DUP PF-RIGHTS? 0= IF 2DROP 0 EXIT THEN
  SWAP PF-LIVE ?DUP IF
    OVER OVER 4 + @ AND ROT = IF @ ELSE DROP 0 THEN
  ELSE DROP 0 THEN ;
: PF-DUP ( fd rights -- fd' | 0 )
  OVER >R DUP >R PF-GET ?DUP IF
    R> PF-NEW ?DUP IF
      DUP PF-LIVE R> PF-LIVE C + SWAP C + 8 MOVE
    ELSE R> DROP 0 THEN
  ELSE R> R> 2DROP 0 THEN ;
: PF-CLOSE ( fd -- flag )
  PF-LIVE ?DUP IF DUP 0 SWAP ! 4 + 0 SWAP ! -1 ELSE 0 THEN ;
: PF-COUNT ( -- n )
  0 PF-SLOTS FOR PF-SLOTS R@ - PF-ROW @ IF 1+ THEN NEXT ;

: PF-EXIT ( status reason pid -- )
  DUP 0 > 0= IF 2DROP DROP EXIT THEN
  PF-SLOTS FOR
    PF-SLOTS R@ - PF-ROW 2DUP @ = IF
      >R OVER R@ 10 + ! ROT DUP R@ C + ! ROT ROT R> DROP
    ELSE DROP THEN
  NEXT 2DROP DROP ;
: PF-STATUS ( fd -- status reason )
  DUP PF-OBSERVE PF-GET IF PF-LIVE DUP C + @ SWAP 10 + @ ELSE DROP 0 -1 THEN ;
