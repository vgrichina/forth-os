\ css.fth: style sheets, and the style of each node, see ../BROWSER.md. Needs html.fth; layout.fth comes next.
\   STYLES makes them for the tree of PARSE: n STYLE-OF is a number, shared by all nodes that look the same
\ Known: names, *, .class, #id, [attribute], :not() :nth-child() :first-child and a few more, blank > + ~ between them,
\ lists, specificity, !important, @media with widths, var(), simple calc(). What is unknown is skipped, as the standard says.
HEX
: ?NEW     ( text u name u -- ) FIND IF 2DROP ELSE EVALUATE THEN ;
S" : TUCK SWAP OVER ;" S" TUCK" ?NEW   S" : 2SWAP ROT >R ROT R> ;" S" 2SWAP" ?NEW
NATIVE-ON
VARIABLE ZOOM   1 ZOOM !           \ pixels of the glass for one of CSS
VARIABLE VW     168 VW !           \ width of the window in CSS pixels
: VH       ( -- n ) VW @ 10 * 9 / ;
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
: PAST-BLOCK ( -- ) \ from a { to behind its }
  0 BEGIN P@ ?DUP WHILE DUP 7B = IF SWAP 1+ SWAP THEN 7D = IF 1- THEN PAST-ONE DUP 0= UNTIL THEN DROP ;
: PAST-PARENS ( -- ) \ from a ( to behind its ), but not out of a block
  0 BEGIN P@ DUP 7B = OVER 7D = OR 0= AND ?DUP WHILE DUP 28 = IF SWAP 1+ SWAP THEN 29 = IF 1- THEN PAST-ONE DUP 0= UNTIL THEN DROP ;
: ONE-OF?  ( c a u -- f ) FOR COUNT >R OVER R> = IF R> DROP 2DROP -1 EXIT THEN NEXT 2DROP 0 ;
: TO-ONE   ( a u -- ) \ of these characters, or the end
  BEGIN P@ ?DUP WHILE >R 2DUP R> ROT ROT ONE-OF? 0= WHILE P@ 28 = IF PAST-PARENS ELSE PAST-ONE THEN REPEAT THEN 2DROP ;
: NAME-CHAR? ( c -- f ) DUP LETTER? OVER 30 3A WITHIN OR OVER 2D = OR OVER 5F = OR OVER 5C = OR SWAP 7F > OR ;
: IDENT    ( -- a u ) P> @ BEGIN P@ NAME-CHAR? WHILE PAST-ONE REPEAT P> @ OVER - ;
\ Names of classes and the like are kept as a number made of their letters
: +HASH    ( h c -- h ) OVER 5 LSHIFT + + DUP B RSHIFT XOR ;
: NAME-HASH     ( a u -- h ) 0 ROT ROT FOR COUNT DUP 5C = IF DROP ELSE >R SWAP R> +HASH SWAP THEN NEXT DROP ?DUP 0= IF 1 THEN ;
: LOW-HASH ( a u -- h ) 0 ROT ROT FOR COUNT LOW >R SWAP R> +HASH SWAP NEXT DROP ?DUP 0= IF 1 THEN ;
: MAPPED   ( name u list u -- n -1 | 0 ) \ the list has words, each with a digit behind it
  2SWAP NM# ! NM !  BEGIN DUP WHILE
    0 BEGIN 2DUP > IF >R OVER R@ + C@ 20 = 0= R> SWAP ELSE 0 THEN WHILE 1+ REPEAT           ( a u k )
    DUP 1- NM# @ = IF >R OVER NM @ NM# @ SAME? R> SWAP IF NIP + 1- C@ DIGIT-OF -1 EXIT THEN THEN
    1+ OVER MIN DUP >R - SWAP R> + SWAP REPEAT 2DROP 0 ;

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
: MIX-IN    ( rgb alpha shift -- part ) >R SWAP R@ RSHIFT FF AND OVER * SWAP FF SWAP - FF * + FF / R> LSHIFT ;
: OVER-WHITE    ( rgb alpha -- v ) \ alpha up to FF, over white
  DUP 0= IF 2DROP 0 9 >V EXIT THEN  DUP F8 > IF DROP ELSE 2DUP 10 MIX-IN >R 2DUP 8 MIX-IN >R 0 MIX-IN R> R> OR OR THEN 8 >V ;
: NUM-ARG  ( -- v | 0 ) \ the next of a function
  BEGIN READ-MORE P@ 2C = P@ 2F = OR WHILE P+ REPEAT  P@ 29 = IF 0 ELSE VALUE THEN ;
VARIABLE BAD-COLOR                 \ something in it was no number
: PART-OF  ( whole -- n ) \ a number, or so many percent of whole
  NUM-ARG DUP V-UNIT DUP 3 = SWAP 7 = OR OVER AND 0= IF -1 BAD-COLOR ! THEN
  DUP V-NUM SWAP V-UNIT 3 = IF SWAP 186A0 SCALE ELSE NIP 3E8 / THEN ;
: ALPHA    ( -- n ) NUM-ARG DUP 0= IF DROP FF EXIT THEN DUP V-NUM SWAP V-UNIT 3 = IF 64 / THEN FF 3E8 SCALE 0 MAX FF MIN ;
: BYTE     ( n -- n ) 0 MAX FF MIN ;
: RGB-OF      ( -- v ) FF PART-OF BYTE 8 LSHIFT FF PART-OF BYTE OR 8 LSHIFT FF PART-OF BYTE OR ALPHA OVER-WHITE ;
VARIABLE HL   VARIABLE HA
: HUE-OF      ( h -- c ) 168 MOD DUP 5A - SWAP 10E SWAP - MIN -1E MAX 1E MIN  HA @ * 1E /  HL @ SWAP - BYTE ;
: HSL      ( -- v )
  168 PART-OF 168 MOD 168 +  FF PART-OF BYTE  FF PART-OF BYTE DUP HL !  FF OVER - MIN * FF / HA !
  DUP HUE-OF 8 LSHIFT OVER F0 + HUE-OF OR 8 LSHIFT SWAP 78 + HUE-OF OR ALPHA OVER-WHITE ;
: HEX-COLOR ( -- v )
  0 0 BEGIN P@ DIGIT-OF DUP 10 < WHILE P+ ROT 4 LSHIFT OR SWAP 1+ REPEAT DROP                 ( n count )
  DUP 3 = IF DROP 4 LSHIFT F OR 4 THEN
  DUP 4 = IF DROP 0 SWAP 4 FOR DUP R@ 1- 2 LSHIFT RSHIFT F AND 11 * ROT 8 LSHIFT OR SWAP NEXT DROP 8 THEN
  DUP 6 = IF DROP 8 >V EXIT THEN  8 = IF DUP 8 RSHIFT SWAP FF AND OVER-WHITE ELSE DROP NO-VALUE THEN ;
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
  2DUP S" inherit0 initial1 unset2 revert2 auto3 none3 normal3 fit-content4 max-content4 min-content4 currentcolor5 transparent6" MAPPED IF
    NIP NIP DUP 3 < IF B >V EXIT THEN  DUP 5 < IF 9 + 0 SWAP >V EXIT THEN  5 = 1 AND 9 >V EXIT THEN
  NM# ! NM !  COLOR-NAMES BEGIN COUNT DUP WHILE
    DUP NM# @ = IF OVER NM @ NM# @ SAME? IF + @ FFFFFF AND 8 >V EXIT THEN THEN + 3 + REPEAT 2DROP  0 A >V ;
: IN-PX    ( v -- n f ) \ if that can be said already
  DUP V-NUM SWAP V-UNIT DUP 1 = IF EXIT THEN  DUP 4 = IF DROP 4 LSHIFT -1 EXIT THEN  5 = IF VW @ 64 SCALE -1 ELSE 0 THEN ;
: SUM      ( v v minus? -- v ) \ auto if one is a percentage: so calc(100% - 20px) fills the line
  >R  2DUP V-UNIT SWAP V-UNIT = IF V-NUM R> IF NEGATE THEN OVER V-NUM + SWAP V-UNIT >V EXIT THEN
  OVER V-UNIT 3 = OVER V-UNIT 3 = OR IF R> DROP 2DROP 0 C >V EXIT THEN
  IN-PX ROT IN-PX ROT AND 0= IF R> DROP 2DROP NO-VALUE EXIT THEN                   ( n2 n1 )
  SWAP R> IF NEGATE THEN + 1 >V ;
: PRODUCT  ( v v -- v ) DUP V-UNIT 7 = 0= IF SWAP THEN V-NUM OVER V-NUM SWAP DUP 0< IF NEGATE SWAP NEGATE SWAP THEN 3E8 SCALE SWAP V-UNIT >V ;
: QUOTIENT ( v v -- v ) V-NUM 1 MAX >R DUP V-NUM 3E8 R> SCALE SWAP V-UNIT >V ;
: CALC     ( -- v ) \ from left to right
  VALUE BEGIN READ-MORE P@ DUP 2A = OVER 2F = OR OVER 2B = OR OVER 2D = OR WHILE P+ >R VALUE
    DUP 0= IF R> 2DROP DROP NO-VALUE EXIT THEN
    R@ 2A = IF PRODUCT ELSE R@ 2F = IF QUOTIENT ELSE R@ 2D = SUM THEN THEN R> DROP REPEAT DROP ;
: FIND-VAR ( hash -- a u -1 | 0 ) VARS BEGIN @ DUP WHILE 2DUP 4 + @ = IF NIP DUP C + SWAP 8 + @ -1 EXIT THEN REPEAT NIP ;
: PAST-CLOSE ( -- ) S" )" TO-ONE P@ 29 = IF P+ THEN ;
: VAR-IN   ( -- f ) \ what the variable is comes next
  PAST-BLANKS IDENT NAME-HASH  -1 VAR-LIMIT +!  VAR-LIMIT @ 0< #READERS @ E > OR IF DROP PAST-CLOSE 0 EXIT THEN
  FIND-VAR IF PAST-CLOSE  #READERS @ 8 * READERS + P> @ OVER ! 4 + P-END @ SWAP !  1 #READERS +!  OVER + P-END ! P> ! -1 EXIT THEN
  PAST-BLANKS P@ 2C = IF P+ 1 LOOSE +! -1 ELSE PAST-CLOSE 0 THEN ;
: A-VAR    ( -- v ) VAR-IN IF VALUE ELSE NO-VALUE THEN ;
: FUNCTION ( a u -- v ) \ we are at the (
  S" rgb0 rgba0 hsl1 hsla1 var2 calc3 min4 max4 clamp4 light-dark4 linear-gradient5 radial-gradient5 -webkit-linear-gradient5 repeating-linear-gradient5 conic-gradient5"
  MAPPED 0= IF PAST-PARENS NO-VALUE EXIT THEN  P+
  DUP 2 = IF DROP A-VAR EXIT THEN  DUP 5 = IF DROP NO-VALUE EXIT THEN              \ a color in it is found as the next value
  #READERS @ >R LOOSE @ >R  0 BAD-COLOR !
  DUP 2 < IF IF HSL ELSE RGB-OF THEN BAD-COLOR @ IF DROP NO-VALUE THEN ELSE 3 = IF CALC ELSE VALUE THEN THEN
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

\ --- a style: 7C bytes. Where a property lies in it is also its number in a setting ---
\ Lengths are 2 bytes: pixels of the glass + 4000, E000 + sixteenths of a percent, FFFF auto or none, FFFE as wide as the text.
\ Colors are 4: 00RRGGBB, or FF000000 none, for a border that of the text; FE000000 a transparent border
00 CONSTANT .INK                   \ what is inherited comes first
04 CONSTANT .SIZE                  \ of the letters, in 1/16 of a pixel
06 CONSTANT .LEAD                  \ height of a line: 0 normal, pixels, or 8000 + 1/256 of the size
08 CONSTANT .FACE                  \ 1 bold, 2 italic, 4 monospace
09 CONSTANT .ALIGN                 \ 0 left, 1 right, 2 center, 3 center with the blocks in it, as <center>
0A CONSTANT .SPACES                \ 1 pre, 2 nowrap, 3 pre-wrap, 4 pre-line
0B CONSTANT .MARK                  \ of a list: 0 disc, 1 circle, 2 square, 3 1., 4 a., 5 A., 6 i., 7 I., 8 none
0C CONSTANT .LINED                 \ 1 underlined, 2 struck out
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
19 CONSTANT .FLEX                  \ 1 column, 2 wrap, 4 the other way round, 8 it is a grid, 10 filled column by column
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
7C CONSTANT /STYLE
0 CONSTANT @NONE   1 CONSTANT @BLOCK   2 CONSTANT @INLINE   3 CONSTANT @INLINE-BLOCK   4 CONSTANT @ITEM   5 CONSTANT @TABLE
6 CONSTANT @ROWGROUP   7 CONSTANT @TR   8 CONSTANT @TD   9 CONSTANT @CAP   A CONSTANT @COL   B CONSTANT @FLEX
C CONSTANT @INLINE-FLEX   D CONSTANT @INLINE-TABLE

\ --- long values: a style has their number, the same ones are there once. In front 400 cells to find them again ---
C000 CONSTANT LONGS#   VARIABLE LONGS   VARIABLE LONGS>      \ the length of each lies before it
: LONG     ( n -- a ) 4 * LONGS @ + ;
VARIABLE L-A   VARIABLE L-U
: >LONG    ( a u -- n | 0 ) \ u is a multiple of 4; 0: no room
  L-U ! L-A !  0 L-A @ L-U @ 4 / FOR DUP @ ROT SWAP +HASH SWAP 4 + NEXT DROP                ( hash )
  10 FOR 3FF AND DUP LONG @ DUP 0= IF DROP
      R> DROP  LONGS> @ L-U @ + 4 + LONGS# < 0= IF DROP 0 EXIT THEN
      LONGS> @ LONGS @ +  L-U @ OVER ! 4 +  L-A @ OVER L-U @ MOVE  LONGS @ - 4 /  L-U @ 4 + LONGS> +!  DUP ROT LONG ! EXIT THEN
    DUP LONG  DUP 4 - @ L-U @ = IF L-A @ L-U @ SAME? ELSE DROP 0 THEN IF NIP R> DROP EXIT THEN  DROP 1+ NEXT DROP 0 ;

\ --- settings: a number and 4 bytes each, FF at the end; 80: important ---
VARIABLE IMPORTANT
: SET,     ( v prop -- ) 10 ROOM?  IMPORTANT @ OR B, L, ;
: BITS,    ( bits mask prop -- ) >R 8 LSHIFT OR F0000000 OR R> SET, ;
VARIABLE LIST-A   VARIABLE LIST-U  \ the words a property knows
: WORD?    ( v -- f ) V-UNIT DUP 8 B WITHIN SWAP C E WITHIN OR ;                   \ some are colors too
: IN-LIST  ( v list u -- n -1 | 0 ) ROT WORD? IF >R >R WORD-A @ WORD-U @ R> R> MAPPED ELSE 2DROP 0 THEN ;
: KEYED    ( prop -- ) \ with a mask for its byte above it, if it has only some bits of that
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
  S" none0 hidden0 solid8 dashed8 dotted8 double8 groove8 ridge8 inset8 outset8" IN-LIST DUP IF SWAP 4 LSHIFT SWAP THEN ;
: LINE-WIDTH ( v -- v -1 | 0 )
  DUP V-UNIT A = IF S" thin1 medium3 thick5" IN-LIST IF 3E8 * 1 >V -1 ELSE 0 THEN EXIT THEN
  DUP LENGTH? OVER V-UNIT 8 < AND OVER AND IF -1 ELSE DROP 0 THEN ;
: EDGE-TINT     ( v -- v ) DUP 90000000 = IF DROP 90000002 THEN ;                       \ transparent
: BORDER-WIDTHS ( prop -- ) ALL-FOUR IF 4 FOR R@ 1- FOUR@ LINE-WIDTH IF OVER R@ 1- + SET, THEN NEXT THEN DROP ;
: BORDER-COLORS ( prop -- ) ALL-FOUR IF 4 FOR R@ 1- FOUR@ DUP COLOR? IF EDGE-TINT OVER R@ 1- 4 * + SET, ELSE DROP THEN NEXT THEN DROP ;
: BORDER-STYLES ( prop -- ) \ the words have to be looked at one by one
  0 BEGIN DUP 4 < IF VALUE ELSE 0 THEN ?DUP WHILE LINE-STYLE 0= IF 0 THEN OVER FOUR! 1+ REPEAT
  DUP IF SPREAD4 4 FOR R@ 1- FOUR@ OVER R@ 1- + 80 SWAP BITS, NEXT DROP ELSE 2DROP THEN ;
: ONE-STYLE ( prop -- ) VALUE LINE-STYLE IF SWAP 80 SWAP BITS, ELSE DROP THEN ;
: ONE-WIDTH ( prop -- ) VALUE LINE-WIDTH IF SWAP SET, ELSE DROP THEN ;
: ONE-COLOR ( prop -- ) VALUE DUP COLOR? IF EDGE-TINT SWAP SET, ELSE 2DROP THEN ;
VARIABLE B-WIDTH   VARIABLE B-STYLE   VARIABLE B-COLOR
: BORDER!  ( side -- )
  DUP .BORDER + B-WIDTH @ OVER SET,  B-STYLE @ 80 ROT BITS,  4 * .TINT + B-COLOR @ SWAP SET, ;
: BORDER   ( side -- ) \ width, style and color in any order; side 4: all
  10000BB8 B-WIDTH !  0 B-STYLE !  90000001 B-COLOR !
  BEGIN VALUE DUP WHILE
    DUP LINE-STYLE IF B-STYLE ! ELSE DUP LINE-WIDTH IF B-WIDTH ! ELSE DUP COLOR? IF DUP EDGE-TINT B-COLOR ! THEN THEN THEN DROP REPEAT DROP
  DUP 4 = IF DROP 4 FOR R@ 1- BORDER! NEXT ELSE BORDER! THEN ;
: BACKGROUND ( prop -- ) \ the first color in it, also of a gradient
  BEGIN VALUE DUP WHILE DUP COLOR? IF SWAP SET, EXIT THEN DROP REPEAT DROP 90000000 SWAP SET, ;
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
: TRANSFORM ( prop -- ) \ only what moves the box
  2 FOR DUP R@ 1- 2* + 10000000 SWAP SET, NEXT  BEGIN READ-MORE P@ WHILE
    P@ NAME-CHAR? 0= IF P+ ELSE IDENT P@ 28 = 0= IF 2DROP ELSE
    S" translate1 translate3d1 translateX2 translateY3" MAPPED 0= IF PAST-PARENS ELSE  P+
      2DUP 3 < IF MOVE-BY ELSE DROP THEN  2 = 0= IF DUP 2 + MOVE-BY THEN  PAST-CLOSE THEN THEN THEN REPEAT DROP ;
: OVERFLOW ( prop -- ) \ 100 and 200 of it: along x, along y
  DUP 8 RSHIFT DUP 1 AND 6 * SWAP 2 AND 60 * OR SWAP                               ( mask prop )
  VALUE DUP 0= IF DROP 2DROP EXIT THEN  S" visible0 hidden3 clip3 auto1 scroll1" IN-LIST 0= IF 0 THEN
  DUP 1 AND 82 * SWAP 2 AND 22 * OR  ROT TUCK AND SWAP ROT FF AND BITS, ;
: MASKED-BY     ( prop -- ) VALUE DUP IF S" none0" IN-LIST 0= IF 8 THEN 8 ROT BITS, ELSE 2DROP THEN ;
: FITS     ( prop -- ) VALUE DUP IF S" cover1 contain2 scale-down2" IN-LIST 0= IF 0 THEN 4 LSHIFT 30 ROT BITS, ELSE 2DROP THEN ;
: OPACITY  ( prop -- ) VALUE DUP V-UNIT DUP 3 = SWAP 7 = OR IF DUP V-NUM SWAP V-UNIT 3 = IF 64 / THEN FF 3E8 SCALE BYTE FF ROT BITS, ELSE 2DROP THEN ;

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
: BEHIND-SLASH ( prop -- ) S" /" TO-ONE P@ IF P+ TRACKS ELSE DROP THEN ;                       \ grid-template: rows / columns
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

\ --- properties: the next, what reads the value, its number, its name, and the words it knows, in a row ---
VARIABLE PROPERTIES   0 PROPERTIES !
: TEXT,    ( a u -- ) DUP C, S, ;
: P:       ( "name" "reader" "number" "words ;" -- )
  ALIGN HERE PROPERTIES @ , PROPERTIES !  PARSE-NAME ' , PARSE-NAME NUMBER DROP ,  TEXT,
  HERE 0 C, BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE S, 20 C, REPEAT 2DROP  HERE OVER - 1- SWAP C! ;
P: grid-template-columns TRACKS 68 ;      P: grid-template BEHIND-SLASH 68 ;    P: grid BEHIND-SLASH 68 ;        P: order ORDER 79 ;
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
P: text-decoration KEYED C none0 underline1 line-through2 ;                 P: text-decoration-line KEYED C none0 underline1 line-through2 ;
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
P: background BACKGROUND 1C ;          P: background-color COLOR-OF 1C ;       P: color COLOR-OF 0 ;
P: max-width LENGTH-OF 48 ;               P: height LENGTH-OF 4A ;                P: width LENGTH-OF 44 ;
P: padding-top LENGTH-OF 28 ;             P: padding-right LENGTH-OF 2A ;         P: padding-bottom LENGTH-OF 2C ;      P: padding-left LENGTH-OF 2E ;
P: margin-top LENGTH-OF 20 ;              P: margin-right LENGTH-OF 22 ;          P: margin-bottom LENGTH-OF 24 ;       P: margin-left LENGTH-OF 26 ;
P: padding SIDES 28 ;                  P: margin SIDES 20 ;
P: display KEYED 14 none0 block1 inline2 inline-block3 list-item4 table5 table-row-group6 table-header-group6 table-footer-group6 table-row7
  table-cell8 table-caption9 table-column0 table-column-group0 flexB inline-flexC gridE flow-root1 contents2 inline-tableD inline-gridF ;
ALIGN
: PROPERTY ( a u -- entry | 0 )
  NM# ! NM !  PROPERTIES BEGIN @ DUP WHILE DUP C + COUNT NM# @ = IF NM @ NM# @ SAME? IF EXIT THEN ELSE DROP THEN REPEAT ;

\ --- declarations ---
VARIABLE FOR-ALL                   \ the rule is for the root: so its variables count
: READING-IT  ( a u xt -- ) \ xt reads this text
  P> @ >R P-END @ >R  >R OVER + P-END ! P> !  0 #READERS ! 0 LOOSE ! 20 VAR-LIMIT !  R> EXECUTE  R> P-END ! R> P> ! ;
: NO-TAIL  ( a u -- a u ) BEGIN DUP IF 2DUP + 1- C@ DUP 21 = SWAP WHITE? OR ELSE 0 THEN WHILE 1- REPEAT ;
: IMPORTANT? ( a u -- a u f )
  NO-TAIL DUP 9 > IF 2DUP + 9 - DUP S" important" SAME? SWAP 1- C@ DUP 21 = SWAP WHITE? OR AND ELSE 0 THEN
  DUP IF >R 9 - NO-TAIL R> THEN ;
VARIABLE PROP
: SET-PROP ( -- ) PROP @ DUP C + COUNT + COUNT LIST-U ! LIST-A !  DUP 8 + @ SWAP 4 + @ EXECUTE ;
VARIABLE ONLY-VARS                 \ the first time through all sheets
: DEFINE   ( value u name u -- ) \ a variable; the last one counts
  NAME-HASH >R  DUP 10 + ROOM?  VARS @ LAID> @ VARS ! L,  R> L,  DUP L,  FOR COUNT B, NEXT DROP ;
: LOCAL    ( value u name u -- ) \ a variable of any other rule counts in the rest of that rule only: Tailwind uses them so
  NAME-HASH OVER F + -4 AND BORROW >R  R@ 4 + !  DUP R@ 8 + !  R@ C + SWAP MOVE  VARS @ R@ !  R> VARS ! ;
: IS?      ( a u str u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: DECLARATION ( -- )
  IDENT PAST-BLANKS P@ 3A = 0= IF 2DROP S" ;{}" TO-ONE P@ 7B = IF PAST-BLOCK THEN EXIT THEN
  P+ P> @ S" ;{}" TO-ONE P> @ OVER - 2SWAP                                         ( value u name u )
  P@ 7B = IF 2DROP 2DROP PAST-BLOCK EXIT THEN
  DUP 2 > IF OVER W@ 2D2D = ELSE 0 THEN IF FOR-ALL @ ONLY-VARS @ 2DUP AND IF 2DROP DEFINE ELSE OR IF 2DROP 2DROP ELSE LOCAL THEN THEN EXIT THEN
  ONLY-VARS @ IF 2DROP 2DROP EXIT THEN
  PROPERTY DUP PROP ! 0= IF 2DROP EXIT THEN
  IMPORTANT? 80 AND IMPORTANT ! ['] SET-PROP READING-IT  0 IMPORTANT ! ;
: DECLARATIONS ( -- settings ) \ up to a } or the end
  ROOF @ >R VARS @ >R  LAID> @  BEGIN PAST-BLANKS P@ DUP IF 7D = 0= THEN WHILE P@ 3B = IF P+ ELSE DECLARATION THEN REPEAT  10 ROOM? FF B,
  R> R> ONLY-VARS @ IF 2DROP ELSE ROOF ! VARS ! THEN ;
NATIVE-OFF
DECIMAL
