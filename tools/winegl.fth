\ Optional phone probe after NP-START. WQ-TIME uses Wine's encoder, then
\ presents a textured quad on the Adreno. Only the two verified layouts,
\ identity transforms, opaque white vertices and a 2x1 RGBA texture.
HEX NATIVE-OFF
CREATE WQ-BATCH 200 ALLOT  CREATE WQ-TEX 8 ALLOT
CREATE WQ-UNIT 40 ALLOT  WQ-UNIT 40 ERASE
3F800000 WQ-UNIT ! 3F800000 WQ-UNIT 14 + !
3F800000 WQ-UNIT 28 + ! 3F800000 WQ-UNIT 3C + !
VARIABLE WQ-IMAGE VARIABLE WQ-STRIDE VARIABLE WQ-COUNT
: WQ-NEED 0= IF S" Unsupported Wine quad" ERROR THEN ;
: WQ-GET ( command u dst n -- )
  >R >R S" ASK-FRESH" WEB-RUN NP-BOX @ S" BOX-ASKS" WEB-RUN WQ-NEED
  S" BOX-ASKED" WEB-RUN 10 + @
  R> R> >R OVER S" P-WASM" WEB-RUN - 20000000 R@ - SWAP U< 0= WQ-NEED
  R> NP-BOX @ BOX> WQ-NEED ;
: WQ-VALID ( -- )
  WQ-BATCH @ 1E8 = WQ-BATCH 4 + @ 10000 = AND WQ-BATCH 8 + @ 4 = AND IF
    4C WQ-STRIDE ! 6 WQ-COUNT !
  ELSE
    WQ-BATCH @ 1F0 = WQ-BATCH 4 + @ 10009 = AND WQ-BATCH 8 + @ 9 = AND WQ-NEED
    74 WQ-STRIDE ! 4 WQ-COUNT !
  THEN
  WQ-BATCH C + @ 0= WQ-NEED WQ-BATCH 10 + @ 0= WQ-NEED
  WQ-BATCH 14 + @ WQ-COUNT @ WQ-STRIDE @ * = WQ-NEED
  WQ-BATCH 18 + @ 20 = WQ-NEED WQ-BATCH 1C + @ 1 = WQ-NEED
  WQ-BATCH 20 + WQ-COUNT @ FOR
    DUP 38 + @ 3F800000 = WQ-NEED
    DUP C + 4 FOR DUP @ 3F800000 = WQ-NEED 4 + NEXT DROP
    DUP 9 FOR DUP @ 7FFFFFFF AND 3F800000 SWAP U< 0= WQ-NEED 4 + NEXT DROP
    WQ-STRIDE @ +
  NEXT DROP ;
: WQ-SETUP
  S" : WQ-ADDR PARSE-NAME JS-RUN IF JS> V>INT WASM-AT @ + 6B00010 ! REPLIED ELSE JDROP THEN ;" NP-BOX @ S" GIVE" WEB-RUN
  S" /web/winegl.js" RESOLVE FETCH NP-JS
  S" globalThis.wg=wineGL(e,host.memory);wg.setup(true)" NP-JS
  S" WQ-ADDR wg.tex()" WQ-TEX 8 WQ-GET ;
: WQ-DRAW ( flip -- )
  IF S" WQ-ADDR wg.encodeArrays(true)" ELSE S" WQ-ADDR wg.encodeArrays(false)" THEN
  WQ-BATCH 1F0 WQ-GET WQ-VALID ;
: WQ-INIT
  GPU-OPEN WQ-NEED 2 1 1 30 IMAGE DUP WQ-NEED WQ-IMAGE !
  WQ-TEX 0 WQ-IMAGE @ LEVEL 2DROP DROP 8 MOVE ;
CREATE WQ-INDICES 0 , 1 , 2 , 0 , 2 , 3 ,
: WQ-RENDER
  0 CLEAR SHADED WQ-UNIT PLACE
  WQ-IMAGE @ USE 0C0 FRESH DUP WQ-NEED DUP MESH
  WQ-BATCH 20 + WQ-COUNT @ FOR
    2DUP SWAP C MOVE 2DUP 1C + SWAP C + 8 MOVE
    OVER 1C + -1 SWAP ! WQ-STRIDE @ + SWAP 20 + SWAP
  NEXT 2DROP
  18 FRESH DUP WQ-NEED DUP 6 FOR
    WQ-COUNT @ 6 = IF 6 R@ - ELSE 6 R@ - 4 * WQ-INDICES + @ THEN OVER ! 4 +
  NEXT DROP 6 BATCH ;
: WQ-FRAME WQ-RENDER NEXT-SHOWN WQ-NEED ;
: WQ-SHOW 78 FOR WQ-FRAME NEXT ;
: WQ-RATE WQ-VALID WQ-INIT TICKS >R ['] WQ-SHOW OWN
  TICKS R> - DECIMAL . HZ . HEX ;
\ Read the same 1080x1920 RGB draw back from a GPU-accessible target.
: WQ-RGB ( addr -- rgb )
  DUP C@ 10 LSHIFT OVER 1+ C@ 8 LSHIFT OR SWAP 2 + C@ OR ;
: WQ-READ
  WQ-VALID WQ-INIT 600000 ROOM-FOR DUP WQ-NEED FFF + -1000 AND
  DUP ORIGIN + 20A6 GPU-SAY WQ-RENDER GPU-SYNC WQ-NEED
  CC0 3C0 * + DUP 32A + WQ-RGB . 97E + WQ-RGB . ;
: WQ-LIVE 6 FOR R@ 1 AND WQ-DRAW WQ-FRAME NEXT ;
: WQ-TIME WQ-INIT TICKS >R ['] WQ-LIVE OWN TICKS R> - DECIMAL . HZ . HEX ;
\ Early PE startup checks for a local executable. Initialize once.
: WQ-FIRST
  S" globalThis.step=n=>{e.run(n);return [e.get_eip(),e.get_esp(),e.get_eax(),e.get_ecx(),e.get_edx(),e.get_yield_reason()].join()};e.init_dx_com_thunks();step(1)" NP-JS ;
: WQ-START NP-START WQ-FIRST ;
: WQ-PACK
  NP-PREPARE
  S" /web/winefiles.js" RESOLVE FETCH NP-JS
  S" fetch('pack.bin').then(r=>r.arrayBuffer()).then(b=>globalThis.pack=b);0" NP-JS NP-ANSWER
  S" mountStartup(wineFiles(host,()=>globalThis.e),pack);pack.byteLength" NP-JS
  NP-LINK WQ-FIRST ;
: WQ-STEP S" step(128)" NP-JS ;
