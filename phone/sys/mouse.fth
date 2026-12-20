\ mouse.fth: the finger as the mouse of paint.fth, which includes this, on the phone; the PC
\ has a mouse. A finger in the picture is the left button, see MOUSED in vga.fth
DECIMAL
: MOUSE-ON  1 MOUSED ! ;
: MOUSE-OFF 0 MOUSED ! 0 MBTN ! ;
: INPUT?    ( -- f ) \ take one event, if there is one
  EVENT ?DUP IF KEY-EVENT -1 EXIT THEN
  WANTED @ 512 AND DUP IF
    FINGERS FX ROW0 @ - 640 * ROWS# @ /  0 MAX 639 MIN MX !
    1079 FINGERS 1+ W@ - 480 * 1080 /  0 MAX 479 MIN MY !  DROP 1 THEN  MBTN !  0 ;
