\ info.fth: sprites, states and kinds of things, from info.c. Numbers are those of
\ info.h, but only what the shareware episode can show is filled in.
DECIMAL
CREATE SPRNAMES             \ 4 letters each
ROW, TROOSHTGPUNGPISGPISFSHTFSHT2CHGGCHGFMISGMISFSAWGPLSGPLSFBFGGBFGFBLUDPUFF
ROW, BAL1BAL2PLSSPLSEMISLBFS1BFE1BFE2TFOGIFOGPLAYPOSSSPOSVILEFIREFATBFBXPSKEL
ROW, MANFFATTCPOSSARGHEADBAL7BOSSBOS2SKULSPIDBSPIAPLSAPBXCYBRPAINSSWVKEENBBRN
ROW, BOSFARM1ARM2BAR1BEXPFCANBON1BON2BKEYRKEYYKEYBSKURSKUYSKUSTIMMEDISOULPINV
ROW, PSTRPINSMEGASUITPMAPPVISCLIPAMMOROCKBROKCELLCELPSHELSBOXBPAKBFUGMGUNCSAW
ROW, LAUNPLASSHOTSGN2COLUSMT2GOR1POL2POL5POL4POL3POL1POL6GOR2GOR3GOR4GOR5SMIT
ROW, COL1COL2COL3COL4CANDCBRACOL6TRE1TRE2ELECCEYEFSKUCOL5TBLUTGRNTREDSMBTSMGT
ROW, SMRTHDB1HDB2HDB3HDB4HDB5HDB6POB1POB2BRS1TLMPTLP2
138 CONSTANT #SPRITES
ALIGN

\ --- states: one picture of a thing, and what it does when that comes up ---
0 FIELD ST.SPRITE FIELD ST.FRAME    \ frame 0 = A, + 8000 hex: bright in the dark
  FIELD ST.TICS                     \ how long, -1 for ever
  FIELD ST.ACTION                   \ 0 or a word: see ACTIONS!
  FIELD ST.NEXT                     \ number
CONSTANT /STATE
967 CONSTANT #STATES
CREATE STATES #STATES /STATE * ALLOT  STATES #STATES /STATE * ERASE
: >STATE    ( n -- a ) /STATE * STATES + ;

: 2SWAP     ( a b c d -- c d a b ) ROT >R ROT R> ;
: FROM      ( a u c -- u2 ) \ length of the text from the first c on
  >R BEGIN DUP IF OVER C@ R@ = 0= ELSE 0 THEN WHILE STEP REPEAT NIP R> DROP ;
: SPLIT     ( a u c -- a2 u2 a u1 ) \ text before the first c on top, text after it below
  >R 2DUP R> FROM >R  R@ -  2DUP + 1+  R> 1- 0 MAX  2SWAP ;
: VALUE     ( a u -- n ) 2DUP NUMBER IF NIP NIP ELSE DROP ERROR-HOOK THEN ;
: SPRITE#   ( a u -- n ) DROP #SPRITES BEGIN 1- 2DUP 4 * SPRNAMES + 4 SAME? UNTIL NIP ;
VARIABLE ST#  VARIABLE SPR
: FILL-STATE ( a u -- ) \ as A*7:Light1>1 : frame, bright, tics, action, next if not the one after
  ST# @ >STATE >R  1 ST# +!  SPR @ R@ ST.SPRITE !
  62 SPLIT 2SWAP DUP IF VALUE ELSE 2DROP ST# @ THEN R@ ST.NEXT !
  58 SPLIT 2SWAP DUP IF HERE R@ ST.ACTION ! DUP C, S, ALIGN ELSE 2DROP THEN
  OVER C@ 65 - >R STEP OVER C@ 42 = IF STEP R> 32768 + >R THEN
  VALUE R> SWAP R@ ST.TICS ! R> ST.FRAME ! ;
: S:        \ first number, sprite, states ;
  PARSE-NAME VALUE ST# !  PARSE-NAME SPRITE# SPR !
  BEGIN PARSE-NAME OVER C@ 59 = 0= WHILE FILL-STATE REPEAT 2DROP ;

S: 0 TROO A-1>0 ;
S: 1 SHTG E0:Light0>0 ;
S: 2 PUNG A1:WeaponReady>2 A1:Lower>3 A1:Raise>4 B4 C4:Punch D5 C4 B5:ReFire>2 ;
S: 10 PISG A1:WeaponReady>10 A1:Lower>11 A1:Raise>12 A4 B6:FirePistol C4 B5:ReFire>10 ;
S: 17 PISF A*7:Light1>1 ;
S: 18 SHTG A1:WeaponReady>18 A1:Lower>19 A1:Raise>20 A3 A7:FireShotgun B5 C5 D4 C5 B5 A3 ;
S: 29 SHTG A7:ReFire>18 ;
S: 30 SHTF A*4:Light1 B*3:Light2>1 ;
S: 49 CHGG A1:WeaponReady>49 A1:Lower>50 A1:Raise>51 A4:FireCGun B4:FireCGun B0:ReFire>49 ;
S: 55 CHGF A*5:Light1>1 B*5:Light2>1 ;
S: 57 MISG A1:WeaponReady>57 A1:Lower>58 A1:Raise>59 B8:GunFlash B12:FireMissile B0:ReFire>57 ;
S: 63 MISF A*3:Light1 B*4 C*4:Light2 D*4:Light2>1 ;
S: 67 SAWG C4:WeaponReady D4:WeaponReady>67 C1:Lower>69 C1:Raise>70 A4:Saw B4:Saw B0:ReFire>67 ;
S: 90 BLUD C8 B8 A8>0 ;
S: 93 PUFF A*4 B4 C4 D4>0 ;
S: 97 BAL1 A*4 B*4>97 C*6 D*6 E*6>0 ;
S: 114 MISL A*1>114 ;
S: 127 MISL B*8:Explode C*6 D*4>0 ;
S: 130 TFOG A*6 B*6 A*6 B*6 C*6 D*6 E*6 F*6 G*6 H*6 I*6 J*6>0 ;
S: 142 IFOG A*6 B*6 A*6 B*6 C*6 D*6 E*6>0 ;
S: 149 PLAY A-1>0 A4 B4 C4 D4>150 E12>149 F*6>154 G4 G4:Pain>149 H10 I10:PlayerScream J10:Fall ;
S: 161 PLAY K10 L10 M10 N-1>0 O5 P5:XScream Q5:Fall R5 S5 T5 U5 V5 W-1>0 ;
S: 174 POSS A10:Look B10:Look>174 A4:Chase A4:Chase B4:Chase B4:Chase C4:Chase C4:Chase D4:Chase ;
S: 183 POSS D4:Chase>176 E10:FaceTarget F8:PosAttack E8>176 G3 G3:Pain>176 H5 I5:Scream J5:Fall ;
S: 192 POSS K5 L-1>0 M5 N5:XScream O5:Fall P5 Q5 R5 S5 T5 U-1>0 ;
S: 207 SPOS A10:Look B10:Look>207 A3:Chase A3:Chase B3:Chase B3:Chase C3:Chase C3:Chase D3:Chase ;
S: 216 SPOS D3:Chase>209 E10:FaceTarget F*10:SPosAttack E10>209 G3 G3:Pain>209 H5 I5:Scream ;
S: 224 SPOS J5:Fall K5 L-1>0 M5 N5:XScream O5:Fall P5 Q5 R5 S5 T5 U-1>0 ;
S: 442 TROO A10:Look B10:Look>442 A3:Chase A3:Chase B3:Chase B3:Chase C3:Chase C3:Chase D3:Chase ;
S: 451 TROO D3:Chase>444 E8:FaceTarget F8:FaceTarget G6:TroopAttack>444 H2 H2:Pain>444 I8 ;
S: 458 TROO J8:Scream K6 L6:Fall M-1>0 N5 O5:XScream P5 Q5:Fall R5 S5 T5 U-1>0 ;
S: 475 SARG A10:Look B10:Look>475 A2:Chase A2:Chase B2:Chase B2:Chase C2:Chase C2:Chase D2:Chase ;
S: 484 SARG D2:Chase>477 E8:FaceTarget F8:FaceTarget G8:SargAttack>477 H2 H2:Pain>477 I8 ;
S: 491 SARG J8:Scream K4 L4:Fall M4 N-1>0 ;
S: 522 BAL7 A*4 B*4>522 C*6 D*6 E*6>0 ;
S: 527 BOSS A10:Look B10:Look>527 A3:Chase A3:Chase B3:Chase B3:Chase C3:Chase C3:Chase D3:Chase ;
S: 536 BOSS D3:Chase>529 E8:FaceTarget F8:FaceTarget G8:BruisAttack>529 H2 H2:Pain>529 I8 ;
S: 543 BOSS J8:Scream K8 L8:Fall M8 N8 O-1:BossDeath>0 ;
S: 802 ARM1 A6 B*7>802 ;
S: 804 ARM2 A6 B*6>804 ;
S: 806 BAR1 A6 B6>806 ;
S: 808 BEXP A*5 B*5:Scream C*5 D*10:Explode E*10>0 ;
S: 816 BON1 A6 B6 C6 D6 C6 B6>816 ;
S: 822 BON2 A6 B6 C6 D6 C6 B6>822 ;
S: 828 BKEY A10 B*10>828 ;
S: 830 RKEY A10 B*10>830 ;
S: 832 YKEY A10 B*10>832 ;
S: 840 STIM A-1>0 ;
S: 841 MEDI A-1>0 ;
S: 842 SOUL A*6 B*6 C*6 D*6 C*6 B*6>842 ;
S: 853 PINS A*6 B*6 C*6 D*6>853 ;
S: 861 SUIT A*-1>0 ;
S: 862 PMAP A*6 B*6 C*6 D*6 C*6 B*6>862 ;
S: 868 PVIS A*6 B6>868 ;
S: 870 CLIP A-1>0 ;
S: 871 AMMO A-1>0 ;
S: 872 ROCK A-1>0 ;
S: 873 BROK A-1>0 ;
S: 876 SHEL A-1>0 ;
S: 877 SBOX A-1>0 ;
S: 878 BPAK A-1>0 ;
S: 880 MGUN A-1>0 ;
S: 881 CSAW A-1>0 ;
S: 882 LAUN A-1>0 ;
S: 884 SHOT A-1>0 ;
S: 886 COLU A*-1>0 ;
S: 888 GOR1 A10 B15 C8 B6>888 ;
S: 895 POL5 A-1>0 ;
S: 911 CAND A*-1>0 ;
S: 912 CBRA A*-1>0 ;
S: 916 ELEC A-1>0 ;
S: 934 TRED A*4 B*4 C*4 D*4>934 ;

\ The actions are written later. This turns the names into words: A_LOOK for Look.
CREATE NAME 32 ALLOT
: ACTION    ( counted string -- xt )
  S" A_" NAME SWAP MOVE  COUNT DUP >R NAME 2 + SWAP MOVE
  NAME R> 2 + 2DUP FIND DUP IF NIP NIP 4 + @ ELSE DROP ERROR-HOOK THEN ;
: ACTIONS!  #STATES FOR R@ 1- >STATE ST.ACTION DUP @ ?DUP IF ACTION SWAP ! ELSE DROP THEN NEXT ;

\ --- kinds of things ---
0 FIELD I.DOOMED                    \ number in the THINGS of a map, or -1
  FIELD I.SPAWN FIELD I.HEALTH FIELD I.SEE FIELD I.REACTION FIELD I.PAIN FIELD I.CHANCE
  FIELD I.MELEE FIELD I.MISSILE FIELD I.DEATH FIELD I.XDEATH    \ states
  FIELD I.SPEED                     \ fixed point for missiles
  FIELD I.RADIUS FIELD I.HEIGHT     \ fixed point
  FIELD I.MASS FIELD I.DAMAGE
  FIELD I.NOISY                     \ 1: picks its cries at random, 2: grunts. Both use RANDOM
  FIELD I.FLAGS
  FIELD I.CRY FIELD I.BITE FIELD I.MOAN FIELD I.GASP FIELD I.MUTTER CONSTANT /INFO   \ see sound.fth
137 CONSTANT #TYPES
CREATE MOBJINFO #TYPES /INFO * ALLOT  MOBJINFO #TYPES /INFO * ERASE
: >INFO     ( n -- a ) /INFO * MOBJINFO + ;
: NUM       ( -- n ) PARSE-NAME VALUE ;
: >FIXED    ( a -- ) DUP @ 65536 * SWAP ! ;
: DONE      ( info -- ) >R HEX NUM DECIMAL DUP R@ I.FLAGS !
  65536 AND IF R@ I.SPEED >FIXED THEN R@ I.RADIUS >FIXED R> I.HEIGHT >FIXED ;
: I:        \ type and all fields
  NUM >INFO DUP 17 FOR NUM OVER ! 4 + NEXT DROP DONE ;
: T:        \ the rest is usual: type, number in maps, state, flags
  NUM >INFO >R NUM R@ I.DOOMED ! NUM R@ I.SPAWN ! 1000 R@ I.HEALTH ! 8 R@ I.REACTION !
  20 R@ I.RADIUS ! 16 R@ I.HEIGHT ! 100 R@ I.MASS ! R> DONE ;

\       map spawn health see react pain  %  melee miss death xdeath speed rad hgt mass dmg noisy flags
I:   0    -1  149   100  150  0  156  255    0  154  158  165   0  16  56   100   0  0  2000C06  \ player
I:   1  3004  174    20  176  8  187  200    0  184  189  194   8  20  56   100   0  3   400006  \ possessed
I:   2     9  207    30  209  8  220  170    0  217  222  227   8  20  56   100   0  3   400006  \ shotguy
I:  11  3001  442    60  444  8  455  200  452  452  457  462   8  20  56   100   0  3   400006  \ troop
I:  12  3002  475   150  477  8  488  180  485    0  490    0  10  30  56   400   0  2   400006  \ sergeant
I:  13    58  475   150  477  8  488  180  485    0  490    0  10  30  56   400   0  2   440006  \ shadows
I:  15  3003  527  1000  529  8  540   50  537  537  542    0   8  24  64  1000   0  2   400006  \ bruiser
I:  16    -1  522  1000    0  8    0    0    0    0  524    0  15   6   8   100   8  0    10610  \ bruisershot
I:  30  2035  806    20    0  8    0    0    0    0  808    0   0  10  42   100   0  0    80006  \ barrel
I:  31    -1   97  1000    0  8    0    0    0    0   99    0  10   6   8   100   3  0    10610  \ troopshot
I:  33    -1  114  1000    0  8    0    0    0    0  127    0  20  11   8   100  20  0    10610  \ rocket
I:  81  2028  886  1000    0  8    0    0    0    0    0    0   0  16  16   100   0  0        2  \ misc31
I:  93    46  934  1000    0  8    0    0    0    0    0    0   0  16  16   100   0  0        2  \ misc43
I:  98    48  916  1000    0  8    0    0    0    0    0    0   0  16  16   100   0  0        2  \ misc48
I: 100    35  912  1000    0  8    0    0    0    0    0    0   0  16  16   100   0  0        2  \ misc50

\     map state flags
T:  37   -1  93     210  \ puff
T:  38   -1  90      10  \ blood
T:  39   -1 130     210  \ teleport fog
T:  40   -1 142     210  \ item fog
T:  41   14   0      18  \ teleport landing
T:  43 2018 802       1  \ green armor
T:  44 2019 804       1  \ blue armor
T:  45 2014 816  800001  \ health bonus
T:  46 2015 822  800001  \ armor bonus
T:  47    5 828 2000001  \ blue card
T:  48   13 830 2000001  \ red card
T:  49    6 832 2000001  \ yellow card
T:  53 2011 840       1  \ stimpack
T:  54 2012 841       1  \ medikit
T:  55 2013 842  800001  \ soulsphere
T:  58 2024 853  800001  \ partial invisibility
T:  59 2025 861       1  \ radiation suit
T:  60 2026 862  800001  \ computer map
T:  61 2045 868  800001  \ light amplification
T:  63 2007 870       1  \ clip
T:  64 2048 871       1  \ box of bullets
T:  65 2010 872       1  \ rocket
T:  66 2046 873       1  \ box of rockets
T:  69 2008 876       1  \ 4 shells
T:  70 2049 877       1  \ box of shells
T:  71    8 878       1  \ backpack
T:  73 2002 880       1  \ chaingun
T:  74 2005 881       1  \ chainsaw
T:  75 2003 882       1  \ rocket launcher
T:  77 2001 884       1  \ shotgun
T:  99   34 911       0  \ candle
T: 112   15 164       0  \ dead player
T: 118   10 173       0  \ player in pieces
T: 119   12 173       0  \ same
T: 121   24 895       0  \ pool of blood and bones
HEX
