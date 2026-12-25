\ Headless PE startup fixture. Unimplemented Wine imports return zero.
HEX NATIVE-ON
: WINE-STUB ( index slots argc results -- ) NIP 4 LSHIFT WR-ZERO DROP ;
' WINE-STUB 'WASM-HOST !
: WINE-GET ( a u -- x ) WASM-CALL WASM-RESULT ;
: WINE-PE ( a u -- )
  DUP >R S" get_staging" WINE-GET 0 R@ WM-EFFECTIVE-ADDRESS SWAP WA-BYTES
  R> WASM-ARG S" load_pe" WINE-GET DUP . WX-CHECK
  S" init_dx_com_thunks" WASM-CALL WR-RESET ;
: WINE-STEP ( blocks -- )
  WASM-ARG S" run" WASM-CALL WR-RESET
  S" get_eip" WINE-GET . S" get_esp" WINE-GET . S" get_eax" WINE-GET .
  S" get_ecx" WINE-GET . S" get_edx" WINE-GET . ;
