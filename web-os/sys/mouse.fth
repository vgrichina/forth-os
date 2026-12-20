\ mouse.fth: the mouse of paint.fth, which includes this, in a web page. The page keeps its
\ place in the picture, see MOUSE-AT
DECIMAL
: MOUSE-ON  ;
: MOUSE-OFF 0 MBTN ! ;
: INPUT?    ( -- f ) \ take one event, if there is one
  EVENT ?DUP IF KEY-EVENT -1 EXIT THEN
  MOUSE-AT @ MX !  MOUSE-AT 4 + @ MY !  MOUSE-AT 8 + @ 3 AND DUP 3 = IF DROP 1 THEN MBTN !  0 ;
