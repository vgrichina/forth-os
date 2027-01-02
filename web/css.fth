\ css.fth: style sheets, and the style of each node, see ../BROWSER.md. Needs html.fth; layout.fth comes next.
\   STYLES makes them for the tree of PARSE: n STYLE-OF is a number, shared by all nodes that look the same
\ Known: names, *, .class, #id, [attribute], :not() :nth-child() :first-child :nth-last-of-type() and more, blank > + ~ between them,
\ lists, specificity, !important, @media with widths, var(), simple calc(). What is unknown is skipped, as the standard says.
HEX
-1 OF-PAGE !
: ?NEW     ( text u name u -- ) FIND IF 2DROP ELSE EVALUATE THEN ;
S" : TUCK SWAP OVER ;" S" TUCK" ?NEW   S" : 2SWAP ROT >R ROT R> ;" S" 2SWAP" ?NEW
NATIVE-ON
VARIABLE ZOOM   1 ZOOM !           \ pixels of the glass for one of CSS
VARIABLE VW     168 VW !           \ width of the window in CSS pixels
CREATE WINDOW-SHAPE 9 , 10 ,         \ of the window, wide and high: 16:9 as the tests give Chrome; view.fth sets the glass's
: VH       ( -- n ) VW @ WINDOW-SHAPE 4 + @ * WINDOW-SHAPE @ / ;   \ height of the window in CSS pixels
: W!       ( n a -- ) DUP >R @ -10000 AND SWAP FFFF AND OR R> ! ;
: U*/      ( u u d -- u ) \ rounded
  >R UM* SWAP R@ 1 RSHIFT + DUP R@ 1 RSHIFT U< IF SWAP 1+ ELSE SWAP THEN R> UM/MOD NIP ;
: SCALE    ( n u d -- n ) >R OVER 0< IF SWAP NEGATE SWAP R> U*/ NEGATE ELSE R> U*/ THEN ;
\ --- room: what stays lies behind the tree, up to LAID>; what is needed only for a while, from ROOF on ---
VARIABLE LAID>   VARIABLE ROOF
: ROOM?    ( n -- ) LAID> @ + ROOF @ U< 0= IF FULL THROW THEN ;
: B,       ( c -- ) LAID> @ C!  1 LAID> +! ;
: L,       ( n -- ) LAID> @ !  4 LAID> +! ;
: BORROW   ( n -- a ) DUP ROOM?  NEGATE ROOF +!  ROOF @ ;
: NAUGHTS  ( a n -- ) 2 RSHIFT FOR 0 OVER ! 4 + NEXT DROP ;   \ as ERASE, faster, whole cells

\ --- reading ---
VARIABLE P>   VARIABLE P-END
: P@       ( -- c ) P> @ DUP P-END @ U< IF C@ 1 MAX ELSE DROP 0 THEN ;       \ 0: the end
: P+       1 P> +! ;
: P2@      ( -- c ) P+ P@ -1 P> +! ;
: PAST-COMMENT 2 P> +! BEGIN P@ ?DUP WHILE P+ 2A = IF P@ 2F = IF P+ EXIT THEN THEN REPEAT ;
: PAST-BLANKS ( -- )
  BEGIN P@ DUP WHITE? IF DROP P+ -1 ELSE 2F = IF P2@ 2A = DUP IF PAST-COMMENT THEN ELSE 0 THEN THEN 0= UNTIL ;
: PAST-STRING ( -- ) \ it ends at the end of a line too
  P@ P+ BEGIN P@ DUP WHILE P+ DUP 5C = IF DROP P@ IF P+ THEN ELSE DUP A = IF 2DROP EXIT THEN OVER = IF DROP EXIT THEN THEN
  REPEAT 2DROP ;
: PAST-ONE ( -- ) \ a character, a string or a comment
  P@ DUP 22 = OVER 27 = OR IF DROP PAST-STRING EXIT THEN
  DUP 5C = IF DROP P+ P@ IF P+ THEN EXIT THEN
  2F = IF P2@ 2A = IF PAST-COMMENT EXIT THEN THEN P+ ;
CREATE CHAR-MARKS 100 ALLOT        \ 1 it could mean something in front of a { ; } or ), 2 not in a name, or a \, 4 a name of the root can end so
: MARKED   ( bit a u -- ) FOR COUNT CHAR-MARKS + >R OVER R@ C@ XOR R> C! NEXT 2DROP ;
: MARK-ALL ( -- )
  CHAR-MARKS 100 FOR 1 OVER C! 1+ NEXT DROP   1 S" abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_ .#:%+~>*=" MARKED  0 CHAR-MARKS A + C!
  CHAR-MARKS 80 FOR 2 OVER C@ OR OVER C! 1+ NEXT DROP   2 S" abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_" MARKED   4 S" tlyTLY*" MARKED ;   MARK-ALL
: PAST-PLAIN ( -- ) \ those without 1: most of a sheet
  P-END @ P> @ BEGIN 2DUP > IF DUP C@ CHAR-MARKS + C@ 1 AND ELSE 1 THEN 0= WHILE 1+ REPEAT P> ! DROP ;
: PAST-BLOCK ( -- ) \ from a { to behind its }
  0 BEGIN PAST-PLAIN P@ ?DUP WHILE DUP 7B = IF SWAP 1+ SWAP THEN 7D = IF 1- THEN PAST-ONE DUP 0= UNTIL THEN DROP ;
: PAST-PARENS ( -- ) \ from a ( to behind its ), but not out of a block
  0 BEGIN P@ DUP 7B = OVER 7D = OR 0= AND ?DUP WHILE DUP 28 = IF SWAP 1+ SWAP THEN 29 = IF 1- THEN PAST-ONE DUP 0= UNTIL THEN DROP ;
: ONE-OF?  ( c a u -- f ) FOR COUNT >R OVER R> = IF R> DROP 2DROP -1 EXIT THEN NEXT 2DROP 0 ;
: TO-ONE   ( a u -- ) \ of these characters, or the end; all of them have 1 in CHAR-MARKS
  BEGIN PAST-PLAIN P@ ?DUP WHILE >R 2DUP R> ROT ROT ONE-OF? 0= WHILE P@ 28 = IF PAST-PARENS ELSE PAST-ONE THEN REPEAT THEN 2DROP ;
: NAME-CHAR? ( c -- f ) DUP LETTER? OVER 30 3A WITHIN OR OVER 2D = OR OVER 5F = OR OVER 5C = OR SWAP 7F > OR ;
: IDENT    ( -- a u )
  P> @  BEGIN  P-END @ P> @ BEGIN 2DUP > IF DUP C@ CHAR-MARKS + C@ 2 AND ELSE 1 THEN 0= WHILE 1+ REPEAT P> ! DROP  P@ 5C = WHILE PAST-ONE REPEAT  P> @ OVER - ;
\ Names of classes and the like are kept as a number made of their letters
: +HASH    ( h c -- h ) OVER 5 LSHIFT + + DUP B RSHIFT XOR ;
: NAME-HASH     ( a u -- h ) 0 ROT ROT FOR COUNT DUP 5C = IF DROP ELSE >R SWAP R> +HASH SWAP THEN NEXT DROP ?DUP 0= IF 1 THEN ;
: LOW-HASH ( a u -- h ) 0 ROT ROT FOR COUNT LOW >R SWAP R> +HASH SWAP NEXT DROP ?DUP 0= IF 1 THEN ;
: MAPPED   ( name u list u -- n -1 | 0 ) \ the list has words, each with a digit behind it
  2SWAP NM# ! NM !  BEGIN DUP WHILE
    0 BEGIN 2DUP > IF >R OVER R@ + C@ 20 = 0= R> SWAP ELSE 0 THEN WHILE 1+ REPEAT           ( a u k )
    DUP 1- NM# @ = IF >R OVER NM @ NM# @ SAME? R> SWAP IF NIP + 1- C@ DIGIT-OF -1 EXIT THEN THEN
    1+ OVER MIN DUP >R - SWAP R> + SWAP REPEAT 2DROP 0 ;

\ --- long values: a style has their number, the same ones are there once. In front 400 cells to find them again ---
14000 CONSTANT LONGS#   VARIABLE LONGS   VARIABLE LONGS>      \ the length of each lies before it
: LONG     ( n -- a ) 4 * LONGS @ + ;
VARIABLE L-A   VARIABLE L-U
: >LONG    ( a u -- n | 0 ) \ u is a multiple of 4; 0: no room. All 400 cells are tried: a value is not lost by chance
  L-U ! L-A !  0 L-A @ L-U @ 4 / FOR DUP @ ROT SWAP +HASH SWAP 4 + NEXT DROP                ( hash )
  400 FOR 3FF AND DUP LONG @ DUP 0= IF DROP
      R> DROP  LONGS> @ L-U @ + 4 + LONGS# < 0= IF DROP 0 EXIT THEN
      LONGS> @ LONGS @ +  L-U @ OVER ! 4 +  L-A @ OVER L-U @ MOVE  LONGS @ - 4 /  L-U @ 4 + LONGS> +!  DUP ROT LONG ! EXIT THEN
    DUP LONG  DUP 4 - @ L-U @ = IF L-A @ L-U @ SAME? ELSE DROP 0 THEN IF NIP R> DROP EXIT THEN  DROP 1+ NEXT DROP 0 ;

\ --- values: 4 bits of unit, then a number in thousandths, or a color ---
\ 0 fr, 1 px, 2 em, 3 %, 4 rem, 5 vw, 6 vh, 7 a number, 8 color, 9 no color (0) or that of the text (1), A a word, in WORD-A,
\ B inherit (0), initial (1), unset (2), C auto or none, D as wide as the text, E a character, F bits for a byte, and which
: >V       ( n unit -- v ) 1C LSHIFT SWAP FFFFFFF AND OR ;
: V-UNIT   ( v -- unit ) 1C RSHIFT ;
: V-NUM    ( v -- n ) FFFFFFF AND 8000000 XOR 8000000 - ;
F0000000 CONSTANT NO-VALUE
VARIABLE WORD-A   VARIABLE WORD-U
\ var(): the text of the variable is read in place of it
CREATE READERS 80 ALLOT   VARIABLE #READERS   VARIABLE LOOSE   VARIABLE VAR-LIMIT   VARIABLE VARS
: READ-ON  ( -- ) \ back to the text around
  -1 #READERS +!  #READERS @ 8 * READERS + DUP @ P> ! 4 + @ P-END ! ;
: READ-MORE   ( -- ) \ to the next that counts
  BEGIN PAST-BLANKS  P@ 0= #READERS @ 0 > AND IF READ-ON -1 ELSE P@ 29 = LOOSE @ 0 > AND IF P+ -1 LOOSE +! -1 ELSE 0 THEN THEN 0= UNTIL ;
VARIABLE 'VALUE
VARIABLE NEST                      \ brackets in brackets
: NESTED   ( xt -- n ) NEST @ 28 > IF DROP 0 EXIT THEN  1 NEST +! EXECUTE -1 NEST +! ;
: VALUE    ( -- v | 0 ) 'VALUE @ NESTED ;
: DIGITS-IN   ( n -- n ) BEGIN P@ 30 - DUP A U< WHILE SWAP DUP 4E20 < IF A * + ELSE NIP THEN P+ REPEAT DROP ;
: A-NUMBER ( -- n )
  P@ DUP 2D = SWAP 2B = OVER OR IF P+ THEN  0 DIGITS-IN 4E20 MIN 3E8 *                          ( minus? n )
  P@ 2E = IF P+ 64 BEGIN P@ 30 - DUP A U< WHILE P+ OVER * ROT + SWAP A / REPEAT 2DROP THEN  SWAP IF NEGATE THEN ;
: WITH-UNIT ( n -- v )
  P@ 25 = IF P+ 3 >V EXIT THEN  P@ LETTER? 0= IF 7 >V EXIT THEN
  IDENT 2DUP S" px1 em2 rem4 vw5 vh6 dvh6 svh6 lvh6 vmin5 vi5 dvw5 deg7 fr0" MAPPED IF NIP NIP DUP 0= IF SWAP 1 MAX SWAP THEN >V EXIT THEN
  S" pt0 pc1 in2 cm3 mm4 ex5 ch5" MAPPED 0= IF DROP NO-VALUE EXIT THEN
  DUP 5 = IF DROP 2 / 2 >V EXIT THEN  DUP 0= IF DROP 4 3 ELSE DUP 1 = IF DROP 10 1 ELSE DUP 2 = IF DROP 60 1 ELSE
    3 = IF 2580 ELSE 3C0 THEN FE THEN THEN THEN SCALE 7A12000 MIN -7A12000 MAX 1 >V ;
: CLEAR-COLOR ( rgb alpha -- v ) \ alpha up to FF. If one sees through it: unit 9 with bit 27, 7 bits each for the three, 6 for alpha
  DUP 2 < IF 2DROP 0 9 >V EXIT THEN  DUP FB > IF DROP 8 >V EXIT THEN
  2 RSHIFT 1 MAX  OVER 1 RSHIFT 7F AND 6 LSHIFT OR  OVER 9 RSHIFT 7F AND D LSHIFT OR  SWAP 11 RSHIFT 7F AND 14 LSHIFT OR  8000000 OR 9 >V ;
: SEVEN    ( v shift -- c ) RSHIFT 7F AND DUP 2* SWAP 6 RSHIFT OR ;
: COLOR-PARTS ( v -- rgb alpha ) \ alpha 0: there is none
  DUP V-UNIT 8 = IF FFFFFF AND FF EXIT THEN  DUP 8000000 AND 0= IF DROP 0 0 EXIT THEN
  DUP 3F AND DUP 2 LSHIFT SWAP 4 RSHIFT OR SWAP  DUP 14 SEVEN 8 LSHIFT OVER D SEVEN OR 8 LSHIFT SWAP 6 SEVEN OR SWAP ;
: BLENDED  ( rgb under alpha -- rgb ) \ two of the three at once
  DUP 7 RSHIFT + >R  OVER FF00FF AND R@ * OVER FF00FF AND 100 R@ - * + 8 RSHIFT FF00FF AND
  ROT FF00 AND R@ * ROT FF00 AND 100 R> - * + 8 RSHIFT FF00 AND OR ;
: NUM-ARG  ( -- v | 0 ) \ the next of a function
  BEGIN READ-MORE P@ 2C = P@ 2F = OR WHILE P+ REPEAT  P@ 29 = IF 0 ELSE VALUE THEN ;
VARIABLE BAD-COLOR                 \ something in it was no number
: PART-OF  ( whole -- n ) \ a number, or so many percent of whole
  NUM-ARG DUP V-UNIT DUP 3 = SWAP 7 = OR OVER AND 0= IF -1 BAD-COLOR ! THEN
  DUP V-NUM SWAP V-UNIT 3 = IF SWAP 186A0 SCALE ELSE NIP 3E8 / THEN ;
: ALPHA    ( -- n ) NUM-ARG DUP 0= IF DROP FF EXIT THEN DUP V-NUM SWAP V-UNIT 3 = IF 64 / THEN FF 3E8 SCALE 0 MAX FF MIN ;
: BYTE     ( n -- n ) 0 MAX FF MIN ;
: RGB-OF      ( -- v ) FF PART-OF BYTE 8 LSHIFT FF PART-OF BYTE OR 8 LSHIFT FF PART-OF BYTE OR ALPHA CLEAR-COLOR ;
VARIABLE HL   VARIABLE HA
: HUE-OF      ( h -- c ) 168 MOD DUP 5A - SWAP 10E SWAP - MIN -1E MAX 1E MIN  HA @ * 1E /  HL @ SWAP - BYTE ;
: HSL      ( -- v )
  168 PART-OF 168 MOD 168 +  FF PART-OF BYTE  FF PART-OF BYTE DUP HL !  FF OVER - MIN * FF / HA !
  DUP HUE-OF 8 LSHIFT OVER F0 + HUE-OF OR 8 LSHIFT SWAP 78 + HUE-OF OR ALPHA CLEAR-COLOR ;
CREATE SINES5 0 , 165 , 2C7 , 424 , 579 , 6C3 , 800 , 92D , A49 , B50 , C42 , D1B , DDB , E80 , F09 , F74 , FC2 , FF0 , 1000 , 1000 ,
: SINE-OF  ( degrees -- n ) \ 1000 is 1
  168 MOD DUP 0< IF 168 + THEN  DUP B4 < IF 0 ELSE B4 - -1 THEN SWAP  DUP 5A > IF B4 SWAP - THEN
  5 /MOD 4 * SINES5 + DUP @ SWAP 4 + @ OVER - ROT * 5 / + SWAP IF NEGATE THEN ;
: ROOT     ( u -- n ) \ up to 1000000
  0 C FOR DUP 1 R@ 1- LSHIFT + DUP DUP * >R ROT DUP R> < IF NIP ELSE ROT DROP THEN SWAP NEXT NIP ;
CREATE GAMMAS 0 , CB , 219 , 34A , 46B , 580 , 68C , 791 , 88F , 989 , A7D , B6E , C5A , D44 , E2B , F0F , FF0 , FF0 ,
: GAMMA    ( n -- c ) \ from as much light, F4240 is all
  0 MAX F4240 MIN 100000 F4240 SCALE ROOT  40 /MOD 4 * GAMMAS + DUP @ SWAP 4 + @ OVER - ROT * 40 / + 8 + 4 RSHIFT FF MIN ;
VARIABLE OK-L   VARIABLE OK-A   VARIABLE OK-B       \ F4240 is 1
: TIMES-T  ( n c -- n ) DUP 0< IF NEGATE SWAP NEGATE SWAP THEN 2710 SCALE ;
: LMS      ( a b -- n ) OK-B @ SWAP TIMES-T  SWAP OK-A @ SWAP TIMES-T +  OK-L @ + 0 MAX  DUP DUP F4240 SCALE F4240 SCALE ;
: CHANNEL  ( l m s -- c ) OK-B @ SWAP TIMES-T  SWAP OK-A @ SWAP TIMES-T +  SWAP OK-L @ SWAP TIMES-T +  GAMMA ;
: OKLAB    ( l a b -- rgb )
  OK-B ! OK-A ! OK-L !  F7B 86E LMS  -420 -27F LMS  -37F -3273 LMS  OK-B ! OK-A ! OK-L !
  9F3F -8135 906 CHANNEL 8 LSHIFT  -318C 65F2 -D55 CHANNEL OR 8 LSHIFT  -2A -1B7A 42B4 CHANNEL OR ;
: OK-ARG   ( all -- n ) \ the next, a number or so many percent of all, F4240 is 1; none is 0
  NUM-ARG DUP V-UNIT 3 = IF V-NUM SWAP 186A0 SCALE ELSE NIP DUP V-UNIT 7 = IF V-NUM -3E8 MAX 3E8 MIN 3E8 * ELSE
    V-UNIT C = 0= IF -1 BAD-COLOR ! THEN 0 THEN THEN  -F4240 MAX F4240 MIN ;
: OKLAB-OF ( -- v ) F4240 OK-ARG 0 MAX  61A80 OK-ARG  61A80 OK-ARG  OKLAB ALPHA CLEAR-COLOR ;
: OKLCH    ( -- v )
  F4240 OK-ARG 0 MAX  61A80 OK-ARG 0 MAX  NUM-ARG DUP V-UNIT 7 = IF V-NUM 3E8 / ELSE V-UNIT C = 0= IF -1 BAD-COLOR ! THEN 0 THEN     ( l c hue )
  2DUP 5A + SINE-OF SWAP 1000 SCALE ROT ROT SINE-OF SWAP 1000 SCALE  OKLAB ALPHA CLEAR-COLOR ;
: COLOR-IN ( -- v ) \ color(srgb 1 0 .5): whatever its name, as if it was sRGB
  READ-MORE IDENT 2DROP  0 3 FOR 8 LSHIFT F4240 OK-ARG 0 MAX FF F4240 SCALE OR NEXT  ALPHA CLEAR-COLOR ;
: MIX-PART ( -- v percent ) \ -1: it does not say how much
  NUM-ARG DUP V-UNIT 3 = IF V-NUM NUM-ARG SWAP ELSE READ-MORE P@ 30 3A WITHIN IF VALUE V-NUM ELSE -1 THEN THEN
  OVER V-UNIT 8 A WITHIN 0= IF -1 BAD-COLOR ! THEN ;
: COLOR-MIX ( -- v ) \ in sRGB, whatever it says
  S" ," TO-ONE  MIX-PART MIX-PART ROT                                                  ( v1 v2 p2 p1 )
  2DUP AND 0< IF 2DROP 1 1 THEN  DUP 0< IF DROP 186A0 OVER - 0 MAX THEN  OVER 0< IF NIP 186A0 OVER - 0 MAX SWAP THEN
  DUP ROT + 1 MAX FF SWAP SCALE >R                                                     ( v1 v2 ; how much of the first, FF is all )
  COLOR-PARTS FF R@ - *  ROT COLOR-PARTS R> *  ROT 2DUP + DUP 0= IF 2DROP 2DROP DROP 0 9 >V EXIT THEN    ( rgb2 rgb1 a1 a2 sum )
  NIP DUP >R FF SWAP SCALE >R SWAP R> BLENDED  R> FF / CLEAR-COLOR ;
: HEX-COLOR ( -- v )
  0 0 BEGIN P@ DIGIT-OF DUP 10 < WHILE P+ ROT 4 LSHIFT OR SWAP 1+ REPEAT DROP                 ( n count )
  DUP 3 = IF DROP 4 LSHIFT F OR 4 THEN
  DUP 4 = IF DROP 0 SWAP 4 FOR DUP R@ 1- 2 LSHIFT RSHIFT F AND 11 * ROT 8 LSHIFT OR SWAP NEXT DROP 8 THEN
  DUP 6 = IF DROP 8 >V EXIT THEN  8 = IF DUP 8 RSHIFT SWAP FF AND CLEAR-COLOR ELSE DROP NO-VALUE THEN ;
: COLORS:  ( "name color .. ;" -- )
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE DUP C, S, PARSE-NAME NUMBER DROP DUP C, DUP 8 RSHIFT C, 10 RSHIFT C, REPEAT 2DROP 0 C, ALIGN ;
CREATE COLOR-NAMES
COLORS: black 0 white FFFFFF red FF0000 green 8000 blue FF gray 808080 grey 808080 silver C0C0C0 yellow FFFF00 orange FFA500
  navy 80 maroon 800000 purple 800080 teal 8080 olive 808000 lime FF00 aqua FFFF cyan FFFF fuchsia FF00FF magenta FF00FF pink FFC0CB
  brown A52A2A gold FFD700 tan D2B48C beige F5F5DC ivory FFFFF0 snow FFFAFA linen FAF0E6 wheat F5DEB3 coral FF7F50 salmon FA8072
  tomato FF6347 crimson DC143C firebrick B22222 darkred 8B0000 indigo 4B0082 violet EE82EE orchid DA70D6 plum DDA0DD khaki F0E68C
  lavender E6E6FA whitesmoke F5F5F5 gainsboro DCDCDC lightgray D3D3D3 lightgrey D3D3D3 darkgray A9A9A9 darkgrey A9A9A9 dimgray 696969
  dimgrey 696969 slategray 708090 slategrey 708090 lightslategray 778899 darkslategray 2F4F4F darkslategrey 2F4F4F steelblue 4682B4
  royalblue 4169E1 dodgerblue 1E90FF deepskyblue BFFF skyblue 87CEEB lightskyblue 87CEFA lightblue ADD8E6 powderblue B0E0E6
  cornflowerblue 6495ED cadetblue 5F9EA0 darkblue 8B mediumblue CD midnightblue 191970 aliceblue F0F8FF azure F0FFFF ghostwhite F8F8FF
  lightcyan E0FFFF turquoise 40E0D0 darkturquoise CED1 darkcyan 8B8B darkgreen 6400 forestgreen 228B22 seagreen 2E8B57
  mediumseagreen 3CB371 limegreen 32CD32 lightgreen 90EE90 palegreen 98FB98 springgreen FF7F yellowgreen 9ACD32 greenyellow ADFF2F
  olivedrab 6B8E23 darkolivegreen 556B2F honeydew F0FFF0 mintcream F5FFFA aquamarine 7FFFD4 darkorange FF8C00 orangered FF4500
  chocolate D2691E sienna A0522D saddlebrown 8B4513 peru CD853F sandybrown F4A460 burlywood DEB887 goldenrod DAA520
  darkgoldenrod B8860B hotpink FF69B4 deeppink FF1493 lightpink FFB6C1 lightyellow FFFFE0 lightgoldenrodyellow FAFAD2 lemonchiffon FFFACD
  cornsilk FFF8DC antiquewhite FAEBD7 bisque FFE4C4 blanchedalmond FFEBCD moccasin FFE4B5 navajowhite FFDEAD papayawhip FFEFD5
  peachpuff FFDAB9 mistyrose FFE4E1 seashell FFF5EE oldlace FDF5E6 floralwhite FFFAF0 lavenderblush FFF0F5 thistle D8BFD8
  rosybrown BC8F8F indianred CD5C5C lightcoral F08080 darksalmon E9967A lightsalmon FFA07A slateblue 6A5ACD darkslateblue 483D8B
  mediumslateblue 7B68EE mediumpurple 9370DB rebeccapurple 663399 blueviolet 8A2BE2 darkviolet 9400D3 darkorchid 9932CC
  mediumorchid BA55D3 darkmagenta 8B008B mediumvioletred C71585 palevioletred DB7093 ;
: A-WORD   ( a u -- v )
  2DUP WORD-U ! WORD-A !
  2DUP S" inherit0 initial1 unset2 revert2 auto3 none3 normal3 fit-content4 max-content4 min-content4 currentcolor5 transparent6 infinity7" MAPPED IF
    NIP NIP DUP 7 = IF DROP 7FFFFFF 7 >V EXIT THEN  DUP 3 < IF B >V EXIT THEN  DUP 5 < IF 9 + 0 SWAP >V EXIT THEN  5 = 1 AND 9 >V EXIT THEN
  NM# ! NM !  COLOR-NAMES BEGIN COUNT DUP WHILE
    DUP NM# @ = IF OVER NM @ NM# @ SAME? IF + @ FFFFFF AND 8 >V EXIT THEN THEN + 3 + REPEAT 2DROP  0 A >V ;
: IN-PX    ( v -- n f ) \ if that can be said already
  DUP 70000000 = IF DROP 0 -1 EXIT THEN
  DUP V-NUM SWAP V-UNIT DUP 1 = IF DROP -1 EXIT THEN  DUP 4 = IF DROP 4 LSHIFT -1 EXIT THEN
  DUP 5 = IF DROP VW @ 64 SCALE -1 EXIT THEN  6 = IF VH 64 SCALE -1 ELSE 0 THEN ;
: SUM      ( v v minus? -- v ) \ auto if one is a percentage: so calc(100% - 20px) fills the line
  >R  OVER NO-VALUE = OVER NO-VALUE = OR IF R> DROP 2DROP NO-VALUE EXIT THEN
  2DUP V-UNIT SWAP V-UNIT = IF V-NUM R> IF NEGATE THEN OVER V-NUM + SWAP V-UNIT >V EXIT THEN
  OVER V-UNIT 3 = OVER V-UNIT 3 = OR IF R> DROP 2DROP 0 C >V EXIT THEN
  IN-PX ROT IN-PX ROT AND 0= IF R> DROP 2DROP NO-VALUE EXIT THEN                   ( n2 n1 )
  SWAP R> IF NEGATE THEN + 1 >V ;
: PRODUCT  ( v v -- v )
  OVER NO-VALUE = OVER NO-VALUE = OR IF 2DROP NO-VALUE EXIT THEN
  DUP V-UNIT 7 = 0= IF SWAP THEN V-NUM OVER V-NUM SWAP DUP 0< IF NEGATE SWAP NEGATE SWAP THEN 3E8 SCALE SWAP V-UNIT >V ;
: QUOTIENT ( v v -- v )
  OVER NO-VALUE = OVER NO-VALUE = OR IF 2DROP NO-VALUE EXIT THEN
  V-NUM 1 MAX >R DUP V-NUM 3E8 R> SCALE SWAP V-UNIT >V ;
: CALC-TERM ( -- v )
  VALUE BEGIN READ-MORE P@ DUP 2A = OVER 2F = OR WHILE P+ >R VALUE
    DUP 0= IF R> 2DROP DROP NO-VALUE EXIT THEN
    R> 2A = IF PRODUCT ELSE QUOTIENT THEN REPEAT DROP ;
: CALC     ( -- v )
  CALC-TERM BEGIN READ-MORE P@ DUP 2B = OVER 2D = OR WHILE P+ >R CALC-TERM
    DUP 0= IF R> 2DROP DROP NO-VALUE EXIT THEN
    R> 2D = SUM REPEAT DROP ;
: CSS-NUM? ( v -- f ) DUP IF V-UNIT 8 < ELSE DROP 0 THEN ;
: CSS-LESS? ( v1 v2 -- less? f )
  OVER CSS-NUM? OVER CSS-NUM? AND 0= IF 2DROP 0 0 EXIT THEN
  2DUP V-UNIT SWAP V-UNIT = IF V-NUM SWAP V-NUM SWAP < -1 EXIT THEN
  IN-PX ROT IN-PX ROT AND IF SWAP < -1 ELSE 2DROP 0 0 THEN ;
: PICK-V   ( v1 v2 max? -- v )
  >R  OVER DUP 0= SWAP NO-VALUE = OR OVER DUP 0= SWAP NO-VALUE = OR OR IF R> DROP 2DROP NO-VALUE EXIT THEN
  2DUP CSS-LESS? IF R> XOR IF DROP ELSE NIP THEN EXIT THEN
  DROP  R> 0= OVER 300186A0 = AND IF
    DUP V-UNIT 6 = IF NIP EXIT THEN
    DUP V-UNIT 1 = IF DUP V-NUM VW @ 3E8 * < IF NIP EXIT THEN THEN
  THEN  DROP ;
: MIN-MAX  ( max? -- v ) >R CALC BEGIN READ-MORE P@ 2C = WHILE P+ CALC R@ PICK-V REPEAT R> DROP ;
: CLAMP-OF ( -- v )
  CALC  READ-MORE P@ 2C = 0= IF DROP NO-VALUE EXIT THEN P+
  CALC  READ-MORE P@ 2C = 0= IF 2DROP NO-VALUE EXIT THEN P+
  CALC  0 PICK-V  SWAP -1 PICK-V ;
: CSS-ENV  ( -- v )
  READ-MORE IDENT
  S" safe-area-inset-top0 safe-area-inset-right0 safe-area-inset-bottom0 safe-area-inset-left0 safe-area-max-inset-top0 safe-area-max-inset-right0 safe-area-max-inset-bottom0 safe-area-max-inset-left0"
  MAPPED IF DROP 10000000 EXIT THEN
  READ-MORE P@ 2C = IF P+ CALC ELSE 10000000 THEN ;
: FIND-VAR ( hash -- a u -1 | 0 ) VARS BEGIN @ DUP WHILE 2DUP 4 + @ = IF NIP DUP 8 + @ SWAP C + @ -1 EXIT THEN REPEAT NIP ;
: PAST-CLOSE ( -- ) S" )" TO-ONE P@ 29 = IF P+ THEN ;
: VAR-IN   ( -- f ) \ what the variable is comes next
  PAST-BLANKS IDENT NAME-HASH  -1 VAR-LIMIT +!  VAR-LIMIT @ 0< #READERS @ E > OR IF DROP PAST-CLOSE 0 EXIT THEN
  FIND-VAR IF PAST-CLOSE  #READERS @ 8 * READERS + P> @ OVER ! 4 + P-END @ SWAP !  1 #READERS +!  OVER + P-END ! P> ! -1 EXIT THEN
  PAST-BLANKS P@ 2C = IF P+ 1 LOOSE +! -1 ELSE PAST-CLOSE 0 THEN ;
: A-VAR    ( -- v ) VAR-IN IF VALUE ELSE NO-VALUE THEN ;
NATIVE-OFF                         \ small counts here, it runs seldom
\ --- pictures and gradients: long values. 1, sides or 0, how many stops, else x and y of its direction (2 bytes each), and for each its color as in a
\ style and its place in thousandths of a percent; or 2, where in the page the address was, its length, and the address ---
F0000001 CONSTANT AN-IMAGE   VARIABLE THE-IMAGE   VARIABLE FIRST-COLOR
CREATE GRAD 210 ALLOT
: #STOPS   ( -- a ) GRAD 8 + ;
: STOP-AT  ( i -- a ) 8 * GRAD + 10 + ;
: COLOR-CELL ( v -- color ) COLOR-PARTS DUP IF FF XOR 18 LSHIFT OR ELSE 2DROP FF000000 THEN ;
: STOP,    ( color place -- ) #STOPS @ DUP 10 < IF STOP-AT TUCK 4 + ! !  1 #STOPS +! ELSE DROP 2DROP THEN ;
: STOP-PLACE ( n -- ) \ of the last one; a second place is one more
  0 MAX 186A0 MIN  #STOPS @ 0= IF DROP EXIT THEN  #STOPS @ 1- STOP-AT DUP 4 + @ 0< IF 4 + ! ELSE @ SWAP STOP, THEN ;
: NEXT-PLACE ( i -- j place ) \ the next one that has a place
  BEGIN 1+ DUP STOP-AT 4 + @ DUP 0< WHILE DROP REPEAT ;
: ALL-PLACES ( -- )
  0 STOP-AT 4 + DUP @ 0 MAX SWAP !  #STOPS @ 1- STOP-AT 4 + DUP @ 0< IF 186A0 SWAP ! ELSE DROP THEN
  1 BEGIN DUP #STOPS @ < WHILE  DUP 1- STOP-AT 4 + @ >R                                 ( i ; before )
    DUP STOP-AT 4 + @ 0< IF DUP NEXT-PLACE R@ - SWAP 1+ ROT DUP >R - / R> SWAP R@ + ELSE DUP STOP-AT 4 + @ THEN  R> MAX  OVER STOP-AT 4 + ! 1+ REPEAT DROP ;
: GRADIENT ( -- f ) \ to THE-IMAGE
  GRAD 10 ERASE  1 GRAD !  B4 GRAD 4 + !  0 FIRST-COLOR !
  BEGIN NUM-ARG DUP WHILE
    DUP V-UNIT 8 A WITHIN IF FIRST-COLOR @ 0= IF DUP FIRST-COLOR ! THEN COLOR-CELL -1 STOP, ELSE
    DUP V-UNIT 3 = IF V-NUM STOP-PLACE ELSE
    DUP V-UNIT 7 = IF V-NUM #STOPS @ IF STOP-PLACE ELSE 3E8 / 168 MOD DUP 0< IF 168 + THEN GRAD 4 + ! THEN ELSE
    V-UNIT A = IF WORD-A @ WORD-U @ S" top1 right2 bottom4 left8" MAPPED IF GRAD 4 + @ DUP 1000 AND 0= IF DROP 1000 THEN OR GRAD 4 + ! THEN THEN
    THEN THEN THEN REPEAT DROP
  #STOPS @ 0= IF 0 EXIT THEN  #STOPS @ 1 = IF 0 STOP-AT @ -1 STOP, THEN
  GRAD 4 + @ DUP 1000 AND IF F AND ELSE DUP 5A + SINE-OF NEGATE 10 LSHIFT  SWAP SINE-OF FFFF AND OR  GRAD C + !  0 THEN GRAD 4 + !
  ALL-PLACES  GRAD #STOPS @ 8 * 10 + >LONG DUP THE-IMAGE ! ;
VARIABLE G-AT-POS   VARIABLE RAD-PX?
: RAD-AT!  ( n -- )
  0 MAX 3E8 MIN  G-AT-POS @ 1 = IF GRAD 4 + DUP @ FFFF0000 AND ROT OR SWAP !  2 G-AT-POS ! EXIT THEN
  G-AT-POS @ 2 = IF GRAD C + DUP @ FFFF0000 AND ROT OR SWAP !  3 G-AT-POS ! EXIT THEN DROP ;
: RAD-CX-PX! ( px16 -- ) ZOOM @ * FFFF AND GRAD 4 + DUP @ FFFF0000 AND 80000 OR ROT OR SWAP !  2 G-AT-POS ! ;
: RAD-CALC ( -- f ) \ handle calc(100% - 5px) or calc(50% - .5px) in radial-gradient at-position
  READ-MORE P> @ S" calc(" SAME? 0= IF 0 EXIT THEN
  5 P> +!  VALUE  READ-MORE P@ DUP 2D = SWAP 2B = OR IF P@ >R P+ VALUE R> 2D = ELSE 0 0 THEN  PAST-CLOSE
  ROT DUP V-UNIT 3 = IF
    V-NUM DUP 186A0 = IF DROP  SWAP DUP V-UNIT 1 = IF V-NUM 10 3E8 SCALE SWAP IF NEGATE THEN
      G-AT-POS @ 1 = IF RAD-CX-PX! -1 EXIT THEN DROP ELSE 2DROP THEN  3E8 RAD-AT! -1 EXIT THEN
    NIP NIP 64 / RAD-AT! -1 EXIT
  THEN 2DROP DROP -1 ;
: RAD-WORD ( -- )
  WORD-A @ WORD-U @ S" circle1 closest-side2 at3 left4 right5 top6 bottom7 center8" MAPPED 0= IF EXIT THEN
  DUP 1 = IF DROP GRAD 4 + DUP @ 10000 OR SWAP ! EXIT THEN
  DUP 2 = IF DROP GRAD 4 + DUP @ 20000 OR SWAP ! EXIT THEN
  DUP 3 = IF DROP 1 G-AT-POS ! EXIT THEN
  G-AT-POS @ 0= IF DROP EXIT THEN
  DUP 4 = IF DROP 0 RAD-AT! EXIT THEN  DUP 5 = IF DROP 3E8 RAD-AT! EXIT THEN
  DUP 6 = IF DROP 0 GRAD C + DUP @ FFFF0000 AND SWAP ! 3 G-AT-POS ! EXIT THEN
  DUP 7 = IF DROP 3E8 GRAD C + DUP @ FFFF0000 AND ROT OR SWAP ! 3 G-AT-POS ! EXIT THEN
  DROP 1F4 RAD-AT! ;
VARIABLE RAD-MAX
: RAD-NORM-PX ( -- ) \ normalize px stops to 0..186A0 and store max radius (1/16 glass px) in GRAD+C high 16
  0 #STOPS @ FOR R@ 1- STOP-AT 4 + @ MAX NEXT  DUP 1 < IF DROP EXIT THEN
  DUP RAD-MAX !  ZOOM @ * 10 3E8 SCALE 1 MAX FFFF MIN 10 LSHIFT GRAD C + DUP @ FFFF AND ROT OR SWAP !
  GRAD 4 + DUP @ 40000 OR SWAP !
  #STOPS @ FOR R@ 1- STOP-AT 4 + DUP @ DUP 0< 0= IF 186A0 RAD-MAX @ SCALE SWAP ! ELSE 2DROP THEN NEXT ;
: RADIAL-GRAD ( -- f ) \ type 3: +4 = cx | flags<<16 (1=circle 2=closest-side 4=px-stops 8=px-cx), +8 = #stops, +C = cy | rad16<<16
  GRAD 10 ERASE  3 GRAD !  1F4 GRAD 4 + !  1F4 GRAD C + !  0 FIRST-COLOR !  0 G-AT-POS !  0 RAD-PX? !
  BEGIN G-AT-POS @ DUP 1 = SWAP 2 = OR IF RAD-CALC ELSE 0 THEN IF -1 -1 ELSE NUM-ARG DUP THEN WHILE
    DUP -1 = IF DROP ELSE
    DUP V-UNIT 8 A WITHIN IF 0 G-AT-POS !  FIRST-COLOR @ 0= IF DUP FIRST-COLOR ! THEN COLOR-CELL -1 STOP, ELSE
    DUP V-UNIT 1 = IF #STOPS @ IF -1 RAD-PX? ! V-NUM STOP-PLACE ELSE G-AT-POS @ 1 = IF V-NUM 10 3E8 SCALE RAD-CX-PX! ELSE DROP THEN THEN ELSE
    DUP V-UNIT 3 = IF V-NUM #STOPS @ IF STOP-PLACE ELSE G-AT-POS @ IF 64 / RAD-AT! ELSE DROP THEN THEN ELSE
    DUP V-UNIT 7 = IF V-NUM #STOPS @ IF STOP-PLACE ELSE G-AT-POS @ IF 64 / RAD-AT! ELSE DROP THEN THEN ELSE
    V-UNIT A = IF RAD-WORD THEN THEN THEN THEN THEN THEN REPEAT DROP
  #STOPS @ 0= IF 0 EXIT THEN  #STOPS @ 1 = IF 0 STOP-AT @ -1 STOP, THEN
  RAD-PX? @ IF RAD-NORM-PX THEN
  ALL-PLACES  GRAD #STOPS @ 8 * 10 + >LONG DUP THE-IMAGE ! ;
CREATE URL-MADE 1010 ALLOT
: URL-OF   ( -- f )
  PAST-BLANKS  P@ DUP 22 = SWAP 27 = OR IF P> @ 1+ PAST-STRING P> @ OVER - 1- ELSE P> @ S" )" TO-ONE P> @ OVER - BEGIN DUP IF 2DUP + 1- C@ WHITE? ELSE 0 THEN WHILE 1- REPEAT THEN
  DUP 1 1000 WITHIN 0= IF 2DROP 0 EXIT THEN
  URL-MADE OVER F + -4 AND ERASE  2 URL-MADE !  OVER URL-MADE 4 + !  DUP URL-MADE 8 + !  DUP >R URL-MADE C + SWAP MOVE
  URL-MADE R> F + -4 AND >LONG DUP THE-IMAGE ! ;
: FUNCTION ( a u -- v ) \ we are at the (
  S" rgb0 rgba0 hsl1 hsla1 var2 calc3 light-dark4 linear-gradient5 radial-gradientG -webkit-linear-gradient6
    repeating-linear-gradient6 conic-gradient6 url7 oklch8 oklab9 color-mixA colorB minC maxD clampE envF"
  MAPPED 0= IF PAST-PARENS NO-VALUE EXIT THEN  P+
  DUP 2 = IF DROP A-VAR EXIT THEN
  #READERS @ >R LOOSE @ >R  0 BAD-COLOR !
  DUP 2 < OVER 8 C WITHIN OR IF  DUP 0= IF DROP RGB-OF ELSE DUP 1 = IF DROP HSL ELSE DUP 8 = IF DROP OKLCH ELSE DUP 9 = IF DROP OKLAB-OF ELSE
      A = IF COLOR-MIX ELSE COLOR-IN THEN THEN THEN THEN THEN  BAD-COLOR @ IF DROP NO-VALUE THEN ELSE
    DUP 3 = IF DROP CALC ELSE DUP 4 = IF DROP VALUE ELSE DUP 7 = IF DROP URL-OF IF AN-IMAGE ELSE NO-VALUE THEN ELSE
    DUP C = IF DROP 0 MIN-MAX ELSE DUP D = IF DROP -1 MIN-MAX ELSE DUP E = IF DROP CLAMP-OF ELSE DUP F = IF DROP CSS-ENV ELSE
    DUP FF = IF DROP RADIAL-GRAD IF AN-IMAGE ELSE NO-VALUE THEN ELSE
      GRADIENT SWAP 5 = IF IF AN-IMAGE ELSE NO-VALUE THEN ELSE DROP FIRST-COLOR @ ?DUP 0= IF NO-VALUE THEN THEN THEN THEN THEN THEN THEN THEN THEN THEN THEN
  LOOSE @ R@ - 0 MAX R> LOOSE !  R> BEGIN #READERS @ OVER > WHILE READ-ON REPEAT DROP
  1+ FOR PAST-CLOSE NEXT ;
: NUMBER-HERE? ( -- f )
  P@ DUP 30 3A WITHIN IF DROP -1 EXIT THEN
  DUP 2E = OVER 2B = OR SWAP 2D = OR IF P2@ DUP 30 3A WITHIN SWAP 2E = OR ELSE 0 THEN ;
: A-VALUE  ( -- v | 0 )
  0 WORD-U !  READ-MORE P@ DUP 0= IF EXIT THEN                                         \ a color after a word is not that word
  DUP 23 = IF DROP P+ HEX-COLOR EXIT THEN
  DUP 22 = OVER 27 = OR IF DROP P> @ 1+ WORD-A ! PAST-STRING P> @ WORD-A @ - 1- 0 MAX WORD-U ! 0 A >V EXIT THEN
  DUP 28 = IF DROP P+ CALC PAST-CLOSE EXIT THEN
  NUMBER-HERE? IF DROP A-NUMBER WITH-UNIT EXIT THEN
  DUP NAME-CHAR? IF DROP IDENT P@ 28 = IF FUNCTION ELSE A-WORD THEN EXIT THEN  P+ E >V ;
' A-VALUE 'VALUE !

NATIVE-ON
\ --- a style: 84 bytes. Where a property lies in it is also its number in a setting ---
\ Lengths are 2 bytes: pixels of the glass + 4000, E000 + sixteenths of a percent, FFFF auto or none, FFFE as wide as the text.
\ Colors are 4: 00RRGGBB, the highest byte is how much of what is behind comes through; FF000000 none, for a border that of the text; FE000000 a transparent border
00 CONSTANT .INK                   \ what is inherited comes first
04 CONSTANT .SIZE                  \ of the letters, in 1/16 of a pixel
06 CONSTANT .LEAD                  \ height of a line: 0 normal, pixels, or 8000 + 1/256 of the size
08 CONSTANT .FACE                  \ 1 bold, 2 italic, 4 monospace
09 CONSTANT .ALIGN                 \ 0 left, 1 right, 2 center, 3 center with the blocks in it, as <center>
0A CONSTANT .SPACES                \ 1 pre, 2 nowrap, 3 pre-wrap, 4 pre-line
0B CONSTANT .MARK                  \ of a list: 0 disc, 1 circle, 2 square, 3 1., 4 a., 5 A., 6 i., 7 I., 8 none
0C CONSTANT .LINED                 \ 1 underlined, 2 struck out, 4 passes pointer events through, 8 important translation
8 CONSTANT IMPORTANT-MOVE-BIT
0D CONSTANT .HIDDEN
0E CONSTANT .CAPITALS              \ 1 all, 2 none, 3 the first
0F CONSTANT .COLLAPSE
10 CONSTANT .GRID                  \ border-spacing
12 CONSTANT .INDENT
14 CONSTANT .SHOW                  \ display: see below
15 CONSTANT .FLOAT                 \ 1 left, 2 right
16 CONSTANT .CLEAR                 \ 1 left, 2 right, 3 both; 4: an absolute box that would be in the line
17 CONSTANT .HOW                   \ 1 border-box, 2 overflow is not visible, 4 what is outside is cut off at the sides, 40 above and below,
                                   \ 80 as 2, for overflow-y; 8 its background is an icon by mask-image, 10 object-fit: cover, 20 contain
18 CONSTANT .RISE                  \ vertical-align: 0 baseline, 1 sub, 2 super, 3 top, 4 middle, 5 bottom
19 CONSTANT .FLEX                  \ 1 column, 2 wrap, 4 the other way round, 8 it is a grid, 10 filled column by column, 20 flow-root
1A CONSTANT .SPREAD                \ justify-content: 0 start, 1 center, 2 end, 3 between, 4 around, 5 evenly
1B CONSTANT .CROSS                 \ align-items: 0 stretch, 1 center, 2 start, 3 end
1C CONSTANT .BACK
20 CONSTANT .MARGIN                \ each four: top, right, bottom, left
28 CONSTANT .PADDING
30 CONSTANT .BORDER                \ 1 byte each; 80: it has a style
34 CONSTANT .TINT
44 CONSTANT .WIDE   46 CONSTANT .MIN-WIDE   48 CONSTANT .MAX-WIDE   4A CONSTANT .HIGH   4C CONSTANT .MIN-HIGH   4E CONSTANT .MAX-HIGH
50 CONSTANT .GROW                  \ in eighths
51 CONSTANT .SHRINK
52 CONSTANT .PLACE                 \ position: 1 relative, 2 absolute, 3 fixed, 4 sticky
53 CONSTANT .OPAQUE                \ opacity, FF: all
54 CONSTANT .BASIS   56 CONSTANT .GAP
58 CONSTANT .INSET                 \ top, right, bottom, left
60 CONSTANT .ZED                   \ z-index + 8000, 0: auto
64 CONSTANT .MOVE                  \ by transform: translate, x and y
68 CONSTANT .COLUMNS               \ of a grid: number of a long value, see >LONG
6A CONSTANT .AT                    \ in a grid: column and row, from line and to line; signed, 0 auto, 40 + n so many
6E CONSTANT .GAP-Y
70 CONSTANT .ROUND                 \ radius of the corners
72 CONSTANT .IMAGE   74 CONSTANT .SHADOW   76 CONSTANT .CONTENT                               \ long values
78 CONSTANT .SELF                  \ align-self: 0 auto, else 1 + as in .CROSS
79 CONSTANT .ORDER                 \ + 80
7A CONSTANT .CROSS-X               \ justify-items, as .CROSS
7B CONSTANT .SELF-X
7C CONSTANT .CORNERS               \ which are round: 1 top left, 2 top right, 4 bottom right, 8 bottom left
7D CONSTANT .PICTURED              \ background-size: 0 its own, 1 cover, 2 contain, 3 all of the box; 4 only once; 10 it is seen only in the letters
62 CONSTANT .BACK-X   7E CONSTANT .BACK-Y                          \ where it lies
80 CONSTANT .GROUND                \ the color that is behind the letters
84 CONSTANT .RATIO                 \ aspect-ratio: w * 400 / h (1..FFFF), 0: auto
86 CONSTANT .ROWS                  \ grid-template-rows: number of a long value, see >LONG
88 CONSTANT .BACK-W   8A CONSTANT .BACK-H          \ explicit background-size lengths, AUTO if not given
8C CONSTANT /STYLE
0 CONSTANT @NONE   1 CONSTANT @BLOCK   2 CONSTANT @INLINE   3 CONSTANT @INLINE-BLOCK   4 CONSTANT @ITEM   5 CONSTANT @TABLE
6 CONSTANT @ROWGROUP   7 CONSTANT @TR   8 CONSTANT @TD   9 CONSTANT @CAP   A CONSTANT @COL   B CONSTANT @FLEX
C CONSTANT @INLINE-FLEX   D CONSTANT @INLINE-TABLE   E CONSTANT @CONTENTS

\ --- settings: a number and 4 bytes each, FF at the end; 80: important ---
VARIABLE IMPORTANT
VARIABLE IMPORTANT-POINTERS   0 IMPORTANT-POINTERS !
: SET,     ( v prop -- ) 10 ROOM?  IMPORTANT @ OR B, L, ;
: BITS,    ( bits mask prop -- ) >R 8 LSHIFT OR F0000000 OR R> SET, ;
VARIABLE LIST-A   VARIABLE LIST-U  \ the words a property knows
: WORD?    ( v -- f ) V-UNIT DUP 8 B WITHIN SWAP C E WITHIN OR ;                   \ some are colors too
: IN-LIST  ( v list u -- n -1 | 0 ) ROT WORD? IF >R >R WORD-A @ WORD-U @ R> R> MAPPED ELSE 2DROP 0 THEN ;
: KEYED    ( prop -- ) \ with a mask for its byte above it, if it has only some bits of that
  DUP 40C = IMPORTANT @ AND IF TREE# @ IMPORTANT-POINTERS ! THEN
  DUP 8 RSHIFT ?DUP 0= IF FF THEN SWAP FF AND                                      ( mask prop )
  BEGIN VALUE DUP WHILE
    DUP LIST-A @ LIST-U @ IN-LIST IF NIP ROT ROT BITS, EXIT THEN
    DUP V-UNIT B = IF SWAP SET, DROP EXIT THEN DROP REPEAT DROP 2DROP ;
: LENGTH?  ( v -- f ) DUP V-UNIT DUP 1 7 WITHIN SWAP B E WITHIN OR SWAP 70000000 = OR ;  \ 0 needs no unit
: A-LENGTH ( -- v -1 | 0 ) VALUE DUP LENGTH? OVER AND IF -1 ELSE DROP 0 THEN ;
: LENGTH-OF   ( prop -- ) A-LENGTH IF SWAP SET, ELSE DROP THEN ;
: LEADING  ( prop -- ) VALUE DUP LENGTH? OVER AND OVER V-UNIT 7 = OR IF SWAP SET, ELSE 2DROP THEN ;
: COLOR?   ( v -- f ) V-UNIT DUP 8 A WITHIN SWAP B = OR ;
: COLOR-OF    ( prop -- ) VALUE DUP COLOR? IF SWAP SET, ELSE 2DROP THEN ;
CREATE FOUR 10 ALLOT
: FOUR@    ( i -- v ) 4 * FOUR + @ ;
: FOUR!    ( v i -- ) 4 * FOUR + ! ;
: SPREAD4  ( n -- ) \ as top, right, bottom, left
  DUP 1 = IF 0 FOUR@ 1 FOUR! THEN  DUP 3 < IF 0 FOUR@ 2 FOUR! THEN  4 < IF 1 FOUR@ 3 FOUR! THEN ;
: ALL-FOUR ( -- f ) 0 BEGIN DUP 4 < IF VALUE ELSE 0 THEN ?DUP WHILE OVER FOUR! 1+ REPEAT  DUP SPREAD4 ;
: SIDES    ( prop -- ) ALL-FOUR IF
    4 FOR R@ 1- FOUR@ LENGTH? 0= IF R> 2DROP EXIT THEN NEXT
    4 FOR DUP R@ 1- 2* + R@ 1- FOUR@ SWAP SET, NEXT THEN DROP ;
: BOTH     ( first other -- ) \ margin-inline and so on: two ends of it
  A-LENGTH 0= IF 2DROP EXIT THEN  DUP >R SWAP >R SWAP SET,  R> R> A-LENGTH IF NIP THEN SWAP SET, ;
: ENDS-Y     ( prop -- ) DUP 4 + BOTH ;
: ENDS-X   ( prop -- ) DUP 6 + SWAP 2 + BOTH ;
: LINE-STYLE ( v -- bits -1 | 0 )
  S" none0 hidden0 solid8 dashed9 dottedA double8 groove8 ridge8 inset8 outset8" IN-LIST DUP IF SWAP 4 LSHIFT SWAP THEN ;
: LINE-WIDTH ( v -- v -1 | 0 )
  DUP V-UNIT A = IF S" thin1 medium3 thick5" IN-LIST IF 3E8 * 1 >V -1 ELSE 0 THEN EXIT THEN
  DUP LENGTH? OVER V-UNIT 8 < AND OVER AND IF -1 ELSE DROP 0 THEN ;
: EDGE-TINT     ( v -- v ) DUP 90000000 = IF DROP 90000002 THEN ;                       \ transparent
: BORDER-WIDTHS ( prop -- ) ALL-FOUR IF 4 FOR R@ 1- FOUR@ LINE-WIDTH IF OVER R@ 1- + SET, THEN NEXT THEN DROP ;
: BORDER-COLORS ( prop -- ) ALL-FOUR IF 4 FOR R@ 1- FOUR@ DUP COLOR? IF EDGE-TINT OVER R@ 1- 4 * + SET, ELSE DROP THEN NEXT THEN DROP ;
: BORDER-STYLES ( prop -- ) \ the words have to be looked at one by one
  0 BEGIN DUP 4 < IF VALUE ELSE 0 THEN ?DUP WHILE LINE-STYLE 0= IF 0 THEN OVER FOUR! 1+ REPEAT
  DUP IF SPREAD4  0 FOUR@ 30 AND 2 LSHIFT C0 .PICTURED BITS,
    4 FOR DUP R@ 1- FOUR@ 80 AND 80 ROT R@ 1- + BITS, NEXT DROP ELSE 2DROP THEN ;
: ONE-STYLE ( prop -- ) VALUE LINE-STYLE IF DUP 30 AND 2 LSHIFT C0 .PICTURED BITS, 80 AND 80 ROT BITS, ELSE DROP THEN ;
: ONE-WIDTH ( prop -- ) VALUE LINE-WIDTH IF SWAP SET, ELSE DROP THEN ;
: ONE-COLOR ( prop -- ) VALUE DUP COLOR? IF EDGE-TINT SWAP SET, ELSE 2DROP THEN ;
VARIABLE B-WIDTH   VARIABLE B-STYLE   VARIABLE B-COLOR
: BORDER!  ( side -- )
  DUP .BORDER + B-WIDTH @ OVER SET,  B-STYLE @ 80 AND 80 ROT BITS,  B-STYLE @ 30 AND 2 LSHIFT C0 .PICTURED BITS,
  4 * .TINT + B-COLOR @ SWAP SET, ;
: BORDER   ( side -- ) \ width, style and color in any order; side 4: all
  10000BB8 B-WIDTH !  0 B-STYLE !  90000001 B-COLOR !
  BEGIN VALUE DUP WHILE
    DUP LINE-STYLE IF B-STYLE ! ELSE DUP LINE-WIDTH IF B-WIDTH ! ELSE DUP COLOR? IF DUP EDGE-TINT B-COLOR ! THEN THEN THEN DROP REPEAT DROP
  DUP 4 = IF DROP 4 FOR R@ 1- BORDER! NEXT ELSE BORDER! THEN ;
VARIABLE SPOT-X   VARIABLE SPOT-Y   VARIABLE BACK-BITS   VARIABLE CENTERED   VARIABLE SIZE-W   VARIABLE SIZE-H
: NO-SPOT  ( -- ) -1 SPOT-X !  -1 SPOT-Y !  0 BACK-BITS !  0 CENTERED !  C0000000 DUP SIZE-W ! SIZE-H ! ;
: A-SPOT   ( v -- ) \ of background-position, or repeat
  DUP S" left0 right1 top2 bottom3 center4 no-repeat5" IN-LIST IF NIP
    DUP 2 < IF 186A0 * 3 >V SPOT-X ! ELSE DUP 4 < IF 2 - 186A0 * 3 >V SPOT-Y ! ELSE 4 = IF -1 CENTERED ! ELSE BACK-BITS @ 4 OR BACK-BITS ! THEN THEN THEN EXIT THEN
  DUP LENGTH? OVER V-UNIT 8 < AND IF SPOT-X @ -1 = CENTERED @ 0= AND IF SPOT-X ! ELSE SPOT-Y @ -1 = IF SPOT-Y ! ELSE DROP THEN THEN ELSE DROP THEN ;
: A-SIZE-OF ( v -- ) \ of background-size
  DUP S" cover1 contain2" IN-LIST IF NIP BACK-BITS @ OR BACK-BITS ! EXIT THEN
  DUP V-UNIT A = IF A-SPOT EXIT THEN
  DUP 300186A0 = IF DROP BACK-BITS @ 3 OR BACK-BITS ! EXIT THEN
  DUP LENGTH? OVER V-UNIT 8 < AND IF
    SIZE-W @ C0000000 = IF SIZE-W ! ELSE SIZE-H @ C0000000 = IF SIZE-H ! ELSE DROP THEN THEN EXIT
  THEN DROP ;
: SIZE,    ( -- ) SIZE-W @ 7 SET,  SIZE-H @ 11 SET, ;
: SPOT,    ( -- )
  SPOT-X @ SPOT-Y @ AND -1 =  CENTERED @ 0= AND IF 10000000 ELSE 3000C350 THEN                                    ( if it says nothing )
  SPOT-X @ DUP -1 = IF DROP DUP THEN .BACK-X SET,  SPOT-Y @ DUP -1 = IF DROP DUP THEN .BACK-Y SET, DROP ;
: BACK-SPOT ( prop -- ) DROP NO-SPOT BEGIN VALUE DUP 0= OVER E000002C = OR 0= WHILE A-SPOT REPEAT DROP SPOT, ;
: BACK-SIZE ( prop -- ) NO-SPOT BEGIN VALUE DUP 0= OVER E000002C = OR 0= WHILE A-SIZE-OF REPEAT DROP  BACK-BITS @ 3 ROT BITS, SIZE, ;
: BACK-REPEAT ( prop -- ) NO-SPOT VALUE A-SPOT  BACK-BITS @ 4 ROT BITS, ;
8 CONSTANT BG-MAX
CREATE BG-LAYERS BG-MAX 2 + 4 * ALLOT   \ type 4: +0=4, +4=count, +8..=long-id | (10000 if padding-box)
VARIABLE #BG   VARIABLE BG-CUR   VARIABLE BG-CLIP
: BG-FLUSH ( -- )
  BG-CUR @ IF
    #BG @ BG-MAX < IF BG-CUR @ BG-CLIP @ OR  #BG @ 4 * BG-LAYERS 8 + + !  1 #BG +! THEN
    0 BG-CUR !
  THEN  0 BG-CLIP ! ;
: BG-STORE ( -- long )
  BG-FLUSH  #BG @ 0= IF 0 EXIT THEN
  #BG @ 1 = BG-LAYERS 8 + @ 10000 AND 0= AND IF BG-LAYERS 8 + @ FFFF AND EXIT THEN
  4 BG-LAYERS !  #BG @ BG-LAYERS 4 + !  BG-LAYERS #BG @ 4 * 8 + >LONG ;
: BG-BOX?  ( v -- f )
  DUP S" padding-box1 content-box1 border-box0" IN-LIST IF NIP IF 10000 ELSE 0 THEN BG-CLIP ! -1 ELSE DROP 0 THEN ;
: BACK-IMAGE ( prop -- ) \ one or more comma-separated images/gradients
  0 #BG ! 0 BG-CUR ! 0 BG-CLIP !
  BEGIN VALUE DUP WHILE
    DUP AN-IMAGE = IF DROP BG-CUR @ 0= IF THE-IMAGE @ BG-CUR ! THEN ELSE
    DUP E000002C = IF DROP BG-FLUSH ELSE
    DUP V-UNIT 8 = IF .BACK SET, ELSE DROP THEN THEN THEN REPEAT DROP
  BG-STORE 7 >V SWAP SET, ;
VARIABLE BACK-COLOR
: BACKGROUND ( prop -- ) \ its color, and all pictures or gradients with per-layer clip
  NO-SPOT 90000000 BACK-COLOR !  0 #BG ! 0 BG-CUR ! 0 BG-CLIP !  0                      ( prop how )
  BEGIN VALUE DUP WHILE \ how: 0 place of 1st layer, 1 size of 1st layer, 2 later layers
    DUP AN-IMAGE = IF DROP BG-CUR @ 0= IF THE-IMAGE @ BG-CUR ! THEN ELSE  DUP COLOR? IF BACK-COLOR ! ELSE
    DUP E000002C = IF 2DROP BG-FLUSH 2 ELSE  DUP E000002F = IF DROP 1 OR ELSE
    DUP BG-BOX? IF DROP ELSE
    OVER 0= IF A-SPOT ELSE OVER 1 = IF A-SIZE-OF ELSE DROP THEN THEN THEN THEN THEN THEN THEN REPEAT 2DROP
  BACK-COLOR @ SWAP SET,  BG-STORE 7 >V .IMAGE SET,  BACK-BITS @ 7 .PICTURED BITS, SPOT, SIZE, ;
: ROUNDED  ( prop -- ) \ one radius, and which corners have it
  0 BEGIN DUP 4 < IF VALUE DUP LENGTH? 0= IF DROP 0 THEN ELSE 0 THEN ?DUP WHILE OVER FOUR! 1+ REPEAT
  DUP 0= IF 2DROP EXIT THEN
  DUP 1 = 0 FOUR@ V-UNIT B = AND IF DROP 0 FOUR@ DUP ROT SET, .CORNERS SET, EXIT THEN
  SPREAD4  0 4 FOR 2* R@ 1- FOUR@ DUP V-NUM 0 > SWAP V-UNIT 8 < AND IF 1 OR OVER R@ 1- FOUR@ SWAP SET, THEN NEXT
  F .CORNERS BITS, DROP ;
: ONE-ROUND ( corner -- ) A-LENGTH IF DUP V-NUM 0 > IF .ROUND SET, DUP ELSE DROP 0 THEN SWAP .CORNERS BITS, ELSE DROP THEN ;
NATIVE-OFF                         \ small counts here, it runs seldom
6 CONSTANT SHADES#
CREATE SHADE 18 ALLOT   CREATE SHADES SHADES# 18 * ALLOT   VARIABLE #SHADES   VARIABLE #SHADE   VARIABLE INSIDE?
: SHADE-0  ( -- ) SHADE 18 ERASE  90000001 SHADE 10 + !  0 #SHADE !  0 INSIDE? ! ;
: SHADE?   ( -- f ) SHADE 10 + @ 90000000 = 0=  #SHADE @ 1 > AND  0 4 FOR R@ 1- 4 * SHADE + @ V-NUM OR NEXT AND ;
: SHADE,   ( -- )
  SHADE? IF #SHADES @ SHADES# < IF INSIDE? @ SHADE 14 + !  SHADE #SHADES @ 18 * SHADES + 18 MOVE  1 #SHADES +! THEN THEN ;
: SHADOWS  ( prop -- ) \ up to SHADES# outer and inset shadows (24 bytes each)
  0 #SHADES !  SHADE-0
  BEGIN VALUE DUP 0= OVER E000002C = OR IF
      SHADE,  SHADE-0  0=
    ELSE
      DUP COLOR? IF SHADE 10 + ! ELSE DUP LENGTH? OVER V-UNIT 8 < AND #SHADE @ 4 < AND IF #SHADE @ 4 * SHADE + ! 1 #SHADE +! ELSE
        S" inset1" IN-LIST IF INSIDE? ! THEN THEN THEN  0
    THEN UNTIL
  #SHADES @ IF SHADES #SHADES @ 18 * >LONG ELSE 0 THEN  7 >V SWAP SET, ;
CREATE SAID 104 ALLOT              \ how long, and the text
: SAID+    ( c -- ) SAID @ FC < IF SAID 4 + SAID @ + C!  1 SAID +! ELSE DROP THEN ;
: ESCAPED  ( a u -- a u ) \ behind a \
  DUP 0= IF EXIT THEN  OVER C@ DIGIT-OF 10 U< 0= IF OVER C@ SAID+ STEP EXIT THEN
  0 >R BEGIN DUP IF OVER C@ DIGIT-OF DUP 10 U< R@ 100000 < AND ELSE 0 0 THEN WHILE R> 4 LSHIFT OR >R STEP REPEAT DROP
  DUP IF OVER C@ WHITE? IF STEP THEN THEN  R> 1 MAX 10FFFF MIN ['] SAID+ UTF, ;
: CONTENT  ( prop -- ) \ of ::before and ::after: only text; "" makes a box, too
  SAID 104 ERASE  0 >R  BEGIN VALUE DUP 0= OVER E000002F = OR 0= WHILE V-UNIT A = IF WORD-A @ 1- C@ DUP 22 = SWAP 27 = OR IF
    WORD-A @ WORD-U @ BEGIN DUP WHILE OVER C@ >R STEP R> DUP 5C = IF DROP ESCAPED ELSE SAID+ THEN REPEAT 2DROP  R> DROP 1 >R THEN THEN REPEAT DROP
  R> IF SAID SAID @ 7 + -4 AND >LONG ELSE 0 THEN 7 >V SWAP SET, ;
NATIVE-ON
: CONTAINS? ( a u str u -- f ) NM# ! NM ! BEGIN DUP NM# @ < 0= WHILE OVER NM @ NM# @ SAME? IF 2DROP -1 EXIT THEN STEP REPEAT 2DROP 0 ;
: FAMILY?   ( str u -- f ) WORD-A @ WORD-U @ 2SWAP CONTAINS? ;
: FAMILY   ( prop -- ) VALUE V-UNIT A = IF
    S" mono" FAMILY? S" courier" FAMILY? OR S" consol" FAMILY? OR S" menlo" FAMILY? OR 4 AND SWAP 4 SWAP BITS, ELSE DROP THEN ;
: BOLD     ( v -- bit -1 | 0 )
  DUP V-UNIT 7 = IF V-NUM 86470 > 1 AND -1 EXIT THEN                               \ above 550
  S" bold1 bolder1 normal0 lighter0" IN-LIST ;
: WEIGHT   ( prop -- ) VALUE BOLD IF SWAP 1 SWAP BITS, ELSE DROP THEN ;
CREATE FONT-SIZES 9 C, A C, D C, 10 C, 12 C, 18 C, 20 C, 30 C, ALIGN
: A-SIZE   ( v -- v -1 | 0 )
  DUP LENGTH? OVER V-UNIT 7 < AND IF -1 EXIT THEN
  S" xx-small0 x-small1 small2 medium3 large4 x-large5 xx-large6 xxx-large7 smaller8 larger9" IN-LIST 0= IF 0 EXIT THEN
  DUP 8 < IF FONT-SIZES + C@ 3E8 * 1 ELSE 8 = IF 341 ELSE 4B0 THEN 2 THEN >V -1 ;
: FONT-SIZE ( prop -- )
  VALUE DUP 0= IF 2DROP EXIT THEN  DUP V-UNIT B = IF SWAP SET, EXIT THEN  A-SIZE IF SWAP SET, ELSE DROP THEN ;
: FONT-OF     ( prop -- ) \ font: italic bold 12px/1.5 serif
  DROP  0 FF .FACE BITS,  BEGIN VALUE DUP WHILE
    DUP V-UNIT B = IF DUP .SIZE SET, DUP .LEAD SET, .FACE SET, EXIT THEN
    DUP BOLD IF 1 .FACE BITS, DROP ELSE  DUP S" italic2 oblique2" IN-LIST IF 2 .FACE BITS, DROP ELSE
      A-SIZE IF .SIZE SET,  READ-MORE P@ 2F = IF P+ .LEAD LEADING ELSE C0000000 .LEAD SET, THEN  .FACE FAMILY EXIT THEN THEN THEN
  REPEAT DROP ;
: EIGHTHS  ( v prop -- ) SWAP V-NUM 8 3E8 SCALE 0 MAX FF MIN FF ROT BITS, ;
: GROWS    ( prop -- ) VALUE DUP V-UNIT 7 = IF SWAP EIGHTHS ELSE 2DROP THEN ;
: FLEX     ( prop -- ) \ flex: 1 1 200px, 1, auto, none
  DROP 0  BEGIN VALUE DUP WHILE                                                    ( numbers v )
    DUP V-UNIT 7 = IF OVER 0= IF 10000000 .BASIS SET, .GROW ELSE .SHRINK THEN EIGHTHS 1+ ELSE
    DUP V-UNIT C = IF S" none0 auto8" IN-LIST 0= IF 0 THEN
      OVER IF DROP ELSE DUP FF .SHRINK BITS, FF .GROW BITS, THEN C0000000 .BASIS SET, ELSE
    DUP LENGTH? IF .BASIS SET, ELSE DROP THEN THEN THEN REPEAT 2DROP ;
: Z-INDEX  ( prop -- ) VALUE DUP V-UNIT 7 = IF V-NUM 3E8 / 8000 + ELSE DROP 0 THEN 7 >V SWAP SET, ;
: MOVE-BY  ( prop -- ) NUM-ARG DUP LENGTH? OVER AND IF SWAP SET, ELSE 2DROP THEN ;
: TRANSLATE ( prop -- ) 2 FOR DUP R@ 1- 2* + 10000000 SWAP SET, NEXT  DUP LENGTH-OF 2 + LENGTH-OF ;
: TRANSFORM ( prop -- ) \ translation, plus horizontal flip for scaleX(-1) / scale(-1, ...)
  0 20 .PICTURED BITS,
  2 FOR DUP R@ 1- 2* + 10000000 SWAP SET, NEXT  BEGIN READ-MORE P@ WHILE
    P@ NAME-CHAR? 0= IF P+ ELSE IDENT P@ 28 = 0= IF 2DROP ELSE
    S" translate1 translate3d1 translateX2 translateY3 scale4 scaleX4" MAPPED 0= IF PAST-PARENS ELSE  P+
      DUP 4 = IF DROP NUM-ARG DUP V-UNIT 7 = SWAP V-NUM 0< AND IF 20 20 .PICTURED BITS, THEN
      ELSE 2DUP 3 < IF MOVE-BY ELSE DROP THEN  2 = 0= IF DUP 2 + MOVE-BY THEN THEN
      PAST-CLOSE THEN THEN THEN REPEAT DROP ;
: OVERFLOW ( prop -- ) \ 100 and 200 of it: along x, along y
  DUP 8 RSHIFT DUP 1 AND 6 * SWAP 2 AND 60 * OR SWAP                               ( mask prop )
  VALUE DUP 0= IF DROP 2DROP EXIT THEN  S" visible0 hidden3 clip3 auto1 scroll1" IN-LIST 0= IF 0 THEN
  DUP 1 AND 82 * SWAP 2 AND 22 * OR  ROT TUCK AND SWAP ROT FF AND BITS, ;
: MASKED-BY     ( prop -- ) VALUE DUP IF S" none0" IN-LIST 0= IF 8 THEN 8 ROT BITS, ELSE 2DROP THEN ;
: FITS     ( prop -- ) VALUE DUP IF S" cover1 contain2 scale-down2" IN-LIST 0= IF 0 THEN 4 LSHIFT 30 ROT BITS, ELSE 2DROP THEN ;
: OPACITY  ( prop -- ) VALUE DUP V-UNIT DUP 3 = SWAP 7 = OR IF DUP V-NUM SWAP V-UNIT 3 = IF 64 / THEN FF 3E8 SCALE BYTE FF ROT BITS, ELSE 2DROP THEN ;

NATIVE-OFF
\ --- grids. The columns are a long value: how many, which of them are repeated as often as they fit: from, how many, 1 if no empty ones
\ are kept; then for each the least and the most ---
40 CONSTANT TRACKS#   CREATE TRACK-BUF TRACKS# 8 * 10 + ALLOT   VARIABLE #TRACKS   VARIABLE 'TRACK-LIST
: IN-PARENS ( xt -- ) \ xt reads what is in the brackets, then we are behind them
  P+ #READERS @ >R LOOSE @ >R 0 LOOSE !  EXECUTE  LOOSE @ R> LOOSE !  R> BEGIN #READERS @ OVER > WHILE READ-ON REPEAT DROP  1+ FOR PAST-CLOSE NEXT ;
: TRACK+   ( least most -- ) #TRACKS @ TRACKS# < IF #TRACKS @ 8 * TRACK-BUF + 10 + TUCK 4 + ! !  1 #TRACKS +! ELSE 2DROP THEN ;
: AS-TRACK ( v -- ) DUP V-UNIT 0= OVER AND IF C0000000 SWAP TRACK+ ELSE DUP LENGTH? IF DUP TRACK+ ELSE DROP THEN THEN ;
: MINMAX   ( -- )
  NUM-ARG DUP V-UNIT 0= IF DROP C0000000 THEN  NUM-ARG  2DUP DUP LENGTH? SWAP V-UNIT 0= OR SWAP LENGTH? AND OVER AND IF TRACK+ ELSE 2DROP THEN ;
VARIABLE IN-REPEAT
: REPEATED ( -- )
  IN-REPEAT @ IF EXIT THEN  -1 IN-REPEAT !
  NUM-ARG DUP V-UNIT 7 = IF V-NUM 3E8 / 1 MAX TRACKS# MIN ELSE DROP WORD-A @ WORD-U @ S" auto-fill0 auto-fit1" MAPPED IF NEGATE ELSE 1 THEN THEN
  #TRACKS @ SWAP 'TRACK-LIST @ EXECUTE  0 IN-REPEAT !  #TRACKS @ ROT TUCK -                 ( times from n )
  ROT DUP 1 < IF NEGATE TRACK-BUF C + ! TRACK-BUF 8 + ! TRACK-BUF 4 + ! ELSE
    1- FOR DUP FOR #TRACKS @ OVER - 8 * TRACK-BUF + 10 + DUP @ SWAP 4 + @ TRACK+ NEXT NEXT 2DROP THEN ;
: ONE-TRACK ( -- )
  P@ 5B = IF S" ]" TO-ONE P@ IF P+ THEN EXIT THEN                                      \ names of lines
  P> @  P@ NAME-CHAR? NUMBER-HERE? 0= AND IF IDENT P@ 28 = IF S" var1 minmax2 repeat3 fit-content4" MAPPED ELSE 2DROP 0 THEN ELSE 0 THEN
  0= IF P> ! VALUE AS-TRACK EXIT THEN  NIP
  DUP 1 = IF DROP P+ VAR-IN DROP EXIT THEN  DUP 2 = IF DROP ['] MINMAX IN-PARENS EXIT THEN
  3 = IF ['] REPEATED IN-PARENS ELSE C0000000 D0000000 TRACK+ PAST-PARENS THEN ;
: TRACK-LIST ( -- ) BEGIN READ-MORE P@ DUP 0= OVER 29 = OR SWAP 2F = OR 0= WHILE ONE-TRACK REPEAT ;
' TRACK-LIST 'TRACK-LIST !
: TRACKS   ( prop -- )
  0 #TRACKS ! 0 IN-REPEAT !  TRACK-BUF 10 ERASE  TRACK-LIST  #TRACKS @ DUP TRACK-BUF !
  IF TRACK-BUF #TRACKS @ 8 * 10 + >LONG ELSE 0 THEN 7 >V SWAP SET, ;
: BEHIND-SLASH ( prop -- ) \ grid-template: rows / columns
  P> @ S" /" TO-ONE P@ IF
    P> @ >R  P> !  5 TRACKS  R> 1+ P> !  TRACKS
  ELSE 2DROP THEN ;
: A-LINE   ( -- c ) \ up to a /
  0 0 BEGIN READ-MORE P@ DUP 0= SWAP 2F = OR 0= WHILE                                   ( span? line )
    VALUE DUP V-UNIT 7 = IF V-NUM 3E8 / -3F MAX 3F MIN NIP ELSE S" span1" IN-LIST IF ROT 2DROP 1 SWAP THEN THEN REPEAT
  SWAP IF 1 MAX 40 + THEN FF AND ;
: SPAN?    ( c -- f ) 40 80 WITHIN ;
: LINES,   ( from to prop -- )
  >R  OVER SPAN? IF DUP 0= IF SWAP ELSE DUP 40 < IF TUCK SWAP 40 - - 1 MAX SWAP ELSE NIP 0 SWAP THEN THEN THEN  FF R@ 1+ BITS, FF R> BITS, ;
: NEXT-LINE ( -- c ) P@ 2F = IF P+ A-LINE ELSE 0 THEN ;
: LINES    ( prop -- ) >R A-LINE NEXT-LINE R> LINES, ;
: ONE-LINE ( prop -- ) A-LINE DUP SPAN? IF SWAP 1 OR ELSE SWAP THEN FF SWAP BITS, ;
: AREA     ( prop -- ) DROP A-LINE NEXT-LINE NEXT-LINE NEXT-LINE  >R SWAP R> .AT LINES,  .AT 2 + LINES, ;   \ row, column, end of the row, of the column
: GAPS-OF  ( prop -- ) DROP A-LENGTH IF DUP .GAP-Y SET, A-LENGTH IF NIP THEN .GAP SET, THEN ;
: TWO-WAYS ( props -- ) \ place-items: down, across
  DUP 8 RSHIFT SWAP FF AND  VALUE LIST-A @ LIST-U @ IN-LIST 0= IF 2DROP EXIT THEN
  DUP >R FF ROT BITS,  VALUE LIST-A @ LIST-U @ IN-LIST IF R> DROP ELSE R> THEN FF ROT BITS, ;
: ORDER    ( prop -- ) VALUE DUP V-UNIT 7 = IF V-NUM 3E8 / 80 + BYTE FF ROT BITS, ELSE 2DROP THEN ;
: FLOW-OF  ( prop -- ) DROP BEGIN VALUE DUP WHILE
    DUP S" row0 column1 row-reverse4 column-reverse5" IN-LIST IF 5 .FLEX BITS, DROP ELSE S" nowrap0 wrap2 wrap-reverse2" IN-LIST IF 2 .FLEX BITS, THEN THEN REPEAT DROP ;
: ASPECT-RATIO ( prop -- ) \ auto, r, or a / b; stored as w * 400 / h (1..FFFF), 0: auto
  VALUE DUP 0= IF 2DROP EXIT THEN
  DUP V-UNIT B = IF SWAP SET, EXIT THEN
  DUP V-UNIT C = IF DROP VALUE DUP 0= IF DROP 70000000 SWAP SET, EXIT THEN THEN
  DUP V-UNIT 7 = 0= IF 2DROP EXIT THEN
  V-NUM DUP 1 < IF 2DROP EXIT THEN
  READ-MORE P@ 2F = IF P+ VALUE DUP V-UNIT 7 = 0= IF 2DROP DROP EXIT THEN V-NUM DUP 1 < IF 2DROP DROP EXIT THEN ELSE 3E8 THEN
  400 SWAP SCALE 1 MAX FFFF MIN 7 >V SWAP SET, ;
: DISPLAY-VAL ( prop -- ) \ display: E contents; 10 grid, 11 inline-grid, 12 flow-root (normalized in FINISH)
  BEGIN VALUE DUP WHILE
    DUP S" contentsE grid0 inline-grid1 flow-root2" IN-LIST IF
      NIP DUP E = 0= IF 10 + THEN FF ROT BITS, EXIT THEN
    DUP LIST-A @ LIST-U @ IN-LIST IF NIP FF ROT BITS, EXIT THEN
    DUP V-UNIT B = IF SWAP SET, EXIT THEN DROP REPEAT 2DROP ;

\ --- properties: the next, what reads the value, its number, its name, and the words it knows, in a row ---
CREATE PROPERTIES 100 ALLOT   PROPERTIES 100 ERASE     \ 40 lists
: LIKE-IT  ( a u -- list ) 2DUP 2 / + C@ 2* SWAP 3 * + SWAP C@ + 3F AND 4 * PROPERTIES + ;   \ small or capital letters: the same
: TEXT,    ( a u -- ) DUP C, S, ;
: P:       ( "name" "reader" "number" "words ;" -- )
  ALIGN PARSE-NAME 2DUP LIKE-IT HERE OVER @ , SWAP !  ' , PARSE-NAME NUMBER DROP ,  TEXT,
  HERE 0 C, BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE S, 20 C, REPEAT 2DROP  HERE OVER - 1- SWAP C! ;
P: grid-template-columns TRACKS 68 ;      P: grid-template-rows TRACKS 5 ;      P: grid-template BEHIND-SLASH 68 ;    P: grid BEHIND-SLASH 68 ;        P: order ORDER 79 ;
P: grid-column LINES 6A ;                 P: grid-row LINES 6C ;                P: grid-area AREA 6A ;            P: grid-auto-flow KEYED 1019 row0 columnG ;
P: grid-column-start ONE-LINE 6A ;        P: grid-column-end ONE-LINE 6B ;      P: grid-row-start ONE-LINE 6C ;  P: grid-row-end ONE-LINE 6D ;
P: justify-items KEYED 7A normal0 stretch0 center1 flex-start2 start2 left2 baseline2 flex-end3 end3 right3 ;
P: justify-self KEYED 7B auto0 normal0 stretch1 center2 flex-start3 start3 left3 baseline3 flex-end4 end4 right4 ;
P: align-self KEYED 78 auto0 normal0 stretch1 center2 flex-start3 start3 baseline3 flex-end4 end4 ;
P: place-items TWO-WAYS 7A1B normal0 stretch0 center1 flex-start2 start2 baseline2 flex-end3 end3 ;
P: place-self TWO-WAYS 7B78 auto0 normal0 stretch1 center2 flex-start3 start3 baseline3 flex-end4 end4 ;
P: grid-gap GAPS-OF 56 ;               P: gap GAPS-OF 56 ;                     P: column-gap LENGTH-OF 56 ;     P: grid-column-gap LENGTH-OF 56 ;
P: row-gap LENGTH-OF 6E ;                 P: grid-row-gap LENGTH-OF 6E ;
P: transform TRANSFORM 64 ;               P: translate TRANSLATE 64 ;           P: opacity OPACITY 53 ;          P: z-index Z-INDEX 60 ;
P: inset SIDES 58 ;                       P: inset-inline ENDS-X 58 ;           P: inset-block ENDS-Y 58 ;
P: top LENGTH-OF 58 ;                     P: right LENGTH-OF 5A ;               P: bottom LENGTH-OF 5C ;         P: left LENGTH-OF 5E ;
P: mask MASKED-BY 17 ;                      P: mask-image MASKED-BY 17 ;              P: -webkit-mask MASKED-BY 17 ;       P: -webkit-mask-image MASKED-BY 17 ;
P: object-fit FITS 17 ;                    P: position KEYED 52 static0 relative1 absolute2 fixed3 sticky4 -webkit-sticky4 ;
P: flex FLEX 50 ;                      P: flex-grow GROWS 50 ;              P: flex-shrink GROWS 51 ;          P: flex-basis LENGTH-OF 54 ;
P: flex-direction KEYED 519 row0 column1 row-reverse4 column-reverse5 ;     P: flex-wrap KEYED 219 nowrap0 wrap2 wrap-reverse2 ;
P: flex-flow FLOW-OF 19 ;                 P: place-content KEYED 1A normal0 start0 stretch0 center1 end2 space-between3 space-around4 space-evenly5 ;
P: justify-content KEYED 1A normal0 flex-start0 start0 left0 center1 flex-end2 end2 right2 space-between3 space-around4 space-evenly5 ;
P: align-items KEYED 1B normal0 stretch0 center1 flex-start2 start2 baseline2 flex-end3 end3 ;
P: border-spacing LENGTH-OF 10 ;          P: border-collapse KEYED F separate0 collapse1 ;
P: vertical-align KEYED 18 baseline0 sub1 super2 top3 text-top3 middle4 bottom5 text-bottom5 ;
P: box-sizing KEYED 117 content-box0 border-box1 ;
P: overflow OVERFLOW 317 ;                P: overflow-x OVERFLOW 117 ;          P: overflow-y OVERFLOW 217 ;
P: visibility KEYED D visible0 hidden1 collapse1 ;
P: text-transform KEYED E none0 uppercase1 lowercase2 capitalize3 ;
P: text-indent LENGTH-OF 12 ;
P: list-style KEYED B none8 disc0 circle1 square2 decimal3 lower-alpha4 lower-latin4 upper-alpha5 upper-latin5 lower-roman6 upper-roman7 ;
P: list-style-type KEYED B none8 disc0 circle1 square2 decimal3 lower-alpha4 lower-latin4 upper-alpha5 upper-latin5 lower-roman6 upper-roman7 ;
P: white-space KEYED A normal0 pre1 nowrap2 pre-wrap3 pre-line4 break-spaces3 ;
P: pointer-events KEYED 40C auto0 none4 ;
P: text-decoration KEYED 30C none0 underline1 line-through2 ;                 P: text-decoration-line KEYED 30C none0 underline1 line-through2 ;
P: min-height LENGTH-OF 4C ;              P: max-height LENGTH-OF 4E ;            P: min-width LENGTH-OF 46 ;
P: border-color BORDER-COLORS 34 ;     P: border-width BORDER-WIDTHS 30 ;   P: border-style BORDER-STYLES 30 ;
P: border-top-color ONE-COLOR 34 ;     P: border-right-color ONE-COLOR 38 ; P: border-bottom-color ONE-COLOR 3C ; P: border-left-color ONE-COLOR 40 ;
P: border-top-width ONE-WIDTH 30 ;     P: border-right-width ONE-WIDTH 31 ; P: border-bottom-width ONE-WIDTH 32 ; P: border-left-width ONE-WIDTH 33 ;
P: border-top-style ONE-STYLE 30 ;     P: border-right-style ONE-STYLE 31 ; P: border-bottom-style ONE-STYLE 32 ; P: border-left-style ONE-STYLE 33 ;
P: border-top BORDER 0 ;               P: border-right BORDER 1 ;           P: border-bottom BORDER 2 ;        P: border-left BORDER 3 ;
P: border BORDER 4 ;
P: padding-inline ENDS-X 28 ;          P: padding-block ENDS-Y 28 ;           P: margin-inline ENDS-X 20 ;       P: margin-block ENDS-Y 20 ;
P: padding-inline-start LENGTH-OF 2E ;    P: padding-inline-end LENGTH-OF 2A ;    P: margin-inline-start LENGTH-OF 26 ; P: margin-inline-end LENGTH-OF 22 ;
P: margin-block-start LENGTH-OF 20 ;      P: margin-block-end LENGTH-OF 24 ;      P: padding-block-start LENGTH-OF 28 ; P: padding-block-end LENGTH-OF 2C ;
P: clear KEYED 16 none0 left1 right2 both3 inline-start1 inline-end2 ;      P: float KEYED 15 none0 left1 right2 inline-start1 inline-end2 ;
P: font FONT-OF 4 ;                       P: font-family FAMILY 8 ;            P: font-style KEYED 208 normal0 italic2 oblique2 ;
P: font-weight WEIGHT 8 ;              P: font-size FONT-SIZE 4 ;           P: line-height LEADING 6 ;
P: text-align KEYED 9 left0 start0 justify0 right1 end1 center2 -webkit-center3 ;
P: content CONTENT 76 ;                   P: box-shadow SHADOWS 74 ;             P: background-image BACK-IMAGE 72 ;   P: background-size BACK-SIZE 7D ;
P: border-radius ROUNDED 70 ;             P: border-top-left-radius ONE-ROUND 1 ; P: border-top-right-radius ONE-ROUND 2 ;
P: border-bottom-right-radius ONE-ROUND 4 ; P: border-bottom-left-radius ONE-ROUND 8 ;
P: background-position BACK-SPOT 62 ;     P: background-repeat BACK-REPEAT 7D ;
P: background-clip KEYED 107D border-box0 padding-box0 content-box0 textG ;  P: -webkit-background-clip KEYED 107D border-box0 padding-box0 content-box0 textG ;
P: background BACKGROUND 1C ;          P: background-color COLOR-OF 1C ;       P: color COLOR-OF 0 ;
P: max-width LENGTH-OF 48 ;               P: height LENGTH-OF 4A ;                P: width LENGTH-OF 44 ;
P: padding-top LENGTH-OF 28 ;             P: padding-right LENGTH-OF 2A ;         P: padding-bottom LENGTH-OF 2C ;      P: padding-left LENGTH-OF 2E ;
P: margin-top LENGTH-OF 20 ;              P: margin-right LENGTH-OF 22 ;          P: margin-bottom LENGTH-OF 24 ;       P: margin-left LENGTH-OF 26 ;
P: padding SIDES 28 ;                  P: margin SIDES 20 ;
P: aspect-ratio ASPECT-RATIO 3 ;
P: display DISPLAY-VAL 14 none0 block1 inline2 inline-block3 list-item4 table5 table-row-group6 table-header-group6 table-footer-group6 table-row7
  table-cell8 table-caption9 table-column0 table-column-group0 flexB inline-flexC inline-tableD ;
ALIGN
NATIVE-ON
: PROPERTY ( a u -- entry | 0 )
  2DUP LIKE-IT >R NM# ! NM !  R> BEGIN @ DUP WHILE DUP C + COUNT NM# @ = IF NM @ NM# @ SAME? IF EXIT THEN ELSE DROP THEN REPEAT ;

\ --- declarations ---
01 CONSTANT PROP-VAR
02 CONSTANT PROP-DEFER
03 CONSTANT PROP-RATIO
05 CONSTANT PROP-ROWS
07 CONSTANT PROP-BACK-W
11 CONSTANT PROP-BACK-H
: READING-IT  ( a u xt -- ) \ xt reads this text
  P> @ >R P-END @ >R  >R OVER + P-END ! P> !  0 #READERS ! 0 LOOSE ! 40 VAR-LIMIT !  R> EXECUTE  R> P-END ! R> P> ! ;
: NO-TAIL  ( a u -- a u ) BEGIN DUP IF 2DUP + 1- C@ DUP 21 = SWAP WHITE? OR ELSE 0 THEN WHILE 1- REPEAT ;
: IMPORTANT? ( a u -- a u f )
  NO-TAIL DUP 9 > IF 2DUP + 9 - DUP S" important" SAME? SWAP 1- C@ DUP 21 = SWAP WHITE? OR AND ELSE 0 THEN
  DUP IF >R 9 - NO-TAIL R> THEN ;
VARIABLE PROP
: SET-PROP ( -- ) PROP @ DUP C + COUNT + COUNT LIST-U ! LIST-A !  DUP 8 + @ SWAP 4 + @ EXECUTE ;
: VAR,     ( val-a val-u hash imp -- ) 18 ROOM? PROP-VAR OR B, L, SWAP L, L, ;
: DEFER,   ( val-a val-u prop-entry imp -- ) 18 ROOM? PROP-DEFER OR B, L, SWAP L, L, ;
: IS?      ( a u str u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: DECLARATION ( -- )
  IDENT PAST-BLANKS P@ 3A = 0= IF 2DROP S" ;{}" TO-ONE P@ 7B = IF PAST-BLOCK THEN EXIT THEN
  P+ P> @ S" ;{}" TO-ONE P> @ OVER - 2SWAP                                         ( value u name u )
  P@ 7B = IF 2DROP 2DROP PAST-BLOCK EXIT THEN
  DUP 2 > IF OVER W@ 2D2D = ELSE 0 THEN IF
    NAME-HASH >R IMPORTANT? 80 AND R> SWAP VAR, EXIT THEN
  PROPERTY DUP PROP ! 0= IF 2DROP EXIT THEN
  IMPORTANT? 80 AND IMPORTANT !
  2DUP S" var(" CONTAINS? IF PROP @ IMPORTANT @ DEFER, ELSE ['] SET-PROP READING-IT THEN
  0 IMPORTANT ! ;
: DECLARATIONS ( -- settings ) \ up to a } or the end
  LAID> @  BEGIN PAST-BLANKS P@ DUP IF 7D = 0= THEN WHILE P@ 3B = IF P+ ELSE DECLARATION THEN REPEAT  10 ROOM? FF B, ;
NATIVE-OFF
0 OF-PAGE !
DECIMAL
