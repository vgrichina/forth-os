\ Minimal window host for the Wine Notepad fixture. The EDIT control,
\ its selection and its buffer live in Wine. Host arguments are 16-byte slots.
HEX NATIVE-ON
VARIABLE WE-ARGS VARIABLE WE-ARGC VARIABLE WE-NAME VARIABLE WE-LEN
VARIABLE WE-FOCUS VARIABLE WE-TEXT
CREATE WE-WINDOWS 10 14 * ALLOT WE-WINDOWS 10 14 * ERASE
: WE-ARG ( n -- x ) DUP WE-ARGC @ U< WX-CHECK 4 LSHIFT WE-ARGS @ + @ ;
: WE-IS ( a n -- f ) DUP WE-LEN @ = IF WE-NAME @ SWAP SAME? ELSE 2DROP 0 THEN ;
: WE-WINDOW ( id -- p ) 0F AND 14 * WE-WINDOWS + ;
: WE-SIZE ( p w h -- ) WA-2PICK 10 + ! SWAP C + ! ;
: WE-XY ( p x y -- ) WA-2PICK 8 + ! SWAP 4 + ! ;
: WE-RECT ( p out -- )
  OVER 4 + @ OVER ! OVER 8 + @ OVER 4 + !
  OVER C + @ OVER @ + OVER 8 + !
  SWAP 10 + @ OVER 4 + @ + SWAP C + ! ;
: WE-ANSWER ( -- x )
  S" get_screen_size" WE-IS IF 2D00168 EXIT THEN
  S" gdi_surface_create" WE-IS S" gdi_surface_delete" WE-IS OR
  S" gdi_surface_attach" WE-IS OR IF 1 EXIT THEN
  WE-ARGC @ 0= IF 0 EXIT THEN
  0 WE-ARG WE-WINDOW
  S" create_window" WE-IS IF
    0 WE-ARG OVER ! DUP 2 WE-ARG 3 WE-ARG WE-XY 4 WE-ARG 5 WE-ARG WE-SIZE 0 WE-ARG EXIT THEN
  DUP @ 0 WE-ARG = IF
    S" get_window_client_size" WE-IS IF DUP C + @ SWAP 10 + @ 10 LSHIFT OR EXIT THEN
    S" get_window_rect" WE-IS IF 1 WE-ARG 0 10 WM-EFFECTIVE-ADDRESS WE-RECT 0 EXIT THEN
    S" move_window" WE-IS IF
      5 WE-ARG 1 AND 0= IF DUP 3 WE-ARG 4 WE-ARG WE-SIZE THEN
      5 WE-ARG 2 AND 0= IF DUP 1 WE-ARG 2 WE-ARG WE-XY THEN THEN
  THEN DROP 0 ;
: WE-HOST ( index slots argc results -- )
  >R WE-ARGC ! WE-ARGS ! 4 LSHIFT WA-IMPORTS @ + DUP 8 + @ WE-NAME ! C + @ WE-LEN !
  WE-ANSWER R> DUP IF 4 LSHIFT WE-ARGS @ SWAP WR-ZERO WE-ARGS @ ! ELSE 2DROP THEN ;
' WE-HOST 'WASM-HOST !
: WE-RUN WASM-ARG S" run" WASM-CALL WR-RESET ;
: WE-START
  1 WE-RUN 18 WE-RUN B WE-RUN 20 WE-RUN 3C WE-RUN 40 WE-RUN 40 WE-RUN
  3 FOR 20 WE-RUN NEXT 18 WE-RUN 1 WE-RUN 7 FOR 20 WE-RUN NEXT
  S" get_focus_hwnd" WINE-GET DUP WX-CHECK WE-FOCUS !
  1000 WASM-ARG S" guest_alloc" WINE-GET DUP WX-CHECK WE-TEXT ! ;
: WE-KEY ( c -- )
  WE-FOCUS @ WASM-ARG 102 WASM-ARG WASM-ARG 0 WASM-ARG S" send_message" WASM-CALL WR-RESET ;
: WE-TYPE ( a u -- ) FOR DUP C@ WE-KEY 1+ NEXT DROP ;
: WE-READ ( -- a u )
  WE-FOCUS @ WASM-ARG WE-TEXT @ WASM-ARG 1000 WASM-ARG S" get_edit_text" WINE-GET
  DUP 1000 U< WX-CHECK WE-TEXT @ WASM-ARG S" guest_to_wasm" WINE-GET
  0 WA-2PICK WM-EFFECTIVE-ADDRESS SWAP ;
