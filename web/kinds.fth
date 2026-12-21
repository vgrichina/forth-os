\ kinds.fth: a picture of any kind to pixels. What it is its first bytes say, not its name. After the files of all kinds.
\   a u PICTURE-OPEN ( -- w h | 0 0 )   then PNG-FOR, then   to PICTURE-DRAW ( -- ok? ), all as png.fth has it
\ SPARE to SPARE-END is memory they may use until it is drawn.
HEX  NATIVE-ON
VARIABLE 'DRAW
: MARKUP?  ( a -- f ) DUP C@ EF = IF 3 + THEN  8 FOR DUP C@ WHITE? 1 AND + NEXT  C@ 3C = ;
: PICTURE-OPEN ( a u -- w h | 0 0 )
  DUP 10 < IF 2DROP 0 0 EXIT THEN  OVER NUM4
  DUP 47494638 = IF DROP ['] GIF-DRAW 'DRAW ! GIF-OPEN EXIT THEN
  DUP 52494646 = IF DROP ['] WEBP-DRAW 'DRAW ! WEBP-OPEN EXIT THEN
  ROT DUP MARKUP? >R ROT ROT R> IF DROP ['] SVG-DRAW 'DRAW ! SVG-OPEN EXIT THEN
  10 RSHIFT FFD8 = IF ['] JPEG-DRAW 'DRAW ! JPEG-OPEN EXIT THEN
  ['] PNG-DRAW 'DRAW ! PNG-OPEN ;
: PICTURE-DRAW ( to -- ok? ) 'DRAW @ EXECUTE ;
NATIVE-OFF
DECIMAL
