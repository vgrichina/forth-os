\ voice.fth: the microphone as programs want it that listen to speech: 16000 samples a second, mono,
\ 16 bits, without DC, without what a lower rate would fold back, and about equally loud. And the
\ way back, to the speaker. After sound64.fth, mic.fth, glass.fth and sys/write.fth, and after
\ NATIVE-ON: threaded it is too slow for the phone.
\ Another platform has a file of its own in this place, with these words:
\   VOICE-ON    ( xt -- ok? )  microphone on. The word ( a n -- ) will get the samples, oldest first
\   VOICE-DO    ( -- )         call it often, .9 seconds may pass at most: gives the word all there is,
\                              always 400 samples (64 ms) at a time. They stay at a only until it returns
\   VOICE-OFF   ( -- )         off, and what the ADSP has recorded is overwritten. The word may call it
\   VOICE-GAPS  ( -- a )       how often sound was lost since VOICE-ON
\   SPEAK-ON    ( -- ok? )     the speaker on, for the same kind of samples, as loud as LOUDER has set it
\   SPEAK       ( a n -- )     plays them after the others; waits for room
\   SPEAK-ROOM? ( -- f )       150 samples more and it need not wait
\   SPEAK-LEFT  ( -- n )       samples given and not heard yet: so this is the position
\   SPEAK-OFF   ( -- )         stops at once
\   VOICE-END   ( -- )         all off, and the sound as it was found
\   PAINTED     ( xt -- )      runs it, it may draw; then the picture shows. As the phone is held,
\                              1920 x 1080, a cell of text is 18 x 2B. Text and pictures share the screen
\   BOX         ( x y w h -- ) in the color INK, RGB
\   BIG         ( c color col line -- )  a letter of 3 x 3 cells in one of the 16 colors
\   TEXT-SHOWN  ( -- )         what has changed in the text goes to the screen, over the pictures
\   TEXT-WIPES  ( -- )         the next time that is all of it, so the pictures are gone
\   READS       ( cluster a -- ) a file to a, fast; S16@ ( a -- n ) a sample; CARRY ( from to u -- )
\ Whoever says VOICE-ON must see to it that VOICE-OFF runs, also after an error or Ctrl-C: use CATCH.
\ Only here: VOICE-GAIN, 0 finds out how much, else it is fixed, 100 is 1. VOICE-MIC: 1 for calls, 3 hands-free
\ To try it: VARIABLE N   : COUNTED N +! DROP ;   ' COUNTED VOICE-ON .   VOICE-DO N @ .   VOICE-END
HEX
\ --- in plain Forth; then the same for ARM, 64 bits, which other CPUs skip ---
: S16@     ( a -- n ) COUNT SWAP C@ 8 LSHIFT OR DUP 8000 AND 2* - ;
: ASR      ( n bits -- n ) OVER 0< >R SWAP R@ XOR SWAP RSHIFT R> XOR ;
: CARRY    ( from to u -- ) MOVE ; \ to lower addresses or far away; on ARM rounded up to 10
VARIABLE V-STEP
: WEIGHED  ( samples filter step n -- 16 * their sum, weighted ) \ each step bytes further in the filter
  SWAP V-STEP !  0 SWAP FOR >R                         ( samples filter, sum )
    2DUP S16@ SWAP S16@ * R> + >R  V-STEP @ + SWAP 2 + SWAP  R> NEXT
  NIP NIP B ASR ;
: GAINED   ( n gain -- n*gain/1000, cut off at 16 bits )
  OVER C ASR OVER * ROT ROT SWAP FFF AND * C RSHIFT +  7FFF MIN -8000 MAX ;
: UPWARDS  ( color step a n -- ) \ n pixels, each step further
  FOR ROT 2DUP SWAP C!  2DUP 8 RSHIFT SWAP 1+ C!  2DUP 10 RSHIFT SWAP 2 + C!  ROT ROT OVER + NEXT 2DROP DROP ;
: ARM?     ( -- f ) S" GICD" FIND 0= 0= ;
: FASTER   ( -- ) ARM? 0= IF BEGIN PARSE-NAME S" ;" SAME? UNTIL THEN ;
\ ldrsh w22,[x20,x22]
FASTER CODE S16@ 78F66A96 ;
\ ldr w0,[x23],#4; asr w22,w0,w22
FASTER CODE ASR B84046E0 1AD62816 ;
\ ldp w1,w0,[x23],#8; add x0,x20,x0; add x1,x20,x1; 1: ldp x2,x3,[x0],#16; stp x2,x3,[x1],#16;
\ subs w22,w22,#16; b.hi 1b; ldr w22,[x23],#4
FASTER CODE CARRY 28C102E1 8B000280 8B010281 A8C10C02 A8810C22 710042D6 54FFFFA8 B84046F6 ;
\ ldp w1,w2,[x23],#8; ldr w3,[x23],#4; add x2,x20,x2; add x3,x20,x3; mov x4,#0;
\ 1: ldrsh x5,[x3],#2; ldrsh x6,[x2]; add x2,x2,x1; madd x4,x5,x6,x4; subs w22,w22,#1; b.ne 1b;
\ asr x4,x4,#11; mov w22,w4
FASTER CODE WEIGHED 28C10AE1 B84046E3 8B020282 8B030283 D2800004 78802465 79800046 8B010042
  9B0610A4 710006D6 54FFFF61 934BFC84 2A0403F6 ;
\ ldr w0,[x23],#4; smull x0,w0,w22; asr x0,x0,#12; mov w1,#7FFF; cmp x0,x1; csel x0,x0,x1,lt;
\ mvn x1,x1; cmp x0,x1; csel x0,x0,x1,gt; mov w22,w0
FASTER CODE GAINED B84046E0 9B367C00 934CFC00 528FFFE1 EB01001F 9A81B000 AA2103E1 EB01001F 9A81C000 2A0003F6 ;
\ ldp w1,w2,[x23],#8; ldr w3,[x23],#4; add x1,x20,x1; lsr w4,w3,#8; lsr w5,w3,#16;
\ 1: strb w3,[x1]; strb w4,[x1,#1]; strb w5,[x1,#2]; add x1,x1,x2; subs w22,w22,#1; b.gt 1b;
\ ldr w22,[x23],#4
FASTER CODE UPWARDS 28C10AE1 B84046E3 8B010281 53087C64 53107C65 39000023 39000424 39000825
  8B020021 710006D6 54FFFF6C B84046F6 ;

\ A low pass for 48000 a second: flat up to 6900 Hz, from 8000 on 69 dB less. 207 weights, sum 8000:
\ a sinc, 7400 Hz, under a Kaiser window, beta 7. It is symmetric, this is the first half and the middle
CF CONSTANT #FILTER   CREATE FILTER 1A0 ALLOT
: WEIGHTS ( -- ) 68 FOR PARSE-NAME NUMBER DROP
  DUP 68 R@ - 2* FILTER + W!  #FILTER 69 - R@ + 2* FILTER + W! NEXT ;
WEIGHTS
  0 -1 0 1 1 1 -1 -2 -2 0 3 3 1 -3 -5 -2 3 7 5 -3 -9 -8 1 B C 2 -C -11 -7 B 16 E -8 -1A -16 3 1D 20 5 -1E
  -2A -11 1C 34 1F -15 -3D -31 9 42 45 9 -43 -5A -21 3D 6D 3F -2E -7D -62 16 87 88 D -87 -B0 -3C 7C D5 75
  -60 -F5 -BA 32 10B 107 11 -111 -15A -6D 101 1B0 E7 -D3 -206 -182 7D 258 24C 14 -2A1 -35D -106 2DE 4F8 2BC
  -30D -805 -6C8 329 12FF 2192 2778

\ --- 48000 to 16000 a second ---
CC CONSTANT BEFORE#                \ samples kept from the piece before, so that the filter has all it needs
CREATE V-IN 1A00 ALLOT   V-IN BEFORE# 2* + CONSTANT V-NEW      \ C00 new ones
CREATE V-RAW 1000 ALLOT            \ 400 cells: 10 is one step of the microphone
CREATE V-OUT 800 ALLOT
VARIABLE V-DC                      \ 40 times the mean of the last moments
VARIABLE V-PEAK   VARIABLE V-LOUD  \ of this piece; how loud speech is, slowly forgotten
VARIABLE V-GAIN   VARIABLE V-AIM   VARIABLE V-EASE      \ 10000 is 1; where it goes; how slowly
VARIABLE VOICE-GAIN  0 VOICE-GAIN !
: V-FRESH  ( -- ) \ as if the first sample had been there for long, so that DC makes no click
  V-NEW S16@  DUP 400 * V-DC !  V-IN BEFORE# FOR 2DUP W! 2 + NEXT 2DROP  0 V-GAIN !  C00 V-LOUD ! ;
: THINNED  ( -- )
  0 V-PEAK !  V-IN V-RAW 400 FOR                        ( in raw )
    OVER FILTER 2 #FILTER WEIGHED  V-DC @ 6 ASR -  DUP V-DC +!      \ 40 Hz and less go
    DUP ABS V-PEAK @ MAX V-PEAK !  OVER !  4 + SWAP 6 + SWAP NEXT 2DROP
  V-IN 1800 + V-IN BEFORE# 2* CARRY ;
\ The loudest is to be 3000 of 7FFF. Louder than before: less gain within 2 ms, but a knock counts only as
\ 4 times as loud. Softer: more, 4 dB a second. Pauses, 24 dB below speech, change nothing. 80 times at most
: EASED    ( -- )
  V-PEAK @ V-LOUD @ 2DUP > IF 4 * MIN ELSE SWAP OVER 10 / > IF DUP 20 / - THEN THEN
  600 MAX DUP V-LOUD !  3000000 SWAP /  VOICE-GAIN @ ?DUP IF NIP THEN
  8 LSHIFT DUP V-AIM !  V-GAIN @ < IF 5 ELSE A THEN V-EASE ! ;
: LOUD-ENOUGH ( -- )
  V-RAW V-OUT 400 FOR
    OVER @  V-AIM @ V-GAIN @ - V-EASE @ ASR V-GAIN +!  V-GAIN @ 8 ASR GAINED
    OVER W!  2 + SWAP 4 + SWAP NEXT 2DROP ;

\ --- the ADSP fills F pieces of C00 samples in turn, for as long as each is given back to it ---
F CONSTANT V-PIECES   1800 CONSTANT V-SIZE
VARIABLE VOICE-MIC  1 VOICE-MIC !
VARIABLE VOICE-GAPS   VARIABLE V-WORD   VARIABLE V-USED   VARIABLE V-SINCE
: V-AT     ( n -- physical ) V-PIECES MOD V-SIZE * HEARD + ;
: V-GIVE   ( n -- ) DUP V-AT V-SIZE ROT CATCHER ;
: V-STREAM ( -- ok? ) \ as LISTEN does
  DEAF  2 MIC-PORT COPP-ON MIC-COPP !  HEARD 80000 MAP HEARD-ID !
  MIC-COPP @ 0< HEARD-ID @ 0= OR IF 0 EXIT THEN  MIC-STREAM 0= IF 0 EXIT THEN
  0 CAUGHT !  0 V-USED !  V-PIECES FOR V-PIECES R@ - V-GIVE NEXT
  10DAA ASM-IN[ 0 A, 0 A, 0 A, ]APR  TICKS V-SINCE ! ;
VARIABLE V-OURS                    \ the sound was off before
: V-SOUND  ( -- ok? ) SOUND-LIVE @ IF -1 ELSE SOUND-ON DUP V-OURS ! THEN ;
: V-START  ( -- ok? )
  0 VOICE-GAPS !  V-SOUND IF VOICE-MIC @ MIC-ON IF V-STREAM EXIT THEN THEN 0 ;
: V-STOP   ( -- ) \ if the ADSP does not answer, the codec must still be told
  MIC-LIVE @ IF ['] MIC-OFF CATCH IF 1 HOLD +! 0 HEARER ! 0 HEARD-ID ! -1 MIC-COPP ! MIC-OFF THEN THEN
  0 CAUGHT !  0 V-USED ! ;
\ SAFELY, as Ctrl-C in the middle of a message would leave the ADSP's channel unusable
: VOICE-OFF ( -- ) ['] V-STOP SAFELY ;
: V-BEGIN  ( -- ok? ) ['] V-START SAFELY ;
: VOICE-ON ( xt -- ok? )
  V-WORD !  VOICE-OFF  ['] V-BEGIN CATCH ?DUP IF VOICE-OFF THROW THEN  DUP 0= IF VOICE-OFF THEN ;
: V-HEAR   ( -- )
  BEGIN AUDIO-GET 0= UNTIL  CAUGHT @ V-USED @ -  DUP IF TICKS V-SINCE ! THEN
  V-PIECES < 0= IF 1 VOICE-GAPS +! THEN ;
: V-TAKE   ( -- )
  V-USED @ DUP V-AT PHYS V-NEW V-SIZE CARRY  DUP 0= IF V-FRESH THEN  V-PIECES + V-GIVE  1 V-USED +! ;
: VOICE-DO ( -- )
  MIC-LIVE @ 0= IF EXIT THEN  ['] V-HEAR SAFELY
  BEGIN V-USED @ CAUGHT @ < WHILE
    ['] V-TAKE SAFELY  THINNED EASED LOUD-ENOUGH  V-OUT 400 V-WORD @ EXECUTE REPEAT
  TICKS V-SINCE @ - HZ 2* U< 0= MIC-LIVE @ AND IF S" the microphone sends nothing" ERROR THEN ;

\ --- and back: two zeros after each sample, and the same filter ---
150 CONSTANT S-MOST
CREATE S-IN 340 ALLOT   CREATE S-OUT 800 ALLOT          \ 44 samples from before, then new ones
: S-PIECE  ( a n -- )
  >R  S-IN 88 + R@ 2* CARRY
  S-IN S-OUT R@ FOR                                     ( in out )
    3 FOR OVER FILTER R@ 1- 2* + 6 45 WEIGHED 300 GAINED OVER W!  2 + NEXT
    SWAP 2 + SWAP NEXT 2DROP
  S-IN R@ 2* + S-IN 88 CARRY  S-OUT R> 6 * PCM ;
: S-START  ( -- ok? ) S-IN 88 ERASE  V-SOUND IF BB80 1 PCM-ON ELSE 0 THEN ;
: SPEAK-ON ( -- ok? ) ['] S-START SAFELY ;
: SPEAK    ( a n -- )
  BEGIN DUP WHILE 2DUP S-MOST MIN ['] S-PIECE SAFELY
    DUP S-MOST MIN DUP >R - SWAP R> 2* + SWAP REPEAT 2DROP ;
: SPEAK-OFF ( -- ) ['] PCM-END SAFELY ;
: SPEAK-LEFT  ( -- n ) PCM-LEFT S-MOST * ;
: SPEAK-ROOM? ( -- f ) PCM-LEFT 8 < ;
: VOICE-END ( -- ) \ each of them whatever the others do, the microphone first
  ['] VOICE-OFF CATCH  ['] SPEAK-OFF CATCH DROP
  V-OURS @ SOUND-LIVE @ AND IF ['] SOUND-OFF CATCH DROP THEN  0 V-OURS !  THROW ;
: VOICE-CLEAR ( -- ) \ opt-in erasure of private audio scratch after a recording/session
  MIC-LIVE @ 0= IF V-IN 1A00 ERASE V-RAW 1000 ERASE V-OUT 800 ERASE THEN
  PCM-LIVE @ 0= IF S-IN 340 ERASE S-OUT 800 ERASE THEN ;

\ --- the screen and the disk, for programs that show it ---
VARIABLE INK   VARIABLE B-HIGH
: PIXEL    ( x y -- a ) 435 SWAP - BYTES @ *  SWAP STRIDE @ * +  FB @ + ;
: BOX      ( x y w h -- )
  DUP B-HIGH !  SWAP >R + 1- PIXEL  R> FOR INK @ BYTES @ ROT DUP >R B-HIGH @ UPWARDS  R> STRIDE @ + NEXT DROP ;
: BIG      ( c color col line -- )
  48 PEN C + !  81 PEN 10 + !  50 * + >R 8 LSHIFT +  R> DRAW  18 PEN C + !  2B PEN 10 + ! ;
\ Nobody may draw while a picture goes to the panel, nor the text's FRAME while we paint
: PAINTED  ( xt -- ) BEGIN SENDING? 0= UNTIL  1 BUSY !  CATCH  0 BUSY !  THROW  SEND ;
: TEXT-SHOWN ( -- ) 40 MS FRAME ;  \ FRAME wants some time since the last picture
: TEXT-WIPES ( -- ) ALL-CHANGED ;
: QUICK    ( lba a -- ) SWAP 9 LSHIFT DISK + SWAP 200 CARRY ;             \ SECTOR goes byte by byte
: READS    ( cluster a -- ) ['] QUICK IO !  ['] CHAIN CATCH  ['] SECTOR IO !  THROW DROP ;
