\ sound.fth: the sounds of the game, from s_sound.c, sounds.c and info.c: the lumps DS.. of
\ the WAD. Where the system lacks forth/mix64.fth, as on a PC, the game is silent.
HEX
: STAND-INS
  S" SFX-ON" FIND IF EXIT THEN
  S" : SFX-ON 0 ;  : SFX 2DROP 2DROP ;  : SFX-STOP DROP ;  : SFX-BUSY? DROP 0 ;
     : SFX-VOLUME 2DROP ;  : MORE-SOUND ;" EVALUATE ;
STAND-INS

\ --- each lump's name becomes the address of its number and priority: small is important ---
CREATE NOISES 40 8 * ALLOT   VARIABLE NOISE>  NOISES NOISE> !
: LUMPS:   ( priority "name" ... ; -- )
  BEGIN >IN @ PARSE-NAME OVER C@ 3B = 0= WHILE                          ( priority in a u )
    LUMP# MUST NOISE> @ !  OVER NOISE> @ 4 + !  >IN ! NOISE> @ CONSTANT  8 NOISE> +!
  REPEAT 2DROP 2DROP ;
DECIMAL
 32 LUMPS: DSTELEPT DSPLDETH DSBRSDTH ;
 60 LUMPS: DSBAREXP DSGETPOW ;
 64 LUMPS: DSPISTOL DSSHOTGN DSSGCOCK DSSAWUP DSSAWFUL DSSAWHIT DSRLAUNC DSPUNCH ;
 70 LUMPS: DSFIRSHT DSFIRXPL DSSGTATK DSCLAW DSSGTDTH DSPODTH1 DSPODTH2 DSPODTH3 DSBGDTH1 DSBGDTH2 ;
 78 LUMPS: DSSWTCHN DSSWTCHX DSSLOP DSITEMUP DSWPNUP DSNOWAY ;
 94 LUMPS: DSBRSSIT ;
 96 LUMPS: DSPLPAIN DSDMPAIN DSPOPAIN DSOOF ;
 98 LUMPS: DSSGTSIT DSPOSIT1 DSPOSIT2 DSPOSIT3 DSBGSIT1 DSBGSIT2 ;
100 LUMPS: DSPSTART DSPSTOP DSDOROPN DSDORCLS ;
118 LUMPS: DSSAWIDL ;   119 LUMPS: DSSTNMOV ;   120 LUMPS: DSPOSACT DSBGACT DSDMACT ;

\ What they say. Zombies and imps have several cries and gasps, here the first; see CRY
: SAYS     ( cry bite moan gasp mutter type -- )
  >INFO >R  R@ I.MUTTER ! R@ I.GASP ! R@ I.MOAN ! R@ I.BITE ! R> I.CRY ! ;
\ cry    bite     moan     gasp    mutter
0        0        DSPLPAIN 0        0         0 SAYS   \ player
DSPOSIT1 0        DSPOPAIN DSPODTH1 DSPOSACT  1 SAYS   \ possessed
DSPOSIT1 0        DSPOPAIN DSPODTH1 DSPOSACT  2 SAYS   \ shotguy
DSBGSIT1 0        DSPOPAIN DSBGDTH1 DSBGACT  11 SAYS   \ troop
DSSGTSIT DSSGTATK DSDMPAIN DSSGTDTH DSDMACT  12 SAYS   \ sergeant
DSSGTSIT DSSGTATK DSDMPAIN DSSGTDTH DSDMACT  13 SAYS   \ shadows
DSBRSSIT 0        DSDMPAIN DSBRSDTH DSDMACT  15 SAYS   \ bruiser
DSFIRSHT 0        0        DSFIRXPL 0        16 SAYS   \ bruisershot
0        0        0        DSBAREXP 0        30 SAYS   \ barrel
DSFIRSHT 0        0        DSFIRXPL 0        31 SAYS   \ troopshot
DSRLAUNC 0        0        DSBAREXP 0        33 SAYS   \ rocket
HEX

\ --- eight channels. A sound comes from a thing, or from 0: not from a place ---
VARIABLE AUDIBLE  0 AUDIBLE !
C0 CONSTANT LOUDEST                      \ two at once seldom get cut off at 100
CREATE SPEAKERS 8 8 * ALLOT              \ who makes the sound of each channel; its priority
: SPEAKER  ( channel -- a ) 8 * SPEAKERS + ;
: QUIET    ( -- ) 8 FOR R@ 1- SFX-STOP NEXT ;
: HUSH     ( origin -- ) \ each makes only one sound at a time
  8 FOR DUP R@ 1- SPEAKER @ = IF R@ 1- SFX-STOP THEN NEXT DROP ;
: CHANNEL  ( priority -- channel | -1 ) \ a free one, or one with nothing more important
  0 BEGIN DUP 8 < WHILE DUP SFX-BUSY? 0= IF NIP EXIT THEN 1+ REPEAT DROP
  0 BEGIN DUP 8 < WHILE 2DUP SPEAKER 4 + @ > 0= IF NIP EXIT THEN 1+ REPEAT 2DROP -1 ;
: VOLUME   ( origin -- n ) \ full up to A0 away, none from 4B0 on; map 8 is all heard
  DUP 0= OVER PLAYER P.MO @ = OR IF DROP LOUDEST EXIT THEN
  4B0 SWAP PLAYER P.MO @ FAR 10 >> -  LOUDEST * 410 S/  LOUDEST MIN
  GAMEMAP @ 8 = IF LOUDEST 8 S/ ELSE 0 THEN MAX ;
: FLIP     ( a u -- ) FOR DUP C@ 80 XOR OVER C! 1+ NEXT DROP ;
: SAMPLES  ( lump -- a u ) \ behind a head of 8 bytes, whose first we clear once they are
  LUMP SWAP DUP W@ IF 0 OVER W!  2DUP 8 + SWAP 8 - FLIP THEN            \ signed, and
  18 + SWAP 28 - ;                                                      \ 10 bytes of padding
: SOUND    ( origin noise|0 -- )
  DUP 0= AUDIBLE @ 0= OR IF 2DROP EXIT THEN
  OVER VOLUME DUP 0= IF 2DROP DROP EXIT THEN >R                         ( origin noise ; volume )
  OVER HUSH  DUP 4 + @ CHANNEL DUP 0< IF R> 2DROP 2DROP EXIT THEN >R
  DUP 4 + @ R@ SPEAKER 4 + !  SWAP R@ SPEAKER !  @ SAMPLES  R> R> SWAP SFX ;
: SOUND0   ( noise -- ) 0 SWAP SOUND ;
: SECTOR-SOUND ( sector noise -- ) SWAP S.SX 0 M.X - SWAP SOUND ;       \ its X and Y as a thing's
: FOLLOW   ( -- ) \ each tic: things and player have moved
  AUDIBLE @ IF 8 FOR R@ 1- SFX-BUSY? IF
    R@ 1- SPEAKER @ VOLUME  R@ 1- SFX-VOLUME THEN NEXT THEN ;
: SOUND-INIT ( -- ) ['] SFX-ON CATCH IF 0 THEN AUDIBLE !  QUIET ;
