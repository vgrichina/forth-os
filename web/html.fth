\ html.fth: HTML to a tree, after the rules of the standard for broken pages too, see ../BROWSER.md.
\   S" <p id=x>Hi <b>you" PARSE .TREE      the text must stay where it is while the tree is in use
\   S" p b" SELECT EACH .TEXT              also #x, p.note, .a.b; FIRST gives the first node or 0
\   n CHILD  n NEXT-OF  n NAME-OF  n S" href" ATTR-OF  n .TEXT
\ A node is a number; 0 is the page. Its record, 12 bytes: tag, flags, style (2), position in the text,
\ skip: the first node after all inside it. The next record is the first child, if skip is beyond it.
HEX
NATIVE-ON
S" RAM-MOVE" FIND CONSTANT BROWSER-RAM
: BROWSER-RAM-WORDS
  BROWSER-RAM 0= IF S" : RAM-MOVE MOVE ; : RAM-ERASE ERASE ;" EVALUATE THEN ;
BROWSER-RAM-WORDS
800000 CONSTANT WEB-AT             \ room for pages: texts, trees, lines
17F0000 CONSTANT WEB-END             \ behind it: buffers of text.fth, from 17F8000 to 1FF0000 what makes pictures, and pictures.fth

\ --- two pages. The variables of a page lie in one block: so the page on the glass and the one that is being made behind it can
\ change places, in each turn that others have meanwhile. See get.fth, "beside the old page" ---
VARIABLE OPENING?   0 OPENING? !   \ -1: a page is being opened, 1: the one at hand is laid out anew; the viewer has its turns
VARIABLE TWIN   0 TWIN !           \ the other block has 0 nothing, 1 a page that is over, 2 a whole one
VARIABLE UNMADE   0 UNMADE !       \ it was stopped, and no page is whole: SHOW-PAGE makes the tree once more
VARIABLE TWIN-AT   VARIABLE TWIN-TO           \ with 2: here the new one is made, behind the old; and there it goes when it is done
800 CONSTANT TWIN#   CREATE TWIN-A TWIN# ALLOT   TWIN-A TWIN# RAM-ERASE   CREATE TWIN-B TWIN# ALLOT
VARIABLE TWIN>   TWIN-A TWIN> !
VARIABLE OF-PAGE   -1 OF-PAGE !    \ do variables go there?
: PAGE-ROOM ( n "name" -- ) TWIN> @ CONSTANT  TWIN> +!  TWIN> @ TWIN-A TWIN# + > IF S" TWIN# IS TOO SMALL" ERROR THEN ;
: VARIABLE ( "name" -- ) OF-PAGE @ IF 4 PAGE-ROOM ELSE VARIABLE THEN ;
: TRADE    ( -- )
  TWIN-B TWIN-A TWIN> @ OVER - 2 RSHIFT FOR OVER @ OVER @ >R OVER ! 4 + SWAP R> OVER ! 4 + SWAP NEXT 2DROP ;
0 OF-PAGE !   VARIABLE BREATHS   VARIABLE #TREES   0 #TREES !   VARIABLE UNPAUSED   0 UNPAUSED !   -1 OF-PAGE !
9 CONSTANT CANNOT-GO               \ thrown when a page is not to be had, or not wanted any more
: BREATH   ( -- ) \ said in all that takes long: PAUSE each 8th time. Nobody needs what the letters, addresses or decoders had before
  1 BREATHS +!  BREATHS @ 7 AND UNPAUSED @ OR IF EXIT THEN  PAUSE  OPENING? @ IF HASTE @ IF CANNOT-GO THROW THEN THEN ;

VARIABLE WEB>   WEB-AT WEB> !      \ free from here. PARSE puts its nodes there, but does not move it
VARIABLE LISTS                     \ behind the boxes of layout.fth: records to paint start here
VARIABLE PAINT-END   0 PAINT-END ! \ and end here; 0: this tree is not laid out
VARIABLE 'GIVE-WAY   0 'GIVE-WAY ! \ ( -- ) ends what runs beside us and needs the page as it is, see view.fth
: GIVE-WAY ( -- ) 'GIVE-WAY @ ?DUP IF EXECUTE THEN ;
: OVER-NOW ( -- ) \ the page at hand is no more, a new tree or layout begins
  GIVE-WAY  0 PAINT-END !  OPENING? @ TWIN @ 0= AND IF 1 TWIN !  TWIN-A TWIN-B TWIN# RAM-MOVE THEN ;
: FREE-FROM ( a -- ) \ here the text ends that the next tree is made of; an old page there stays whole
  3 + -4 AND  TWIN @ 2 = IF DUP TWIN-AT @ U< IF TWIN-TO ! TWIN-AT @ THEN THEN WEB> ! ;
: ASIDE    ( -- a | 0 ) \ room for 4 MB behind the page at hand, which stays whole then; 0: there is not so much
  WEB-END 408000 -  DUP LISTS @ 80000 + U<  PAINT-END @ 0= OR IF DROP 0 THEN ;
VARIABLE HANDLES                   \ of change.fth, or 0: no program changes this page
VARIABLE NODES   VARIABLE #NODES   VARIABLE TREE#   \ the last: another number for each tree that PARSE makes
: NODE     ( n -- a ) C * NODES @ + ;
: TREE-END ( -- a ) #NODES @ NODE ;
: CHILD    ( n -- n ) 1+ ;
: NEXT-OF  ( n -- n ) NODE 8 + @ ;
: TAG-OF   ( n -- tag ) NODE C@ ;
: FLAGS-OF ( n -- flags ) NODE 1+ C@ ;
: PLACE-OF ( n -- a ) NODE 4 + @ ; \ 0: made up, it has no text
VARIABLE EXTRA                     \ are there nodes for ::before and ::after? See rules.fth
CREATE KEPT 40 ALLOT   VARIABLE #KEPT   0 #KEPT !      \ variables that hold a node; they get its new number when those come or go
: KEEPER   ( i -- a ) 8 * KEPT + ;
: KEEP     ( a -- ) #KEPT @ 8 < IF #KEPT @ 8 * KEPT + !  1 #KEPT +! ELSE DROP THEN ;
: KEEP-UP  ( old new -- ) #KEPT @ FOR OVER R@ 1- 8 * KEPT + 4 + @ = IF DUP R@ 1- 8 * KEPT + @ ! THEN NEXT 2DROP ;
\ Flags of a text: 1 no entities in it, 2 ends with its blanks, 4 ends at ]]>, 20 its place is a cell with the length, then the text.
\ 40: such a one, too, made for ::before or ::after. Of an element: 8 SVG, 10 MathML. While the tree is built 80: is still open

\ --- tags are numbers ---
CREATE TAG-NAMES 400 ALLOT   VARIABLE #TAGS
CREATE TAG-SLOTS 200 ALLOT   TAG-SLOTS 200 RAM-ERASE      \ number + 1, found by a sum of the letters
VARIABLE NM   VARIABLE NM#
: TAG-NAME ( tag -- a u ) 4 * TAG-NAMES + @ COUNT ;
: TAG-SLOT ( a u -- slot ) \ where it is, or an empty one for it
  2DUP NM# ! NM !  0 SWAP FOR DUP 5 LSHIFT + OVER C@ UPC + SWAP 1+ SWAP NEXT NIP
  BEGIN 1FF AND DUP TAG-SLOTS + DUP C@ DUP IF
      1- TAG-NAME NM# @ = IF NM @ NM# @ SAME? ELSE DROP 0 THEN ELSE 0= THEN
    IF NIP EXIT THEN DROP 1+ AGAIN ;
: >TAG     ( a u -- tag ) TAG-SLOT C@ 1- FF AND ;     \ FF: unknown, its name is in the text
: TAGS:    ( "names ;" -- )
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE
    2DUP TAG-SLOT >R  HERE #TAGS @ 4 * TAG-NAMES + !  DUP C, S,  1 #TAGS +!  #TAGS @ R> C!
  REPEAT 2DROP ALIGN ;
TAGS: #document #text #comment #doctype html head body title base basefont bgsound link meta style script
  noscript noframes template a address applet area article aside b big blockquote br button caption center
  code col colgroup dd details dialog dir div dl dt em embed fieldset figcaption figure font footer form
  frame frameset h1 h2 h3 h4 h5 h6 header hgroup hr i iframe image img input keygen li listing main marquee
  menu nav nobr noembed object ol optgroup option p param plaintext pre rb rp rt rtc ruby s search section
  select small source span strike strong sub summary sup table tbody td textarea tfoot th thead tr track tt
  u ul var wbr xmp canvas svg math audio video ;
#TAGS @ CONSTANT HTML-TAGS         \ from here on only inside svg and math
TAGS: mi mo mn ms mtext annotation-xml foreignobject desc malignmark mglyph ;
: T        ( "name" -- tag )
  PARSE-NAME 2DUP >TAG DUP FF = IF DROP ERROR THEN NIP NIP  STATE @ IF [COMPILE] LITERAL THEN ; IMMEDIATE
: HAS?     ( tag set -- f ) OVER 3 RSHIFT + C@ SWAP 7 AND RSHIFT 1 AND NEGATE ;
: IN{      ( "names }" -- ) \ in a definition ( tag -- f ): is it one of these? A bit for each tag
  COMPILE BRANCH HERE 0 ,  HERE 20 ALLOT DUP 20 RAM-ERASE
  BEGIN PARSE-NAME OVER C@ 7D = 0= WHILE
    2DUP >TAG DUP FF = IF DROP ERROR THEN NIP NIP
    2DUP 3 RSHIFT + SWAP 7 AND 1 SWAP LSHIFT OVER C@ OR SWAP C!
  REPEAT 2DROP  HERE ROT !  [COMPILE] LITERAL COMPILE HAS? ; IMMEDIATE

\ --- reading the text. Where it ends we see a > ---
VARIABLE TXT>   VARIABLE TXT-END   \ the next character; the end
: C>       ( a -- c ) DUP TXT-END @ < IF C@ ELSE DROP 3E THEN ;
: WHITE?   ( c -- f ) DUP 20 = SWAP 9 E WITHIN OR ;
: LETTER?  ( c -- f ) UPC 41 5B WITHIN ;
: TO-CHAR  ( a c -- a' ) \ to the first c, or the end
  >R BEGIN DUP TXT-END @ < IF DUP C@ R@ = 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP ;
: PAST-WHITE ( a -- a' ) BEGIN DUP TXT-END @ < IF DUP C@ WHITE? ELSE 0 THEN WHILE 1+ REPEAT ;
: STARTS?  ( a str u -- f ) \ upper case or lower, all the same
  >R OVER R@ + TXT-END @ > IF R> DROP 2DROP 0 ELSE R> SAME? THEN ;
: TO-STRING ( a str u -- a' ) \ to the first such string, or the end
  >R >R BEGIN R@ C@ TO-CHAR DUP TXT-END @ < IF DUP R> R@ OVER >R STARTS? 0= ELSE 0 THEN WHILE 1+ REPEAT
  R> R> 2DROP ;
: DELIMITER? ( c -- f ) DUP WHITE? OVER 2F = OR SWAP 3E = OR ;
: NAME-END ( a -- a' ) BEGIN DUP C> DELIMITER? 0= WHILE 1+ REPEAT ;
: NAME-AT  ( a -- a+1 u ) 1+ DUP NAME-END OVER - ;     \ of the tag that starts here
VARIABLE AN   VARIABLE AN#   VARIABLE AV   VARIABLE AV#     \ an attribute's name and value
VARIABLE SLASH                     \ the last thing before the > was a /
: ATTR+    ( a -- a' f ) \ the next attribute; 0: none, a' is at the >
  BEGIN DUP C> DUP WHITE? OVER 2F = OR WHILE 2F = SLASH ! 1+ REPEAT
  3E = IF 0 EXIT THEN  0 SLASH !
  DUP AN !  1+ BEGIN DUP C> DUP DELIMITER? SWAP 3D = OR 0= WHILE 1+ REPEAT  DUP AN @ - AN# !
  DUP AV ! 0 AV# !
  DUP PAST-WHITE DUP C> 3D = IF
    NIP 1+ PAST-WHITE  DUP AV !
    DUP C> DUP 22 = OVER 27 = OR IF SWAP 1+ DUP AV ! SWAP TO-CHAR DUP AV @ - AV# ! 1+ TXT-END @ MIN
    ELSE DROP BEGIN DUP C> DUP WHITE? SWAP 3E = OR 0= WHILE 1+ REPEAT DUP AV @ - AV# ! THEN
  ELSE DROP THEN -1 ;
VARIABLE WANTED   VARIABLE WANTED#
: ATTR-AT  ( a name u -- value u -1 | 0 ) \ of the tag at a
  WANTED# ! WANTED !  NAME-AT + BEGIN ATTR+ WHILE
    AN# @ WANTED# @ = IF AN @ WANTED @ WANTED# @ SAME? IF DROP AV @ AV# @ -1 EXIT THEN THEN
  REPEAT DROP 0 ;
: ENDS?    ( text end str u -- text end f )
  NM# ! NM !  2DUP SWAP - NM# @ < IF 0 ELSE DUP NM# @ - NM @ NM# @ SAME? THEN ;
: COMMENT-AT ( a -- text u next ) \ the comment, or what counts as one, at a
  DUP S" <!--" STARTS? 0= IF
    1+ DUP C> 3F = 0= IF 1+ THEN  DUP 3E TO-CHAR 2DUP SWAP - SWAP 1+ TXT-END @ MIN EXIT THEN
  4 +  DUP S" >" STARTS? IF 0 OVER 1+ EXIT THEN  DUP S" ->" STARTS? IF 0 OVER 2 + EXIT THEN
  DUP BEGIN S" --" TO-STRING DUP TXT-END @ < WHILE
    DUP S" -->" STARTS? IF 2DUP SWAP - SWAP 3 + EXIT THEN
    DUP S" --!>" STARTS? IF 2DUP SWAP - SWAP 4 + EXIT THEN  1+ REPEAT  ( text end )
  S" --!" ENDS? IF 3 - ELSE S" --" ENDS? IF 2 - ELSE S" -" ENDS? IF 1- THEN THEN THEN   \ it has no end
  OVER - TXT-END @ ;

\ --- the token being read ---
VARIABLE TK                        \ its kind: 0 the end, 1 text, 2 comment, 3 doctype, 4 <tag>, 5 </tag>
VARIABLE TOK                       \ where it starts
VARIABLE TAG   VARIABLE TAG-CODE   \ the latter also with the tags of svg and math
VARIABLE TN   VARIABLE TN#         \ name of the tag
VARIABLE LONE                      \ it ended in />
VARIABLE TEXT-FLAGS
VARIABLE RAW-TAG   VARIABLE RAW-FLAGS   \ only its end tag ends the text we are in; 0: none
VARIABLE ESCAPED                   \ in a script: 1 after <!--, 2 after <script> in that
VARIABLE IN-FOREIGN?               \ inside svg or math, where CDATA counts
: FULL-TAG ( a kind -- )
  TK !  DUP TN !  NAME-END DUP TN @ - TN# !  0 SLASH !  BEGIN ATTR+ 0= UNTIL  SLASH @ LONE !
  DUP TXT-END @ < 0= IF TXT> ! 0 TK ! EXIT THEN  1+ TXT> !
  TN @ TN# @ >TAG DUP TAG-CODE !  DUP HTML-TAGS < 0= IF DROP FF THEN TAG ! ;
: DELIMITED? ( a -- f ) DUP TXT-END @ < IF C@ DELIMITER? ELSE DROP 0 THEN ;
: IN-SCRIPT ( a -- ) \ follow <!-- <script> </script> -->
  ESCAPED @ 0= IF DUP S" <!--" STARTS? 0= IF DROP EXIT THEN 1 ESCAPED ! 2 + ELSE
    DUP S" <script" STARTS? OVER 7 + DELIMITED? AND IF 2 ESCAPED ! THEN THEN
  TXT-END @ >R TXT> @ TXT-END ! S" -->" TO-STRING TXT> @ < IF 0 ESCAPED ! THEN R> TXT-END ! ;
: RAW-TOKEN ( a -- )
  RAW-TAG @ T plaintext = 0= IF  DUP S" </" STARTS? IF DUP 2 + RAW-TAG @ TAG-NAME DUP >R STARTS? OVER 2 + R> + DELIMITED? AND IF
    ESCAPED @ 2 = IF 1 ESCAPED ! ELSE 2 + 5 FULL-TAG EXIT THEN THEN THEN THEN
  1 TK !  RAW-FLAGS @ TEXT-FLAGS !  DUP 1+ 3C TO-CHAR TXT> !
  RAW-TAG @ T script = IF IN-SCRIPT ELSE DROP THEN ;
: TOKEN    ( -- )
  0 TEXT-FLAGS !
  TXT> @ DUP TOK !  DUP TXT-END @ < 0= IF DROP 0 TK ! EXIT THEN
  RAW-TAG @ IF RAW-TOKEN EXIT THEN
  DUP C@ 3C = OVER 2 + TXT-END @ > 0= AND IF
    DUP 1+ C@
    DUP LETTER? IF DROP 1+ 4 FULL-TAG EXIT THEN
    DUP 2F = OVER 21 = OR SWAP 3F = OR IF
      DUP S" </" STARTS? IF
        DUP 2 + TXT-END @ < IF
          DUP 2 + C@ DUP LETTER? IF DROP 2 + 5 FULL-TAG EXIT THEN
          3E = IF 3 + TXT> ! RECURSE EXIT THEN  2 TK !  COMMENT-AT TXT> ! 2DROP EXIT THEN
      ELSE
        IN-FOREIGN? @ IF DUP S" <![CDATA[" STARTS? IF
          9 + DUP TOK !  DUP S" ]]>" TO-STRING DUP 3 + TXT-END @ MIN TXT> !
          < 0= IF RECURSE EXIT THEN  5 TEXT-FLAGS !  1 TK ! EXIT THEN THEN
        DUP S" <!doctype" STARTS? IF 3 TK ! 3E TO-CHAR 1+ TXT-END @ MIN TXT> ! EXIT THEN
        2 TK !  COMMENT-AT TXT> ! 2DROP EXIT THEN THEN THEN
  1 TK !  1+ 3C TO-CHAR TXT> ! ;

\ --- the tree while it grows: nodes with links, as broken pages make us move them. 28 bytes:
\ as above up to the place, then next, previous, parent, first and last child ---
VARIABLE NEW>   VARIABLE NEW-END
VARIABLE ROOT-NODE                 \ the page
: >NEXT    8 + ;
: >PREV    C + ;
: >UP      10 + ;
: >FIRST   14 + ;
: >LAST    18 + ;
7 CONSTANT FULL                    \ thrown when there is no more room: the tree ends there
: ?FULL    ( n -- ) \ after CATCH: the page ends where the room did; but with an old one before it, it gets all the room first
  DUP FULL = TWIN @ 2 = 0= AND 0= AND THROW ;
: NEW-NODE ( place flags tag -- node )
  NEW> @ DUP NEW-END @ < 0= IF FULL THROW THEN  1C NEW> +!
  7 FOR 0 OVER ! 4 + NEXT 1C -                     \ ERASE is slow: it is older than the stitcher
  >R  R@ C! R@ 1+ C! R@ 4 + !  R> ;
: APPEND   ( node parent -- )
  >R  R@ OVER >UP !  R@ >LAST @ ?DUP IF 2DUP >NEXT ! OVER >PREV ! ELSE DUP R@ >FIRST ! THEN  R> >LAST ! ;
: PUT-BEFORE ( node other -- )
  >R  R@ >UP @ OVER >UP !  R@ OVER >NEXT !
  R@ >PREV @ ?DUP IF 2DUP >NEXT ! OVER >PREV ! ELSE DUP R@ >UP @ >FIRST ! THEN  R> >PREV ! ;
: TAKE-OUT ( node -- )
  >R  R@ >UP @ IF
    R@ >NEXT @  R@ >PREV @ ?DUP IF >NEXT ! ELSE R@ >UP @ >FIRST ! THEN
    R@ >PREV @  R@ >NEXT @ ?DUP IF >PREV ! ELSE R@ >UP @ >LAST ! THEN
  THEN  0 R@ >NEXT ! 0 R@ >PREV ! 0 R> >UP ! ;
: COPY-OF  ( node -- node' ) \ an empty one with the same tag
  DUP 4 + @ OVER 1+ C@ 7F AND ROT C@ NEW-NODE ;

\ --- two lists: the elements still open, and the formatting to open again (0: a limit to that) ---
200 CONSTANT DEEPEST               \ as in Chrome: deeper ones go beside each other
CREATE OPENS DEEPEST 4 * 8 + ALLOT   VARIABLE #OPEN
CREATE FORMATS 410 ALLOT             VARIABLE #FORMATS
: OPEN@    ( i -- node ) 4 * OPENS + @ ;
: FORMAT@  ( i -- node ) 4 * FORMATS + @ ;
: CUT-OUT  ( i list count -- )
  >R  DUP ROT 4 * +  DUP 4 + SWAP ROT R@ @ 4 * +  ( from to end ) >R OVER R> SWAP - RAM-MOVE  -1 R> +! ;
: SQUEEZE-IN ( n i list count -- )
  >R  SWAP OVER R@ @ 4 * + >R  4 * + R>           ( n at end )
  BEGIN 2DUP < WHILE 4 - DUP @ OVER 4 + ! REPEAT DROP !  1 R> +! ;
: CUR      ( -- node ) #OPEN @ 1- OPEN@ ;
: CUR-TAG  ( -- tag ) CUR C@ ;
: OPEN?    ( node -- f ) 1+ C@ 80 AND ;
: IS-OPEN  ( node -- ) 1+ DUP C@ 80 OR SWAP C! ;
: IS-SHUT  ( node -- ) 1+ DUP C@ 7F AND SWAP C! ;
: SHUT     ( -- ) #OPEN @ 2 > IF CUR IS-SHUT -1 #OPEN +! THEN ;   \ the page and <html> stay
: SHUT-AT  ( i -- ) #OPEN @ SWAP - 0 MAX FOR SHUT NEXT ;          \ it and all above
: SHUT-ONE ( i -- ) DUP OPEN@ IS-SHUT OPENS #OPEN CUT-OUT ;
: OPEN-AT  ( node -- i ) #OPEN @ BEGIN 1- 2DUP OPEN@ = OVER 0= OR UNTIL NIP ;
: FORMAT-AT ( node -- i | -1 ) #FORMATS @ BEGIN DUP WHILE 1- 2DUP FORMAT@ = IF NIP EXIT THEN REPEAT 2DROP -1 ;

\ --- families of tags ---
: SPECIAL? IN{ #document html head body title base basefont bgsound link meta style script noscript noframes
  template address applet area article aside blockquote br button caption center col colgroup dd details dir
  div dl dt embed fieldset figcaption figure footer form frame frameset h1 h2 h3 h4 h5 h6 header hgroup hr
  iframe img input keygen li listing main marquee menu nav noembed object ol p param plaintext pre
  search section select source summary table tbody td textarea tfoot th thead tr track ul wbr xmp
  mi mo mn ms mtext annotation-xml foreignobject desc } ;
: WALL?    IN{ #document applet caption html table td th marquee object select template
  mi mo mn ms mtext annotation-xml foreignobject desc } ;
: LIST-WALL?   DUP WALL? SWAP IN{ ol ul } OR ;
: BUTTON-WALL? DUP WALL? SWAP T button = OR ;
: TABLE-WALL?  IN{ #document html table template } ;
: HEADING?     IN{ h1 h2 h3 h4 h5 h6 } ;
: IN-HEAD?     IN{ base basefont bgsound link meta noframes script style template title } ;
: TABLE-PART?  IN{ caption col colgroup tbody td tfoot th thead tr } ;
: TABLE-BODY?  IN{ tbody tfoot thead } ;
: INSIDE   ( tag xt -- f ) \ is such an element open, with no wall before it?
  SWAP #OPEN @ BEGIN 1-  2DUP OPEN@ C@ = IF 2DROP DROP -1 EXIT THEN
    DUP OPEN@ C@ >R ROT R> OVER EXECUTE  >R ROT ROT R> UNTIL 2DROP DROP 0 ;
: INSIDE?  ( tag -- f ) ['] WALL? INSIDE ;
: IN-TABLE? ( tag -- f ) ['] TABLE-WALL? INSIDE ;
: SHUT-TO  ( tag -- ) BEGIN CUR-TAG OVER = SHUT #OPEN @ 3 < OR UNTIL DROP ;
: IMPLIED  ( tag -- ) \ end what needs no end tag, but not this one
  BEGIN CUR-TAG DUP IN{ dd dt li optgroup option p rb rp rt rtc } SWAP ROT DUP >R = 0= AND R> SWAP WHILE SHUT REPEAT DROP ;
: SHUT-WITH ( tag -- ) DUP IMPLIED SHUT-TO ;
: SHUT-P   T p ['] BUTTON-WALL? INSIDE IF T p SHUT-WITH THEN ;
: SAME-TAG? ( node -- f ) \ as the token?
  DUP C@ TAG @ = 0= OVER 1+ C@ 18 AND OR IF DROP 0 EXIT THEN
  TAG @ FF = IF 4 + @ NAME-AT TN# @ = IF TN @ TN# @ SAME? ELSE DROP 0 THEN ELSE DROP -1 THEN ;

\ --- putting nodes in ---
VARIABLE FOSTER                    \ what does not belong in a table goes before it
: BEFORE-TABLE ( node -- )
  #OPEN @ BEGIN 1- DUP OPEN@ C@ IN{ #document table template } UNTIL      ( node i )
  DUP OPEN@ DUP C@ T table = IF
    DUP >UP @ IF NIP PUT-BEFORE ELSE DROP 1- OPEN@ APPEND THEN
  ELSE NIP DUP C@ 0= IF DROP 1 OPEN@ THEN APPEND THEN ;
: PUT-IN   ( node parent -- )
  FOSTER @ IF DUP C@ IN{ table tbody tfoot thead tr } IF DROP BEFORE-TABLE EXIT THEN THEN APPEND ;
: PUT-OPEN ( node -- )
  #OPEN @ DEEPEST = IF SHUT THEN  DUP CUR PUT-IN  DUP IS-OPEN  #OPEN @ 4 * OPENS + !  1 #OPEN +! ;
: OPEN-TAG ( -- ) TOK @ 0 TAG @ NEW-NODE PUT-OPEN ;                \ the token's
: LONE-TAG ( -- ) OPEN-TAG SHUT ;
: OPEN-NEW ( tag -- ) 0 0 ROT NEW-NODE PUT-OPEN ;                  \ one that is not in the text
: PUT-TEXT ( flags -- ) TOK @ SWAP T #text NEW-NODE CUR PUT-IN ;
\ Both take the blanks off the start of a text; true if that was all
: SKIP-WHITE ( -- f ) TK @ 1 = IF TOK @ PAST-WHITE DUP TOK ! TXT> @ < 0= ELSE 0 THEN ;
: KEEP-WHITE ( -- f ) TK @ 1 = IF TOK @ C@ WHITE? IF 2 PUT-TEXT THEN THEN SKIP-WHITE ;
: BLANK-TEXT? ( -- f ) TOK @ PAST-WHITE TXT> @ < 0= ;

\ --- formatting: b, i, a and the like, which go on in the next block ---
: ROOM-FORMATS  #FORMATS @ 100 = IF 0 FORMATS #FORMATS CUT-OUT THEN ;
: LIMIT-FORMATS ROOM-FORMATS  0 #FORMATS @ 4 * FORMATS + !  1 #FORMATS +! ;
: DROP-FORMATS ( -- ) \ to the last limit
  BEGIN #FORMATS @ IF -1 #FORMATS +!  #FORMATS @ FORMAT@ 0= ELSE -1 THEN UNTIL ;
: ALIKE?   ( node node -- f ) \ the same text in both tags?
  4 + @ SWAP 4 + @ BEGIN OVER C> OVER C> = WHILE DUP C> 3E = IF 2DROP -1 EXIT THEN 1+ SWAP 1+ SWAP REPEAT 2DROP 0 ;
: KEEP-FORMAT ( -- ) \ the current element; of four alike the first goes
  ROOM-FORMATS  0 -1 #FORMATS @ BEGIN DUP IF 1- DUP FORMAT@ ELSE 0 THEN WHILE   ( n first i )
    DUP FORMAT@ CUR ALIKE? IF NIP SWAP 1+ SWAP DUP THEN REPEAT DROP
  SWAP 3 < IF DROP ELSE FORMATS #FORMATS CUT-OUT THEN
  CUR #FORMATS @ 4 * FORMATS + !  1 #FORMATS +! ;
: GO-ON?   ( i -- f ) FORMAT@ DUP IF OPEN? 0= THEN ;
: REFORMAT ( -- ) \ open again what was ended by the end of a block
  #FORMATS @ DUP 0= IF DROP EXIT THEN
  BEGIN DUP IF DUP 1- GO-ON? ELSE 0 THEN WHILE 1- REPEAT
  BEGIN DUP #FORMATS @ < WHILE
    DUP FORMAT@ COPY-OF  2DUP SWAP 4 * FORMATS + !  PUT-OPEN 1+ REPEAT DROP ;
: FORMAT-TAG? ( tag -- i | -1 ) \ the last one of that kind after the limit
  #FORMATS @ BEGIN DUP IF 1- DUP FORMAT@ ELSE 0 THEN WHILE
    2DUP FORMAT@ C@ = IF NIP EXIT THEN REPEAT 2DROP -1 ;
: ANY-END  ( -- )
  #OPEN @ BEGIN 1-  DUP OPEN@ SAME-TAG? IF TAG @ IMPLIED SHUT-AT EXIT THEN
    DUP OPEN@ C@ SPECIAL? UNTIL DROP ;
\ The adoption agency: </b> where blocks inside <b> are still open. The b ends before the outermost
\ of them, the block moves out, and what was in it gets a b of its own
VARIABLE OLD   VARIABLE BLOCK   VARIABLE MOVING   VARIABLE SPOT   VARIABLE STEPS
: OUTERMOST ( i -- i' | 0 ) BEGIN 1+ DUP #OPEN @ < WHILE DUP OPEN@ C@ SPECIAL? IF EXIT THEN REPEAT DROP 0 ;
: FORGET-FORMAT ( i -- ) DUP SPOT @ < IF -1 SPOT +! THEN FORMATS #FORMATS CUT-OUT ;
: BETWEEN  ( i k -- ) \ copy or drop element i, between the b and the block; k: its place in FORMATS
  DUP 0< IF DROP SHUT-ONE EXIT THEN
  OVER OPEN@ DUP IS-SHUT COPY-OF DUP IS-OPEN >R
  MOVING @ BLOCK @ = IF DUP 1+ SPOT ! THEN
  4 * FORMATS + R@ SWAP !  4 * OPENS + R@ SWAP !
  MOVING @ DUP TAKE-OUT R@ APPEND  R> MOVING ! ;
: MOVE-OUT ( b i -- ) \ places of the b and the block
  DUP OPEN@ DUP BLOCK ! MOVING !  0 STEPS !
  BEGIN 1- 2DUP = 0= WHILE
    1 STEPS +!  DUP OPEN@ FORMAT-AT
    STEPS @ 3 > IF DUP 0< 0= IF FORGET-FORMAT -1 THEN THEN
    OVER SWAP BETWEEN REPEAT DROP
  MOVING @ DUP TAKE-OUT OVER 1- OPEN@ PUT-IN
  OLD @ COPY-OF                                   ( b copy )
  BEGIN BLOCK @ >FIRST @ ?DUP WHILE DUP TAKE-OUT OVER APPEND REPEAT
  DUP BLOCK @ APPEND  DUP IS-OPEN
  DUP SPOT @ FORMATS #FORMATS SQUEEZE-IN  OLD @ FORMAT-AT FORMATS #FORMATS CUT-OUT
  SWAP SHUT-ONE  BLOCK @ OPEN-AT 1+ OPENS #OPEN SQUEEZE-IN ;
: REACHABLE? ( i -- f ) \ no wall between it and the top
  BEGIN 1+ DUP #OPEN @ < WHILE DUP OPEN@ C@ WALL? IF DROP 0 EXIT THEN REPEAT DROP -1 ;
: END-FORMAT ( tag -- )
  DUP CUR-TAG = CUR FORMAT-AT 0< AND IF DROP SHUT EXIT THEN
  ROOM-FORMATS
  8 FOR
    DUP FORMAT-TAG? DUP 0< IF 2DROP R> DROP ANY-END EXIT THEN
    DUP SPOT !  DUP FORMAT@ DUP OLD !  OPEN? 0= IF FORMATS #FORMATS CUT-OUT DROP R> DROP EXIT THEN  DROP
    OLD @ OPEN-AT  DUP REACHABLE? 0= IF 2DROP R> DROP EXIT THEN
    DUP OUTERMOST DUP 0= IF DROP SHUT-AT SPOT @ FORMATS #FORMATS CUT-OUT DROP R> DROP EXIT THEN
    MOVE-OUT
  NEXT DROP ;

\ --- the states of the standard's tree builder. Each word ( -- again ) deals with one token; true: the
\ token is for the new state ---
: STATES:  ( n "names" -- ) 0 BEGIN DUP CONSTANT 1+ 2DUP = UNTIL 2DROP ;
14 STATES: @START @HTML @HEAD @IN-HEAD @NOSCRIPT @PAST-HEAD @BODY @TEXT @TABLE @CAPTION @COLUMNS @ROWS @ROW
  @CELL @TEMPLATE @PAST-BODY @FRAMES @PAST-FRAMES @END @END-FRAMES
VARIABLE AS                        \ the state
VARIABLE AS-BEFORE                 \ the one before @TEXT
VARIABLE HEAD-EL   VARIABLE FORM-EL
VARIABLE FRAMES-OK                 \ nothing to see yet, so <frameset> may replace <body>
VARIABLE QUIRKS
CREATE TEMPLATES 300 ALLOT   VARIABLE #TEMPLATES   \ the state in each open <template>
VARIABLE CONTEXT                   \ only what is in an element is being read, see FRAGMENT: the state for that; or 0
VARIABLE IN-TEMPLATE?              \ and that is a <template>: 1
: >AS      ( state -- again ) AS ! -1 ;
: <TAG>?   ( -- f ) TK @ 4 = ;
: </TAG>?  ( -- f ) TK @ 5 = ;
: TEMPLATE! ( state -- ) #TEMPLATES @ 1- 0 MAX TEMPLATES + C! ;
: RAW      ( flags -- ) \ the tag's element; only text up to its end tag
  RAW-FLAGS !  OPEN-TAG  TAG @ RAW-TAG !  0 ESCAPED !  AS @ AS-BEFORE !  @TEXT AS ! ;
CREATE STATE-IN \ which state an element means
  T td C, @CELL C,  T th C, @CELL C,  T tr C, @ROW C,  T tbody C, @ROWS C,  T thead C, @ROWS C,  T tfoot C, @ROWS C,
  T caption C, @CAPTION C,  T colgroup C, @COLUMNS C,  T table C, @TABLE C,  T head C, @IN-HEAD C,
  T body C, @BODY C,  T frameset C, @FRAMES C,  0 C, 0 C,
: STATE-OF ( tag -- state | 0 ) STATE-IN BEGIN DUP C@ WHILE 2DUP C@ = IF NIP 1+ C@ EXIT THEN 2 + REPEAT 2DROP 0 ;
: STATE-AGAIN ( -- ) \ find out from the open elements
  #OPEN @ BEGIN 1- DUP 1 > WHILE
    DUP OPEN@ C@  DUP T template = #TEMPLATES @ AND IF 2DROP #TEMPLATES @ 1- TEMPLATES + C@ AS ! EXIT THEN
    STATE-OF ?DUP IF AS ! DROP EXIT THEN REPEAT DROP
  CONTEXT @ ?DUP IF #TEMPLATES @ IF DROP TEMPLATES C@ THEN AS ! EXIT THEN
  HEAD-EL @ IF @PAST-HEAD ELSE @HEAD THEN AS ! ;
: END-TEMPLATE ( -- )
  0 IMPLIED  T template SHUT-TO  DROP-FORMATS  #TEMPLATES @ 1- 0 MAX #TEMPLATES !  STATE-AGAIN ;

: OPEN-TEMPLATE? ( -- f ) #TEMPLATES @ IN-TEMPLATE? @ > ;

: IN-START ( -- again ) SKIP-WHITE IF 0 EXIT THEN  1 QUIRKS !  @HTML >AS ;
: OF-TOP?  ( -- f ) TAG @ IN{ head body html br } ;
: IN-HTML  ( -- again )
  SKIP-WHITE IF 0 EXIT THEN  </TAG>? OF-TOP? 0= AND IF 0 EXIT THEN
  <TAG>? TAG @ T html = AND IF OPEN-TAG @HEAD AS ! 0 ELSE T html OPEN-NEW @HEAD >AS THEN ;
: NEW-HEAD ( -- ) CUR HEAD-EL ! @IN-HEAD AS ! ;
: BEFORE-HEAD ( -- again )
  SKIP-WHITE IF 0 EXIT THEN  </TAG>? OF-TOP? 0= AND IF 0 EXIT THEN
  <TAG>? IF TAG @ T html = IF 0 EXIT THEN  TAG @ T head = IF OPEN-TAG NEW-HEAD 0 EXIT THEN THEN
  T head OPEN-NEW NEW-HEAD -1 ;
: HEAD-TAG ( -- ) \ <tag> one of IN-HEAD?
  TAG @ DUP IN{ base basefont bgsound link meta } IF DROP LONE-TAG EXIT THEN
  DUP T title = IF DROP 0 RAW EXIT THEN
  T template = IF OPEN-TAG LIMIT-FORMATS @TEMPLATE AS ! #TEMPLATES @ 1+ 300 MIN #TEMPLATES ! @TEMPLATE TEMPLATE! EXIT THEN
  1 RAW ;
: IN-HEAD  ( -- again )
  KEEP-WHITE IF 0 EXIT THEN
  <TAG>? IF
    TAG @ IN-HEAD? IF HEAD-TAG 0 EXIT THEN
    TAG @ T noscript = IF OPEN-TAG @NOSCRIPT AS ! 0 EXIT THEN
    TAG @ IN{ html head } IF 0 EXIT THEN THEN
  </TAG>? IF
    TAG @ T head = IF SHUT @PAST-HEAD AS ! 0 EXIT THEN
    TAG @ T template = IF OPEN-TEMPLATE? IF END-TEMPLATE THEN 0 EXIT THEN
    OF-TOP? 0= IF 0 EXIT THEN THEN
  SHUT @PAST-HEAD >AS ;
: IN-NOSCRIPT ( -- again ) \ in the head
  KEEP-WHITE IF 0 EXIT THEN
  <TAG>? IF TAG @ IN{ basefont bgsound link meta noframes style } IF HEAD-TAG 0 EXIT THEN
    TAG @ IN{ html head noscript } IF 0 EXIT THEN THEN
  </TAG>? IF TAG @ T noscript = IF SHUT @IN-HEAD AS ! 0 EXIT THEN  TAG @ T br = 0= IF 0 EXIT THEN THEN
  SHUT @IN-HEAD >AS ;
: PAST-HEAD ( -- again )
  KEEP-WHITE IF 0 EXIT THEN
  <TAG>? IF
    TAG @ T body = IF OPEN-TAG 0 FRAMES-OK ! @BODY AS ! 0 EXIT THEN
    TAG @ T frameset = IF OPEN-TAG @FRAMES AS ! 0 EXIT THEN
    TAG @ IN-HEAD? IF
      HEAD-EL @ DUP IS-OPEN #OPEN @ 4 * OPENS + ! 1 #OPEN +!  HEAD-TAG  HEAD-EL @ OPEN-AT SHUT-ONE 0 EXIT THEN
    TAG @ IN{ html head } IF 0 EXIT THEN THEN
  </TAG>? IF TAG @ T template = IF IN-HEAD EXIT THEN  OF-TOP? 0= IF 0 EXIT THEN THEN
  T body OPEN-NEW @BODY >AS ;
: IN-TEXT  ( -- again )
  TK @ 1 = IF RAW-FLAGS @ PUT-TEXT 0 EXIT THEN
  SHUT  0 RAW-TAG !  AS-BEFORE @ AS !  TK @ 0= ;

\ --- in <body> ---
: ITEM?    ( tag -- f ) TAG @ T li = IF T li = ELSE IN{ dd dt } THEN ;
: NEW-ITEM ( -- ) \ li, dd, dt: ends the one before
  #OPEN @ BEGIN 1- DUP OPEN@ C@  DUP ITEM? IF SHUT-WITH -1 ELSE
    DUP SPECIAL? SWAP IN{ address div p } 0= AND THEN UNTIL DROP  SHUT-P OPEN-TAG ;
: SKIP-LINE ( -- ) \ the first line end in <pre>
  TXT> @ TXT-END @ < IF TXT> @ C@ D = IF 1 TXT> +! THEN  TXT> @ C> A = IF 1 TXT> +! THEN THEN ;
: END-LINK ( -- ) \ no <a> in an <a>
  T a FORMAT-TAG? DUP 0< IF DROP EXIT THEN  FORMAT@ T a END-FORMAT
  DUP FORMAT-AT DUP 0< IF DROP ELSE FORMATS #FORMATS CUT-OUT THEN
  DUP OPEN? IF OPEN-AT SHUT-ONE ELSE DROP THEN ;
: HIDDEN-INPUT? ( -- f ) TOK @ S" type" ATTR-AT IF 6 = IF S" hidden" SAME? ELSE DROP 0 THEN ELSE 0 THEN ;
: FOREIGN-TAG ( flags tag -- flags tag ) \ 8 svg, 10 math; a title there counts as desc, and only svg in svg is known by its number
  2DUP T svg = SWAP 8 = AND IF EXIT THEN
  DUP HTML-TAGS < IF T title = IF T desc ELSE FF THEN THEN
  2DUP T foreignobject T malignmark WITHIN SWAP 8 = = 0= IF DROP FF THEN ;  \ those two only count in svg, the rest in math
: PUT-FOREIGN ( flags -- )
  TAG-CODE @ FOREIGN-TAG  TOK @ ROT ROT NEW-NODE PUT-OPEN  LONE @ IF SHUT THEN ;
: BLOCK-START? ( tag -- f ) IN{ address article aside blockquote center details dialog dir div dl fieldset figcaption
  figure footer header hgroup main menu nav ol p search section summary ul } ;
: BODY-START ( -- )
  TAG @
  DUP FF = IF DROP REFORMAT OPEN-TAG EXIT THEN
  DUP BLOCK-START? IF DROP SHUT-P OPEN-TAG EXIT THEN
  DUP T a = IF DROP END-LINK REFORMAT OPEN-TAG KEEP-FORMAT EXIT THEN
  DUP IN{ b big code em font i s small strike strong tt u } IF DROP REFORMAT OPEN-TAG KEEP-FORMAT EXIT THEN
  DUP IN{ li dd dt } IF DROP 0 FRAMES-OK ! NEW-ITEM EXIT THEN
  DUP IN{ area br embed img keygen wbr image } IF
    T image = IF T img TAG ! THEN  REFORMAT LONE-TAG 0 FRAMES-OK ! EXIT THEN
  DUP IN-HEAD? IF HEAD-TAG T template = IF 0 FRAMES-OK ! THEN EXIT THEN
  DUP HEADING? IF DROP SHUT-P CUR-TAG HEADING? IF SHUT THEN OPEN-TAG EXIT THEN
  DUP IN{ pre listing } IF DROP SHUT-P OPEN-TAG SKIP-LINE 0 FRAMES-OK ! EXIT THEN
  DUP T table = IF DROP QUIRKS @ 0= IF SHUT-P THEN OPEN-TAG 0 FRAMES-OK ! @TABLE AS ! EXIT THEN
  DUP TABLE-PART? OVER IN{ html head frame } OR IF DROP EXIT THEN
  DUP T body = IF DROP 0 FRAMES-OK ! EXIT THEN
  DUP T form = IF DROP FORM-EL @ 0= #TEMPLATES @ OR IF
    SHUT-P OPEN-TAG #TEMPLATES @ 0= IF CUR FORM-EL ! THEN THEN EXIT THEN
  DUP T input = IF DROP T select INSIDE? IF T select SHUT-TO THEN
    REFORMAT LONE-TAG HIDDEN-INPUT? 0= IF 0 FRAMES-OK ! THEN EXIT THEN
  DUP IN{ param source track } IF DROP LONE-TAG EXIT THEN
  DUP T hr = IF DROP SHUT-P T select INSIDE? IF 0 IMPLIED THEN LONE-TAG 0 FRAMES-OK ! EXIT THEN
  DUP T button = IF DROP T button INSIDE? IF T button SHUT-WITH THEN REFORMAT OPEN-TAG 0 FRAMES-OK ! EXIT THEN
  DUP T nobr = IF DROP REFORMAT T nobr INSIDE? IF T nobr END-FORMAT REFORMAT THEN OPEN-TAG KEEP-FORMAT EXIT THEN
  DUP IN{ applet marquee object } IF DROP REFORMAT OPEN-TAG LIMIT-FORMATS 0 FRAMES-OK ! EXIT THEN
  DUP T textarea = IF DROP 0 RAW SKIP-LINE 0 FRAMES-OK ! EXIT THEN
  DUP T xmp = IF DROP SHUT-P REFORMAT 0 FRAMES-OK ! 1 RAW EXIT THEN
  DUP T iframe = IF DROP 0 FRAMES-OK ! 1 RAW EXIT THEN
  DUP T noembed = IF DROP 1 RAW EXIT THEN
  DUP T plaintext = IF DROP SHUT-P OPEN-TAG T plaintext RAW-TAG ! 1 RAW-FLAGS ! EXIT THEN
  DUP T select = IF DROP T select INSIDE? IF T select SHUT-TO ELSE REFORMAT OPEN-TAG 0 FRAMES-OK ! THEN EXIT THEN
  DUP IN{ option optgroup } IF
    T select INSIDE? IF T option = IF T optgroup ELSE 0 THEN IMPLIED ELSE DROP CUR-TAG T option = IF SHUT THEN THEN
    REFORMAT OPEN-TAG EXIT THEN
  DUP IN{ rb rtc rp rt } IF T ruby INSIDE? IF IN{ rb rtc } IF 0 ELSE T rtc THEN IMPLIED ELSE DROP THEN OPEN-TAG EXIT THEN
  DUP IN{ svg math } IF T svg = IF 8 ELSE 10 THEN REFORMAT PUT-FOREIGN EXIT THEN
  DUP T frameset = IF DROP
    FRAMES-OK @ #OPEN @ 2 > AND IF 2 OPEN@ C@ T body = IF 2 OPEN@ TAKE-OUT 2 SHUT-AT OPEN-TAG @FRAMES AS ! THEN THEN EXIT THEN
  DROP REFORMAT OPEN-TAG ;
: END-FORM ( -- )
  #TEMPLATES @ IF T form INSIDE? IF T form SHUT-WITH THEN EXIT THEN
  FORM-EL @ 0 FORM-EL !  ?DUP 0= IF EXIT THEN
  DUP OPEN? 0= IF DROP EXIT THEN  OPEN-AT DUP REACHABLE? 0= IF DROP EXIT THEN  0 IMPLIED
  DUP #OPEN @ < IF SHUT-ONE ELSE DROP THEN ;
: END-HEADING ( -- )
  0 #OPEN @ BEGIN 1- DUP OPEN@ C@ DUP HEADING? IF DROP NIP -1 SWAP -1 ELSE WALL? THEN UNTIL DROP   ( found? )
  IF 0 IMPLIED BEGIN CUR-TAG HEADING? SHUT #OPEN @ 3 < OR UNTIL THEN ;
: BODY-END ( -- again )
  TAG @
  DUP T p = IF DROP T p ['] BUTTON-WALL? INSIDE 0= IF T p OPEN-NEW THEN SHUT-P 0 EXIT THEN
  DUP IN{ a b big code em font i nobr s small strike strong tt u } IF END-FORMAT 0 EXIT THEN
  DUP T p = 0= OVER BLOCK-START? AND OVER IN{ button listing pre select } OR IF
    DUP INSIDE? IF SHUT-WITH ELSE DROP THEN 0 EXIT THEN
  DUP T li = IF ['] LIST-WALL? INSIDE IF T li SHUT-WITH THEN 0 EXIT THEN
  DUP IN{ dd dt } IF DUP INSIDE? IF SHUT-WITH ELSE DROP THEN 0 EXIT THEN
  DUP HEADING? IF DROP END-HEADING 0 EXIT THEN
  DUP IN{ body html } IF DROP T body INSIDE? IF @PAST-BODY AS !  TAG @ T html = ELSE 0 THEN EXIT THEN
  DUP T form = IF DROP END-FORM 0 EXIT THEN
  DUP IN{ applet marquee object } IF DUP INSIDE? IF SHUT-WITH DROP-FORMATS ELSE DROP THEN 0 EXIT THEN
  DUP T template = IF DROP IN-HEAD EXIT THEN
  T br = IF REFORMAT T br OPEN-NEW SHUT 0 FRAMES-OK ! 0 EXIT THEN
  ANY-END 0 ;
: IN-TEMPLATE ( -- again )
  TK @ 0= IF OPEN-TEMPLATE? DUP IF END-TEMPLATE THEN EXIT THEN
  <TAG>? IF
    TAG @ IN-HEAD? IF HEAD-TAG 0 EXIT THEN
    TAG @ DUP T col = IF DROP @COLUMNS ELSE DUP T tr = IF DROP @ROWS ELSE DUP IN{ td th } IF DROP @ROW ELSE
      TABLE-PART? IF @TABLE ELSE @BODY THEN THEN THEN THEN  DUP TEMPLATE! >AS EXIT THEN
  </TAG>? IF TAG @ T template = IF IN-HEAD ELSE 0 THEN EXIT THEN
  REFORMAT TEXT-FLAGS @ PUT-TEXT 0 ;
: IN-BODY  ( -- again )
  TK @ DUP 1 = IF DROP REFORMAT TEXT-FLAGS @ PUT-TEXT BLANK-TEXT? 0= IF 0 FRAMES-OK ! THEN 0 EXIT THEN
  DUP 4 = IF DROP BODY-START 0 EXIT THEN
  5 = IF BODY-END EXIT THEN  #TEMPLATES @ IF IN-TEMPLATE ELSE 0 THEN ;

\ --- in tables ---
: UP-TO-TABLE BEGIN CUR-TAG IN{ #document html table template } 0= WHILE SHUT REPEAT ;
: UP-TO-ROWS  BEGIN CUR-TAG IN{ #document html tbody tfoot thead template } 0= WHILE SHUT REPEAT ;
: UP-TO-ROW   BEGIN CUR-TAG IN{ #document html tr template } 0= WHILE SHUT REPEAT ;
: STRAY    ( -- again ) 1 FOSTER ! IN-BODY 0 FOSTER ! ;   \ what does not belong here
: IN-TABLE ( -- again )
  TK @ 1 = IF CUR-TAG IN{ table tbody template tfoot thead tr } BLANK-TEXT? AND IF 0 PUT-TEXT 0 ELSE STRAY THEN EXIT THEN
  <TAG>? IF TAG @
    DUP T caption = IF DROP UP-TO-TABLE LIMIT-FORMATS OPEN-TAG @CAPTION AS ! 0 EXIT THEN
    DUP T colgroup = IF DROP UP-TO-TABLE OPEN-TAG @COLUMNS AS ! 0 EXIT THEN
    DUP T col = IF DROP UP-TO-TABLE T colgroup OPEN-NEW @COLUMNS >AS EXIT THEN
    DUP TABLE-BODY? IF DROP UP-TO-TABLE OPEN-TAG @ROWS AS ! 0 EXIT THEN
    DUP IN{ td th tr } IF DROP UP-TO-TABLE T tbody OPEN-NEW @ROWS >AS EXIT THEN
    DUP T table = IF IN-TABLE? IF T table SHUT-TO STATE-AGAIN -1 ELSE 0 THEN EXIT THEN
    DUP IN{ style script template } IF DROP HEAD-TAG 0 EXIT THEN
    DUP T input = HIDDEN-INPUT? AND IF DROP LONE-TAG 0 EXIT THEN
    T form = IF FORM-EL @ 0= IF OPEN-TAG #TEMPLATES @ 0= IF CUR FORM-EL ! THEN SHUT THEN 0 EXIT THEN THEN
  </TAG>? IF TAG @
    DUP T table = IF IN-TABLE? IF T table SHUT-TO STATE-AGAIN THEN 0 EXIT THEN
    DUP TABLE-PART? OVER IN{ body html } OR IF DROP 0 EXIT THEN
    T template = IF IN-HEAD EXIT THEN THEN
  TK @ IF STRAY ELSE IN-BODY THEN ;
: IN-CAPTION ( -- again )
  <TAG>? TAG @ TABLE-PART? AND  </TAG>? TAG @ IN{ table caption } AND OR IF
    T caption IN-TABLE? 0= IF 0 EXIT THEN
    0 IMPLIED T caption SHUT-TO DROP-FORMATS @TABLE AS !  </TAG>? TAG @ T caption = AND 0= EXIT THEN
  </TAG>? TAG @ TABLE-PART? TAG @ IN{ body html } OR AND IF 0 EXIT THEN  IN-BODY ;
: IN-COLUMNS ( -- again )
  KEEP-WHITE IF 0 EXIT THEN
  <TAG>? IF TAG @ T html = IF 0 EXIT THEN  TAG @ T col = IF LONE-TAG 0 EXIT THEN
    TAG @ T template = IF HEAD-TAG 0 EXIT THEN THEN
  </TAG>? IF TAG @ T col = IF 0 EXIT THEN  TAG @ T template = IF IN-HEAD EXIT THEN THEN
  TK @ 0= IF IN-BODY EXIT THEN
  CUR-TAG T colgroup = 0= IF 0 EXIT THEN  SHUT @TABLE AS !  </TAG>? TAG @ T colgroup = AND 0= ;
: END-ROWS ( -- ) UP-TO-ROWS SHUT @TABLE AS ! ;
: IN-ROWS  ( -- again )
  <TAG>? IF
    TAG @ T tr = IF UP-TO-ROWS OPEN-TAG @ROW AS ! 0 EXIT THEN
    TAG @ IN{ td th } IF UP-TO-ROWS T tr OPEN-NEW @ROW >AS EXIT THEN THEN
  </TAG>? TAG @ TABLE-BODY? AND IF TAG @ IN-TABLE? IF END-ROWS THEN 0 EXIT THEN
  <TAG>? TAG @ TABLE-PART? AND  </TAG>? TAG @ T table = AND OR IF
    T tbody IN-TABLE? T thead IN-TABLE? OR T tfoot IN-TABLE? OR DUP IF END-ROWS THEN EXIT THEN
  </TAG>? TAG @ TABLE-PART? TAG @ IN{ body html } OR AND IF 0 EXIT THEN  IN-TABLE ;
: END-ROW? ( -- f ) T tr IN-TABLE? DUP IF UP-TO-ROW SHUT @ROWS AS ! THEN ;
: IN-ROW   ( -- again )
  <TAG>? IF
    TAG @ IN{ td th } IF UP-TO-ROW OPEN-TAG @CELL AS ! LIMIT-FORMATS 0 EXIT THEN
    TAG @ TABLE-PART? IF END-ROW? EXIT THEN THEN
  </TAG>? IF
    TAG @ T tr = IF END-ROW? DROP 0 EXIT THEN
    TAG @ T table = IF END-ROW? EXIT THEN
    TAG @ TABLE-BODY? IF TAG @ IN-TABLE? IF END-ROW? ELSE 0 THEN EXIT THEN
    TAG @ TABLE-PART? TAG @ IN{ body html } OR IF 0 EXIT THEN THEN  IN-TABLE ;
: END-CELL ( -- ) 0 IMPLIED BEGIN CUR-TAG IN{ #document html td th } SHUT UNTIL DROP-FORMATS @ROW AS ! ;
: IN-CELL  ( -- again )
  </TAG>? IF TAG @
    DUP IN{ td th } IF DUP IN-TABLE? IF DUP IMPLIED SHUT-TO DROP-FORMATS @ROW AS ! ELSE DROP THEN 0 EXIT THEN
    DUP IN{ body caption col colgroup html } IF DROP 0 EXIT THEN
    DUP TABLE-PART? OVER T table = OR IF IN-TABLE? DUP IF END-CELL THEN EXIT THEN DROP THEN
  <TAG>? TAG @ TABLE-PART? AND IF T td IN-TABLE? T th IN-TABLE? OR DUP IF END-CELL THEN EXIT THEN  IN-BODY ;

\ --- after the body, and framesets ---
: PAST-BODY ( -- again )
  TK @ 0= IF IN-BODY EXIT THEN  TK @ 1 = BLANK-TEXT? AND IF IN-BODY EXIT THEN
  <TAG>? TAG @ T html = AND IF 0 EXIT THEN
  </TAG>? TAG @ T html = AND AS @ @PAST-BODY = AND IF @END AS ! 0 EXIT THEN  @BODY >AS ;
: FRAME-TEXT ( -- ) \ only its blanks
  BEGIN TOK @ TXT> @ < WHILE KEEP-WHITE DROP 1 TOK +! REPEAT ;
: IN-FRAMES ( -- again )
  TK @ 1 = IF FRAME-TEXT 0 EXIT THEN
  <TAG>? IF TAG @ DUP T noframes = IF HEAD-TAG THEN  AS @ @FRAMES = IF
    DUP T frameset = IF OPEN-TAG THEN  DUP T frame = IF LONE-TAG THEN THEN DROP 0 EXIT THEN
  </TAG>? IF
    AS @ @FRAMES = TAG @ T frameset = AND IF SHUT CUR-TAG T frameset = 0= IF @PAST-FRAMES AS ! THEN THEN
    AS @ @PAST-FRAMES = TAG @ T html = AND IF @END-FRAMES AS ! THEN THEN 0 ;
CREATE STATE-WORDS  ' IN-START , ' IN-HTML , ' BEFORE-HEAD , ' IN-HEAD , ' IN-NOSCRIPT , ' PAST-HEAD , ' IN-BODY ,
  ' IN-TEXT , ' IN-TABLE , ' IN-CAPTION , ' IN-COLUMNS , ' IN-ROWS , ' IN-ROW , ' IN-CELL , ' IN-TEMPLATE ,
  ' PAST-BODY , ' IN-FRAMES , ' IN-FRAMES , ' PAST-BODY , ' IN-FRAMES ,
: BY-STATE ( -- again ) AS @ 4 * STATE-WORDS + @ EXECUTE ;

\ --- svg and math ---
: HTML-INSIDE? ( node -- f ) \ a foreign element that has HTML in it
  DUP C@ IN{ foreignobject desc } IF DROP -1 EXIT THEN
  DUP C@ T annotation-xml = 0= IF DROP 0 EXIT THEN
  4 + @ S" encoding" ATTR-AT 0= IF 0 EXIT THEN
  2DUP 9 = IF S" text/html" SAME? ELSE DROP 0 THEN >R
  15 = IF S" application/xhtml+xml" SAME? ELSE DROP 0 THEN R> OR ;
: MATH-TEXT? ( node -- f ) C@ IN{ mi mo mn ms mtext } ;
: FOREIGN? ( -- f ) \ is the token for IN-FOREIGN?
  IN-FOREIGN? @ 0= TK @ 0= OR IF 0 EXIT THEN
  TK @ 1 = <TAG>? OR IF
    CUR HTML-INSIDE? IF 0 EXIT THEN
    CUR MATH-TEXT? <TAG>? TAG-CODE @ IN{ mglyph malignmark } AND 0= AND IF 0 EXIT THEN
    CUR-TAG T annotation-xml = <TAG>? AND TAG @ T svg = AND IF 0 EXIT THEN THEN -1 ;
: BREAKS-OUT? ( -- f )
  </TAG>? IF TAG @ IN{ br p } EXIT THEN
  TAG @ IN{ b big blockquote body br center code dd div dl dt em embed h1 h2 h3 h4 h5 h6 head hr i img li listing
    menu meta nobr ol p pre ruby s small span strong strike sub sup table tt u ul var } IF -1 EXIT THEN
  TAG @ T font = IF TOK @ DUP S" color" ATTR-AT DUP IF NIP NIP THEN SWAP
    DUP S" face" ATTR-AT DUP IF NIP NIP THEN SWAP  S" size" ATTR-AT DUP IF NIP NIP THEN OR OR ELSE 0 THEN ;
: FOREIGN-END ( -- again )
  #OPEN @ BEGIN 1- DUP OPEN@  DUP 1+ C@ 18 AND 0= IF 2DROP BY-STATE EXIT THEN
    4 + @ NAME-AT TN# @ = IF TN @ TN# @ SAME? ELSE DROP 0 THEN UNTIL  SHUT-AT 0 ;
: IN-FOREIGN ( -- again )
  TK @ 1 = IF TEXT-FLAGS @ PUT-TEXT BLANK-TEXT? 0= IF 0 FRAMES-OK ! THEN 0 EXIT THEN
  BREAKS-OUT? IF
    BEGIN CUR 1+ C@ 18 AND 0= CUR HTML-INSIDE? OR CUR MATH-TEXT? OR 0= WHILE SHUT REPEAT BY-STATE EXIT THEN
  </TAG>? IF FOREIGN-END ELSE CUR 1+ C@ 18 AND PUT-FOREIGN 0 THEN ;

\ --- doctype: those with old names make a page behave as before the standards ---
: QUOTED   ( a -- a' ) \ sets AV and AV#; AV is 0 if there is no quoted text
  0 AV ! 0 AV# !  PAST-WHITE  DUP C> DUP 22 = OVER 27 = OR IF
    SWAP 1+ DUP AV ! BEGIN 2DUP C> DUP 3E = >R = R> OR 0= WHILE 1+ REPEAT NIP
    DUP AV @ - AV# !  DUP C> 3E = 0= IF 1+ THEN ELSE DROP THEN ;
VARIABLE PUB   VARIABLE PUB#   VARIABLE SYST   VARIABLE SYST#
: DOCTYPE-AT ( a -- name u ) \ and PUB and SYST
  0 PUB ! 0 PUB# ! 0 SYST ! 0 SYST# !
  9 + PAST-WHITE DUP BEGIN DUP C> DUP WHITE? SWAP 3E = OR 0= WHILE 1+ REPEAT
  DUP PAST-WHITE
  DUP S" public" STARTS? IF 6 + QUOTED AV @ PUB ! AV# @ PUB# ! PUB @ IF QUOTED AV @ SYST ! AV# @ SYST# ! THEN
  ELSE DUP S" system" STARTS? IF 6 + QUOTED AV @ SYST ! AV# @ SYST# ! THEN THEN DROP OVER - ;
: PUB?     ( a u -- f ) DUP PUB# @ > IF 2DROP 0 ELSE PUB @ SWAP SAME? THEN ;
: OLD-PAGE? ( name u -- f )
  4 = IF S" html" SAME? ELSE DROP 0 THEN 0= IF -1 EXIT THEN
  S" -//W3C//DTD HTML 3" PUB? S" -//W3C//DTD HTML 4.0 T" PUB? OR S" -//W3C//DTD HTML 4.0 F" PUB? OR
  S" -//IETF//DTD HTML" PUB? OR S" -//Netscape" PUB? OR S" -//W3C//DTD W3 HTML" PUB? OR S" html" PUB? PUB# @ 4 = AND OR
  S" -//W3C//DTD HTML 4.01 T" PUB? S" -//W3C//DTD HTML 4.01 F" PUB? OR SYST @ 0= AND OR
  SYST# @ 3A = IF SYST @ S" http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd" SAME? OR THEN ;

\ --- all of it ---
: ONE-STEP ( -- again )
  TK @ 2 = IF
    TOK @ 0 T #comment NEW-NODE  IN-FOREIGN? @ IF CUR APPEND 0 EXIT THEN  AS @ DUP @PAST-BODY = IF DROP 1 OPEN@ ELSE
      DUP @END = SWAP @END-FRAMES = OR IF ROOT-NODE @ ELSE CUR THEN THEN APPEND 0 EXIT THEN
  TK @ 3 = IF AS @ @START = IF
    TOK @ 0 T #doctype NEW-NODE ROOT-NODE @ APPEND  TOK @ DOCTYPE-AT OLD-PAGE? QUIRKS !  @HTML AS ! THEN 0 EXIT THEN
  FOREIGN? IF IN-FOREIGN ELSE BY-STATE THEN ;
: BUILD    ( -- )
  BEGIN BREATH  CUR 1+ C@ 18 AND IN-FOREIGN? !  TOKEN
    40 BEGIN 1- DUP IF ONE-STEP ELSE 0 THEN WHILE CUR 1+ C@ 18 AND IN-FOREIGN? ! REPEAT DROP  TK @ 0= UNTIL ;
VARIABLE OUT
: RECORD   ( node -- ) \ the next one of 12 bytes; >PREV becomes its address, skip: just itself
  OUT @ OVER >PREV !  DUP C@ OVER 1+ C@ 7F AND 8 LSHIFT OR OUT @ !  4 + @ OUT @ 4 + !
  1 #NODES +!  #NODES @ OUT @ 8 + !  C OUT +! ;
: FLATTEN  ( -- ) \ in the order of the page, behind the links
  0 #NODES !  NEW> @ OUT !  0 ROOT-NODE @              ( depth node )
  BEGIN BREATH  DUP RECORD  DUP >FIRST @ ?DUP IF NIP SWAP 1+ SWAP ELSE
    BEGIN DUP ROOT-NODE @ = IF 0 ELSE DUP >NEXT @ 0= THEN WHILE
      >UP @ SWAP 1- SWAP
      OVER DEEPEST < IF #NODES @ OVER >PREV @ 8 + ! THEN REPEAT
    DUP ROOT-NODE @ = IF 2DROP EXIT THEN  >NEXT @ THEN AGAIN ;
: CELLS> ( from to bytes -- )
  >R 2DUP OR R> SWAP 3 AND 0= BROWSER-RAM 0= 0= AND IF -4 AND RAM-MOVE EXIT THEN
  2 RSHIFT FOR OVER @ OVER ! 4 + SWAP 4 + SWAP NEXT 2DROP ;
: TREE-FROM ( a u at end -- ) \ of that text, with this room
  OVER - 28 U/MOD NIP 1C * OVER + NEW-END !  DUP NODES ! NEW> !  OVER + TXT-END !  TXT> !
  0 #OPEN ! 0 #FORMATS ! 0 #TEMPLATES ! 0 FOSTER ! 0 HEAD-EL ! 0 FORM-EL ! 0 RAW-TAG ! 1 FRAMES-OK ! 0 CONTEXT ! 0 IN-TEMPLATE? !
  @START AS !
  0 0 T #document NEW-NODE DUP ROOT-NODE ! OPENS ! 1 #OPEN ! ;
VARIABLE PLAIN   0 PLAIN !         \ set: the text is no HTML, to be shown as it is
: PARSE    ( a u -- )
  OVER-NOW  1 #TREES +! #TREES @ TREE# !  0 HANDLES !  0 QUIRKS !  0 EXTRA !
  WEB> @ 3 + -4 AND  WEB-END OVER - 280 < IF S" NO ROOM FOR A PAGE" ERROR THEN  WEB-END TREE-FROM
  TXT> @ C> EF = IF TXT> @ 1+ C> BB = IF 3 TXT> +! THEN THEN        \ a mark for UTF-8
  PLAIN @ IF T html OPEN-NEW T head OPEN-NEW SHUT T body OPEN-NEW T pre OPEN-NEW
    T plaintext RAW-TAG ! 1 RAW-FLAGS ! @BODY AS ! THEN
  ['] BUILD CATCH ?FULL  0 UNMADE !
  FLATTEN  NEW> @ NODES @ #NODES @ C * CELLS> ;
CREATE NO-TAG 3C C, 78 C, 3E C, 0 C,
: CONTEXT-OF ( tag -- state ) \ what the text in such an element is read as
  DUP IN{ title textarea style xmp iframe noembed noframes script plaintext } IF
    IN{ title textarea } 1+ RAW-FLAGS !  T plaintext RAW-TAG !  @BODY EXIT THEN
  DUP T template = IF DROP 1 #TEMPLATES ! 1 IN-TEMPLATE? ! @TEMPLATE DUP TEMPLATE! EXIT THEN
  DUP T html = IF DROP @HEAD EXIT THEN
  DUP IN{ head td th } IF DROP 0 ELSE STATE-OF THEN  ?DUP 0= IF @BODY THEN ;
: FRAGMENT ( a u tag flags from to -- first ) \ innerHTML of such an element: another tree there; what belongs in it starts with that node
  -1 UNPAUSED !  >R >R ROT >R ROT R> R> R> TREE-FROM  T html OPEN-NEW                          ( tag flags )
  ?DUP IF NO-TAG SWAP ROT NEW-NODE PUT-OPEN @BODY ELSE CONTEXT-OF THEN  DUP CONTEXT ! AS !
  ['] BUILD CATCH  0 UNPAUSED !  ?FULL  FLATTEN  NEW> @ NODES @ #NODES @ C * CELLS>
  2  #NODES @ 2 > IF 2 PLACE-OF NO-TAG = IF 1+ THEN THEN ;

\ --- characters: UTF-8, and what starts with & ---
: ENTITY,  ( a u code -- ) >R DUP C, S, R> DUP C, 8 RSHIFT C, ;
: FROM:    ( code "names ;" -- ) \ one code after the other
  BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE ROT DUP >R ENTITY, R> 1+ REPEAT 2DROP DROP ;
: PAIRS:   ( "name code .. ;" -- ) BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE PARSE-NAME NUMBER DROP ENTITY, REPEAT 2DROP ;
CREATE ENTITIES                    \ length, name, code in 2 bytes; the likely ones first
PAIRS: amp 26 lt 3C gt 3E quot 22 nbsp A0 apos 27 mdash 2014 ndash 2013 rsquo 2019 lsquo 2018 ldquo 201C rdquo 201D
  hellip 2026 bull 2022 AMP 26 LT 3C GT 3E QUOT 22 COPY A9 REG AE ;
A0 FROM: nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr
  deg plusmn sup2 sup3 acute micro para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest
  Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave Iacute Icirc Iuml
  ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml Yacute THORN szlig
  agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave iacute icirc iuml
  eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml yacute thorn yuml ;
391 FROM: Alpha Beta Gamma Delta Epsilon Zeta Eta Theta Iota Kappa Lambda Mu Nu Xi Omicron Pi Rho ;
3A3 FROM: Sigma Tau Upsilon Phi Chi Psi Omega ;
3B1 FROM: alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigmaf sigma
  tau upsilon phi chi psi omega ;
2190 FROM: larr uarr rarr darr harr ;
21D0 FROM: lArr uArr rArr dArr hArr ;
PAIRS: num 23 excl 21 dollar 24 percnt 25 lpar 28 rpar 29 ast 2A plus 2B comma 2C period 2E sol 2F colon 3A semi 3B
  equals 3D quest 3F commat 40 lsqb 5B bsol 5C rsqb 5D lowbar 5F grave 60 lcub 7B verbar 7C rcub 7D Tab 9 NewLine A
  OElig 152 oelig 153 Scaron 160 scaron 161 Yuml 178 fnof 192 circ 2C6 tilde 2DC thetasym 3D1 upsih 3D2 piv 3D6
  ensp 2002 emsp 2003 thinsp 2009 zwnj 200C zwj 200D lrm 200E rlm 200F sbquo 201A bdquo 201E dagger 2020 Dagger 2021
  permil 2030 prime 2032 Prime 2033 lsaquo 2039 rsaquo 203A oline 203E frasl 2044 euro 20AC image 2111 weierp 2118
  real 211C trade 2122 alefsym 2135 crarr 21B5 forall 2200 part 2202 exist 2203 empty 2205 nabla 2207 isin 2208
  notin 2209 ni 220B prod 220F sum 2211 minus 2212 lowast 2217 radic 221A prop 221D infin 221E ang 2220 and 2227
  or 2228 cap 2229 cup 222A int 222B there4 2234 sim 223C cong 2245 asymp 2248 ne 2260 equiv 2261 le 2264 ge 2265
  sub 2282 sup 2283 nsub 2284 sube 2286 supe 2287 oplus 2295 otimes 2297 perp 22A5 sdot 22C5 lceil 2308 rceil 2309
  lfloor 230A rfloor 230B lang 27E8 rang 27E9 loz 25CA spades 2660 clubs 2663 hearts 2665 diams 2666 check 2713 ;
0 C, ALIGN
: OLD:     BEGIN PARSE-NAME OVER C@ 3B = 0= WHILE NUMBER DROP DUP C, 8 RSHIFT C, REPEAT 2DROP ;
CREATE OLD-CODES                   \ 80 to 9F in pages from Windows, 2 bytes each
OLD: 20AC 81 201A 192 201E 2026 2020 2021 2C6 2030 160 2039 152 8D 17D 8F 90 2018 2019 201C 201D 2022 2013 2014 2DC
  2122 161 203A 153 9D 17E 178 ;
: OLD-CODE ( c -- c' ) DUP 80 A0 WITHIN IF 80 - 2* OLD-CODES + W@ THEN ;
: EXACT?   ( a a u -- f ) FOR OVER C@ OVER C@ = 0= IF R> DROP 2DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
: NAMED    ( a u -- code | 0 )
  NM# ! NM !  ENTITIES BEGIN COUNT DUP WHILE                        ( name u )
    DUP NM# @ = IF OVER NM @ NM# @ EXACT? IF + W@ EXIT THEN THEN + 2 + REPEAT 2DROP 0 ;
VARIABLE STOP                      \ the end of what is being decoded
VARIABLE HOW                       \ 1: as it is, no &; 2: the value of an attribute
: AT@      ( a -- c ) DUP STOP @ < IF C@ ELSE DROP 0 THEN ;
: DIGIT-OF ( c -- n ) \ FF: none
  UPC 30 - DUP A U< IF EXIT THEN  7 - DUP A 10 WITHIN 0= IF DROP FF THEN ;
: CODE-OK  ( n -- c ) OLD-CODE DUP 0= OVER D800 E000 WITHIN OR OVER 10FFFF > OR IF DROP FFFD THEN ;
: NUMBERED ( a -- a' c | a 0 ) \ at the #
  DUP 1+ DUP AT@ UPC 58 = IF 1+ 10 ELSE A THEN >R        ( a a' )
  DUP AT@ DIGIT-OF R@ < 0= IF R> 2DROP 0 EXIT THEN  NIP 0
  BEGIN OVER AT@ DIGIT-OF DUP R@ < WHILE SWAP R@ * + 110000 MIN SWAP 1+ SWAP REPEAT DROP R> DROP
  OVER AT@ 3B = IF SWAP 1+ SWAP THEN CODE-OK ;
: ALNUM?   ( c -- f ) DUP LETTER? SWAP 30 3A WITHIN OR ;
: OLD-NAME? ( code -- f ) \ it may end without a ;
  DUP A0 100 WITHIN OVER 26 = OR OVER 22 = OR OVER 3C = OR SWAP 3E = OR ;
: ENTITY   ( a -- a' c ) \ at the &, which stays if it is nothing else
  1+ DUP AT@ 23 = IF NUMBERED DUP 0= IF DROP 26 THEN EXIT THEN
  0 BEGIN 2DUP + AT@ ALNUM? OVER 20 < AND WHILE 1+ REPEAT           ( a u )
  BEGIN DUP WHILE
    2DUP NAMED ?DUP IF                                              ( a u code )
      >R 2DUP + AT@  DUP 3B = IF DROP + 1+ R> EXIT THEN
      DUP ALNUM? SWAP 3D = OR HOW @ 2 AND AND 0= R@ OLD-NAME? AND IF + R> EXIT THEN  R> DROP THEN
    1- REPEAT DROP 26 ;
VARIABLE FIRST-AT
: UTF      ( a -- a' c ) \ what is no UTF-8 is taken for a letter of old pages
  DUP FIRST-AT !  COUNT                                             ( a' c )
  DUP C2 F5 WITHIN 0= IF OLD-CODE EXIT THEN
  DUP E0 < IF 1F AND 1 ELSE DUP F0 < IF F AND 2 ELSE 7 AND 3 THEN THEN
  FOR OVER AT@ DUP C0 AND 80 = 0= IF R> 2DROP 2DROP FIRST-AT @ COUNT OLD-CODE EXIT THEN
    3F AND SWAP 6 LSHIFT OR SWAP 1+ SWAP NEXT ;
: CHAR+    ( a -- a' c ) \ the next character; 0 is one that does not count
  DUP C@
  DUP 26 = HOW @ 1 AND 0= AND IF DROP ENTITY EXIT THEN
  DUP 7F > IF DROP UTF EXIT THEN
  DUP 0= IF HOW @ 1 AND NEGATE FFFD AND OR THEN
  SWAP 1+ SWAP  DUP D = IF DROP DUP AT@ A = IF 1+ THEN A THEN ;
: UTF,     ( c xt -- ) \ each of its bytes to xt ( c -- )
  OVER 80 < IF EXECUTE EXIT THEN
  >R  DUP 800 < IF DUP 6 RSHIFT C0 OR R@ EXECUTE ELSE
    DUP 10000 < IF DUP C RSHIFT E0 OR R@ EXECUTE ELSE
      DUP 12 RSHIFT F0 OR R@ EXECUTE  DUP C RSHIFT 3F AND 80 OR R@ EXECUTE THEN
    DUP 6 RSHIFT 3F AND 80 OR R@ EXECUTE THEN  3F AND 80 OR R> EXECUTE ;
: EMIT-UTF ( c -- ) ['] EMIT UTF, ;
: DECODED  ( a u how xt -- ) \ each character to xt ( c -- )
  >R HOW !  OVER + STOP !  BEGIN DUP STOP @ < WHILE CHAR+ ?DUP IF R@ EXECUTE THEN REPEAT DROP R> DROP ;

\ --- asking the tree ---
: TEXT-AT  ( place flags -- a u ) \ the text of a text, as it is in the page
  OVER 0= IF 2DROP 0 0 EXIT THEN  DUP 60 AND IF DROP DUP 4 + SWAP @ EXIT THEN  OVER SWAP
  DUP 4 AND IF DROP S" ]]>" TO-STRING ELSE 2 AND IF PAST-WHITE ELSE 1+ 3C TO-CHAR THEN THEN OVER - ;
: TEXT-OF  ( n -- a u ) DUP PLACE-OF SWAP FLAGS-OF TEXT-AT ;
: FOR-TEXT ( n xt -- ) >R DUP TEXT-OF ROT FLAGS-OF 1 AND R> DECODED ;   \ xt for each character
: FOREIGN-NODE? ( n -- f ) FLAGS-OF 18 AND ;
: NAME-OF  ( n -- a u )
  DUP TAG-OF FF = OVER FOREIGN-NODE? OR IF PLACE-OF NAME-AT ELSE TAG-OF TAG-NAME THEN ;
: TAG?     ( n -- f ) \ an element with a tag in the text?
  DUP TAG-OF 3 > SWAP PLACE-OF AND 0= 0= ;
: ATTR-OF  ( n name u -- value u -1 | 0 ) \ the value is not decoded
  >R >R DUP TAG? IF PLACE-OF R> R> ATTR-AT ELSE DROP R> R> 2DROP 0 THEN ;
: .ATTR    ( n name u -- ) ATTR-OF IF 2 ['] EMIT-UTF DECODED THEN ;
: UNSEEN?  ( n -- f ) TAG-OF IN{ script style template noframes noembed iframe } ;
: .TEXT    ( n -- ) \ of all texts in it, as they are
  DUP NEXT-OF SWAP BEGIN 2DUP > WHILE
    DUP TAG-OF T #text = IF DUP ['] EMIT-UTF FOR-TEXT THEN
    DUP UNSEEN? IF NEXT-OF ELSE 1+ THEN REPEAT 2DROP ;
: .HREF    ( n -- ) S" href" .ATTR CR ;

\ --- the tree as text, as in html5lib-tests ---
CREATE UPTO DEEPEST 4 + 4 * ALLOT   VARIABLE DEEP       \ where those end that we are in
: LOW      ( c -- c ) DUP 41 5B WITHIN 20 AND + ;
: .LOW     ( a u -- ) FOR COUNT LOW EMIT NEXT DROP ;
: .QUOTED  ( a u how -- ) 22 EMIT ['] EMIT-UTF DECODED 22 EMIT ;
: INDENTED ( -- ) ." | " DEEP @ 1- 2* SPACES ;
: .ATTRS   ( n -- )
  PLACE-OF DUP 0= IF DROP EXIT THEN
  DUP NAME-AT + BEGIN ATTR+ WHILE                       ( place next )
    OVER AN @ AN# @ AV @ >R ATTR-AT IF DROP R@ = IF     \ of two with the same name the first counts
      INDENTED ."   " AN @ AN# @ .LOW ." =" AV @ AV# @ 2 .QUOTED CR THEN THEN R> DROP
  REPEAT 2DROP ;
: .DOCTYPE ( n -- )
  ." <!DOCTYPE " PLACE-OF DOCTYPE-AT .LOW
  PUB @ SYST @ OR IF SPACE PUB @ PUB# @ 1 .QUOTED SPACE SYST @ SYST# @ 1 .QUOTED THEN ." >" CR ;
: .NODE    ( n -- )
  INDENTED  DUP TAG-OF
  DUP T #comment = IF DROP ." <!-- " DUP FLAGS-OF 20 AND IF TEXT-OF ELSE PLACE-OF COMMENT-AT DROP THEN 1 ['] EMIT-UTF DECODED ."  -->" CR EXIT THEN
  T #doctype = IF .DOCTYPE EXIT THEN
  ." <" DUP FOREIGN-NODE? DUP 8 = IF ." svg " THEN 10 = IF ." math " THEN  DUP NAME-OF .LOW ." >" CR  .ATTRS ;
: .TEXTS   ( n -- n' ) \ neighbours are one text
  INDENTED 22 EMIT  BEGIN DUP ['] EMIT-UTF FOR-TEXT  1+
    DUP DEEP @ 4 * UPTO + @ < IF DUP TAG-OF T #text = ELSE 0 THEN 0= UNTIL  22 EMIT CR ;
: .TREE    ( -- )
  #NODES @ UPTO 4 + !  1 DEEP !  1
  BEGIN BEGIN DUP DEEP @ 4 * UPTO + @ < 0= DEEP @ AND WHILE -1 DEEP +! REPEAT  DEEP @ WHILE
    DUP TAG-OF T #text = IF .TEXTS ELSE DUP .NODE  DUP NEXT-OF 1 DEEP +! DEEP @ 4 * UPTO + !  1+ THEN
  REPEAT DROP ;

\ --- SELECT: names, #id, .class, [name] and [name=value]; a blank: somewhere inside ---
\ For each part of it we keep how far the last fitting element goes: whoever comes before that is inside
CREATE SELECTOR 100 ALLOT
CREATE PARTS 100 ALLOT   VARIABLE #PARTS \ each: tag (0: any), name and length, the rest and length, how far
: PART     ( i -- a ) 18 * PARTS + ;
: MARK?    ( c -- f ) DUP 23 = OVER 2E = OR SWAP 5B = OR ;
: PART,    ( a u -- )
  #PARTS @ 9 > IF 2DROP EXIT THEN
  #PARTS @ PART >R  1 #PARTS +!
  2DUP BEGIN DUP IF OVER C@ MARK? 0= ELSE 0 THEN WHILE STEP REPEAT   ( a u rest u )
  DUP R@ 10 + ! SWAP R@ C + !  -
  DUP IF OVER C@ 2A = IF DROP 0 THEN THEN                            \ *
  DUP IF 2DUP >TAG ELSE 0 THEN R@ !  R@ 8 + ! R> 4 + ! ;
: SELECT   ( a u -- )
  100 MIN >R SELECTOR R@ RAM-MOVE  SELECTOR R>  0 #PARTS !
  BEGIN BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT DUP WHILE
    2DUP BEGIN DUP IF OVER C@ WHITE? 0= ELSE 0 THEN WHILE STEP REPEAT   ( a u rest u )
    >R ROT ROT R@ - ( rest a u ) PART, R>
  REPEAT 2DROP ;
: WORD-IN? ( list u a u -- f ) \ is it one of the words of the list?
  NM# ! NM !  BEGIN DUP WHILE
    0 BEGIN 2DUP > IF >R OVER R@ + C@ R> SWAP WHITE? 0= ELSE 0 THEN WHILE 1+ REPEAT    ( a u n )
    DUP NM# @ = IF >R OVER NM @ NM# @ SAME? R> SWAP IF 2DROP DROP -1 EXIT THEN THEN
    1+ OVER MIN DUP >R - SWAP R> + SWAP REPEAT 2DROP 0 ;
VARIABLE MORE   VARIABLE MORE-END
\ The prompt selector uses the same case folding as WORD-IN?. No spaces
\ inside a bracket. Attribute values are matched as written in the source.
VARIABLE BRACKET-NAME VARIABLE BRACKET-END
: UP-TO-MARK ( a c -- end ) >R
  BEGIN DUP BRACKET-END @ < IF DUP C@ R@ = 0= ELSE 0 THEN WHILE 1+ REPEAT R> DROP ;
: BRACKET? ( n -- f )
  MORE-END @ BRACKET-END ! MORE @ 1+ DUP BRACKET-NAME ! 5D UP-TO-MARK
  DUP MORE-END @ = IF 2DROP 0 EXIT THEN DUP 1+ MORE ! BRACKET-END !
  BRACKET-NAME @ DUP 3D UP-TO-MARK DUP >R OVER - DUP 0= IF R> 2DROP 2DROP 0 EXIT THEN
  ATTR-OF 0= IF R> DROP 0 EXIT THEN
  R> DUP BRACKET-END @ = IF DROP 2DROP -1 EXIT THEN
  1+ BRACKET-END @ OVER - DUP 2 < 0= IF
    OVER C@ DUP 22 = OVER 27 = OR IF BRACKET-END @ 1- C@ = IF 2 - SWAP 1+ SWAP THEN ELSE DROP THEN THEN
  ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: MARKS?   ( n a u -- f ) \ does it have this #id and these .classes?
  OVER + MORE-END ! MORE !
  BEGIN MORE @ MORE-END @ < WHILE
    MORE @ C@ 5B = IF DUP BRACKET? 0= IF DROP 0 EXIT THEN ELSE
    MORE @ DUP C@ SWAP 1+ DUP BEGIN DUP MORE-END @ < IF DUP C@ MARK? 0= ELSE 0 THEN WHILE 1+ REPEAT
    DUP MORE ! OVER - >R >R                              ( n mark )
    OVER SWAP 23 = IF S" id" ELSE S" class" THEN ATTR-OF 0= IF R> R> 2DROP DROP 0 EXIT THEN
    R> R> WORD-IN? 0= IF DROP 0 EXIT THEN THEN
  REPEAT DROP -1 ;
: FITS?    ( n i -- f ) \ by itself
  PART >R  DUP TAG-OF 4 < IF R> 2DROP 0 EXIT THEN
  R@ @ IF
    DUP TAG-OF R@ @ = 0=  OVER TAG-OF FF = 0= AND  OVER FOREIGN-NODE? 0= AND IF R> 2DROP 0 EXIT THEN
    DUP NAME-OF R@ 8 + @ = IF R@ 4 + @ R@ 8 + @ SAME? ELSE DROP 0 THEN 0= IF R> 2DROP 0 EXIT THEN THEN
  R@ C + @ R> 10 + @ MARKS? ;
: CHOSEN?  ( n -- f ) \ asked of one node after the other
  0 #PARTS @ FOR                                        ( n f )
    OVER R@ 1- DUP IF 1- PART 14 + @ < ELSE 2DROP -1 THEN
    IF OVER R@ 1- FITS? IF
      R@ #PARTS @ = IF DROP -1 ELSE OVER NEXT-OF R@ 1- PART 14 + DUP @ ROT MAX SWAP ! THEN THEN THEN
  NEXT NIP ;
: NEXT-ONE ( n -- n' | 0 ) \ the next chosen one after n
  BEGIN 1+ DUP #NODES @ < WHILE DUP CHOSEN? IF EXIT THEN REPEAT DROP 0 ;
: FIRST    ( -- n | 0 ) #PARTS @ FOR 0 R@ 1- PART 14 + ! NEXT  0 NEXT-ONE ;
: FOR-EACH ( xt -- ) >R FIRST BEGIN DUP WHILE R> 2DUP >R >R EXECUTE R> NEXT-ONE REPEAT DROP R> DROP ;
NATIVE-OFF
: EACH     ( "word" -- ) ' FOR-EACH ;       \ word ( n -- ) for each chosen node
0 OF-PAGE !
DECIMAL
