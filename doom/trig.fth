\ trig.fth: sines, tangents and arc tangents: the tables of tables.c, to the bit.
\ They were made with a pi of 3.141592657 and angles rounded to float, so the same
\ is done here, in doubles: SIN-TAN and ARCTAN are machine code.
HEX
\ --- tables: TABLE gives out the room from SCRATCH up ---
VARIABLE ROOM  SCRATCH ROOM !
: TABLE    ( bytes "name" -- ) ROOM @ CONSTANT  ROOM +!
  ROOM @ CODE-SPACE U< 0= IF S" scratch full" ERROR-HOOK THEN ;
A000 TABLE SINES   4000 TABLE TANGENTS   2004 TABLE ARCTANGENTS
\ Fine angles are 2000 to the turn. FINESINE goes a quarter further, for the cosine,
\ and the tangent starts at -90 degrees: fixed = tan( index - 800 )
: FINESINE    ( angle>>13h -- fixed ) 4 * SINES + @ ;
: FINECOSINE  ( angle>>13h -- fixed ) 800 + FINESINE ;
: FINETANGENT ( angle>>13h -- fixed ) FFF AND 4 * TANGENTS + @ ;
: TANTOANGLE  ( 0..800 -- angle )     4 * ARCTANGENTS + @ ;
: TRIG-INIT
  FPU-ON
  2800 FOR R@ 2* 1-  SIN-TAN DROP  R@ 1- 4 * SINES + !  NEXT
  1000 FOR R@ 2* 1001 -  SIN-TAN NIP  R@ 1- 4 * TANGENTS + !  NEXT
  801  FOR R@ 1- ARCTAN  R@ 1- 4 * ARCTANGENTS + !  NEXT ;
TRIG-INIT

\ --- angles ---
: SLOPE>ANGLE ( a b -- angle ) \ of a/b, both positive, at most 45 degrees
  DUP 200 U< IF 2DROP 800 ELSE 8 RSHIFT SWAP 3 LSHIFT SWAP U/ DUP 800 U< 0= IF DROP 800 THEN THEN
  TANTOANGLE ;
: NOT       -1 XOR ;
: ANGLE-OF  ( dx dy -- angle )
  2DUP OR 0= IF DROP EXIT THEN
  OVER 0< >R  DUP 0< >R  ABS SWAP ABS                    \ |dy| |dx|, signs on the return stack
  2DUP < IF SLOPE>ANGLE  R> R> IF 0= IF NOT THEN 80000000 + ELSE IF NEGATE THEN THEN
  ELSE SWAP SLOPE>ANGLE  R@ R> R> = IF SWAP NOT SWAP THEN IF C0000000 ELSE 40000000 THEN + THEN ;
: P>ANGLE2  ( x1 y1 x2 y2 -- angle ) ROT - >R SWAP - R> ANGLE-OF ;
