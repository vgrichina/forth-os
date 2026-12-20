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
\ 1 px, 2 em, 3 %, 4 rem, 5 vw, 6 vh, 7 a number, 8 color, 9 no color (0) or that of the text (1), A a word, in WORD-A,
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
  IDENT 2DUP S" px1 em2 rem4 vw5 vh6 dvh6 svh6 lvh6 vmin5 vi5 dvw5 deg7" MAPPED IF NIP NIP >V EXIT THEN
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
: A-VAR    ( -- v )
  PAST-BLANKS IDENT NAME-HASH  -1 VAR-LIMIT +!  VAR-LIMIT @ 0< #READERS @ E > OR IF DROP PAST-CLOSE NO-VALUE EXIT THEN
  FIND-VAR IF PAST-CLOSE  #READERS @ 8 * READERS + P> @ OVER ! 4 + P-END @ SWAP !  1 #READERS +!  OVER + P-END ! P> ! VALUE EXIT THEN
  PAST-BLANKS P@ 2C = IF P+ 1 LOOSE +! VALUE ELSE PAST-CLOSE NO-VALUE THEN ;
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

\ --- a style: 5C bytes. Where a property lies in it is also its number in a setting ---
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
16 CONSTANT .CLEAR                 \ 1 left, 2 right, 3 both
17 CONSTANT .HOW                   \ 1 border-box, 2 hides what is outside, 4 transparent, 8 its background is an icon by mask-image,
                                   \ 10 object-fit: cover, 20 contain
18 CONSTANT .RISE                  \ vertical-align: 0 baseline, 1 sub, 2 super, 3 top, 4 middle, 5 bottom
19 CONSTANT .FLEX                  \ 1 column, 2 wrap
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
52 CONSTANT .PLACE                 \ position: 1 relative, 2 absolute, 3 fixed
54 CONSTANT .BASIS   56 CONSTANT .GAP   58 CONSTANT .LEFT
5C CONSTANT /STYLE
0 CONSTANT @NONE   1 CONSTANT @BLOCK   2 CONSTANT @INLINE   3 CONSTANT @INLINE-BLOCK   4 CONSTANT @ITEM   5 CONSTANT @TABLE
6 CONSTANT @ROWGROUP   7 CONSTANT @TR   8 CONSTANT @TD   9 CONSTANT @CAP   A CONSTANT @COL   B CONSTANT @FLEX
C CONSTANT @INLINE-FLEX   D CONSTANT @INLINE-TABLE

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
: LENGTH?  ( v -- f ) DUP V-UNIT DUP 0 7 WITHIN SWAP B E WITHIN OR SWAP 70000000 = OR ;  \ 0 needs no unit
: A-LENGTH ( -- v -1 | 0 ) VALUE DUP LENGTH? OVER AND IF -1 ELSE DROP 0 THEN ;
: LENGTH-OF   ( prop -- ) A-LENGTH IF SWAP SET, ELSE DROP THEN ;
: LAST-LENGTH ( prop -- ) A-LENGTH IF A-LENGTH IF NIP THEN SWAP SET, ELSE DROP THEN ;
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
: OFF-TOP  ( prop -- ) A-LENGTH IF DUP V-NUM -F4240 < IF SWAP SET, ELSE 2DROP THEN ELSE DROP THEN ;   \ only if far off the page
: MASKED-BY     ( prop -- ) VALUE DUP IF S" none0" IN-LIST 0= IF 8 THEN 8 ROT BITS, ELSE 2DROP THEN ;
: FITS     ( prop -- ) VALUE DUP IF S" cover1 contain2 scale-down2" IN-LIST 0= IF 0 THEN 4 LSHIFT 30 ROT BITS, ELSE 2DROP THEN ;
: OPACITY  ( prop -- ) VALUE DUP V-UNIT 7 = IF V-NUM 0= 4 AND 4 ROT BITS, ELSE 2DROP THEN ;

\ --- properties: the next, what reads the value, its number, its name, and the words it knows, in a row ---
VARIABLE PROPERTIES   0 PROPERTIES !
: TEXT,    ( a u -- ) DUP C, S, ;
: P:       ( "name" "reader" "number" "words ;" -- )
  ALIGN HERE PROPERTIES @ , PROPERTIES !  PARSE-NAME ' , PARSE-NAME NUMBER DROP ,  TEXT,
  HERE 0 C, BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE S, 20 C, REPEAT 2DROP  HERE OVER - 1- SWAP C! ;
P: grid-gap LAST-LENGTH 56 ;           P: column-gap LENGTH-OF 56 ;            P: gap LAST-LENGTH 56 ;
P: left LENGTH-OF 58 ;                    P: top OFF-TOP 58 ;                   P: opacity OPACITY 17 ;
P: mask MASKED-BY 17 ;                      P: mask-image MASKED-BY 17 ;              P: -webkit-mask MASKED-BY 17 ;       P: -webkit-mask-image MASKED-BY 17 ;
P: object-fit FITS 17 ;                    P: position KEYED 52 static0 relative1 absolute2 fixed3 sticky1 ;
P: flex FLEX 50 ;                      P: flex-grow GROWS 50 ;              P: flex-shrink GROWS 51 ;          P: flex-basis LENGTH-OF 54 ;
P: flex-direction KEYED 119 row0 column1 row-reverse0 column-reverse1 ;     P: flex-wrap KEYED 219 nowrap0 wrap2 wrap-reverse2 ;
P: flex-flow KEYED 319 row0 column1 wrap2 ;
P: justify-content KEYED 1A normal0 flex-start0 start0 left0 center1 flex-end2 end2 right2 space-between3 space-around4 space-evenly5 ;
P: align-items KEYED 1B normal0 stretch0 center1 flex-start2 start2 baseline2 flex-end3 end3 ;
P: border-spacing LENGTH-OF 10 ;          P: border-collapse KEYED F separate0 collapse1 ;
P: vertical-align KEYED 18 baseline0 sub1 super2 top3 text-top3 middle4 bottom5 text-bottom5 ;
P: box-sizing KEYED 117 content-box0 border-box1 ;
P: overflow KEYED 217 visible0 hidden2 clip2 auto2 scroll2 ;                P: overflow-y KEYED 217 visible0 hidden2 clip2 auto2 scroll2 ;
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
  table-cell8 table-caption9 table-column0 table-column-group0 flexB inline-flexC gridE flow-root1 contents2 inline-tableD inline-grid3 ;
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
: IS?      ( a u str u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: DECLARATION ( -- )
  IDENT PAST-BLANKS P@ 3A = 0= IF 2DROP S" ;{}" TO-ONE P@ 7B = IF PAST-BLOCK THEN EXIT THEN
  P+ P> @ S" ;{}" TO-ONE P> @ OVER - 2SWAP                                         ( value u name u )
  P@ 7B = IF 2DROP 2DROP PAST-BLOCK EXIT THEN
  DUP 2 > IF OVER W@ 2D2D = ELSE 0 THEN IF FOR-ALL @ ONLY-VARS @ AND IF DEFINE ELSE 2DROP 2DROP THEN EXIT THEN
  ONLY-VARS @ IF 2DROP 2DROP EXIT THEN
  PROPERTY DUP PROP ! 0= IF 2DROP EXIT THEN
  IMPORTANT? 80 AND IMPORTANT ! ['] SET-PROP READING-IT  0 IMPORTANT ! ;
: DECLARATIONS ( -- settings ) \ up to a } or the end
  LAID> @  BEGIN PAST-BLANKS P@ DUP IF 7D = 0= THEN WHILE P@ 3B = IF P+ ELSE DECLARATION THEN REPEAT  10 ROOM? FF B, ;

\ --- selectors, each part as bytes: 1 tag, 2 id, 3 class: a hash; 4 attribute: how, length, name, length, value;
\ 5 first-child and the like; 6 nth-child: a, b; 7 not: one more; 8 is: choices, each 1, its parts, 0; 0 the end. Then, for the part before it:
\ 0 no more, 1 somewhere above, 2 just above, 3 just before, 4 somewhere before. The last part comes first ---
CREATE SBUF 800 ALLOT   VARIABLE SB>     \ the parts as they are read
CREATE SPARTS 44 ALLOT   CREATE JOINTS 10 ALLOT   VARIABLE #SPARTS
VARIABLE K-ID   VARIABLE K-CLASS   VARIABLE K-TAG   VARIABLE WEIGHT#
: S8,      ( c -- ) SB> @ C! 1 SB> +! ;
: S32,     ( n -- ) SB> @ ! 4 SB> +! ;
: STEXT,   ( a u -- ) FF MIN DUP S8, FOR COUNT S8, NEXT DROP ;
: A-NAME   ( -- hash -1 | 0 ) IDENT DUP IF NAME-HASH -1 ELSE 2DROP 0 THEN ;
: ATTRIBUTE ( -- f ) \ [name^=value]
  P+ PAST-BLANKS  4 S8, SB> @ 0 S8,  IDENT DUP 0= IF 2DROP DROP 0 EXIT THEN STEXT,  40 WEIGHT# +!
  PAST-BLANKS P@ DUP 3D = 0= OVER 5D = 0= AND IF P+ THEN                           ( how c )
  DUP 5D = IF 2DROP P+ 0 S8, -1 EXIT THEN  SWAP C!
  P@ 3D = 0= IF 0 EXIT THEN P+ PAST-BLANKS
  P@ DUP 22 = SWAP 27 = OR IF P> @ 1+ PAST-STRING P> @ OVER - 1- 0 MAX ELSE IDENT THEN STEXT,
  S" ]" TO-ONE P@ DUP IF P+ THEN ;
: NTH      ( -- ) \ 2n+1, odd, 3
  P@ LOW 6F = IF 2 1 ELSE P@ LOW 65 = IF 2 0 ELSE
    P@ 2D = DUP IF P+ THEN  P@ 2B = IF P+ THEN  P@ 30 - A U< IF 0 DIGITS-IN ELSE 1 THEN  SWAP IF NEGATE THEN
    P@ LOW 6E = IF P+ PAST-BLANKS P@ 2D = P@ 2B = IF P+ THEN DUP IF P+ THEN PAST-BLANKS 0 DIGITS-IN SWAP IF NEGATE THEN
      ELSE 0 SWAP THEN THEN THEN  SWAP S32, S32, ;
VARIABLE 'SIMPLE
: ANY-OF   ( weigh? -- f ) \ :is( and :where(, what is in them: for each choice 1, all of it, 0
  WEIGHT# @ K-ID @ K-CLASS @ K-TAG @  8 S8,
  BEGIN 1 S8,
    BEGIN 'SIMPLE @ NESTED 0= IF 2DROP 2DROP DROP 0 EXIT THEN P@ S" .#[:" ONE-OF? 0= UNTIL  0 S8,
    PAST-BLANKS P@ 2C = WHILE P+ PAST-BLANKS REPEAT
  0 S8,  K-TAG ! K-CLASS ! K-ID !  SWAP IF DROP ELSE WEIGHT# ! THEN  P@ 29 = ;
: PSEUDO   ( -- f )
  P+ P@ 3A = IF 0 EXIT THEN  IDENT P@ 28 = IF P+ PAST-BLANKS
      2DUP S" not" IS? IF 2DROP
        K-ID @ K-CLASS @ K-TAG @
        BEGIN SB> @ 7 S8, 'SIMPLE @ NESTED IF DROP ELSE SB> ! THEN  PAST-BLANKS P@ 2C = WHILE P+ PAST-BLANKS REPEAT   \ not(:hover) is true
        K-TAG ! K-CLASS ! K-ID ! PAST-CLOSE -1 EXIT THEN
      S" nth-child6 is1 where0 -webkit-any1" MAPPED 0= IF 0 EXIT THEN
      DUP 6 = IF DROP 6 S8, NTH 40 WEIGHT# +! ELSE ANY-OF 0= IF 0 EXIT THEN THEN PAST-CLOSE -1 EXIT THEN
  S" link1 any-link1 root2 first-child3 last-child4 only-child5 empty6 checked7 disabled8 enabled9" MAPPED DUP IF SWAP 5 S8, S8, 40 WEIGHT# +! THEN ;
: SIMPLE   ( -- f ) \ false if we do not know it
  SB> @ SBUF - 500 > IF 0 EXIT THEN  P@
  DUP 2E = IF DROP P+ A-NAME DUP IF SWAP DUP K-CLASS ! 3 S8, S32, 40 WEIGHT# +! THEN EXIT THEN
  DUP 23 = IF DROP P+ A-NAME DUP IF SWAP DUP K-ID ! 2 S8, S32, 1000 WEIGHT# +! THEN EXIT THEN
  DUP 5B = IF DROP ATTRIBUTE EXIT THEN  DUP 3A = IF DROP PSEUDO EXIT THEN  2A = IF P+ -1 EXIT THEN
  IDENT DUP 0= IF 2DROP 0 EXIT THEN LOW-HASH DUP K-TAG ! 1 S8, S32, 1 WEIGHT# +! -1 ;
' SIMPLE 'SIMPLE !
: COMPOUND ( -- f )
  SB> @ #SPARTS @ 4 * SPARTS + !  1 #SPARTS +!  0 K-ID ! 0 K-CLASS ! 0 K-TAG !
  0 BEGIN P@ DUP NAME-CHAR? SWAP S" .#[:*" ONE-OF? OR WHILE SIMPLE 0= IF DROP 0 EXIT THEN 1+ REPEAT  0 S8, SB> @ #SPARTS @ 4 * SPARTS + ! ;
: A-SELECTOR ( -- f ) \ up to a , or the end
  SBUF SB> !  0 #SPARTS !  0 WEIGHT# !  0 JOINTS C!
  BEGIN PAST-BLANKS COMPOUND 0= IF 0 EXIT THEN
    P> @ PAST-BLANKS P> @ = 0=  P@ DUP 2C = SWAP 0= OR IF DROP -1 EXIT THEN        ( blank? )
    P@ DUP 3E = IF 2DROP P+ 2 ELSE DUP 2B = IF 2DROP P+ 3 ELSE 7E = IF DROP P+ 4 ELSE 1 AND DUP 0= IF EXIT THEN THEN THEN THEN
    #SPARTS @ F > IF DROP 0 EXIT THEN  #SPARTS @ JOINTS + C! AGAIN ;

\ --- rules, 14 bytes: next one, selector, settings, weight (2) and what is in it (2), key.
\ They hang in 100 lists, by the id, class or tag of the last part of the selector ---
VARIABLE BUCKETS                   \ 100 cells
VARIABLE RULE>                     \ the last of this list of selectors; until it has settings it points at the one before
VARIABLE HEAVIER                   \ 8000 for the sheets of the page
VARIABLE #RULES
: BUCKET   ( key -- a ) FF AND 4 * BUCKETS @ + ;
: ADD-RULE ( -- ) \ with the selector just read
  SB> @ SBUF - 40 + ROOM?
  LAID> @  #SPARTS @ FOR
    R@ 4 * SPARTS + DUP @ SWAP 4 - @ TUCK - FOR COUNT B, NEXT DROP  R@ 1- JOINTS + C@ B, NEXT   ( selector )
  K-ID @ ?DUP 0= IF K-CLASS @ ?DUP 0= IF K-TAG @ THEN THEN                         ( selector key )
  DUP >R BUCKET LAID> @ OVER @ L, SWAP !  L,  RULE> @ LAID> @ 8 - RULE> ! L,
  WEIGHT# @ 7FFF MIN HEAVIER @ OR L,  R> L,  1 #RULES +! ;
: FOR-ROOT? ( -- f ) \ :root, html, body or *
  #SPARTS @ 1 = IF SB> @ SBUF -  DUP 3 = IF DROP SBUF @ FFFFFF AND 205 = EXIT THEN  DUP 1 = IF DROP -1 EXIT THEN
    6 = K-TAG @ S" html" NAME-HASH = K-TAG @ S" body" NAME-HASH = OR AND ELSE 0 THEN ;
: SELECTORS ( -- ) \ all of a list
  BEGIN A-SELECTOR IF FOR-ROOT? IF -1 FOR-ALL ! THEN ONLY-VARS @ 0= IF ADD-RULE THEN ELSE S" ," TO-ONE THEN
    PAST-BLANKS P@ WHILE P+ REPEAT ;
: WHAT-IN  ( settings -- flags ) \ 1 the size of letters, 2 something important
  0 SWAP BEGIN COUNT DUP FF = 0= WHILE DUP 7F AND .SIZE = 1 AND SWAP 80 AND 6 RSHIFT OR ROT OR SWAP 4 + REPEAT 2DROP ;
: STYLE-RULE ( -- )
  P> @ S" {;}" TO-ONE P> @ OVER -  P@ P+ 7B = 0= IF 2DROP EXIT THEN
  0 RULE> !  0 FOR-ALL !  ['] SELECTORS READING-IT
  RULE> @ FOR-ALL @ ONLY-VARS @ AND OR 0= IF -1 P> +! PAST-BLOCK EXIT THEN
  DECLARATIONS P@ IF P+ THEN                                                       ( settings )
  ONLY-VARS @ IF DROP EXIT THEN
  DUP WHAT-IN 10 LSHIFT  RULE> @ BEGIN ?DUP WHILE DUP 8 + @ >R  2DUP C + +!  >R OVER R> 8 + !  R> REPEAT 2DROP ;

\ --- @media ---
VARIABLE 'MEDIA
: A-SIZE?  ( -- n ) \ width, or a length, in thousandths of a pixel
  VALUE DUP V-UNIT A = IF DROP WORD-A @ WORD-U @ S" width" IS? IF VW @ ELSE VH THEN 3E8 * EXIT THEN
  DUP V-UNIT 2 = IF V-NUM 4 >V THEN IN-PX DROP ;
: COMPARED ( a -- b f ) \ with what comes behind the < or >=
  P@ P+ >R  P@ 3D = DUP IF P+ THEN >R  A-SIZE?  2DUP = R> AND SWAP ROT OVER        ( equal? b a b )
  R@ 3C = IF < ELSE R@ 3E = IF > ELSE = THEN THEN ROT OR  R> DROP ;
: FEATURE  ( -- f ) \ behind the (
  PAST-BLANKS P@ 28 = P> @ S" not" SAME? OR IF 'MEDIA @ NESTED EXIT THEN
  P> @ IDENT PAST-BLANKS  P@ 3A = IF P+ ROT DROP
    2DUP S" min-width" IS? IF 2DROP A-SIZE? VW @ 3E8 * > 0= EXIT THEN  2DUP S" max-width" IS? IF 2DROP A-SIZE? VW @ 3E8 * < 0= EXIT THEN
    VALUE DROP WORD-A @ WORD-U @ 2SWAP S" prefers-color-scheme1 prefers-reduced-motion2 hover3 any-hover3 pointer4 orientation5" MAPPED 0= IF 2DROP 0 EXIT THEN
    ROT ROT S" light1 reduce2 none3 coarse4 portrait5" MAPPED IF = ELSE DROP 0 THEN EXIT THEN
  2DROP P> !  A-SIZE? -1 BEGIN PAST-BLANKS P@ S" <>=" ONE-OF? WHILE SWAP COMPARED ROT AND REPEAT NIP ;
: MEDIA-LIST ( -- f ) \ up to a { or the ) around it
  0 -1 0 BEGIN PAST-BLANKS P@ S" {);" ONE-OF? P@ 0= OR 0= WHILE                    ( any this not? )
    P@ 2C = IF P+ XOR OR -1 0 ELSE
    P@ 28 = IF P+ >R FEATURE AND R> PAST-CLOSE ELSE
    IDENT DUP 0= IF 2DROP P+ ELSE
    S" not1 or2 print3 speech3 tty3" MAPPED IF
      DUP 1 = IF 2DROP -1 ELSE 2 = IF XOR OR -1 0 ELSE NIP 0 SWAP THEN THEN THEN THEN THEN THEN REPEAT XOR OR ;
' MEDIA-LIST 'MEDIA !

: AT-RULE  ( -- ) \ we enter it or skip it
  P+ IDENT S" media1 supports2 layer3" MAPPED 0= IF 0 THEN
  DUP 1 = IF DROP #READERS @ LOOSE @ 0 #READERS ! 0 LOOSE ! MEDIA-LIST ROT ROT LOOSE ! #READERS ! ELSE
    P> @ S" {;" TO-ONE P> @ OVER -  ROT DUP 2 = IF DROP 2DUP S" grid" CONTAINS? >R S" not" CONTAINS? R> = ELSE NIP NIP 3 = THEN THEN
  S" {;" TO-ONE  P@ 3B = IF DROP P+ EXIT THEN  IF P@ IF P+ THEN ELSE PAST-BLOCK THEN ;
: RULES    ( -- )
  BEGIN PAST-BLANKS P@ ?DUP WHILE
    DUP 40 = IF DROP AT-RULE ELSE DUP 7D = IF DROP P+ ELSE DUP 3C = IF DROP 4 P> +! ELSE
      2D = IF P2@ 2D = ELSE 0 THEN IF 3 P> +! ELSE STYLE-RULE THEN THEN THEN THEN REPEAT ;
VARIABLE 'SHEET                    \ ( url u -- a u ) a style sheet that is at hand, or u = 0
: NO-SHEET 2DROP 0 0 ;   ' NO-SHEET 'SHEET !
CREATE BEEN 80 ALLOT   VARIABLE #BEEN  \ the texts imported already: each counts once, they may go round in a circle
: NEW-ONE? ( a u -- f ) DUP #BEEN @ 20 < AND 0= IF 2DROP 0 EXIT THEN
  DROP #BEEN @ FOR DUP R@ 1- 4 * BEEN + @ = IF R> 2DROP 0 EXIT THEN NEXT  #BEEN @ 4 * BEEN + ! 1 #BEEN +! -1 ;
VARIABLE 'RULES
: IMPORTED ( -- ) \ @import "x" screen;   @import url(x) layer(y) (min-width: 40em);
  PAST-BLANKS  P> @ S" url(" SAME? DUP IF 4 P> +! PAST-BLANKS THEN                  ( url? )
  P@ DUP 22 = SWAP 27 = OR IF P> @ 1+ PAST-STRING P> @ OVER - 1- 0 MAX ELSE P> @ S" );" TO-ONE P> @ OVER - NO-TAIL THEN  ROT IF PAST-CLOSE THEN
  BEGIN PAST-BLANKS P> @ S" layer" SAME? IF 5 ELSE P> @ S" supports" SAME? 8 AND THEN ?DUP WHILE P> +! P@ 28 = IF PAST-PARENS THEN REPEAT
  MEDIA-LIST 0= IF 2DROP EXIT THEN
  'SHEET @ EXECUTE 2DUP NEW-ONE? IF 'RULES @ READING-IT ELSE 2DROP THEN ;
: IMPORTS  ( -- ) \ they come first in a sheet
  BEGIN PAST-BLANKS P@ 40 = WHILE  P> @ P+ IDENT S" import1 charset2 layer2" MAPPED 0= IF P> ! EXIT THEN
    1 = IF IMPORTED THEN  S" {;" TO-ONE P@ 7B = IF P> ! EXIT THEN DROP P@ IF P+ THEN REPEAT ;
: RULES-IN IMPORTS RULES ;   ' RULES-IN 'RULES !
: SHEET    ( a u -- ) 'RULES @ READING-IT ;

\ --- what we give each element, unless the page says otherwise ---
: OWN-SHEET ( -- a u ) S" html,body,div,p,h1,h2,h3,h4,h5,h6,address,article,aside,blockquote,center,dialog,dir,dd,dl,dt,details,summary,fieldset,
figcaption,figure,footer,form,header,hgroup,hr,legend,listing,main,menu,nav,ol,optgroup,option,plaintext,pre,search,section,ul,xmp,frameset{display:block}
head,link,meta,script,style,title,template,base,area,datalist,param,rp,noframes,noembed,iframe,audio,track,source,dialog,[hidden],input[type=hidden]{display:none}
body{margin:8px}p,dl,dir,menu,ol,ul,blockquote,figure,listing,plaintext,pre,xmp{margin-top:1em;margin-bottom:1em}blockquote,figure{margin-left:40px;margin-right:40px}
h1{font-size:2em;margin:.67em 0}h2{font-size:1.5em;margin:.83em 0}h3{font-size:1.17em;margin:1em 0}h4{margin:1.33em 0}h5{font-size:.83em;margin:1.67em 0}
h6{font-size:.67em;margin:2.33em 0}h1,h2,h3,h4,h5,h6,b,strong,th{font-weight:bold}i,em,cite,dfn,var,address{font-style:italic}
ul ul,ul ol,ol ul,ol ol,dl ul,dl ol,ul dl,ol dl{margin-top:0;margin-bottom:0}ul,menu,dir,ol{padding-left:40px;list-style:disc}ol{list-style:decimal}
ul ul,ol ul{list-style:circle}ul ul ul,ul ol ul,ol ul ul,ol ol ul{list-style:square}li{display:list-item}dd{margin-left:40px}
a:link{color:#00e;text-decoration:underline}u,ins{text-decoration:underline}s,strike,del{text-decoration:line-through}mark{background:yellow;color:black}
code,kbd,samp,tt{font-family:monospace;font-size:.8125em}pre,xmp,listing,plaintext{font-family:monospace;font-size:.8125em;white-space:pre}
pre code,pre kbd,pre samp,pre tt,code code{font-size:1em}small,sub,sup{font-size:.8333em}big{font-size:1.2em}sub{vertical-align:sub}sup{vertical-align:super}
hr{border:1px solid gray;margin:.5em auto}center{text-align:-webkit-center}nobr{white-space:nowrap}details>*{display:none}details[open]>*,summary{display:block}
table{display:table;border-spacing:2px;text-indent:0}tr{display:table-row}thead,tbody,tfoot{display:table-row-group}col,colgroup{display:none}
thead,tbody,tfoot,table>tr{vertical-align:middle}tr,td,th{vertical-align:inherit}td,th{display:table-cell;padding:1px}caption{display:table-caption;text-align:center}th{text-align:-webkit-center}
button,input,select,textarea{display:inline-block;font:13.3333px sans-serif;text-align:left;border:2px solid #767676;padding:1px 2px;background:white;color:black;white-space:pre}
button,input[type=submit],input[type=button],input[type=reset]{padding:1px 6px;background:#efefef;text-align:center}
input[type=checkbox],input[type=radio]{margin:3px 3px 3px 4px;width:13px;height:13px;box-sizing:border-box;border-width:1px;padding:0}input[type=image]{border:0;padding:0}
input,textarea,button{overflow:hidden}textarea{white-space:pre-wrap;font-family:monospace}select option{display:none}select option:first-child{display:inline}
fieldset{margin:0 2px;border:2px solid #c0c0c0;padding:.35em .75em .625em}legend{padding:0 2px}img,svg,video,canvas,object,embed{display:inline-block}video>*{display:none}" ;

\ --- a node as rules see it, and all it lies in: records of 90 bytes ---
\ 0 node, 4 the first node after it, 8 tag, C id, 10 classes, 14 how many, 18 which child it is,
\ 1C how many children yet, 20 the last of them, 24 attributes for cells of this table, 28 the child before; 30 its style
VARIABLE RECORDS   VARIABLE DEPTH#  \ a record for each depth; 1 is <html>
VARIABLE CLASSES-END   VARIABLE PATIENCE
VARIABLE ITS-STYLE   VARIABLE ITS-STYLE#   VARIABLE #ATTRS
CREATE TAG-HASHES 400 ALLOT
: HASH-TAGS ( -- ) #TAGS @ FOR R@ 1- DUP TAG-NAME LOW-HASH SWAP 4 * TAG-HASHES + ! NEXT ;  HASH-TAGS
: TAG-HASH ( n -- h ) DUP TAG-OF DUP FF = IF DROP NAME-OF LOW-HASH ELSE NIP 4 * TAG-HASHES + @ THEN ;
: REC      ( depth -- rec ) 90 * RECORDS @ + ;
: CLASS,   ( hash rec -- )
  14 + DUP @ 4 * OVER 4 - @ +  DUP CLASSES-END @ U< IF ROT SWAP ! 1 SWAP +! ELSE DROP 2DROP THEN ;
VARIABLE REC-NOW
: CLASSES  ( a u -- )
  BEGIN BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT DUP WHILE
    2DUP BEGIN DUP IF OVER C@ WHITE? 0= ELSE 0 THEN WHILE STEP REPEAT  >R >R                   ( a u ; u' rest )
    DROP R@ OVER - NAME-HASH REC-NOW @ CLASS,  R> R> REPEAT 2DROP ;
: ATTR?    ( str u -- f ) AN @ AN# @ 2SWAP IS? ;
: READ-NODE ( n rec -- )
  DUP REC-NOW !  2DUP !  OVER NEXT-OF OVER 4 + !  OVER TAG-HASH OVER 8 + !  0 OVER C + !  0 SWAP 14 + !
  0 ITS-STYLE# !  0 #ATTRS !  DUP TAG? IF
    PLACE-OF NAME-AT + BEGIN ATTR+ WHILE  1 #ATTRS +!
      AN# @ 5 = IF S" class" ATTR? IF AV @ AV# @ CLASSES THEN  S" style" ATTR? IF AV @ ITS-STYLE ! AV# @ ITS-STYLE# ! THEN THEN
      S" id" ATTR? IF AV @ AV# @ NAME-HASH REC-NOW @ C + ! THEN REPEAT THEN DROP ;

\ --- does a selector fit? ---
: HAS-CLASS? ( h rec -- f ) DUP 10 + @ SWAP 14 + @ FOR 2DUP @ = IF R> DROP 2DROP -1 EXIT THEN 4 + NEXT 2DROP 0 ;
: LAST?    ( rec depth -- f ) \ no element after it
  1- REC 4 + @ SWAP 4 + @ BEGIN 2DUP > WHILE DUP TAG-OF 3 > IF 2DROP 0 EXIT THEN NEXT-OF REPEAT 2DROP -1 ;
: NTH?     ( i a b -- f )
  ROT SWAP - DUP 0= IF 2DROP -1 EXIT THEN  OVER 0= IF 2DROP 0 EXIT THEN  2DUP XOR 0< IF 2DROP 0 EXIT THEN  ABS SWAP ABS MOD 0= ;
: HAS-ATTR? ( n name u -- f ) ATTR-OF DUP IF NIP NIP THEN ;
: PSEUDO?  ( rec depth code -- f )
  DUP 1 = IF 2DROP @ DUP TAG-OF IN{ a area } IF S" href" HAS-ATTR? ELSE DROP 0 THEN EXIT THEN
  DUP 2 = IF DROP NIP 1 = EXIT THEN  DUP 3 = IF 2DROP 18 + @ 1 = EXIT THEN  DUP 4 = IF DROP LAST? EXIT THEN
  DUP 5 = IF DROP OVER 18 + @ 1 = >R LAST? R> AND EXIT THEN  NIP SWAP @ SWAP
  DUP 6 = IF DROP DUP NEXT-OF 1- = EXIT THEN  DUP 7 = IF DROP S" checked" HAS-ATTR? EXIT THEN
  >R S" disabled" HAS-ATTR? R> 9 = XOR ;
: STARTS-SO? ( a u str u -- f ) ROT OVER < IF 2DROP DROP 0 ELSE SAME? THEN ;
: ENDS-SO? ( a u str u -- f ) ROT 2DUP > IF 2DROP 2DROP 0 ELSE OVER - >R ROT R> + ROT ROT SAME? THEN ;
: OR-MORE? ( a u str u -- f ) \ the same, or that and a - behind it
  ROT 2DUP = IF DROP SAME? EXIT THEN
  < IF ROT 2DUP + C@ 2D = IF ROT ROT SAME? ELSE 2DROP DROP 0 THEN ELSE 2DROP DROP 0 THEN ;
: ATTR-FITS? ( sel n -- f )
  OVER 1+ COUNT ATTR-OF 0= IF DROP 0 EXIT THEN
  ROT DUP 1+ COUNT + COUNT ROT C@                                                  ( value u wanted u how )
  ?DUP 0= IF 2DROP 2DROP -1 EXIT THEN  DUP 3D = IF DROP IS? EXIT THEN
  OVER 0= IF DROP 2DROP 2DROP 0 EXIT THEN
  DUP 7E = IF DROP WORD-IN? EXIT THEN  DUP 2A = IF DROP CONTAINS? EXIT THEN  DUP 5E = IF DROP STARTS-SO? EXIT THEN
  24 = IF ENDS-SO? ELSE OR-MORE? THEN ;
VARIABLE M-REC   VARIABLE M-DEPTH
: ONE-FITS? ( sel op -- sel' f )
  DUP 1 = IF DROP DUP @ M-REC @ 8 + @ = SWAP 4 + SWAP EXIT THEN  DUP 2 = IF DROP DUP @ M-REC @ C + @ = SWAP 4 + SWAP EXIT THEN
  DUP 3 = IF DROP DUP @ M-REC @ HAS-CLASS? SWAP 4 + SWAP EXIT THEN
  DUP 4 = IF DROP DUP M-REC @ @ ATTR-FITS? SWAP 1+ COUNT + COUNT + SWAP EXIT THEN
  DUP 5 = IF DROP COUNT M-REC @ M-DEPTH @ ROT PSEUDO? EXIT THEN
  DUP 6 = IF DROP >R M-REC @ 18 + @ R@ @ R@ 4 + @ NTH? R> 8 + SWAP EXIT THEN
  DUP 8 = IF DROP 0 SWAP BEGIN COUNT WHILE                                         ( any? sel )
      -1 SWAP BEGIN COUNT DUP WHILE RECURSE ROT AND SWAP REPEAT DROP  ROT ROT OR SWAP REPEAT SWAP EXIT THEN
  DROP COUNT RECURSE 0= ;
: PART-FITS? ( sel -- sel' f ) BEGIN COUNT DUP WHILE ONE-FITS? 0= IF 0 EXIT THEN REPEAT DROP -1 ;
CREATE BESIDES 8 110 * ALLOT       \ records for nodes beside it, and their classes
VARIABLE #BESIDE
: LAYER    ( n -- a ) #BESIDE @ 110 * BESIDES + + ;
: BESIDE   ( n i -- rec )
  0 LAYER SWAP OVER 18 + !  DUP 90 + OVER 10 + !  0 OVER 28 + !
  CLASSES-END @ >R  DUP 110 + CLASSES-END !  DUP >R READ-NODE  R> R> CLASSES-END ! ;
: PREV     ( rec depth -- n | 0 ) \ the element before it
  OVER 28 + @ ?DUP IF NIP NIP EXIT THEN
  1- REC @ 1+ SWAP @ >R 0 SWAP BEGIN DUP R@ < WHILE DUP TAG-OF 3 > IF NIP DUP THEN NEXT-OF REPEAT  R> 2DROP ;
: FITS     ( sel rec depth -- f )
  -1 PATIENCE +!  PATIENCE @ 0< IF 2DROP DROP 0 EXIT THEN
  2DUP M-DEPTH ! M-REC !  >R >R PART-FITS? 0= IF DROP R> R> 2DROP 0 EXIT THEN
  R> R> ROT COUNT                                                                  ( rec depth sel joint )
  DUP 0= IF 2DROP 2DROP -1 EXIT THEN
  DUP 3 < IF >R ROT DROP SWAP                                                      ( sel depth ; joint )
    BEGIN 1- DUP WHILE 2DUP DUP REC SWAP RECURSE IF R> DROP 2DROP -1 EXIT THEN R@ 2 = UNTIL THEN R> DROP 2DROP 0 EXIT THEN
  #BESIDE @ 7 > IF 2DROP 2DROP 0 EXIT THEN
  3 = IF >R 2DUP PREV ?DUP 0= IF R> 2DROP DROP 0 EXIT THEN
    ROT 18 + @ 1- BESIDE R> ROT ROT SWAP  1 #BESIDE +! RECURSE -1 #BESIDE +! EXIT THEN
  30 LAYER !  34 LAYER !  @ 38 LAYER !  34 LAYER @ 1- REC @ 1+ 3C LAYER !  0 40 LAYER !      \ all before it, one by one
  BEGIN 3C LAYER @ DUP 38 LAYER @ < WHILE
    DUP TAG-OF 3 > IF 1 40 LAYER +!  DUP 40 LAYER @ BESIDE 30 LAYER @ SWAP 34 LAYER @
      1 #BESIDE +! RECURSE -1 #BESIDE +! IF DROP -1 EXIT THEN THEN  NEXT-OF 3C LAYER ! REPEAT DROP 0 ;

\ --- what counts for a node: up to 100 settings, the weakest first: weight, place, settings, what is in them ---
CREATE CAME-FROMS 1000 ALLOT   VARIABLE #SOURCES   VARIABLE ALL-WHAT
: BEFORE?  ( place weight source -- f ) DUP @ ROT 2DUP = IF 2DROP 4 + @ U< ELSE > NIP NIP THEN ;
: CAME-FROM   ( what settings place weight -- )
  #SOURCES @ FF > IF 2DROP 2DROP EXIT THEN
  1 #SOURCES +!  #SOURCES @ 10 * CAME-FROMS +
  BEGIN 10 - DUP CAME-FROMS > IF >R 2DUP R@ 10 - BEFORE? R> SWAP ELSE 0 THEN WHILE DUP 10 - OVER 10 CELLS> REPEAT
  >R R@ !  R@ 4 + !  R@ 8 + !  DUP R> C + !  ALL-WHAT @ OR ALL-WHAT ! ;
: FROM-RULES ( key -- ) \ all of this key that fit
  DUP BUCKET BEGIN @ ?DUP WHILE
    2DUP 10 + @ = IF DUP 4 + @ DEPTH# @ DUP REC SWAP FITS IF
      DUP >R  R@ E + W@  R@ 8 + @  R@  R> C + W@ CAME-FROM THEN THEN REPEAT DROP ;

\ --- settings to a style ---
CREATE KINDS-OF /STYLE ALLOT          \ 0 a byte, 1 color, 2 size of letters, 3 height of a line, 4 width of a border, 5 pixels, 6 a length
CREATE INITIAL /STYLE ALLOT
: OF-KIND  ( kind from to -- ) BEGIN 2DUP < WHILE >R 2DUP KINDS-OF + C! 1+ R> REPEAT 2DROP DROP ;
KINDS-OF /STYLE ERASE  1 .INK .SIZE OF-KIND  2 .SIZE .LEAD OF-KIND  3 .LEAD .FACE OF-KIND  5 .GRID .SHOW OF-KIND  1 .BACK .MARGIN OF-KIND
6 .MARGIN .BORDER OF-KIND  4 .BORDER .TINT OF-KIND  1 .TINT .WIDE OF-KIND  6 .WIDE .GROW OF-KIND  6 .BASIS .GAP OF-KIND
5 .GAP .LEFT OF-KIND  6 .LEFT /STYLE OF-KIND
VARIABLE STY                       \ the style being made
VARIABLE ABOVE                     \ that of the element around it
VARIABLE ROOT-SIZE                 \ letters of <html>, in 1/16 of a pixel
FFFF CONSTANT AUTO
: S@       ( prop -- c ) STY @ + C@ ;
: SW@      ( prop -- n ) STY @ + W@ ;
: SW!      ( n prop -- ) STY @ + W! ;
: CSS>     ( thousandths -- pixels ) ZOOM @ 3E8 SCALE ;
: AS-PX       ( v -- n ) \ pixels of the glass
  DUP V-NUM SWAP V-UNIT
  DUP 2 = IF DROP .SIZE SW@ 3E80 SCALE ELSE  DUP 4 = IF DROP ROOT-SIZE @ 3E80 SCALE ELSE
  DUP 5 = IF DROP VW @ ZOOM @ * 186A0 SCALE ELSE  6 = IF VH ZOOM @ * 186A0 SCALE ELSE CSS> THEN THEN THEN THEN 7FFF MIN -3FFF MAX ;
: LENGTH>  ( v -- n ) \ as it is in a style
  DUP V-UNIT DUP C = IF 2DROP AUTO EXIT THEN  DUP D = IF 2DROP FFFE EXIT THEN
  3 = IF V-NUM 10 3E8 SCALE 1FFD MIN -1FFF MAX E000 + ELSE AS-PX 4000 + THEN ;
: COPY-PROP ( style prop -- )
  DUP KINDS-OF + C@ DUP 0= SWAP 4 = OR IF TUCK + C@ SWAP STY @ + C! ELSE
  DUP KINDS-OF + C@ 1 = IF TUCK + @ SWAP STY @ + ! ELSE TUCK + W@ SWAP SW! THEN THEN ;
: SIZE>    ( v -- ) \ of letters
  DUP V-UNIT DUP 2 = OVER 3 = OR IF
      SWAP V-NUM SWAP 3 = IF 64 / THEN ABOVE @ .SIZE + W@ 3E8 SCALE
    ELSE 4 = IF V-NUM ROOT-SIZE @ 3E8 SCALE ELSE DUP V-UNIT 1 = IF V-NUM ZOOM @ * 10 3E8 SCALE ELSE AS-PX 4 LSHIFT THEN THEN THEN
  10 MAX FFF MIN .SIZE SW! ;
: LEAD>    ( v -- )
  DUP V-UNIT 7 = IF V-NUM 100 3E8 SCALE 0 MAX 7FFF MIN 8000 OR ELSE
  DUP V-UNIT C = IF DROP 0 ELSE
  DUP V-UNIT 3 = IF V-NUM .SIZE SW@ 186A0 10 * SCALE ELSE AS-PX THEN 1 MAX THEN THEN .LEAD SW! ;
: COLOR>   ( v prop -- )
  OVER V-UNIT 8 = IF SWAP FFFFFF AND ELSE                                          ( prop color )
    SWAP V-NUM DUP 0= IF DROP DUP .INK = IF ABOVE @ @ ELSE FF000000 THEN ELSE
    2 = IF FE000000 ELSE DUP .INK = IF ABOVE @ @ ELSE DUP .BACK = IF .INK STY @ + @ ELSE FF000000 THEN THEN THEN THEN THEN
  SWAP STY @ + ! ;
: BITS>    ( v prop -- ) STY @ + >R  DUP FF AND SWAP 8 RSHIFT FF AND  R@ C@ SWAP FF XOR AND OR R> C! ;
: SET-ONE  ( v prop -- )
  OVER V-UNIT B = IF SWAP V-NUM ?DUP 0= IF ABOVE @ ELSE 1 = IF INITIAL ELSE DUP .SHOW < IF ABOVE @ ELSE INITIAL THEN THEN THEN SWAP COPY-PROP EXIT THEN
  OVER V-UNIT F = IF BITS> EXIT THEN
  DUP KINDS-OF + C@  DUP 1 = IF DROP COLOR> EXIT THEN  DUP 2 = IF 2DROP SIZE> EXIT THEN  DUP 3 = IF 2DROP LEAD> EXIT THEN
  DUP 4 = IF DROP STY @ + >R  DUP AS-PX SWAP V-NUM 0 > 1 AND MAX 0 MAX 7F MIN  R@ C@ 80 AND OR R> C! EXIT THEN
  5 = IF SWAP DUP V-UNIT 3 = IF DROP 4000 ELSE AS-PX 4000 + THEN ELSE SWAP LENGTH> THEN SWAP SW! ;
VARIABLE SIZES?   VARIABLE LOUDER?    \ what APPLY takes: only the size of letters, or all but that; only what is !important, or not
: APPLY    ( settings -- )
  BEGIN COUNT DUP FF = 0= WHILE
    DUP 80 AND LOUDER? @ = IF 7F AND DUP .SIZE = SIZES? @ = IF OVER @ SWAP SET-ONE ELSE DROP THEN ELSE DROP THEN 4 + REPEAT 2DROP ;
: APPLY-ALL ( sizes? loud -- ) LOUDER? ! SIZES? !  CAME-FROMS #SOURCES @ FOR DUP 8 + @ APPLY 10 + NEXT DROP ;
: CASCADE  ( -- )
  ALL-WHAT @ 1 AND IF -1 0 APPLY-ALL  ALL-WHAT @ 2 AND IF -1 80 APPLY-ALL THEN THEN
  0 0 APPLY-ALL  ALL-WHAT @ 2 AND IF 0 80 APPLY-ALL THEN ;

\ --- attributes of old pages ---
: HTML-SIZE, ( prop -- ) P@ 30 3A WITHIN IF A-NUMBER P@ 25 = IF 3 ELSE 1 THEN >V SWAP SET, ELSE DROP THEN ;
: HTML-COLOR, ( prop -- ) \ the # may be missing
  P@ 23 = IF P+ THEN  P> @ HEX-COLOR DUP V-UNIT 8 = P@ 0= AND IF NIP ELSE DROP P> ! VALUE THEN DUP COLOR? IF SWAP SET, ELSE 2DROP THEN ;
: FONT-SIZE, ( -- ) \ 1 to 7, or +1
  P@ DUP 2B = SWAP 2D = OR A-NUMBER 3E8 / SWAP IF 3 + THEN 1 MAX 7 MIN FONT-SIZES + C@ 3E8 * 1 >V .SIZE SET, ;
: FRAME,   ( width -- ) \ a border of a table or a picture
  4 FOR DUP R@ 1- .BORDER + SET,  80 80 R@ 1- .BORDER + BITS,  80808080 R@ 1- 4 * .TINT + SET, NEXT DROP ;
: ALIGN,   ( tag -- )
  P> @ P-END @ OVER - S" left1 right2 center3 middle3 top4 absmiddle5 bottom6" MAPPED 0= IF 0 THEN
  OVER T hr = IF NIP DUP 1 = IF 1 0 >V .MARGIN 6 + SET, THEN 2 = IF 10000000 .MARGIN 2 + SET, THEN EXIT THEN
  OVER IN{ table img iframe object embed } IF
    DUP 1 3 WITHIN IF NIP FF .FLOAT BITS, EXIT THEN
    3 = IF T table = IF C0000000 DUP .MARGIN 2 + SET, .MARGIN 6 + SET, ELSE 4 FF .RISE BITS, THEN ELSE DROP THEN EXIT THEN
  NIP DUP 4 < IF DUP 3 = 0= IF 1- 0 MAX THEN FF .ALIGN BITS, ELSE DROP THEN ;
VARIABLE ITS-TAG
: AN-ATTR  ( which -- ) \ P> is at its value
  ITS-TAG @ SWAP
  DUP 0= OVER F = OR IF SWAP T body = IF P> @ OVER F = 2 AND .MARGIN + HTML-SIZE, P> ! F = 2 AND .MARGIN 4 + + HTML-SIZE, ELSE DROP THEN EXIT THEN
  DUP 1 = IF DROP IN{ input pre } 0= IF .WIDE HTML-SIZE, THEN EXIT THEN  DUP 2 = IF 2DROP .HIGH HTML-SIZE, EXIT THEN
  DUP 3 = IF 2DROP .BACK HTML-COLOR, EXIT THEN  DUP 4 = IF DROP ALIGN, EXIT THEN
  DUP 5 = IF 2DROP P> @ P-END @ OVER - S" top3 middle4 center4 bottom5 baseline0" MAPPED IF FF .RISE BITS, THEN EXIT THEN
  DUP 6 = IF DROP T font = IF .INK HTML-COLOR, THEN EXIT THEN
  DUP 7 = IF DROP DUP T font = IF DROP FONT-SIZE, ELSE T hr = IF .HIGH HTML-SIZE, THEN THEN EXIT THEN
  DUP 8 = IF DROP IN{ table img } IF P@ IF A-NUMBER P@ 0= AND ELSE 3E8 THEN DUP IF ITS-TAG @ T table = IF 100 DEPTH# @ REC 24 + +! THEN THEN 1 >V FRAME, THEN EXIT THEN
  DUP 9 = IF DROP T table = IF A-NUMBER 3E8 / FE MIN 1+ DEPTH# @ REC 24 + +! THEN EXIT THEN
  DUP A = IF DROP T table = IF .GRID HTML-SIZE, THEN EXIT THEN
  DUP B = IF 2DROP 2 FF .SPACES BITS, EXIT THEN
  DUP C = IF DROP IN{ ol ul li } IF
      P> @ P-END @ OVER - S" disc0 circle1 square2 13" MAPPED IF ELSE P@ 61 = IF 4 ELSE P@ 41 = IF 5 ELSE P@ 69 = IF 6 ELSE 7 THEN THEN THEN THEN
      FF .MARK BITS, THEN EXIT THEN
  DUP D = IF DROP T body = IF .INK HTML-COLOR, THEN EXIT THEN
  DROP T br = IF P> @ P-END @ OVER - S" left1 right2 all3 both3" MAPPED IF FF .CLEAR BITS, THEN THEN ;
: ATTR,    ( -- )
  AN @ AN# @ S" width1 height2 bgcolor3 align4 valign5 color6 size7 border8 cellpadding9 cellspacingA nowrapB typeC textD clearE leftmarginF topmargin0" MAPPED
  IF AV @ AV# @ ['] AN-ATTR READING-IT THEN ;
: OF-TABLE, ( -- ) \ what the table says for its cells
  DEPTH# @ BEGIN 1- DUP WHILE DUP REC @ TAG-OF T table = UNTIL
    REC 24 + @  DUP FF AND ?DUP IF 1- 3E8 * 1 >V 4 FOR DUP R@ 1- 2* .PADDING + SET, NEXT DROP THEN
    FF > IF 100003E8 FRAME, THEN ELSE DROP THEN ;
: ATTRS,   ( n -- )
  DUP TAG-OF ITS-TAG !  ITS-TAG @ IN{ td th } IF OF-TABLE, THEN
  #ATTRS @ ITS-TAG @ DUP FF = SWAP IN{ table td th tr tbody thead tfoot img hr font body p div h1 h2 h3 h4 h5 h6 ol ul li br iframe svg object embed
    input pre caption col } OR AND IF PLACE-OF NAME-AT + BEGIN ATTR+ WHILE ATTR, REPEAT THEN DROP ;

\ --- all styles ---
VARIABLE #STYLES   VARIABLE STYLES-TOP   VARIABLE ALIKES   \ they grow downward; 800 cells to find one again
: STYLE#   ( i -- a ) 1+ /STYLE * STYLES-TOP @ SWAP - ;
: STYLE-OF ( n -- a ) NODE 2 + W@ STYLE# ;
: SUM-OF   ( a -- n ) 0 SWAP /STYLE 2 RSHIFT FOR DUP @ ROT SWAP +HASH SWAP 4 + NEXT DROP ;
: CELLS=   ( a a bytes -- f ) 2 RSHIFT FOR OVER @ OVER @ = 0= IF R> DROP 2DROP 0 EXIT THEN 4 + SWAP 4 + NEXT 2DROP -1 ;
: NUMBER-OF ( style -- i ) \ a new one, or one that is the same
  DUP SUM-OF BEGIN 7FF AND DUP 4 * ALIKES @ + @ DUP WHILE                          ( a slot i+1 )
    1- ROT 2DUP SWAP STYLE# /STYLE CELLS= IF DROP NIP EXIT THEN SWAP DROP SWAP 1+ REPEAT DROP
  #STYLES @ 700 < IF #STYLES @ 1+ SWAP 4 * ALIKES @ + ! ELSE DROP THEN
  /STYLE BORROW /STYLE CELLS>  #STYLES @ DUP 1+ FFFF MIN #STYLES ! ;
: FIRST-STYLE ( -- ) \ how it all starts
  INITIAL /STYLE ERASE  ZOOM @ 100 * INITIAL .SIZE + W!  FF000000 INITIAL .BACK + !  @INLINE INITIAL .SHOW + C!  8 INITIAL .SHRINK + C!
  .MARGIN BEGIN DUP .BORDER < WHILE 4000 OVER INITIAL + W! 2 + REPEAT DROP  4 FOR ZOOM @ 3 * 7F MIN INITIAL .BORDER + R@ 1- + C! NEXT
  4 FOR FF000000 INITIAL .TINT + R@ 1- 4 * + ! NEXT  .WIDE BEGIN DUP .GROW < WHILE AUTO OVER INITIAL + W! 2 + REPEAT DROP
  AUTO INITIAL .BASIS + W!  4000 INITIAL .GAP + W!  AUTO INITIAL .LEFT + W!  4000 INITIAL .GRID + W!  4000 INITIAL .INDENT + W! ;
: AS-BLOCK ( -- ) .SHOW S@ DUP C = IF DROP B ELSE DUP D = IF DROP 5 ELSE DUP 2 4 WITHIN OVER 6 9 WITHIN OR IF DROP 1 THEN THEN THEN STY @ .SHOW + C! ;
: FINISH   ( -- )
  .FLOAT S@ .PLACE S@ 1 > OR ABOVE @ .SHOW + C@ B D WITHIN OR DEPTH# @ 1 = OR IF AS-BLOCK THEN
  .SHOW S@ DUP E = IF @BLOCK STY @ .SHOW + C! THEN  @BLOCK = IF 4000 STY @ .GAP + W! THEN     \ a block with a gap is a grid: one column
  .PLACE S@ 1 > IF \ what is only for screen readers, or put away to be shown by a program
    .WIDE SW@ 4000 ZOOM @ + 1+ < .HIGH SW@ 4000 ZOOM @ + 1+ < AND  .LEFT SW@ 3C18 < OR  .HOW S@ 4 AND OR  .HIDDEN S@ OR IF 0 STY @ .SHOW + C! THEN THEN ;
: ELEMENT  ( n -- ) \ its record and its style
  DEPTH# @ REC >R  1 R@ 1C + +!  1 DEPTH# +!
  DEPTH# @ REC  R@ 1C + @ OVER 18 + !  R@ 20 + @ OVER 28 + !  R@ 10 + @ R@ 14 + @ 4 * + OVER 10 + !  0 OVER 1C + ! 0 OVER 20 + ! 0 OVER 24 + !
  OVER R@ 20 + !  R> 30 + ABOVE !  DUP 30 + STY !
  INITIAL STY @ /STYLE CELLS>  ABOVE @ STY @ .SHOW CELLS>
  OVER >R READ-NODE  R@ TAG-OF T table = QUIRKS @ AND IF INITIAL .SIZE + STY @ .SIZE + 8 CELLS> THEN
  0 #SOURCES !  0 ALL-WHAT !  2000 PATIENCE !
  LAID> @ DUP R> ATTRS, 10 ROOM? FF B,  DUP WHAT-IN SWAP 0 7FFF CAME-FROM
  ITS-STYLE# @ IF ITS-STYLE @ ITS-STYLE# @ ['] DECLARATIONS READING-IT DUP WHAT-IN SWAP 0 10000 CAME-FROM THEN
  DEPTH# @ REC >R  0 FROM-RULES  R@ 8 + @ FROM-RULES  R@ C + @ ?DUP IF FROM-RULES THEN
  R@ 10 + @ R> 14 + @ FOR DUP @ FROM-RULES 4 + NEXT DROP  LAID> !
  CASCADE FINISH ;

VARIABLE 'CLASSES   0 'CLASSES !     \ ( -- ) sheets that a page gets from a script, see classes.fth
VARIABLE BY-CLASSES                \ the page names that script

CREATE SHEET-LIST 200 ALLOT   VARIABLE #SHEETS
: SHEET,   ( a u -- ) #SHEETS @ 40 < OVER AND IF #SHEETS @ 8 * SHEET-LIST + SWAP OVER 4 + ! !  1 #SHEETS +! ELSE 2DROP THEN ;
: FOR-US?  ( n -- f ) S" media" ATTR-OF IF DUP IF 0 #READERS ! ['] MEDIA-LIST READING-IT EXIT THEN 2DROP THEN -1 ;
: FIND-SHEETS ( -- )
  0 #SHEETS !  0 BY-CLASSES !  1 BEGIN DUP #NODES @ < WHILE
    DUP TAG-OF T style = IF DUP FOR-US? IF DUP CHILD OVER NEXT-OF 2DUP < IF 1- TEXT-OF + SWAP PLACE-OF TUCK - SHEET, ELSE 2DROP THEN THEN NEXT-OF ELSE
    DUP TAG-OF T script = IF DUP S" src" ATTR-OF IF S" tailwind" CONTAINS? IF -1 BY-CLASSES ! THEN THEN THEN
    DUP TAG-OF T link = IF DUP S" rel" ATTR-OF IF S" stylesheet" IS? ELSE 0 THEN IF DUP FOR-US? IF
      DUP S" href" ATTR-OF IF 'SHEET @ EXECUTE SHEET, THEN THEN THEN THEN 1+ THEN REPEAT DROP ;
: ALL-SHEETS ( -- ) 0 #BEEN !  #SHEETS @ FOR #SHEETS @ R@ - 8 * SHEET-LIST + DUP @ SWAP 4 + @ SHEET NEXT ;
: BLANK-NODE? ( n -- f ) TEXT-OF FOR COUNT WHITE? 0= IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: OF-TEXT  ( n -- i ) \ the style of the element around it; straight in a flex box a text is a block of its own
  DEPTH# @ REC DUP 30 + ABOVE !  ABOVE @ .SHOW + C@ B D WITHIN IF OVER TAG-OF T #text = ELSE 0 THEN IF OVER BLANK-NODE? 0= ELSE 0 THEN
  IF DROP  DEPTH# @ 1+ REC 30 + STY !  INITIAL STY @ /STYLE CELLS>  ABOVE @ STY @ .SHOW CELLS>  @BLOCK STY @ .SHOW + C!  DROP STY @ NUMBER-OF
  ELSE @ NODE 2 + W@ NIP THEN ;
: TREE-STYLES ( -- )
  0 DEPTH# !  RECORDS @ 90 ERASE  #NODES @ 0 REC 4 + !  RECORDS @ 90 DEEPEST 4 + * + 0 REC 10 + !
  INITIAL 0 REC 30 + /STYLE CELLS>  INITIAL NUMBER-OF DROP  INITIAL .SIZE + W@ ROOT-SIZE !
  1 BEGIN DUP #NODES @ < WHILE
    BEGIN DUP DEPTH# @ REC 4 + @ < 0= WHILE -1 DEPTH# +! REPEAT
    DUP TAG-OF 4 < IF DEPTH# @ IF DUP OF-TEXT OVER NODE 2 + W! THEN 1+ ELSE
      DUP ELEMENT  STY @ NUMBER-OF OVER NODE 2 + W!  DEPTH# @ 1 = IF .SIZE SW@ ROOT-SIZE ! THEN
      DUP UNSEEN? .SHOW S@ 0= OR DEPTH# @ DEEPEST > OR IF NEXT-OF -1 DEPTH# +! ELSE 1+ THEN THEN REPEAT DROP ;
: STYLES   ( -- )
  TREE-END LAID> !  WEB-END -4 AND ROOF !  FIND-SHEETS
  0 VARS !  0 #STYLES !  0 #BESIDE !  0 IMPORTANT !
  400 BORROW DUP BUCKETS ! 400 ERASE  2000 BORROW DUP ALIKES ! 2000 ERASE
  0 NEST !  FIRST-STYLE  4000 BORROW 4000 + CLASSES-END !  90 DEEPEST 4 + * BORROW RECORDS !  ROOF @ STYLES-TOP !
  -1 ONLY-VARS ! ALL-SHEETS  0 ONLY-VARS !  0 HEAVIER ! OWN-SHEET SHEET  8000 HEAVIER !  BY-CLASSES @ 'CLASSES @ AND IF 'CLASSES @ EXECUTE THEN  ALL-SHEETS
  TREE-STYLES
  #STYLES @ /STYLE * STYLES-TOP @ OVER - TREE-END ROT 2DUP + DUP STYLES-TOP ! LAID> ! CELLS>  WEB-END -4 AND ROOF ! ;
NATIVE-OFF
DECIMAL
