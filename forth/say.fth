\ say.fth: English text aloud, by a formant voice: no recordings and no network, some numbers for each sound.
\     SAY: the battery is at 85 %     the rest of the line. SAY ( a u -- ) is the same for a program
\     READ-OUT /readme.txt            a file
\     HUSH                            stops it, typed over USB meanwhile; so does any key
\     90 SAY-PACE !  140 SAY-PITCH !  percent of the usual speed; Hz, 118 is usual
\     SOUNDS-OF lighthouse            how it would say that. SAY-SOUNDS ( a u -- ) says such signs
\ Words are looked up in /say/words.bin, see tools/words.js, where it lies on the disk in memory, or if it is not
\ there in the store, as words (node tools/put.js build/say/words.bin); without it, or if they are not in it, by
\ some rules. After sound64.fth, ramdisk.fth and sys/write.fth.
\ Samples reach half of what is possible, as TUNE's do; how loud that is, LOUDER has set.
HEX
NATIVE-ON
LATEST @                           \ names up to SAY-PACE get hidden
\ ldp w0,w1,[x23],#8; add x0,x20,x0; sxtw x1,w1; 1: ldpsw x2,x3,[x0]; ldpsw x4,x5,[x0,#8]; ldrsw x6,[x0,#16];
\ mul x7,x1,x2; madd x7,x3,x5,x7; madd x7,x4,x6,x7; asr x1,x7,#24; stp w1,w5,[x0,#12]; add x0,x0,#20;
\ subs w22,w22,#1; b.ne 1b; mov w22,w1
\ ( x a n -- y ) n resonators, one after the other: y = a*x + b*y1 + c*y2. Each has a b c y1 y2; 1000000 is 1
CODE FILTERS 28C106E0 8B000280 93407C21 69400C02 69411404 B9801006 9B027C27 9B051C67 9B061C87 9358FCE1 29019401 91005000
  710006D6 54FFFEC1 2A0103F6 ;
CODE Q*     B84046E0 9B367C00 9358FC00 2A0003F6 ;       \ ( a b -- a*b/1000000 ) smull, asr
CODE >>     B84046E0 1AD62816 ;                         \ ( n bits -- n ) asr

\ --- the sounds. For each: sign; v vowel, s like one, n nasal, x other, p pause, - the end of one before;
\ ms, ms at least; how much it has its way with its neighbours, ms to them; three formants and how broad they
\ are, Hz, 0: as in the next sound; how loud are voice, breath, hiss; the hiss's middle and width, Hz; what follows
DECIMAL
CREATE SIGNS 512 ALLOT   SIGNS 512 ERASE
: NUMBER,  ( -- ) PARSE-NAME NUMBER DROP , ;
: SIGN,    ( -- ) PARSE-NAME DROP C@ , ;
: SIGNS:   ( n -- ) FOR HERE SIGN,  DUP @ 4 * SIGNS + !  SIGN, 15 FOR NUMBER, NEXT SIGN, NEXT ;
58 SIGNS:
1  v  119  56  2  35  448 1850 2427  53 163 172  83  36  2    0    0 2
2  -   85  44  2  42  325 2245 2518 120 180 250 118   0  0    0    0 0
3  v  120  60  2  35  531 1166 2575 120 129 250  38  88  0    0    0 4
4  -   90  32  2  49  530 1687 2460 120 180 250  62   3  2    0    0 0
5  v   96  48  2  35  900 1472 2524 150 214 126  86   0  4  600  300 6
6  -   90  40  2  49  578  927 2501 120 180 250  86  58  0    0    0 0
7  v  100  63  2  35  419 1055 2544 120 180 150 115  55  0    0    0 8
8  -   85  35  2  53  414  943 2369 120 180  94 133   2  3  600    0 0
9  v   96  48  2  28  453  755 2144  74 144 180 103  49  2    0    0 4
E  v  120  60  2  42  303 2184 2636 120 225 200  57   0  0    0    0 0
i  v   96  40  2  35  370 1786 2476  51 225 153  74  32  2    0    0 0
e  v  130  60  2  28  514 1679 2500 109 159 148 105  14  3  600    0 0
a  v  180  80  2  35  541 1631 2524 120 180 140 112   8  1    0    0 0
o  v  190 100  2  44  809 1030 2735 150 225 250  82   0  0    0    0 0
c  v  190  80  3  35  466  682 2744 120 225 163  71   2  2  600    0 0
V  v  120  48  2  35  394 1083 2438  58 161  90  73  33  2  600    0 0
U  v  160  70  2  42  298 1386 2250 120 180 133  89  22  1    0    0 0
u  v  163  60  2  28  517 1257 2554 120 180 123  85  42  2  600    0 0
@  v   80  32  1  28  363 1400 2450 120 180 166  97  32  2    0    0 0
I  v   72  40  1  28  298 1751 2427 120 180 265  91  43  0    0    0 0
R  v  160  70  3  42  452 1165 1650  92 167 204  85  27  0    0    0 0
w  s   60  55  4  42  354  764 2200  96 180 120  33  13  0    0    0 0
y  s   56  50  4  42  215 2184 2400 120  89 250  68   0  0    0    0 0
r  s   75  40  4  34  309 1214 1759 120 180 250  84  26  0    0    0 0
l  s   75  50  4  28  385  969 2750 120 180 106  58  32  1    0    0 0
m  n   94  50  5  25  210 1286 2136 120 180 250  92  29  0    0    0 0
n  n   70  45  6  25  241 1384 2391 120 225  90  68  27  0    0    0 0
N  n  106  50  6  31  235 1545 2366 120 225  90 112  42  0    0    0 0
p  x   70  50  6  20  205  900 2200 120 180 200   0   0  0    0    0 !
!  x   13  10  6   7  473 1031 2107  64 180 108   1  23  8 1720 2998 "
t  x   65  45  6  25  282 1558 2508 120 225 313   0   0  0    0    0 #
#  x   14  14  6   7  457 1875 2958  71 115 250  10   7  7 4211 2538 "
k  x   65  45  6  31  211    0 2400 120 180 200   0   0  0    0    0 $
$  x   18  18  6   7  481    0 2766  65 128 250   0  20  4 2583 2362 "
"  x   44  12  1  11    0    0    0 120 150 200   0  95  0    0    0 0
b  x   65  45  6  21  202  900 2200 120 180 250  20   0  0    0    0 %
%  x    8   8  6   7  400 1338 1994 112 180 116  57  39  4 1770 3055 0
d  x   60  40  6  20  208 1519 2427 120 180 250  20   0  0    0    0 &
&  x   10  10  6   7  278 1756 2720 120 180 250  41  38  4 2935 1936 0
g  x   60  40  6  31  253    0 1978 120 180 250  20   0  0    0    0 *
*  x   14  14  6   7  320    0 2699  91 180 250  33  45 11 2671 2217 0
x  x   25  20  5  14  261 1606 2312 120 180 250  78  11  2    0    0 0
h  x   60  40  1  21    0    0    0 120 150 200   0  85  0    0    0 0
f  x  119  75  5  28  375 1050 2150  89 180 250   2   0  5 5746 5971 0
v  x   60  40  5  28  200 1433 1939 120 180 204  43  42  3 7894 4693 0
T  x   90  60  5  28  375 1350 2550 150 180 107   0   0  3 7550 4770 0
D  x   45  30  5  28  300 1431 2351 120 144 250  24  30  1 7122 5962 0
s  x  131  70  5  22  300 1650 2080  56 180 250   6   0 24 4579 1568 0
z  x   75  45  5  28  202 1749 3348 120 180 234  13  88 16 5724 1917 0
S  x  105  88  5  31  468 2700 3125 120 180  90   0  12 32 4390  710 0
Z  x   56  45  5  31  260 1800 2500 125 150 200  90   0 150 3500  720 0
C  x   69  40  6  25  250 1619 3300 120 225 250   0   0  1    0    0 (
(  x   75  55  5  14  483 2313 3125  84 196  90   0  19 36 4433 1249 0
J  x   50  35  6  25  202 1613 2600 120 180 250  20   0  0    0    0 )
)  x   50  35  5  14  320 2463 3221 120  70 250   1  43 23 5546  987 0
_  p   60  60  0  14    0    0    0 100 150 200   0   0  0    0    0 0
,  p  180 180  0  14    0    0    0 100 150 200   0   0  0    0    0 0
.  p  350 350  0  14    0    0    0 100 150 200   0   0  0    0    0 0
HEX
: ROW-OF   ( c -- row | 0 ) 7F AND 4 * SIGNS + @ ;
: KIND-OF  ( c -- kind ) ROW-OF DUP IF 4 + @ THEN ;
: VOWEL?   ( c -- f ) KIND-OF 76 = ;
: ONE-OF?  ( c a u -- f ) 0 SWAP FOR >R 2DUP C@ = R> OR SWAP 1+ SWAP NEXT NIP NIP ;

\ --- from signs to pieces: a sign, how many times 5 ms, stress ---
400 CONSTANT SAID-MAX
CREATE SAID SAID-MAX 10 + ALLOT   VARIABLE SAID#        \ the signs of a sentence
CREATE PARTS-OF SAID-MAX 3 * 4 * ALLOT   VARIABLE PARTS#
VARIABLE PACE  64 PACE !
VARIABLE STRESS                    \ 0, 1 a little, 2
: SAID@    ( i -- c ) DUP SAID# @ < IF SAID + C@ ELSE DROP 0 THEN ;
: MARK?    ( c -- f ) DUP 27 = SWAP 60 = OR ;
: AFTER    ( i -- c ) BEGIN 1+ DUP SAID@ MARK? 0= UNTIL SAID@ ;
: LAST?    ( i -- f ) \ no more vowels before a pause?
  BEGIN 1+ DUP SAID@ DUP 0= OVER S" ,.?" ONE-OF? OR IF 2DROP -1 EXIT THEN
    DUP 20 = SWAP VOWEL? OR UNTIL DROP 0 ;
: PERCENT  ( n percent -- n ) * 64 / ;
: HOW-LONG ( i c -- percent ) \ as Klatt measured it, about
  KIND-OF DUP 76 = IF DROP
    STRESS @ 2 = IF 64 ELSE STRESS @ IF 55 ELSE 3E THEN THEN
    OVER AFTER S" ptkfsTSC" ONE-OF? IF 50 PERCENT THEN  SWAP LAST? IF 8C PERCENT THEN EXIT THEN
  70 = IF DROP 64 EXIT THEN
  AFTER KIND-OF DUP 0= OVER 76 = OR SWAP 70 = OR IF 64 ELSE 4B THEN ;
: PART,    ( row frames stress -- )
  PARTS# @ 4 * PARTS-OF + >R  R@ 2 + C!  FF MIN R@ 1+ C!  @ R> C!  1 PARTS# +! ;
VARIABLE TENSE                     \ the stress of this one
: PARTS,   ( i c -- ) \ one sound, with what follows it
  DUP VOWEL? STRESS @ AND TENSE !  2DUP HOW-LONG >R  ROW-OF BEGIN DUP WHILE
    DUP @ 22 = IF OVER AFTER DUP VOWEL? SWAP S" rlwy" ONE-OF? OR ELSE -1 THEN IF     \ breath only before a voice
      DUP 8 + @ OVER C + @ SWAP OVER - R@ PERCENT +  64 * PACE @ /  2 + 5 / 1 MAX
      OVER SWAP TENSE @ PART, THEN
    44 + @ ROW-OF REPEAT 2DROP R> DROP ;
: ANALYSE  ( -- )
  0 PARTS# !  0 STRESS !  0 BEGIN DUP SAID# @ < WHILE
    DUP SAID@  DUP 27 = IF 2 STRESS ! THEN  DUP 60 = IF 1 STRESS ! THEN  DUP 3F = IF DROP 2E THEN
    DUP ROW-OF IF 2DUP PARTS, DUP VOWEL? IF 0 STRESS ! THEN THEN DROP 1+ REPEAT DROP ;

\ --- where each number of the voice is just now. Numbers: 0 1 2 formants, 3 4 5 their width, 6 voice,
\ 7 breath, 8 hiss, 9 its middle, A its width ---
VARIABLE THIS   VARIABLE FRAME#    \ piece, and which 5 ms of it
: PART-OF  ( i -- a ) 0 MAX PARTS# @ 1- MIN 4 * PARTS-OF + ;
: LONG     ( i -- frames ) PART-OF 1+ C@ ;
: VALUE-OF ( i k -- n )
  OVER PARTS# @ < 0= IF NIP DUP 3 < IF 3E8 * 1F4 + ELSE DROP BB8 THEN EXIT THEN
  OVER PART-OF C@ ROW-OF OVER 4 * + 18 + @ ?DUP IF NIP NIP EXIT THEN
  DUP 3 < OVER 8 > OR IF SWAP 1+ SWAP RECURSE ELSE 2DROP 0 THEN ;
: RANK-OF  ( i -- n ) PART-OF C@ ROW-OF 10 + @ ;
: WAY-OF   ( i -- ms ) PART-OF C@ ROW-OF 14 + @ ;
: MIXED    ( x y m t -- n ) >R >R OVER - R> * R> / + ;         \ m of t steps from x to y
: HALFWAY  ( i j k -- n ) \ the number where piece i ends and j begins: formants as their ranks say, loudness the mean
  DUP 5 > IF >R R@ VALUE-OF SWAP R> VALUE-OF + 1 >> EXIT THEN
  >R OVER R@ VALUE-OF OVER R> VALUE-OF OVER - >R >R
  RANK-OF SWAP RANK-OF OVER + 1 MAX  R> R> ROT >R ROT * R> / + ;
: STEPS    ( i k -- n ) \ how long this piece is on the way from or to its neighbour i
  5 > IF DROP 3 ELSE WAY-OF THIS @ WAY-OF MAX 5 / THEN  THIS @ LONG 2 / MIN ;
: BEFORE-IT ( -- i ) THIS @ 1- 0 MAX ;
: BEHIND-IT ( -- i ) THIS @ 1+ PARTS# @ 1- MIN ;
: TRACK    ( k -- n )
  >R  THIS @ R@ VALUE-OF                                                   ( x )
  R@ 6 9 WITHIN THIS @ LONG 4 < AND  THIS @ PART-OF C@ KIND-OF 78 = AND IF R> DROP EXIT THEN
  FRAME# @ BEFORE-IT R@ STEPS 2DUP < IF                                    ( x frame steps )
    DUP ROT -  R> SWAP >R SWAP >R  BEFORE-IT THIS @ ROT HALFWAY  R> R> SWAP MIXED EXIT THEN  2DROP
  BEHIND-IT R@ STEPS  FRAME# @ 1+ THIS @ LONG - OVER +  DUP 0 > IF         ( x steps m )
    SWAP 1+ R> SWAP >R SWAP >R  THIS @ BEHIND-IT ROT HALFWAY  R> R> MIXED EXIT THEN
  2DROP R> DROP ;

\ --- the numbers of a resonator: 22050 samples a second ---
1000000 CONSTANT ONE
: COSINE   ( f -- c ) \ of its angle: the series for the half of it
  956 * DUP Q* DUP DUP Q* >R  ONE OVER 1 >> -  R@ 18 / +  SWAP R@ Q* 2D0 / -  R> DUP Q* 9D80 / +  DUP Q* 2* ONE - ;
: RESONATOR ( f width a -- r )
  >R  956 * DUP DUP Q*  2DUP Q* 6 / NEGATE  SWAP 1 >> +  SWAP - ONE +      ( f r )
  DUP DUP Q* NEGATE R@ 8 + !  SWAP COSINE OVER Q* 2* DUP R@ 4 + !  ONE SWAP - R@ 8 + @ - R> ! ;

A CONSTANT #TRACT                  \ 3 formants that move, 7 that stay
CREATE TRACT #TRACT 1+ 14 * ALLOT  \ the last one is for the hiss
: POLE     ( i -- a ) 14 * TRACT + ;
CREATE UPPER  D48 , DC , 1130 , 10E , 1518 , 140 , 1900 , 15E , 1CE8 , 190 , 20D0 , 1F4 , 251C , 258 ,
CREATE NOW-AT 2C ALLOT             \ the numbers of this frame
: NOW@     ( k -- n ) 4 * NOW-AT + @ ;
VARIABLE PITCH  76 PITCH !         \ where a sentence begins, Hz; it falls by 22
VARIABLE FRAMES#   VARIABLE FRAME-AT   \ of the sentence, and how many are over
VARIABLE TONE-NOW                  \ 16 times the pitch
VARIABLE PHASE   VARIABLE PULSE    \ 10000 is a period
VARIABLE VOICED                    \ loudness of the voice, new with each pulse
VARIABLE SEED
20000 CONSTANT SAY-GAIN
: PREPARE  ( -- ) \ before a sentence
  TRACT #TRACT 1+ 14 * ERASE  7 FOR UPPER R@ 1- 8 * + DUP @ SWAP 4 + @ R@ 2 + POLE RESONATOR DROP NEXT
  0 PARTS# @ FOR R@ 1- LONG + NEXT FRAMES# !  0 FRAME-AT !  0 PHASE !  0 VOICED !  1 SEED !  PITCH @ 10 * TONE-NOW ! ;
: TONE-GOAL ( -- Hz )
  PITCH @  16 FRAME-AT @ * FRAMES# @ / -
  THIS @ PART-OF 2 + C@ DUP 2 = IF DROP 1A ELSE IF A ELSE 0 THEN THEN +    \ higher where the stress is
  82 FRAMES# @ FRAME-AT @ - - DUP 0 > IF                                   \ the end falls, or asks
    SAID# @ 1- SAID@ 3F = IF 32 ELSE -14 THEN * 82 / + ELSE DROP THEN ;
: NEW-FRAME ( -- )
  B FOR R@ 1- TRACK R@ 1- 4 * NOW-AT + ! NEXT
  3 FOR R@ 1- NOW@ R@ 2 + NOW@ R@ 1- POLE RESONATOR DROP NEXT
  9 NOW@ A NOW@ #TRACT POLE RESONATOR ONE SWAP - #TRACT POLE !
  TONE-GOAL 10 * TONE-NOW @ - 3 >> TONE-NOW +!  TONE-NOW @ 1000 * 5622 / PULSE ! ;
: SAMPLE1  ( -- n )
  PHASE @ PULSE @ + DUP FFFF > IF 10000 - 6 NOW@ VOICED ! THEN PHASE !
  SEED @ 41C64E6D * 3039 + DUP SEED !  12 >>                               ( noise )
  PHASE @ 9999 < IF                  \ the voice: air flows for 6 tenths of a period and stops at once
    DUP PHASE @ C LSHIFT 9999 U/MOD NIP  DUP 3 * 2000 SWAP - * C >> VOICED @ *
  ELSE DUP 1 >> 0 THEN                                                     ( noise breath voice )
  SWAP 7 NOW@ * 2 >> +  TRACT #TRACT FILTERS
  SWAP 8 NOW@ *  #TRACT POLE 1 FILTERS  3 * +  SAY-GAIN Q*  -3FFF MAX 3FFF MIN ;

\ --- to the speaker ---
VARIABLE HUSHED                    \ no more
VARIABLE SAYING                    \ busy
6E CONSTANT #FRAME                 \ samples in 5 ms
CREATE SAY-OUT #FRAME 8 * ALLOT   VARIABLE OUT#          \ 4 frames
: QUIET?   ( -- f ) HUSHED @ IF -1 ELSE INKEY DUP IF -1 HUSHED ! THEN 0= 0= THEN ;
: SAY-ROOM? ( -- f ) \ wait for a single PCM piece, but a tap/TYPE-IN can hush it meanwhile
  PCM-ROOM? IF -1 EXIT THEN
  TICKS BEGIN QUIET? IF DROP 0 EXIT THEN PCM-ROOM? IF DROP -1 EXIT THEN
    PAUSE DUP TICKS SWAP - HZ 2* U< 0= UNTIL DROP S" the sound is stuck" ERROR ;
: FLUSHED  ( -- ) OUT# @ IF SAY-ROOM? IF SAY-OUT OUT# @ 2* PCM THEN THEN 0 OUT# ! ;
: FRAME-OUT ( -- )
  NEW-FRAME  #FRAME FOR SAMPLE1 OUT# @ 2* SAY-OUT + W!  1 OUT# +! NEXT  1 FRAME-AT +!
  OUT# @ #FRAME 4 * = IF FLUSHED THEN ;
: UTTER    ( -- ) \ what is in SAID
  ANALYSE  PARTS# @ 0= IF EXIT THEN  PREPARE  0 OUT# !
  PARTS# @ FOR PARTS# @ R@ - THIS !
    THIS @ LONG FOR THIS @ LONG R@ - FRAME# !  QUIET? IF R> R> 2DROP EXIT THEN  FRAME-OUT NEXT
  NEXT FLUSHED ;

\ --- the dictionary, see tools/words.js ---
VARIABLE WORDS-AT                  \ where it is, or 0
: IN-PLACE ( entry -- a u | 0 ) \ a file where it lies on the disk, if it lies there in one piece
  DUP 1C + @ SWAP CLUSTER DUP >R  OVER 1- 0 MAX CLUS# @ 200 * / FOR
    DUP LINK OVER 1+ = 0= IF R> R> 2DROP 2DROP 0 EXIT THEN 1+ NEXT DROP
  R> 2 - CLUS# @ * DATA @ + 9 LSHIFT DISK + SWAP ;
: WORDS?   ( a -- ) DUP S" WRDS" DROP 4 SAME? IF WORDS-AT ! ELSE DROP THEN ;
: WORDS-FILE ( -- ) 0 WD !  S" say" FOUND IF S" /say/words.bin" PARENT FOUND ?DUP IF IN-PLACE IF WORDS? THEN THEN THEN ;
: OPEN-WORDS ( -- )
  0 WORDS-AT !  WORDS-FILE  WORDS-AT @ IF EXIT THEN
  S" MODEL" FIND ?DUP IF 4 + @ S" words" ROT EXECUTE IF WORDS? ELSE DROP THEN THEN ;
: BLOCK-OF ( i -- a ) 4 * C + WORDS-AT @ + @ WORDS-AT @ + ;
: ORDER-OF ( a u b v -- n ) \ <0: a comes before b
  ROT 2DUP SWAP - >R MIN FOR                                               ( a b )
    OVER C@ OVER C@ - ?DUP IF NIP NIP R> R> 2DROP EXIT THEN  1+ SWAP 1+ SWAP NEXT 2DROP R> ;
VARIABLE SOUGHT   VARIABLE SOUGHT#   VARIABLE GUESS#
CREATE GUESS 20 ALLOT
: BLOCK-IS ( -- i ) \ the last one that begins with the word or with one before it
  0 WORDS-AT @ 8 + @ BEGIN 2DUP SWAP - 1 > WHILE                           ( lo hi )
    2DUP + 2 /  DUP BLOCK-OF COUNT F AND SOUGHT @ SOUGHT# @ ORDER-OF 0 >
    IF NIP ELSE ROT DROP SWAP THEN REPEAT DROP ;
: LOOK-UP  ( a u -- sounds | 0 )
  WORDS-AT @ 0= OVER 1- F U< 0= OR IF 2DROP 0 EXIT THEN
  SOUGHT# ! SOUGHT !  BLOCK-IS BLOCK-OF 40 FOR                             ( a )
    COUNT DUP 0= IF 2DROP R> DROP 0 EXIT THEN
    10 U/MOD 2DUP + GUESS# !  GUESS + SWAP >R OVER SWAP R@ MOVE R> +        ( sounds )
    GUESS# @ SOUGHT# @ = IF GUESS SOUGHT @ SOUGHT# @ SAME? IF R> DROP EXIT THEN THEN
    BEGIN COUNT 80 AND UNTIL NEXT DROP 0 ;

\ --- one word: the dictionary, else with an ending, letter by letter, as two words, by rules ---
CREATE THE-WORD 24 ALLOT  THE-WORD 24 ERASE              \ small letters, 0 before and behind
VARIABLE WORD#
: W>       ( i -- a ) THE-WORD 1+ + ;
: SAID,    ( c -- ) SAID# @ SAID-MAX < IF SAID SAID# @ + C! 1 SAID# +! ELSE DROP THEN ;
: SAID-S,  ( a u -- ) FOR COUNT SAID, NEXT DROP ;
: SAID-D,  ( sounds -- ) BEGIN COUNT DUP 7F AND SAID, 80 AND UNTIL DROP ;
: HAS      ( u -- sounds | 0 ) 0 W> SWAP LOOK-UP ;
: HAS-E    ( u -- sounds | 0 ) \ with an e behind
  DUP W> DUP C@ >R 65 OVER C! SWAP 1+ HAS R> ROT C! ;
: HAS-ONE  ( u -- sounds | 0 ) \ stopp, plann
  DUP 2 > IF DUP W> DUP 1- C@ SWAP 2 - C@ = IF 1- HAS EXIT THEN THEN DROP 0 ;
: ENDS?    ( a u -- f ) WORD# @ OVER - DUP 1 < IF 2DROP DROP 0 ELSE W> SWAP SAME? THEN ;
: LAST-ONE? ( a u -- f ) SAID# @ 1- SAID@ ROT ROT ONE-OF? ;
: WITH-S   ( -- ) S" szSZCJ" LAST-ONE? IF S" Iz" ELSE S" ptkfT" LAST-ONE? IF S" s" ELSE S" z" THEN THEN SAID-S, ;
: WITH-D   ( -- ) S" td" LAST-ONE? IF S" Id" ELSE S" pkfTsSC" LAST-ONE? IF S" t" ELSE S" d" THEN THEN SAID-S, ;
: LESS     ( n -- u ) WORD# @ SWAP - ;
: WITH-ENDING? ( -- f ) \ the same is done in tools/words.js
  S" 's" ENDS? IF 2 LESS HAS DUP IF SAID-D, WITH-S -1 THEN EXIT THEN
  S" s" ENDS? IF 1 LESS HAS ?DUP 0= IF S" es" ENDS? IF 2 LESS HAS ELSE 0 THEN THEN
    DUP IF SAID-D, WITH-S -1 THEN EXIT THEN
  S" ed" ENDS? IF 1 LESS HAS ?DUP 0= IF 2 LESS HAS ?DUP 0= IF 2 LESS HAS-ONE THEN THEN
    DUP IF SAID-D, WITH-D -1 THEN EXIT THEN
  S" ing" ENDS? IF 3 LESS HAS ?DUP 0= IF 3 LESS HAS-E ?DUP 0= IF 3 LESS HAS-ONE THEN THEN
    DUP IF SAID-D, S" iN" SAID-S, -1 THEN EXIT THEN
  S" ly" ENDS? IF 2 LESS HAS DUP IF SAID-D, S" l" LAST-ONE? 0= IF 6C SAID, THEN 45 SAID, -1 THEN EXIT THEN  0 ;

\ A language: its vowels, the letters that make the one before soft, its rules.
\ Rules: [before<]letters[>behind]=sounds. The first that fits is taken. Before and behind: ^ and $ no letter,
\ V a vowel, C another, F a soft one, or a certain letter. Letters are bytes from 61 on
CREATE ENGLISH  S" aeiouy" DUP C, S,  S" eiy" DUP C, S,  S" ^<un=un ness>$=n@s less>$=l@s ful>$=f@l ically>$=iklE ity>$=itE ^<a>$=@ ^<are>$=or ^<ar>V=@r V<ar>$=R arr>V=ar
ar>V=er ar>$=@r war>C=wcr ^w<a>=o a>w=c au=c aw=c all=cl al>k=c able>$=@b@l ai=1 air=er ay=1 a>Ce$=1 ange=1nJ
aste>$=1st a>tion=1 a>CiV=1 a>Cy$=1 ation=1S@n a>$=@ al>$=@l age>$=iJ a=a
^Cr<e>CV=E t<ed>$=Id d<ed>$=Id ^b<e>CV=I bb=b b>$=b mb>$=m b=b
^<ch>r=k sch=sk ch=C ^<cz=z ck=k cc>F=ks cc=k ci>V=S c>F=s c=k
dd=d dge=J d=d
ee=E eer=Er ear>C=R ear=Er ea=E er>V=er er=R eigh=1 ei=E ^<eu=yU eu=U ew=yU ey>$=E x<es>$=Iz s<es>$=Iz h<es>$=Iz
c<es>$=Iz g<es>$=Iz es>$=z pk<ed>$=t ed>$=d en>$=@n el>$=@l et>$=it ement=m@nt e>Ce$=E ^e<e>$=E h<e>$=E m<e>$=E
w<e>$=E e>$= ^C<e>CV=E e=e
ff=f f=f
gg=g ^<gn=n gn>$=n ght=t ^<gh=g gh= ^g<e>=e ge>$=J gu>V=g g>F=J g=g
h=h
igh=3 ight=3t ign>$=3n ild>$=3ld ind>$=3nd ir=R ier>$=ER ies>$=Ez ie>$=3 ie=E i>Ce$=3 ique>$=Ek ion>$=y@n
ious=E@s ing>$=iN ism=iz@m i>$=E ^<i>V=3 ^C<i>CV=3 i>ous=E i>V=E i=i
j=J
^<kn=n kk=k k=k
le>$=@l ll=l l=l
mm=m m=m
ng>$=N ng=Ng n>k=N nn=n n=n
oo>k=V oor=cr oo=U oar=cr oa=7 oe>$=7 oi=9 oy=9 old>$=7ld oll>$=7l ough=c ould=Vd ou=5 ous>$=@s ow>$=7 ow=5
or>$=R ^w<or>=R or=cr o>Ce$=7 o>$=7 o>CV=7 on>$=@n o=o
ph=f pp=p ^<ps=s p=p
qu>e$=k qu=kw q=k
^<rh=r rr=r ^<wr=r r=r
ssion=S@n sion=Z@n sure>$=ZR ss=s sh=S V<s>V=z ^<sc>F=s sc>F=s V<s>$=z s=s
tion=S@n ture>$=CR tch=C th=T tt=t ti>V=S t=t
^<u>CV=yU ur>V=Vr ur=R ui=U ue>$=U ue=U u>Ce$=U ^C<u>CV=U ull>$=Vl uy=3 u=u
v=v
^<who=hU ^<wh=w wh=w w=w
^<x=z x=ks
^<y=y y>Ce$=3 ^C<y>$=3 ^CC<y>$=3 y>$=E y=i
zz=z z=z
" S, 0 C,
VARIABLE LANGUAGE  ENGLISH LANGUAGE !
: VOWELS   ( -- a u ) LANGUAGE @ COUNT ;
: SOFT     ( -- a u ) VOWELS + COUNT ;
: RULES    ( -- a ) SOFT + ;
: FITS?    ( c rule's -- f )
  DUP 60 > IF = EXIT THEN  DUP 5E = OVER 24 = OR IF DROP 0= EXIT THEN
  DUP 56 = IF DROP VOWELS ONE-OF? EXIT THEN  46 = IF SOFT ONE-OF? EXIT THEN
  DUP 0= SWAP VOWELS ONE-OF? OR 0= ;
: BEFORE#  ( rule -- n ) \ how many letters must stand before
  0 OVER BEGIN COUNT DUP 3D = IF 2DROP 2DROP 0 EXIT THEN 3C = 0= WHILE SWAP 1+ SWAP REPEAT DROP NIP ;
VARIABLE TAKEN   VARIABLE TAKING   \ letters the rule is for
: TRY-RULE ( i rule -- sounds | 0 )
  0 TAKEN !  -1 TAKING !  2DUP BEFORE# - W> OVER BEGIN COUNT DUP 3D = 0= WHILE    ( i rule word rule )
    DUP 3C = IF DROP 0 TAKEN ! ELSE DUP 3E = IF DROP 0 TAKING ! ELSE
      >R OVER C@ R> FITS? 0= IF 2DROP 2DROP 0 EXIT THEN
      SWAP 1+ SWAP  TAKING @ IF 1 TAKEN +! THEN THEN THEN
  REPEAT DROP NIP NIP NIP ;
: RULED,   ( sounds -- ) \ until the space; the first full vowel gets the stress
  BEGIN COUNT DUP 20 > WHILE
    DUP VOWEL? OVER 40 = 0= AND STRESS @ AND IF 27 SAID, 0 STRESS ! THEN SAID, REPEAT 2DROP ;
: NEXT-RULE ( rule -- rule ) BEGIN COUNT 21 < UNTIL ;
: BY-RULE  ( i -- i ) \ one step
  RULES BEGIN DUP C@ WHILE  2DUP TRY-RULE ?DUP IF RULED, DROP TAKEN @ + EXIT THEN  NEXT-RULE REPEAT DROP 1+ ;
: BY-RULES ( -- ) 1 STRESS !  0 BEGIN DUP WORD# @ < WHILE BY-RULE REPEAT DROP ;

: GAP      ( -- ) SAID# @ IF 20 SAID, THEN ;
: NTH      ( n a u -- a u ) \ of words with a space after each
  DROP SWAP FOR BEGIN COUNT 21 < UNTIL NEXT  DUP BEGIN COUNT 21 < UNTIL OVER - 1- ;
: SPELL    ( -- )
  WORD# @ FOR WORD# @ R@ - W> C@ 61 - DUP 1A U< IF
    GAP S" '1 b'E s'E d'E 'E 'ef J'E '1C '3 J'1 k'1 'el 'em 'en
'7 p'E k'yU 'or 'es t'E y'U v'E d'ubly`U 'eks w'3 z'E " NTH SAID-S,
  ELSE DROP THEN NEXT ;
VARIABLE CAPITALS                  \ how many of its letters
: LETTERS? ( -- f ) \ to be spelled
  WORD# @ 1 =  CAPITALS @ WORD# @ = WORD# @ 5 < AND OR IF -1 EXIT THEN
  WORD# @ FOR R@ 1- W> C@ VOWELS ONE-OF? IF R> DROP 0 EXIT THEN NEXT -1 ;
: TWO-WORDS? ( -- f ) \ touchscreen, if it were not in it
  WORD# @ 5 - 0 MAX FOR  R@ 2 + HAS IF  R@ 2 + W> WORD# @ R@ 2 + - LOOK-UP IF
    R@ 2 + HAS SAID-D,  R> 2 + W> THE-WORD 1+ WORD# @ + OVER - LOOK-UP SAID-D, -1 EXIT THEN THEN NEXT 0 ;
: WORD,    ( -- ) \ THE-WORD
  SAID# @ >R  LETTERS? WORD# @ HAS 0= AND IF SPELL R> DROP EXIT THEN
  GAP WORD# @ HAS ?DUP IF SAID-D, ELSE WITH-ENDING? 0= IF TWO-WORDS? 0= IF BY-RULES THEN THEN THEN
  R> DUP 1 > IF DUP 2 - SAID + S" D@" DROP 2 SAME? IF DUP AFTER VOWEL? IF  \ the end: not th@
    45 OVER 1- SAID + C! THEN THEN THEN DROP ;
: PLAIN,   ( a u -- ) \ a word of ours
  0 CAPITALS !  DUP WORD# !  0 W> SWAP MOVE  0 WORD# @ W> C!  WORD, ;

\ --- text ---
VARIABLE TEXT   VARIABLE TEXT#     \ what is left
VARIABLE BEFORE                    \ the character before it
: CH       ( i -- c | 0 ) DUP TEXT# @ U< IF TEXT @ + C@ ELSE DROP 0 THEN ;
: ON       ( -- ) 0 CH BEFORE !  1 TEXT +!  -1 TEXT# +! ;
: DIGIT?   ( c -- f ) 30 3A WITHIN ;
: CAPITAL? ( c -- f ) 41 5B WITHIN ;
: SMALL?   ( c -- f ) 61 7B WITHIN ;
: LETTER?  ( c -- f ) 20 OR SMALL? ;
: MORE-OF-IT? ( -- f ) \ does the word go on? forthOs are two
  WORD# @ 0= IF -1 EXIT THEN  WORD# @ 1D > IF 0 EXIT THEN
  0 CH E2 = 2 CH 99 = AND IF ON ON THEN                                    \ a curly '
  0 CH 27 = 0 CH 99 = OR 1 CH LETTER? AND  0 CH LETTER? OR  0 CH CAPITAL? BEFORE @ SMALL? AND 0= AND ;
: A-WORD   ( -- )
  0 WORD# !  0 CAPITALS !  BEGIN MORE-OF-IT? WHILE
    0 CH DUP 99 = IF DROP 27 THEN  DUP CAPITAL? IF 1 CAPITALS +! 20 + THEN WORD# @ W> C!  1 WORD# +!  ON REPEAT
  0 WORD# @ W> C!  WORD# @ 1 = 0 CH DIGIT? AND IF SPELL ELSE WORD, THEN ;  \ a, but A4

: SAY-N    ( n -- )
  DUP F423F > IF F4240 /MOD RECURSE S" million" ELSE  DUP 3E7 > IF 3E8 /MOD RECURSE S" thousand" ELSE
  DUP 63 > IF 64 /MOD RECURSE S" hundred" ELSE
  DUP 14 < IF 0 SWAP 
    S" zero one two three four five six seven eight nine ten
eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen
nineteen " NTH
  ELSE A /MOD 2 -
    S" twenty thirty forty fifty sixty seventy eighty ninety " NTH THEN THEN THEN THEN
  PLAIN, ?DUP IF RECURSE THEN ;
: DIGITS#  ( -- n ) 0 BEGIN DUP CH DIGIT? WHILE 1+ REPEAT ;
: DIGITS>  ( n count -- n ) FOR A * 0 CH 30 - + ON NEXT ;
: GROUP?   ( -- f ) 0 CH 2C = 1 CH DIGIT? AND 2 CH DIGIT? AND 3 CH DIGIT? AND 4 CH DIGIT? 0= AND ;
: A-NUMBER ( -- )
  DIGITS# DUP 9 >  BEFORE @ 2E = OR  0 CH 30 = 1 CH DIGIT? AND OR IF       \ 007, .14: one by one
    FOR 0 1 DIGITS> SAY-N NEXT EXIT THEN
  0 SWAP DIGITS>  BEGIN GROUP? OVER 1F0000 < AND WHILE ON 3 DIGITS> REPEAT  SAY-N ;

: PAUSE,   ( -- ) SAID# @ IF SAID# @ 1- SAID@ 2C = 0= IF 2C SAID, THEN THEN ;
: END,     ( c -- ) \ of a sentence: say it
  SAID# @ 0= IF DROP EXIT THEN  SAID# @ 1- SAID@ 2C = IF -1 SAID# +! THEN  SAID, UTTER  0 SAID# ! ;
: A-SIGN   ( c -- ) \ by its name, but not a row of them
  DUP BEFORE @ = OVER 1 CH = OR IF DROP EXIT THEN
  S" %percent $dollars &and @at #number +plus =equals
*star /slash \backslash _underscore  " DROP
  BEGIN DUP C@ 20 = IF 2DROP EXIT THEN  2DUP C@ = 0= WHILE BEGIN COUNT 21 < UNTIL REPEAT
  NIP 0 SWAP 1+ 0 NTH PLAIN, ;
: OTHER    ( c -- ) \ neither letter nor digit
  DUP 21 < IF A = 1 CH A = AND IF 2E END, THEN EXIT THEN                   \ an empty line
  DUP 2E = 1 CH DIGIT? AND IF DROP S" point" PLAIN, EXIT THEN
  DUP 2E = 1 CH LETTER? AND IF DROP S" dot" PLAIN, EXIT THEN
  DUP S" .!?" ONE-OF? IF DUP 1 CH = IF DROP ELSE 3F = IF 3F ELSE 2E THEN END, THEN EXIT THEN
  DUP 3A = BEFORE @ DIGIT? AND 1 CH DIGIT? AND IF DROP EXIT THEN           \ 10:30
  DUP S" ,;:()" ONE-OF? IF DROP PAUSE, EXIT THEN
  DUP 2D = IF DROP  BEFORE @ 21 < IF 1 CH DIGIT? IF S" minus" PLAIN, ELSE 1 CH 21 < IF PAUSE, THEN THEN THEN EXIT THEN
  A-SIGN ;
: SPEAK    ( -- ) \ the TEXT
  0 SAID# !  0 BEFORE !  BEGIN TEXT# @ 0 > HUSHED @ 0= AND WHILE
    SAID# @ F0 > BEFORE @ 21 < AND IF 2C END, THEN                         \ a long one, in pieces
    0 CH DUP LETTER? IF DROP A-WORD ELSE DUP DIGIT? IF DROP A-NUMBER ELSE OTHER ON THEN THEN
  REPEAT  HUSHED @ 0= IF 2E END, THEN ;
: SAY-FINISH ( sound-was-on -- ) PCM-END 0= IF SOUND-OFF THEN ;
: ALOUD    ( xt -- ) \ with the speaker on; as it was afterwards, whatever happens
  SAYING @ IF DROP S" speaks already, HUSH" ERROR THEN
  SOUND-LIVE @ >R  SOUND-ON IF 5622 1 PCM-ON ELSE 0 THEN 0= IF DROP R> 0= IF SOUND-OFF THEN S" no sound" ERROR THEN
  -1 SAYING !  0 HUSHED !  CATCH  R> ['] SAY-FINISH CATCH
  0 SAYING ! ?DUP IF >R DROP R> THROW THEN THROW ;

\ --- all before this gets hidden ---
PACE CONSTANT SAY-PACE   PITCH CONSTANT SAY-PITCH
: SAY      ( a u -- ) TEXT# ! TEXT !  ['] SPEAK ALOUD ;
: SAY:     ( -- ) SRC @ >IN @ +  SRC# @ >IN @ -  SRC# @ >IN !  SAY ;       \ the rest of the line
: READ-OUT ( -- ) PARSE-NAME RESOLVE DUP IN-PLACE ?DUP IF ROT DROP ELSE FETCH THEN SAY ;
: HUSH     ( -- ) -1 HUSHED ! ;
: SAY-ACTIVE? ( -- f ) SAYING @ ;
: SAY-CLEAR ( -- ) HUSH  SAID SAID-MAX 10 + ERASE  PARTS-OF SAID-MAX 3 * 4 * ERASE
  SAY-OUT #FRAME 8 * ERASE  THE-WORD 24 ERASE  GUESS 20 ERASE  TRACT #TRACT 1+ 14 * ERASE  NOW-AT 2C ERASE
  0 TEXT !  0 TEXT# !  0 SAID# !  0 PARTS# !  0 OUT# !  0 SOUGHT !  0 SOUGHT# !
  S" PCM-WIPE" FIND ?DUP IF 4 + @ EXECUTE THEN ;
: SAY-SOUNDS ( a u -- ) 0 SAID# ! SAID-S,  ['] UTTER ALOUD ;
: SOUNDS-OF ( -- ) 0 SAID# !  PARSE-NAME TEXT# ! TEXT !  0 BEFORE !  A-WORD  SAID SAID# @ TYPE ;
OPEN-WORDS
S" SAY-PACE" FIND !  -1 SEEN !
NATIVE-OFF
DECIMAL
