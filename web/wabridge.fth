\ Browser Wasm on ARM64. Each instance owns the global slots, linear
\ memory and table. Modules share decoded code and native word handles.
\ An export and all its internal calls run on a single stack. A JS import
\ can reenter with a fresh stack. Save offsets only, never addresses.
\ Load after dom.fth and wadecode.fth in the page, before domcanvas.fth.
HEX NATIVE-ON
VARIABLE WB-STACK VARIABLE WB-DEPTH VARIABLE WB-VALUES VARIABLE WB-SLOTS
VARIABLE WB-BASE VARIABLE WB-CBASE VARIABLE WB-ID VARIABLE WB-RESULTS
VARIABLE WB-MAP VARIABLE WB-ROOM VARIABLE WB-TABLE VARIABLE WB-LENGTH
VARIABLE WB-AHEAD VARIABLE WB-FLAGS VARIABLE WB-TARGET VARIABLE WB-ARGS
VARIABLE WB-RET VARIABLE WB-XT VARIABLE WB-EXIT VARIABLE WB-TAIL
VARIABLE WB-DECODED VARIABLE WB-CALLS VARIABLE WB-NATIVES VARIABLE WB-HOSTS
VARIABLE WB-WORDS VARIABLE WB-WORD VARIABLE WB-USED VARIABLE WB-RUNS
CREATE WB-WORDLIST 1000 4 * ALLOT
: WB-CLEAR 0 WB-DECODED ! 0 WB-CALLS ! 0 WB-NATIVES ! 0 WB-HOSTS ! 0 WB-RUNS ! ;
: WB-RESET 0 WB-WORDS ! 0 WB-USED ! WB-CLEAR ;
' WB-RESET +LIB

\ Module cache in a private typed array. First cell is the byte offset
\ of free space, then (offset, records, locals) per function. Only commit
\ after both passes. A resize between calls preserves every offset.
: WB-DESC ( index -- desc )
  DUP WF-FUNC# @ U< WX-CHECK C * WB-MAP @ 4 + + ;
: WB-TYPE ( type -- desc )
  DUP WA-NT @ U< WX-CHECK 4 LSHIFT WA-TYPES @ + ;
: WB-SIG ( index -- type )
  DUP WF-FUNC# @ U< WX-CHECK 4 * WF-TYPEIDS @ + @ ;
: WB-BODY ( index -- addr bytes )
  DUP WF-NF @ U< 0= WX-CHECK WF-NF @ - 8 * WF-RANGES @ +
  DUP @ SWAP 4 + @ DUP WF-MOD# @ WA-U> 0= WX-CHECK
  OVER OVER U< WX-CHECK OVER - SWAP WF-MOD @ + SWAP ;
: WB-FIXUP ( -- )
  WD-BASE @ WD-COUNT @ FOR
    DUP @ 23 25 WITHIN IF
      DUP 4 + @ DUP WM-G# @ U< WX-CHECK WB-FLAGS @ + C@ 7F AND 7F = 1 AND OVER 8 + !
    THEN 20 +
  NEXT DROP ;
\ Compile a whole caller even if its callees are too large to inline.
\ A private header records the validated entry, local count, signature,
\ global count and descriptor offsets. Only a handle reaches the cache.
: WB-BUILD ( index -- handle )
  WB-WORDS @ 1000 U< WF-ASSERT
  WF-SEPARATE
  CODE> @ 3 + -4 AND DUP >R 18 + WF-SITES @ 4 * +
  DUP WF-BYTES + DUP 200000 + CODE-END @ WA-U> 0= WF-ASSERT
  DUP R@ - WB-USED @ + DUP 400000 U< WF-ASSERT WB-USED ! CODE> !
  DUP R@ ! WF-PUBLISH WF-SITES @ R@ 4 + !
  WF-SLOTS @ R@ 8 + ! WF-PARAMS @ R@ C + !
  WF-RESULTS @ R@ 10 + ! WF-G# @ R@ 14 + !
  WF-OFFSETS R@ 18 + WF-SITES @ 4 * WA-BYTES
  R> WB-WORDS @ 4 * WB-WORDLIST + !
  WB-WORDS @ 80000000 OR 1 WB-WORDS +! ;
: WB-DECODE ( index -- ready )
  DUP WB-DESC >R R@ @ IF DROP R> DROP -1 EXIT THEN
  WF-BUSY @ 0= IF
    DUP ['] WB-BUILD CATCH ?DUP IF
      DUP -456 = 0= IF THROW THEN 2DROP
    ELSE R> ! DROP -1 EXIT THEN
  THEN
  WB-BODY WD-MEASURE WB-MAP @ @ +
  DUP WB-ROOM @ WA-U> IF WB-STACK @ 4 + ! R> DROP 0 EXIT THEN
  WB-MAP @ DUP @ + WD-WRITE WB-FIXUP
  WD-LOCALS @ R@ 8 + ! WD-COUNT @ WD-EXTRA @ + R@ 4 + !
  WB-MAP @ @ R> ! WB-MAP @ ! 1 WB-DECODED +! -1 ;
: WB-CODE ( -- )
  WB-ID @ WB-DESC DUP @ DUP 0< IF
    NIP 7FFFFFFF AND DUP WB-WORDS @ U< WX-CHECK
    4 * WB-WORDLIST + @ DUP WB-WORD ! 14 + @ WM-G# @ = WX-CHECK EXIT
  THEN
  0 WB-WORD ! DUP WB-ROOM @ U< WX-CHECK
  DUP WB-MAP @ + WX-CODE !
  WB-ROOM @ SWAP - 5 RSHIFT SWAP 4 + @
  DUP WX-SIZE ! SWAP WA-U> 0= WX-CHECK ;

\ 32-byte header, 256 call frames, 4096 control records, then values.
: WB-BOUNDS ( -- )
  WB-BASE @ WB-SLOTS @ WA-U> 0= WX-CHECK
  WB-SLOTS @ WB-BASE @ - WX-CAP !
  WB-VALUES @ WB-BASE @ 4 LSHIFT + WX-VAL !
  WB-CBASE @ 1000 WA-U> 0= WX-CHECK
  1000 WB-CBASE @ - WX-MAX !
  WB-STACK @ 2020 + WB-CBASE @ 4 LSHIFT + WX-CTRL ! ;
: WB-FRAME ( -- addr )
  WB-DEPTH @ DUP 1- 100 U< WX-CHECK 5 LSHIFT WB-STACK @ + ;
: WB-SAVE ( -- )
  WB-FRAME >R WB-ID @ R@ ! WX-PC @ R@ 4 + !
  WB-BASE @ R@ 8 + ! WX-LOC @ R@ C + !
  WX-SP @ R@ 10 + ! WB-CBASE @ R@ 14 + !
  WX-FP# @ R@ 18 + ! WB-RESULTS @ R> 1C + ! ;
: WB-LOAD ( -- )
  WB-FRAME >R R@ @ WB-ID ! R@ 4 + @ WX-PC !
  R@ 8 + @ WB-BASE ! R@ C + @ WX-LOC !
  R@ 10 + @ WX-SP ! R@ 14 + @ WB-CBASE !
  R@ 18 + @ WX-FP# ! R> 1C + @ WB-RESULTS !
  WB-BOUNDS WB-CODE
  WB-WORD @ WX-FP# @ 0= 0= AND IF WX-LOC @ 3E = WX-CHECK THEN
  WX-SP @ WX-LOC @ U< 0= WX-CHECK WX-SP @ WX-CAP @ WA-U> 0= WX-CHECK
  WX-FP# @ WX-MAX @ WA-U> 0= WX-CHECK ;
: WB-POP ( -- )
  -1 WB-DEPTH +! WB-DEPTH @ IF WB-LOAD THEN ;
: WB-RETURN ( -- )
  WX-SP @ WX-LOC @ - WB-RESULTS @ U< 0= WX-CHECK
  WB-RESULTS @ ?DUP IF
    DUP WX-SP @ SWAP - WX-SLOT WX-VAL @ ROT 4 LSHIFT WA-BYTES
  THEN
  WB-POP ;

\ Resolve a function once, without baking an absolute address into the
\ program. WB-EXIT is -1 for normal dispatch, -2..-5 for storage requests,
\ or the import number for a host call.
: WB-PREP ( index -- ready )
  DUP WB-TARGET ! DUP WB-SIG WB-TYPE DUP @ WB-ARGS ! 4 + @ WB-RET !
  WB-ARGS @ 10000 U< WB-RET @ 10000 U< AND WX-CHECK
  0 WB-XT ! DUP WF-NF @ U< IF DROP -1 EXIT THEN
  WF-BUSY @ 0= IF DUP 4 * WB-AHEAD @ + @ ?DUP IF
    WB-XT ! DROP -1 EXIT THEN THEN
  WB-DECODE DUP 0= IF -5 WB-EXIT ! THEN ;
: WB-NATIVE ( -- )
  WB-XT @ 7FFFFFFF AND DUP WF-COUNT @ U< WX-CHECK 10 * WF-HANDLES + WF-ENTRY !
  WF-ENTRY @ C + @ WM-G# @ = WX-CHECK
  WF-ENTRY @ 4 + @ WB-ARGS @ = WB-RET @ 2 U< AND WX-CHECK
  0 WF-LOCALS WF-ENTRY @ 8 + @ 4 * WM-FILL
  WB-ARGS @ FOR WX-TAKE R@ 1- 4 * WF-LOCALS + ! NEXT
  1 WB-NATIVES +! WM-APPLY WB-RET @ IF WX-PUT ELSE DROP THEN ;
: WB-REQUEST ( args results -- )
  >R WX-SP @ WX-LOC @ - OVER U< 0= WX-CHECK
  NEGATE WX-SP +! WX-SP @ WB-BASE @ + 4 * 4808 + WB-STACK @ 8 + !
  R> WX-SP +! WX-SP @ WX-CAP @ WA-U> 0= WX-CHECK ;
\ The packed ARM64 activation occupies the first 62 vector slots of its
\ own frame. Values below it belong to the caller, above it to children.
: WB-PARAM ( i -- )
  DUP WX-SLOT WA-V@ ROT 8 * 158 + WX-VAL @ + WA-V! ;
: WB-ENTER ( -- )
  WX-CAP @ 3E U< 0= WX-CHECK
  WB-WORD @ C + @ WB-ARGS @ = WX-CHECK
  WB-WORD @ 10 + @ WB-RET @ = WX-CHECK
  \ The source stride is 16, the destination stride is 8 with offset
  \ 344. Work outwards from the intersection to preserve unread slots.
  WB-ARGS @ 2B MIN DUP FOR R@ 1- WB-PARAM NEXT
  BEGIN DUP WB-ARGS @ U< WHILE DUP WB-PARAM 1+ REPEAT DROP
  0 WX-VAL @ WB-WORD @ 8 + @ 4 * WM-FILL
  3E WX-LOC ! 3E WX-SP ! 1 WX-FP# ! 0 WX-PC !
  WB-RET @ WB-RESULTS ! 1 WB-RUNS +! ;
: WB-PUSH ( -- )
  WB-TAIL @ 0= IF
    WB-DEPTH @ 100 U< WX-CHECK
    WX-SP @ WB-ARGS @ - DUP WB-RET @ + WX-SP !
    WX-SP @ WX-CAP @ WA-U> 0= WX-CHECK
    WB-DEPTH @ IF WB-SAVE THEN
    WB-BASE +! WX-FP# @ WB-CBASE +! 1 WB-DEPTH +!
  THEN
  WB-BOUNDS WB-TARGET @ WB-ID ! WB-CODE
  WB-WORD @ IF WB-ENTER EXIT THEN
  WB-ID @ WB-DESC 8 + @ DUP 10000 WA-U> 0= WX-CHECK
  WB-ARGS @ + DUP WX-CAP @ WA-U> 0= WX-CHECK DUP WX-LOC ! WX-SP !
  WX-LOC @ WB-ARGS @ - ?DUP IF 2* >R 0 0 WB-ARGS @ WX-SLOT R> WA-VFILL THEN
  WB-RET @ WB-RESULTS ! 0 WX-PC ! 1 WX-FP# !
  0 WX-FRAME DUP >R 0 0 R> 2 WA-VFILL DUP WX-LOC @ SWAP ! 8 + WB-RET @ 10 LSHIFT SWAP !
  1 WB-CALLS +! ;
: WB-INVOKE ( tail -- )
  WB-TAIL ! WX-SP @ WX-LOC @ - WB-ARGS @ U< 0= WX-CHECK
  WB-TAIL @ IF
    WB-RET @ WB-RESULTS @ = WX-CHECK
    WB-ARGS @ ?DUP IF DUP WX-SP @ SWAP - WX-SLOT WX-VAL @ ROT 4 LSHIFT WA-BYTES THEN
    0 WX-LOC ! WB-ARGS @ WX-SP ! 0 WX-FP# !
  THEN
  WB-XT @ IF WB-NATIVE EXIT THEN
  WB-TARGET @ WF-NF @ U< IF
    WB-ARGS @ WB-RET @ WB-REQUEST WB-TARGET @ WB-EXIT ! 1 WB-HOSTS +! EXIT
  THEN WB-PUSH ;
: WB-ELEMENT ( type slot -- index )
  DUP WB-LENGTH @ U< WX-CHECK
  4 * WB-TABLE @ + @ DUP WB-SIG ROT WB-TYPE 8 + @ = WX-CHECK ;
: WB-INDIRECT ( -- index )
  WX-B @ 0= WX-CHECK WX-A @ WX-PEEK @ WB-ELEMENT ;
: WB-CALL ( op -- )
  DUP 1 AND IF WB-INDIRECT ELSE WX-A @ THEN
  WB-PREP 0= IF DROP -1 WX-PC +! EXIT THEN
  DUP 1 AND IF WX-POP DROP THEN 2 AND WB-INVOKE ;
: WB-SITE ( -- descriptor )
  WX-PC @ 1- DUP WB-WORD @ 4 + @ U< WX-CHECK
  4 * WB-WORD @ 18 + + @ WB-WORD @ @ + ;
: WB-DISPATCH ( -- )
  WB-SITE DUP @ DUP 3FFFFFFF AND SWAP 0< IF WX-VAL @ 110 + @ WB-ELEMENT THEN
  WB-PREP 0= IF DROP 2 WX-FP# ! EXIT THEN
  DUP @ 40000000 AND >R
  DUP 4 + @ WB-ARGS @ = WX-CHECK 8 + @ WX-VAL @ +
  3E WX-SP ! WB-ARGS @ FOR DUP WA-V@ WX-PUSH WA-V! 8 + NEXT DROP
  1 WX-FP# ! R> WB-INVOKE ;
: WB-RESUME ( entry -- result reason )
  WM-BASE @ WM-SIZE @ WX-VAL @ 100 + WA-V! WM-G @ WX-VAL @ 150 + !
  BEGIN
    -1 400 WX-VAL @ 108 + WA-V!
    WX-VAL @ SWAP EXECUTE WX-VAL @ 108 + @ DUP 2 =
  WHILE DROP WB-WORD @ @ + WATCH REPEAT
  0 WX-VAL @ 100 + ! 0 WX-VAL @ 150 + ! ;
: WB-EXECUTE ( -- )
  WX-FP# @ 2 = IF WB-DISPATCH EXIT THEN
  WX-PC @ IF
    WB-SITE WX-SP @ 3E > IF 3E WX-SLOT WA-V@ WA-2PICK 8 + @ WX-VAL @ + WA-V! THEN C +
  ELSE WB-WORD @ @ THEN WB-RESUME
  DUP -1 = IF 2DROP WB-POP EXIT THEN
  DUP 1 = IF DROP WX-PC ! 3E WX-SP ! WB-DISPATCH EXIT THEN
  DUP 0= IF WM-ACCESS-BOUNDS THEN
  DUP -2 = IF S" integer divide by zero" WASM-TRAP THEN
  DUP -3 = IF S" integer overflow" WASM-TRAP THEN
  -4 = IF S" Unaligned WebAssembly atomic access" WASM-TRAP THEN
  S" unreachable" WASM-TRAP ;
: WB-STEP ( -- )
  WB-WORD @ IF WB-EXECUTE EXIT THEN
  WX-ADVANCE WX-NEXT
  DUP 10 14 WITHIN IF WB-CALL EXIT THEN
  DUP 40 = IF DROP 1 1 WB-REQUEST -2 WB-EXIT ! EXIT THEN
  DUP 0FC08 0FC0A WITHIN IF
    WX-A @ WB-STACK @ C + ! 0FC08 = IF 3 0 WB-REQUEST -3 ELSE -4 THEN WB-EXIT ! EXIT
  THEN WX-STEP ;

: WB-BIND ( -- )
  1 WM-WORDS DUP 4808 WA-U> WX-CHECK 4808 - 2 RSHIFT WB-SLOTS !
  DUP WB-STACK ! 12020 + WB-VALUES !
  2 WM-WORDS DUP 0= 0= WX-CHECK 4 * WB-ROOM ! WB-MAP !
  3 WM-VIEW WM-SIZE ! WM-BASE !
  4 WM-WORDS DUP 1000000 U< WX-CHECK WF-FUNC# ! WF-TYPEIDS !
  5 WM-WORDS DUP 1 AND 0= WX-CHECK 1 RSHIFT DUP WF-FUNC# @ WA-U> 0= WX-CHECK
  WF-FUNC# @ SWAP - WF-NF ! WF-RANGES !
  6 WM-WORDS DUP 3 AND 0= WX-CHECK 2 RSHIFT WA-NT ! WA-TYPES !
  7 WM-VIEW WM-G# ! WB-FLAGS !
  8 WM-WORDS WB-LENGTH ! WB-TABLE !
  9 WM-WORDS WF-FUNC# @ = WX-CHECK WB-AHEAD !
  A WM-WORDS WM-G# @ = WX-CHECK WM-G !
  B WM-WORDS DUP WM-G# @ 4 * = WX-CHECK 2 RSHIFT WX-G# ! WX-GL !
  C WM-VIEW WF-MOD# ! WF-MOD ! WX-CONTEXT!
  D WM-VIEW DUP WA-NT @ = WX-CHECK WF-TYPE# ! WF-SIGS !
  WB-FLAGS @ WF-GT ! WM-G# @ WF-G# ! -1 WF-INDEXED ! -1 WF-HAS-MEM !
  WB-MAP @ @ DUP WF-FUNC# @ C * 4 + U< 0= WX-CHECK WB-ROOM @ WA-U> 0= WX-CHECK ;
: WB-BEGIN ( -- )
  WB-BIND -1 WB-EXIT !
  0 WF-INTEGER DUP -1 = IF
    DROP WB-STACK @ @ WB-DEPTH ! WB-LOAD EXIT
  THEN
  DUP WF-NF @ U< 0= WX-CHECK
  0 WB-DEPTH ! 0 WB-BASE ! 0 WB-CBASE ! WB-BOUNDS 0 WX-FP# ! 0 WX-LOC !
  WB-PREP IF
    WB-ARGS @ DUP WX-CAP @ WA-U> 0= WX-CHECK WX-SP ! 0 WB-INVOKE
  THEN ;
: WB-LOOP ( -- )
  BEGIN WX-QUOTA FOR
    WB-EXIT @ -1 <> WB-DEPTH @ 0= OR IF R> DROP EXIT THEN
    WX-FP# @ IF WB-STEP ELSE WB-RETURN THEN
  NEXT WATCH AGAIN ;
: WB-RUN ( -- )
  WB-BEGIN WB-LOOP WB-DEPTH @ DUP WB-STACK @ ! IF WB-SAVE THEN ;
: X-WASM-RUN ( -- v )
  ['] WB-RUN CATCH ?DUP IF
    DUP -456 = IF DROP S" Invalid WebAssembly body" JS-RANGEERROR THEN THROW
  THEN WB-EXIT @ INT>V ; E M: wasmRun
NATIVE-OFF DECIMAL
