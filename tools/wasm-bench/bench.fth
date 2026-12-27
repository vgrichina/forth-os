\ The same script runs in a phone WASM-BOX and the ARM emulator.
\ Supply the unmodified kernels.wasm bytes to KB-LOAD. All arguments
\ and results are i32. Timing excludes preparation and compilation.
HEX NATIVE-ON
CREATE KB-MEM 10000 ALLOT
CREATE KB-ARGS 10 ALLOT
CREATE KB-TABLE 40 ALLOT
VARIABLE KB-MODULE VARIABLE KB-START VARIABLE KB-VALUE
VARIABLE KB-N VARIABLE KB-REPS VARIABLE KB-ID
: KB-ENTRY ( index -- a ) 8 * KB-TABLE + ;
: KB-XT ( index -- xt ) KB-ENTRY @ ;
: KB-COMPILE ( index -- )
  \ Place every entry on the same 64-byte boundary after its 24-byte header.
  HERE 18 + NEGATE 3F AND ALLOT
  DUP KB-ENTRY >R DUP KB-MODULE @ SWAP TICKS KB-START ! WASM-FUNCTION
  TICKS KB-START @ - SWAP DUP 3F AND 0= WF-ASSERT R@ ! WF-BYTES R> 4 + !
  CR ." CODE " SWAP U. WF-BYTES U. U. CR ;
: KB-LOAD ( module bytes -- )
  WASM-INSTANCE KB-MODULE ! 8 FOR 8 R@ - KB-COMPILE NEXT ;
: KB-DUMP ( index -- )
  DUP KB-ENTRY DUP @ SWAP 4 + @ 4 / FOR
    CR ." ARM " OVER U. DUP @ U. 4 +
  NEXT 2DROP CR ;
: KB-DUMPS 8 FOR 8 R@ - KB-DUMP NEXT ;
: KB-! ( x offset -- ) KB-MEM + ! ;
: KB-INIT
  KB-MEM 10000 ERASE
  11 204 KB-! 87654321 208 KB-!
  0 400 KB-! 200 404 KB-! 200 408 KB-! 204 40C KB-!
  1 410 KB-! 200 414 KB-! 200 418 KB-! 208 41C KB-!
  2 420 KB-! 400 424 KB-!
  0 480 KB-! 100 484 KB-! 1 488 KB-! 200 48C KB-!
  2 490 KB-! 0 494 KB-! 480 498 KB-!
  2000 FOR R@ 1- DUP 11 * 4 + SWAP 2* KB-MEM + 800 + 2DUP C! SWAP 8 RSHIFT SWAP 1+ C! NEXT
  1000 FOR R@ 1- DUP 3F AND 11 LSHIFT 3F800000 OR
    SWAP 8 * 5000 + DUP 3FA00000 SWAP 4 + KB-! KB-! NEXT
  10 FOR R@ 1- DUP 20 * 0D000 + >R
    DUP 1+ F AND 20 * 0D000 + R@ KB-!
    204 R@ 8 + KB-! 208 R@ C + KB-!
    DUP 7 AND R@ 10 + KB-! 3 * R> 14 + KB-!
  NEXT ;
: KB-PARAM ( base count -- ) DUP KB-N ! KB-ARGS 4 + ! KB-ARGS ! ;
: KB-SET ( id -- )
  DUP KB-ID ! 11 KB-ARGS 8 + ! 87654321 KB-ARGS C + !
  DUP 3 U< IF IF 480 ELSE 400 THEN 10000 KB-PARAM EXIT THEN
  DUP 3 = IF DROP 0 800 KB-PARAM 0 KB-ARGS 8 + ! 2000 DUP KB-N ! KB-ARGS C + ! EXIT THEN
  DUP 6 = IF DROP 5000 1000 KB-PARAM EXIT THEN
  7 = IF 0D000 ELSE 12345678 THEN 10000 KB-PARAM ;
\ See reference.s. This arithmetic control has no watchdog.
CODE KB-ARM
  28C106E0 B84046E2 340000A1 0B000042 4A160042 71000421 54FFFFA1 2A0203F6 ;
\ CODE can use a different area from HERE. Copy the position-independent
\ control to an aligned entry so its inner loop starts 16 bytes into the
\ same cache line on every run. Time and dump that exact copy.
: KB-ALIGNED
  ['] KB-ARM DUP 24 + @ D65F03C0 = WF-ASSERT
  HERE NEGATE 3F AND ALLOT HERE 28 ALLOT
  DUP >R 28 MOVE R@ HERE WF-SYNC R> ;
KB-ALIGNED CONSTANT KB-ARM-XT
: KB-FORTH ( -- n ) 12345678 10000 FOR 11 + 87654321 XOR NEXT ;
\ These two leaf controls have one RET apiece. Include their NATIVE
\ headers so all phone listings have the same origin.
: KB-CONTROL ( xt id -- )
  OVER @ ['] NATIVE = WF-ASSERT
  CR ." ALIGN " DUP U. OVER 3F AND U. CR SWAP
  40 FOR CR ." ARM " OVER U. DUP @ DUP U. D65F03C0 = IF
    R> DROP 2DROP CR EXIT THEN 4 +
  NEXT 2DROP WF-REJECT ;
: KB-CONTROLS KB-ARM-XT 8 KB-CONTROL ['] KB-FORTH 9 KB-CONTROL ;
: KB-ONE ( -- result )
  12345678 200 KB-!
  KB-ID @ DUP 8 = IF DROP 12345678 10000 11 87654321 KB-ARM-XT EXECUTE EXIT THEN
  DUP 9 = IF DROP KB-FORTH EXIT THEN
  KB-XT >R KB-ARGS R@ C - @ KB-MEM 10000 R> WASM-RUN ;
: KB-CHECK
  8 FOR 8 R@ - DUP KB-SET CR ." CHECK " U. KB-ONE U. KB-MEM 200 + @ U. CR NEXT ;
: KB-RUN ( id -- )
  KB-SET KB-ONE KB-VALUE !
  40000 KB-N @ / KB-REPS !
  TICKS KB-START !
  KB-REPS @ FOR KB-ONE KB-VALUE @ = WF-ASSERT NEXT
  TICKS KB-START @ - CR ." RUN " KB-ID @ U. KB-N @ U. KB-REPS @ U.
  U. HZ U. KB-VALUE @ U. CR ;
: KB-ALL ( reverse -- ) A FOR DUP IF R@ 1- ELSE A R@ - THEN KB-RUN NEXT DROP ;
NATIVE-OFF
