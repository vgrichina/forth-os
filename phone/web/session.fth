\ session.fth: the whole browser in pixels, as SESSION of page.fth is it in text. The last file in its house
HEX  NATIVE-OFF
VARIABLE 'BROWSE
: PIXELS-ON ( -- )
  RNG-ON 0= IF ." No random numbers: pages over https will not open." CR THEN
  ONLINE? 0= 'GET-CACHE @ 0= AND IF CHOOSE THEN  OUR-IP @ 'GET-CACHE @ OR 0= IF EXIT THEN
  TIME-FROM 0= OUR-IP @ AND IF NET-TIME DROP THEN  ?FONTS
  WEB-AT WEB> !  NO-PAGE THE-PAGE !
  S" /web/start.htm" ADDRESS OPEN-URL DROP  'BROWSE @ EXECUTE  PAGE ;
: WITH-PIXELS ( xt -- ) 'BROWSE !  ['] PIXELS-ON WITH-TLS ;
\ At the prompt one connection does for all sheets and pictures
: SHEETS     ( -- ) ['] SHEETS BY-ITSELF ;
: PICTURES   ( -- ) ['] PICTURES BY-ITSELF ;
: BY-GPU    ( -- xt ) S" BROWSE-GPU" FIND ?DUP IF 4 + @ ELSE ['] BROWSE-FB THEN ;   \ no tiles.fth without a GPU
BY-GPU CONSTANT QUICKEST
: GPU-PIXELS     ( -- ) S" TURBO" FIND ?DUP IF 4 + @ EXECUTE DROP THEN  QUICKEST WITH-PIXELS ;
: CPU-PIXELS     ( -- ) ['] BROWSE-FB WITH-PIXELS ;
: BROWSER-TILES  ( -- ) ['] GPU-PIXELS ON-GLASS ;
: BROWSER-PIXELS ( -- ) ['] CPU-PIXELS ON-GLASS ;                \ the last word here: browse.fth looks for it
DECIMAL
