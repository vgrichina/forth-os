\ vga.fth: pictures, sound and time for games, in a web page. The PC and the phone have files of the
\ same name with the same words; disk/sys/vga.fth says what they do. Here a picture lies in memory,
\ with a byte or a cell for each pixel, and the page draws it, see web-os/screen.fth.
HEX
NATIVE-ON
: DIGIT    ( c -- n ) \ gpu.fth's hides that of core.fth, which this is
  UPC 30 - DUP A U< IF EXIT THEN  7 - DUP A U< IF DROP -1 THEN ;
CODE CPY    from to cells -- { M.copyWithin(to>>2,from>>2,(from>>2)+cells) } ;
CODE FILLC  a cells n -- { M.fill(n,a>>2,(a>>2)+cells) } ;
CREATE FNT 2000 ALLOT                \ the letters, 20 bytes each
: FNT!     100 FOR FONT R@ 1- 10 * +  FNT R@ 1- 20 * +  10 MOVE NEXT ;  FNT!
VARIABLE LFB   1040000 LFB !         \ the picture of MODE640, and what the others show
: FIND-VGA ;
: NEED-VGA ;

\ --- colours: r g b, then FF ---
VARIABLE DAC>                        \ the next byte
: DAC      ( n -- ) 4 * PAL + DAC> ! ;
: INK      ( n -- ) 4 * PALETTE + DAC> ! ;
: DAC,     ( c -- ) 3F AND DUP 2* 2* SWAP 4 RSHIFT OR DAC> @ C!  DAC> @ 3 AND 2 = 1 AND 1+ DAC> +! ;

\ --- modes ---
: VIEW     ( a width height stride bytes -- ) \ from now on this is shown
  PBYTES ! STRIDE ! HEIGHT ! WIDTH ! PIXELS ! ;
: PICTURE  ( palette | 0 -- ) COLOURS !  PAL 100 FF000000 FILLC ;
: TEXT-MODE ( -- ) 0 PIXELS !  INKS! ;
: MODE320  ( -- ) LFB @ 3E80 0 FILLC  PAL PICTURE  LFB @ 140 C8 140 1 VIEW ;
: SHOW320  ( a -- ) LFB @ 3E80 CPY ;
: MODE640  ( bits -- )
  LFB @ 4B000 0 FILLC  3 RSHIFT >R  R@ 1 = PAL AND PICTURE  LFB @ 280 1E0 280 R@ * R> VIEW ;
: BRIGHT   ;
: NARROW   ;

\ --- sound: browsers allow it after the first key or click ---
CODE BEEPER  tell(`
  var speaker, tone = hz => {
    if (!speaker) {
      if (!hz || node) return;
      const c = new AudioContext(), v = c.createGain(); v.gain.value = 0.05; v.connect(c.destination);
      speaker = c.createOscillator(); speaker.type = 'square'; speaker.connect(v); speaker.start(); }
    speaker.frequency.value = Math.min(hz, 20000); }; `) ;  BEEPER
: TONES    ;
CODE SPEAKER  n -- { tell(`tone(${1193182/Math.max(n,1)})`) } ;
CODE HUSH     -- { tell('tone(0)') } ;

\ --- time, and the end ---
VARIABLE LAST
: PACE     ( n -- )
  3E8 * 4A9 / BEGIN DUP TICKS LAST @ - - DUP 0 > WHILE 3E8 / NAP REPEAT 2DROP  TICKS LAST ! ;
: PAD      ( key key key key a u -- ) 2DROP 2DROP 2DROP ;
: SCREENED ( xt -- ) CATCH  HUSH TEXT-MODE NATIVE-OFF THROW ;
VARIABLE OLDE
: SHOWING  ( xt -- )
  ECHO @ OLDE ! 0 ECHO !  ['] SCREENED CATCH
  0 SHIFT ! 0 CTRL ! 7 ATTR ! PAGE  OLDE @ ECHO !  THROW ;
DECIMAL
