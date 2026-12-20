\ sound.fth: what is heard: the WAVs of the PAK, through the 8 voices of forth/mix64.fth.
\ 0 to 5 are for what happens, as in the original; 6 is the air around, 7 a torch or a
\ machine near by. Without a speaker all goes on in silence.
HEX
\ --- WAV files: pieces with a name of 4 letters and a size ---
40 TABLE WAV-FILE   S" sound/" WAV-FILE SWAP COPIED
VARIABLE WAV-END
: PIECE-NAMED    ( a letters -- a' u | 0 0 ) \ the piece of that name, from a on
  SWAP BEGIN DUP WAV-END @ U< WHILE
    2DUP @ = IF NIP DUP 8 + SWAP 4 + @ EXIT THEN
    DUP 4 + @ 1+ FFFFFE AND + 8 + REPEAT 2DROP 0 0 ;
: DATA     ( wav -- a u ) C + 61746164 PIECE-NAMED ;
: FLIPPED  ( a u -- ) \ bytes 0 .. FF to -80 .. 7F
  2DUP 2 RSHIFT FOR DUP @ 80808080 XOR OVER ! 4 + NEXT DROP
  3 OVER AND ROT ROT -4 AND + SWAP FOR DUP C@ 80 XOR OVER C! 1+ NEXT DROP ;
: THINNED  ( a u -- u' ) \ 16 bits at 22050 Hz, as 2 of them have it: the high byte of every second
  2 RSHIFT SWAP OVER 0 BEGIN 2DUP > WHILE      ( u' a u' i )
    2 PICK OVER 4 * + 1+ C@ 3 PICK 2 PICK + C! 1+ REPEAT 2DROP DROP ;
: MADE-SIGNED   ( wav -- ) \ the first time: in its place, and a small r at its start says so
  DUP C@ 72 = IF DROP EXIT THEN  72 OVER C!
  DUP DATA  2 PICK 22 + W@ 10 = IF OVER SWAP THINNED SWAP 4 - ! DROP ELSE FLIPPED DROP THEN ;
: WAV      ( a u -- a' n loop | 0 0 0 ) \ n samples; the last "loop" of them go on and on
  DUP >R WAV-FILE 6 + SWAP COPIED  WAV-FILE R> 6 + FILE?
  DUP 0= IF 0 EXIT THEN  OVER + WAV-END !
  DUP MADE-SIGNED  DUP DATA                   ( wav a n )
  ROT DUP 22 + W@ 10 = IF DROP 0 EXIT THEN
  C + 20657563 PIECE-NAMED                   ( a n cue size ) \ where it starts; how long is in the next piece
  OVER 0= IF 2DROP 0 EXIT THEN
  OVER + 18 + @ SWAP 18 + @              ( a n loop start )
  OVER + ROT MIN SWAP ;

\ --- who makes it, and how loud that is where the player's head is ---
0 CELL: H.ENT                            \ or the name, for what goes on and on
CELL: H.CHANNEL CELL: H.VOLUME CELL: H.FADE 3 CELLS: H.AT CONSTANT /HEARD  \ volume 0 to 100
/HEARD 8 * TABLE VOICES
: >HEARD   ( voice -- a ) /HEARD * VOICES + ;
: VOLUME-OF ( voice -- a ) SFX-VOICE 18 + ;
VECTOR APART
: FROM-AFAR ( heard -- n ) \ 0 at 3E8 units, or nearer with more FADE
  DUP H.AT EYE APART V-  1.0 APART VLENGTH 2 PICK H.FADE @ F* F- 0 FMAX  SWAP H.VOLUME @ F* F>S ;
: HOW-LOUD ( heard -- n ) DUP H.ENT @ PLAYER = IF H.VOLUME @ F>S ELSE FROM-AFAR THEN ;
: PLAYS    ( a n loop volume voice -- )
  DUP >R ROT >R SFX  R> R> SFX-VOICE 14 + ! ;

\ --- what happens ---
: TO-GO     ( voice -- n ) SFX-VOICE DUP 10 + @ SWAP @ - 0 MAX ;
VARIABLE SOONEST
: A-VOICE  ( ent channel -- voice | -1 ) \ its own if the channel is not 0, else the one that ends first
  7FFFFFFF SOONEST !  -1                 ( ent channel best )
  0 BEGIN DUP 6 < WHILE
    DUP >HEARD DUP H.ENT @ 5 PICK = IF   ( ent channel best voice heard )
      H.CHANNEL @ 3 PICK =  3 PICK -1 = OR  3 PICK 0= 0= AND IF NIP NIP NIP EXIT THEN ELSE DROP THEN
    DUP >HEARD H.ENT @ PLAYER =  4 PICK PLAYER = 0= AND  OVER SFX-BUSY? AND 0= IF  \ leave the player's
      DUP TO-GO SOONEST @ < IF DUP TO-GO SOONEST ! NIP DUP THEN THEN
  1+ REPEAT DROP NIP NIP ;
: TWIN?    ( a -- f ) \ does another voice begin with the same now?
  0 6 FOR OVER R@ 1- SFX-VOICE @ = OR NEXT NIP ;
VECTOR SOUND-FROM
: MAKES    ( a u ent channel volume fade -- ) \ a sound from SOUND-FROM; volume 1.0, fade 0 to 4.0
  3 PICK 3 PICK A-VOICE DUP 0< IF 2DROP 2DROP 2DROP DROP EXIT THEN
  DUP SFX-STOP  DUP >R >HEARD >R
  F# 0.001 F* R@ H.FADE !  F# 256 F* R@ H.VOLUME !  R@ H.CHANNEL !  R@ H.ENT !  SOUND-FROM R@ H.AT V>V
  R> HOW-LOUD DUP 0= IF R> DROP DROP 2DROP EXIT THEN
  ROT ROT WAV  2 PICK 0= IF R> DROP 2DROP 2DROP EXIT THEN        ( volume a n loop )
  2 PICK TWIN? >R  3 PICK R> R@ SWAP >R PLAYS DROP
  R> R> SWAP IF DUP TO-GO 1- 0 MAX 44E RND MIN SWAP SFX-VOICE +! ELSE DROP THEN ; \ or it would only be louder
VARIABLE SPEAKER?                        \ is there one?
: MADE     ( ent channel string volume attenuation -- ) \ for ON-SOUND
  SPEAKER? @ 0= IF 2DROP 2DROP DROP EXIT THEN
  4 PICK DUP .MINS OVER .MAXS SOUND-FROM V+  SOUND-FROM F# 0.5 ROT .ORIGIN SOUND-FROM V*+
  >R >R >Z DUP ZLEN 2SWAP R> R> MAKES ;
' MADE ON-SOUND !
: MAKES-AT ( a u place -- ) \ nobody's
  SPEAKER? @ IF SOUND-FROM V>V -1 0 1.0 1.0 MAKES ELSE DROP 2DROP THEN ;
: CLICKS   ( a u -- ) SPEAKER? @ IF PLAYER -1 1.0 1.0 MAKES ELSE 2DROP THEN ;         \ the menu

\ --- what goes on and on: water and wind, as the level has it for each leaf; torches and machines ---
80 CONSTANT MOST-HUMS
/HEARD MOST-HUMS * TABLE HUMS   VARIABLE #HUMS
: B-HUM    ( place string volume attenuation -- )
  #HUMS @ MOST-HUMS < IF  #HUMS @ /HEARD * HUMS + >R  1 #HUMS +!
    0 PARAM R@ H.AT V>V  1 P@ R@ H.ENT !  2 P@ F# 256 F* R@ H.VOLUME !  3 P@ F# 0.001 F* R> H.FADE ! THEN ;
4A BUILTIN B-HUM
S" ambience/water1.wav" KNOWN CONSTANT WATER-HUM   S" ambience/wind2.wav" KNOWN CONSTANT WIND-HUM
: AIR      ( -- string volume ) \ 0.3 of what the leaf says
  VIEW-LEAF @ DUP 0= IF 0 EXIT THEN  18 + DUP C@ SWAP 1+ C@
  2DUP < IF NIP WIND-HUM ELSE DROP WATER-HUM THEN  SWAP 4D * 8 RSHIFT DUP 8 < IF DROP 0 THEN ;
: A-HUM    ( n -- heard ) /HEARD * HUMS + ;
: LOUDEST  ( -- string volume ) \ the loudest, and all of its kind together
  0 0 #HUMS @ FOR R@ 1- A-HUM DUP FROM-AFAR 2DUP SWAP H.CHANNEL !     ( string most heard n )
    2 PICK OVER < IF >R H.ENT @ NIP NIP R> ELSE 2DROP THEN NEXT DROP
  0 #HUMS @ FOR R@ 1- A-HUM DUP H.ENT @ 3 PICK = IF H.CHANNEL @ + ELSE DROP THEN NEXT  100 MIN ;
: CHANGES  ( string voice -- ) \ start at volume 0
  2DUP >HEARD H.ENT !  OVER 0= IF NIP SFX-STOP EXIT THEN
  >R >Z DUP ZLEN WAV  2 PICK IF 0 R> PLAYS ELSE 2DROP DROP R> DROP THEN ;
: GOES-ON  ( string volume voice -- ) \ never jumps: 100 in 1/3 second; another one when this is silent
  >R  OVER R@ >HEARD H.ENT @ = 0= IF
    R@ VOLUME-OF @ IF DROP 0 ELSE OVER R@ CHANGES THEN THEN NIP      ( volume )
  R> VOLUME-OF DUP @ ROT OVER -  STEP-TIME @ F# 768 F* F>S 1 MAX DUP >R MIN R> NEGATE MAX + SWAP ! ;

\ --- all of it, once a picture ---
: HUSH     ( -- ) 8 FOR R@ 1- SFX-STOP NEXT  VOICES /HEARD 8 * 0 FILL  0 #HUMS ! ;
: ALL-PLAY ( -- )
  6 FOR R@ 1- >HEARD HOW-LOUD R@ 1- VOLUME-OF ! NEXT  AIR 6 GOES-ON  LOUDEST 7 GOES-ON  MORE-SOUND ;
: SOUNDS   ( -- ) \ if the driver gives up, the game does not. Ctrl-C waits until after it
  SPEAKER? @ IF 1 HOLD +!  ['] ALL-PLAY CATCH IF 0 SPEAKER? !  0 PCM-LIVE ! THEN  RELEASE THEN ;
VARIABLE TRIED                           \ only once until the phone restarts
: SPEAKER  ( -- )
  TRIED @ IF EXIT THEN  1 TRIED !  1 HOLD +!
  ['] SFX-ON CATCH ?DUP IF DROP 0 THEN SPEAKER? !  RELEASE
  SPEAKER? @ 0= IF ." No sound" CR THEN ;
