\ see.fth: SEE word shows a compiled definition. >n is a branch, in cells.
HEX
: .XT     ( xt -- )
  LATEST @ BEGIN DUP IF 2DUP 4 + @ = 0= ELSE 0 THEN WHILE @ REPEAT
  ?DUP IF .ID DROP ELSE U. THEN ;
: STRING? ( ip -- f ) \ a string is a branch over it to LIT address
  DUP @ DUP @ 1 = SWAP 4 + @ ROT 4 + = AND ;
VARIABLE FAR                \ last branch target; an EXIT before it is not the end
: SEE
  ' DUP 40 < IF ." opcode " . EXIT THEN  0 FAR !
  BEGIN
    DUP @ SWAP 4 + SWAP     \ ( ip cell )
    DUP 5 = IF ." machine code " 2DROP EXIT THEN
    DUP 1 = IF DROP DUP @ . 4 + ELSE
    DUP 2 4 WITHIN IF
      OVER STRING? IF
        DROP 22 EMIT DUP 4 + OVER @ C + @ TYPE 22 EMIT SPACE @ 10 +
      ELSE
        .XT DUP @ DUP FAR @ MAX FAR !  OVER - 4 / 3E EMIT . 4 +
      THEN
    ELSE DUP .XT 0= OVER FAR @ > AND IF DROP EXIT THEN THEN THEN
  AGAIN ;
DECIMAL
