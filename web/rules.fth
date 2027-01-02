\ rules.fth: the second half of css.fth: selectors, @media, and which settings count for which node. Needs css.fth.
HEX
-1 OF-PAGE !
NATIVE-ON
\ --- selectors, each part as bytes: 1 tag, 2 id, 3 class: a hash; 4 attribute: how, length, name, length, value;
\ 5 first-child and the like; 6 nth-child: a, b; 7 not: one more; 8 is: choices, each 1, its parts, 0; 9 as 6, but first how:
\ 1 counted from the end, 2 only those of its kind; 0 the end. Then, for the part before it:
\ 0 no more, 1 somewhere above, 2 just above, 3 just before, 4 somewhere before. The last part comes first ---
CREATE SBUF 800 ALLOT   VARIABLE SB>     \ the parts as they are read
CREATE SPARTS 44 ALLOT   CREATE JOINTS 10 ALLOT   VARIABLE #SPARTS
VARIABLE K-ID   VARIABLE K-CLASS   VARIABLE K-TAG   VARIABLE WEIGHT#
VARIABLE K-MADE                    \ 1 ::before, 2 ::after
0 OF-PAGE !
CREATE NAMED-BY 4000 ALLOT         \ does a selector name a class, id or attribute with such a hash? 1 there is [name], 2 one of TESTS, 4 the value itself counts
CREATE TESTS 200 ALLOT             \ 8 bytes for each different [name=value]: hash of the name, where a copy of the selector is
VARIABLE #TESTS   41 #TESTS !      \ 41: no more of them, STYLES is done
VARIABLE NAMED-FOR   0 NAMED-FOR ! \ in the sheets of this tree, by TREE#
-1 OF-PAGE !
: +NAMED   ( bits hash -- ) 3FFF AND NAMED-BY + DUP C@ ROT OR SWAP C! ;
: NAMES    ( hash -- ) 4 SWAP +NAMED ;
: AS-ATTR  ( hash -- hash ) 1555 XOR ;                      \ so that .title and title= are two things
: NAMED?   ( hash -- f ) 3FFF AND NAMED-BY + C@ ;
: S8,      ( c -- ) SB> @ C! 1 SB> +! ;
: S32,     ( n -- ) SB> @ ! 4 SB> +! ;
: STEXT,   ( a u -- ) FF MIN DUP S8, FOR COUNT S8, NEXT DROP ;
: A-NAME   ( -- hash -1 | 0 ) IDENT DUP IF NAME-HASH -1 ELSE 2DROP 0 THEN ;
: TEST,    ( hash a -- ) \ from a up to SB>: how, name, value
  SB> @ OVER -  #TESTS @ FOR TESTS R@ 1- 8 * + 4 + @ >R 2DUP R> SWAP SAME? IF R> 2DROP DROP 2 SWAP AS-ATTR +NAMED EXIT THEN NEXT
  #TESTS @ 3F > IF 2DROP AS-ATTR NAMES EXIT THEN  DUP ROOM?  ROT DUP 2 SWAP AS-ATTR +NAMED                              ( a u hash )
  #TESTS @ 8 * TESTS +  1 #TESTS +!  LAID> @ OVER 4 + !  !  FOR COUNT B, NEXT DROP ;
: ATTRIBUTE ( -- f ) \ [name^=value]
  P+ PAST-BLANKS  4 S8, SB> @ 0 S8,  IDENT DUP 0= IF 2DROP DROP 0 EXIT THEN 2DUP LOW-HASH DUP >R 1 SWAP AS-ATTR +NAMED STEXT,  40 WEIGHT# +!
  PAST-BLANKS P@ DUP 3D = 0= OVER 5D = 0= AND IF P+ THEN                           ( how c )
  DUP 5D = IF 2DROP P+ 0 S8, R> DROP -1 EXIT THEN  OVER C!  ( how )
  P@ 3D = 0= IF R> 2DROP 0 EXIT THEN P+ PAST-BLANKS
  P@ DUP 22 = SWAP 27 = OR IF P> @ 1+ PAST-STRING P> @ OVER - 1- 0 MAX ELSE IDENT THEN STEXT,  R> SWAP TEST,
  S" ]" TO-ONE P@ DUP IF P+ THEN ;
: NTH      ( -- ) \ 2n+1, odd, 3
  P@ LOW 6F = IF 2 1 ELSE P@ LOW 65 = IF 2 0 ELSE
    P@ 2D = DUP IF P+ THEN  P@ 2B = IF P+ THEN  P@ 30 - A U< IF 0 DIGITS-IN ELSE 1 THEN  SWAP IF NEGATE THEN
    P@ LOW 6E = IF P+ PAST-BLANKS P@ 2D = P@ 2B = IF P+ THEN DUP IF P+ THEN PAST-BLANKS 0 DIGITS-IN SWAP IF NEGATE THEN
      ELSE 0 SWAP THEN THEN THEN  SWAP S32, S32, ;
: OF-TYPE  ( how a b -- ) ROT 9 S8, S8, SWAP S32, S32, ;
VARIABLE 'SIMPLE
: ANY-OF   ( weigh? -- f ) \ :is( and :where(, what is in them: for each choice 1, all of it, 0
  WEIGHT# @ K-ID @ K-CLASS @ K-TAG @  8 S8,
  BEGIN 1 S8,
    BEGIN 'SIMPLE @ NESTED 0= IF 2DROP 2DROP DROP 0 EXIT THEN P@ S" .#[:" ONE-OF? 0= UNTIL  0 S8,
    PAST-BLANKS P@ 2C = WHILE P+ PAST-BLANKS REPEAT
  0 S8,  K-TAG ! K-CLASS ! K-ID !  SWAP IF DROP ELSE WEIGHT# ! THEN  P@ 29 = ;
: PSEUDO   ( -- f )
  P+ P@ 3A = DUP IF P+ THEN  IDENT ROT >R  2DUP S" before1 after2" MAPPED IF K-MADE ! 2DROP R> DROP -1 EXIT THEN  R> IF 2DROP 0 EXIT THEN
  P@ 28 = IF P+ PAST-BLANKS
      2DUP S" not" IS? IF 2DROP
        K-ID @ K-CLASS @ K-TAG @
        BEGIN SB> @ 7 S8, 'SIMPLE @ NESTED IF DROP ELSE SB> ! THEN  PAST-BLANKS P@ 2C = WHILE P+ PAST-BLANKS REPEAT   \ not(:hover) is true
        K-TAG ! K-CLASS ! K-ID ! PAST-CLOSE -1 EXIT THEN
      2DUP S" nth-last-child1 nth-of-type2 nth-last-of-type3" MAPPED IF 9 S8, S8, NTH 40 WEIGHT# +! 2DROP PAST-CLOSE -1 EXIT THEN
      S" nth-child6 is1 where0 -webkit-any1" MAPPED 0= IF 0 EXIT THEN
      DUP 6 = IF DROP 6 S8, NTH 40 WEIGHT# +! ELSE ANY-OF 0= IF 0 EXIT THEN THEN PAST-CLOSE -1 EXIT THEN
  2DUP S" first-of-type2 last-of-type3 only-of-type4" MAPPED IF ROT ROT 2DROP  40 WEIGHT# +!
    DUP 4 = IF DROP 2 0 1 OF-TYPE 3 THEN 0 1 OF-TYPE -1 EXIT THEN
  S" link1 any-link1 root2 first-child3 last-child4 only-child5 empty6 checked7 disabled8 enabled9 focusA focus-visibleA invalidB validC requiredD optionalE placeholder-shownF" MAPPED DUP IF SWAP 5 S8, S8, 40 WEIGHT# +! THEN ;
: SIMPLE   ( -- f ) \ false if we do not know it
  SB> @ SBUF - 500 > IF 0 EXIT THEN  P@
  DUP 2E = IF DROP P+ A-NAME DUP IF SWAP DUP K-CLASS ! DUP NAMES 3 S8, S32, 40 WEIGHT# +! THEN EXIT THEN
  DUP 23 = IF DROP P+ A-NAME DUP IF SWAP DUP K-ID ! DUP NAMES 2 S8, S32, 1000 WEIGHT# +! THEN EXIT THEN
  DUP 5B = IF DROP ATTRIBUTE EXIT THEN  DUP 3A = IF DROP PSEUDO EXIT THEN  2A = IF P+ -1 EXIT THEN
  IDENT DUP 0= IF 2DROP 0 EXIT THEN LOW-HASH DUP K-TAG ! 1 S8, S32, 1 WEIGHT# +! -1 ;
' SIMPLE 'SIMPLE !
: COMPOUND ( -- f )
  K-MADE @ IF 0 EXIT THEN                                                          \ nothing comes behind ::before
  SB> @ #SPARTS @ 4 * SPARTS + !  1 #SPARTS +!  0 K-ID ! 0 K-CLASS ! 0 K-TAG ! 0 K-MADE !
  0 BEGIN P@ DUP NAME-CHAR? SWAP S" .#[:*" ONE-OF? OR WHILE SIMPLE 0= IF DROP 0 EXIT THEN 1+ REPEAT  0 S8, SB> @ #SPARTS @ 4 * SPARTS + ! ;
: A-SELECTOR ( -- f ) \ up to a , or the end
  0 K-MADE !  SBUF SB> !  0 #SPARTS !  0 WEIGHT# !  0 JOINTS C!
  BEGIN PAST-BLANKS COMPOUND 0= IF 0 EXIT THEN
    P> @ PAST-BLANKS P> @ = 0=  P@ DUP 2C = SWAP 0= OR IF DROP -1 EXIT THEN        ( blank? )
    P@ DUP 3E = IF 2DROP P+ 2 ELSE DUP 2B = IF 2DROP P+ 3 ELSE 7E = IF DROP P+ 4 ELSE 1 AND DUP 0= IF EXIT THEN THEN THEN THEN
    #SPARTS @ F > IF DROP 0 EXIT THEN  #SPARTS @ JOINTS + C! AGAIN ;

\ --- rules, 1C bytes: next one, selector, settings, weight (2) and what is in it (2), key, names of two cells for ANCS.
\ They hang in 100 lists, by the id, class or tag of the last part of the selector ---
VARIABLE BUCKETS                   \ 100 cells
VARIABLE RULE>                     \ the last of this list of selectors; until it has settings it points at the one before
VARIABLE HEAVIER                   \ 8000 for the sheets of the page
VARIABLE #RULES
: BUCKET   ( key -- a ) FF AND 4 * BUCKETS @ + ;
: MADE-KEY ( key which -- key ) 5A5A5A01 * + ;             \ rules for ::before and ::after have lists of their own
VARIABLE MADE-KEYS                 \ 400 bytes: is there one for a key that ends so?
VARIABLE ANY-MADE                  \ are there such rules, but for *?
: SELECTOR, ( -- a ) \ the one just read
  SB> @ SBUF - 40 + ROOM?
  LAID> @  #SPARTS @ FOR
    R@ 4 * SPARTS + DUP @ SWAP 4 - @ TUCK - FOR COUNT B, NEXT DROP  R@ 1- JOINTS + C@ B, NEXT ;
\ ANCS: 400 counts, how often a name (a tag, id or class, by its last 10 bits) is among those around the element that gets its style.
\ A rule has up to 6 names that have to be there; most rules of a large sheet go without FITS. 0 is no name and always there
VARIABLE ANCS   VARIABLE ANC#      \ the records up to this depth are in it
CREATE WANTS 8 ALLOT   VARIABLE #WANTS
: WANTS,   ( hash -- )
  #WANTS @ 6 < IF 3FF AND  #WANTS @ 3 / 4 * WANTS + DUP @ A LSHIFT ROT OR SWAP !  1 #WANTS +! ELSE DROP THEN ;
: WANTS-OF ( part -- ) \ up to a :not() or :is()
  BEGIN COUNT DUP WHILE
    DUP 4 < IF DROP DUP @ WANTS, 4 + ELSE  DUP 4 = IF DROP 1+ COUNT + COUNT + ELSE  DUP 5 = IF DROP 1+ ELSE
    6 = IF 8 + ELSE DROP EXIT THEN THEN THEN THEN REPEAT 2DROP ;
: WANTED-ONES ( -- ) \ of the selector just read: what > or a blank stands behind is around the element
  WANTS 8 ERASE  0 #WANTS !  #SPARTS @ 1- FOR R@ JOINTS + C@ 1- 2 U< IF R@ 1- 4 * SPARTS + @ WANTS-OF THEN NEXT ;
: ALL-THERE? ( names -- f ) 3 FOR DUP 3FF AND 4 * ANCS @ + @ 0= IF R> 2DROP 0 EXIT THEN A RSHIFT NEXT DROP -1 ;
: MAY-FIT? ( rule -- f )
  DUP 14 + @ DUP IF ALL-THERE? ELSE 1- THEN IF 18 + @ DUP IF ALL-THERE? ELSE 1- THEN ELSE DROP 0 THEN ;
: ADD-RULE ( -- ) \ with the selector just read
  WANTED-ONES
  K-MADE @ IF K-ID @ K-CLASS @ OR K-TAG @ OR IF -1 ANY-MADE ! THEN THEN  SELECTOR,
  K-ID @ ?DUP 0= IF K-CLASS @ ?DUP 0= IF K-TAG @ THEN THEN                          ( selector key )
  K-MADE @ IF -1 OVER 3FF AND MADE-KEYS @ + C! THEN  K-MADE @ MADE-KEY
  DUP >R BUCKET LAID> @ OVER @ L, SWAP !  L,  RULE> @ LAID> @ 8 - RULE> ! L,
  WEIGHT# @ 7FFF MIN HEAVIER @ OR L,  R> L,  WANTS @ L,  WANTS 4 + @ L,  1 #RULES +! ;
: SELECTORS ( -- ) \ all of a list
  BEGIN A-SELECTOR IF ADD-RULE ELSE S" ," TO-ONE THEN
    PAST-BLANKS P@ WHILE P+ REPEAT ;
: WHAT-IN  ( settings -- flags ) \ 1 the size of letters, 2 something important, 4 text of ::before, 8 custom properties
  0 SWAP BEGIN COUNT DUP FF = 0= WHILE
    DUP 7F AND DUP PROP-VAR = IF DROP 80 AND 6 RSHIFT 8 OR ROT OR SWAP C + ELSE
    DUP PROP-DEFER = IF DROP 80 AND 6 RSHIFT OVER @ 4 + @ DUP ['] FONT-SIZE = OVER ['] FONT-OF = OR 1 AND SWAP ['] CONTENT = 4 AND OR OR ROT OR SWAP C + ELSE
    DUP .SIZE = 1 AND SWAP .CONTENT = 4 AND OR SWAP 80 AND 6 RSHIFT OR ROT OR SWAP 4 + THEN THEN REPEAT 2DROP ;
: STYLE-RULE ( -- )
  P> @ S" {;}" TO-ONE P> @ OVER -  P@ P+ 7B = 0= IF 2DROP EXIT THEN
  0 RULE> !  ['] SELECTORS READING-IT
  RULE> @ 0= IF -1 P> +! PAST-BLOCK EXIT THEN
  DECLARATIONS P@ IF P+ THEN                                                       ( settings )
  DUP WHAT-IN 10 LSHIFT  RULE> @ BEGIN ?DUP WHILE DUP 8 + @ >R  2DUP C + +!  >R OVER R> 8 + !  R> REPEAT 2DROP ;

NATIVE-OFF                         \ small counts here, it runs seldom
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
NATIVE-ON
: RULES    ( -- )
  BEGIN BREATH PAST-BLANKS P@ ?DUP WHILE
    DUP 40 = IF DROP AT-RULE ELSE DUP 7D = IF DROP P+ ELSE DUP 3C = IF DROP 4 P> +! ELSE
      2D = IF P2@ 2D = ELSE 0 THEN IF 3 P> +! ELSE STYLE-RULE THEN THEN THEN THEN REPEAT ;
NATIVE-OFF                         \ small counts here, it runs seldom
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

NATIVE-ON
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
button,input,select,textarea{display:inline-block;font:13.3333px sans-serif;text-align:left;border:2px solid #767676;padding:1px 2px;background:white;color:black;white-space:pre}button{white-space:normal}
button,input[type=submit],input[type=button],input[type=reset]{padding:1px 6px;background:#efefef;text-align:center}
input[type=checkbox],input[type=radio]{margin:3px 3px 3px 4px;width:13px;height:13px;box-sizing:border-box;border-width:1px;padding:0}input[type=image]{border:0;padding:0}
input:focus,textarea:focus,select:focus{border-color:#000}input,textarea{overflow:hidden}textarea{white-space:pre-wrap;font-family:monospace}select option{display:none}select option:first-child{display:inline}
fieldset{margin:0 2px;border:2px solid #c0c0c0;padding:.35em .75em .625em}legend{padding:0 2px}img,svg,video,canvas,object,embed{display:inline-block}video>*{display:none}" ;

\ --- a node as rules see it, and all it lies in: records of B8 bytes ---
\ 0 node, 4 the first node after it, 8 tag, C id, 10 classes, 14 how many, 18 which child it is,
\ 1C how many children yet, 20 the last of them, 24 attributes for cells of this table, 28 the child before; 30 its style
VARIABLE RECORDS   VARIABLE DEPTH#  \ a record for each depth; 1 is <html>
VARIABLE CLASSES-END   VARIABLE PATIENCE
VARIABLE ITS-STYLE   VARIABLE ITS-STYLE#   VARIABLE #ATTRS
CREATE TAG-HASHES 400 ALLOT
: HASH-TAGS ( -- ) #TAGS @ FOR R@ 1- DUP TAG-NAME LOW-HASH SWAP 4 * TAG-HASHES + ! NEXT ;  HASH-TAGS
: TAG-HASH ( n -- h ) DUP TAG-OF DUP FF = IF DROP NAME-OF LOW-HASH ELSE NIP 4 * TAG-HASHES + @ THEN ;
C8 CONSTANT /REC
: REC      ( depth -- rec ) /REC * RECORDS @ + ;
: CLASS,   ( hash rec -- )
  14 + DUP @ 4 * OVER 4 - @ +  DUP CLASSES-END @ U< IF ROT SWAP ! 1 SWAP +! ELSE DROP 2DROP THEN ;
VARIABLE REC-NOW
\ LOOKS#: a number for all that selectors and ATTRS, see in a node itself, so that two alike get their style only once, see SHARED
VARIABLE LOOKS#
: +LOOKS   ( n -- ) LOOKS# @ XOR 1000193 * DUP F RSHIFT XOR LOOKS# ! ;
: CLASSES  ( a u -- )
  BEGIN BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT DUP WHILE
    2DUP BEGIN DUP IF OVER C@ WHITE? 0= ELSE 0 THEN WHILE STEP REPEAT  >R >R                   ( a u ; u' rest )
    DROP R@ OVER - NAME-HASH DUP NAMED? IF DUP +LOOKS THEN REC-NOW @ CLASS,  R> R> REPEAT 2DROP ;
: ATTR?    ( str u -- f ) AN @ AN# @ 2SWAP IS? ;
: STARTS-SO? ( a u str u -- f ) ROT OVER < IF 2DROP DROP 0 ELSE SAME? THEN ;
: ENDS-SO? ( a u str u -- f ) ROT 2DUP > IF 2DROP 2DROP 0 ELSE OVER - >R ROT R> + ROT ROT SAME? THEN ;
: OR-MORE? ( a u str u -- f ) \ the same, or that and a - behind it
  ROT 2DUP = IF DROP SAME? EXIT THEN
  < IF ROT 2DUP + C@ 2D = IF ROT ROT SAME? ELSE 2DROP DROP 0 THEN ELSE 2DROP DROP 0 THEN ;
: VALUE-FITS?  ( value u sel -- f ) \ sel is at the how of an attribute, see the top
  DUP 1+ COUNT + COUNT ROT C@                                                  ( value u wanted u how )
  ?DUP 0= IF 2DROP 2DROP -1 EXIT THEN  DUP 3D = IF DROP IS? EXIT THEN
  OVER 0= IF DROP 2DROP 2DROP 0 EXIT THEN
  DUP 7E = IF DROP WORD-IN? EXIT THEN  DUP 2A = IF DROP CONTAINS? EXIT THEN  DUP 5E = IF DROP STARTS-SO? EXIT THEN
  24 = IF ENDS-SO? ELSE OR-MORE? THEN ;
: TESTED   ( hash -- ) \ what the selectors find out about the value in AV; so a thousand ids are alike for [id^=x]
  #TESTS @ DUP 40 > IF DROP 0 THEN FOR
    TESTS R@ 1- 8 * + 2DUP @ = IF AV @ AV# @ ROT 4 + @ VALUE-FITS? IF R@ +LOOKS THEN ELSE DROP THEN NEXT DROP ;
: READ-NODE ( n rec -- )
  DUP REC-NOW !  2DUP !  OVER NEXT-OF OVER 4 + !  OVER TAG-HASH OVER 8 + !  0 OVER C + !  0 SWAP 14 + !
  0 ITS-STYLE# !  0 #ATTRS !  DUP FLAGS-OF 18 AND LOOKS# !  OVER TAG-HASH +LOOKS  DUP TAG? IF
    PLACE-OF NAME-AT + BEGIN ATTR+ WHILE  1 #ATTRS +!
      AN @ AN# @ LOW-HASH DUP AS-ATTR NAMED? ?DUP IF OVER +LOOKS
        DUP 2 AND IF OVER TESTED THEN  4 AND IF AV @ AV# @ NAME-HASH +LOOKS AV# @ +LOOKS THEN THEN DROP
      AN# @ 5 = IF S" class" ATTR? IF AV @ AV# @ CLASSES THEN  S" style" ATTR? IF AV @ ITS-STYLE ! AV# @ ITS-STYLE# ! AV @ AV# @ NAME-HASH +LOOKS AV# @ +LOOKS THEN THEN
      S" id" ATTR? IF AV @ AV# @ NAME-HASH DUP NAMED? IF DUP +LOOKS THEN REC-NOW @ C + ! THEN
      AN# @ 4 = IF S" href" ATTR? IF 1 +LOOKS THEN THEN REPEAT THEN DROP ;

\ --- does a selector fit? ---
: HAS-CLASS? ( h rec -- f ) DUP 10 + @ SWAP 14 + @ FOR 2DUP @ = IF R> DROP 2DROP -1 EXIT THEN 4 + NEXT 2DROP 0 ;
: LAST?    ( rec depth -- f ) \ no element after it
  1- REC 4 + @ SWAP 4 + @ BEGIN 2DUP > WHILE DUP TAG-OF 3 > IF 2DROP 0 EXIT THEN NEXT-OF REPEAT 2DROP -1 ;
: NTH?     ( i a b -- f )
  ROT SWAP - DUP 0= IF 2DROP -1 EXIT THEN  OVER 0= IF 2DROP 0 EXIT THEN  2DUP XOR 0< IF 2DROP 0 EXIT THEN  ABS SWAP ABS MOD 0= ;
VARIABLE BY-PLACE                  \ the deepest node for which it counted where it is among the others beside it
: PLACED   ( depth -- ) BY-PLACE @ MAX BY-PLACE ! ;
: HAS-ATTR? ( n name u -- f ) ATTR-OF DUP IF NIP NIP THEN ;
\ html.fth reads names that begin with = and change.fth leaves them out: they are what a program or a finger did to a field
: CHECKED? ( n -- f ) DUP S" =c" ATTR-OF IF IF C@ 31 = ELSE DROP 0 THEN NIP ELSE S" checked" HAS-ATTR? THEN ;
\ =i is 1 on what JS found invalid, 0 on what it found valid; none if it does not take part (see the forms of domjs.fth)
: VALID?   ( n f -- f ) SWAP S" =i" ATTR-OF IF IF C@ 31 = ELSE DROP 0 THEN = ELSE DROP 0 THEN ;
: FIELD?   ( n -- f ) TAG-OF IN{ input select textarea } ;
: NEEDED?  ( n -- f ) \ :required; the other fields and buttons are :optional
  DUP FIELD? 0= IF DROP 0 EXIT THEN  DUP S" required" HAS-ATTR? 0= IF DROP 0 EXIT THEN
  S" type" ATTR-OF IF S" hidden1 range1 color1 image1 submit1 reset1 button1" MAPPED IF DROP 0 ELSE -1 THEN ELSE -1 THEN ;
: SHOWN?   ( n -- f ) \ is its placeholder shown?
  DUP FIELD? 0= IF DROP 0 EXIT THEN  DUP S" placeholder" HAS-ATTR? 0= IF DROP 0 EXIT THEN
  DUP S" =v" ATTR-OF IF NIP NIP 0= EXIT THEN  S" value" ATTR-OF IF NIP 0= ELSE -1 THEN ;
: PSEUDO?  ( rec depth code -- f )
  DUP 1 = IF 2DROP @ DUP TAG-OF IN{ a area } IF S" href" HAS-ATTR? ELSE DROP 0 THEN EXIT THEN
  DUP 2 = IF DROP NIP 1 = EXIT THEN  DUP 3 = IF 2DROP 18 + @ 1 = EXIT THEN  DUP 4 = IF DROP LAST? EXIT THEN
  DUP 5 = IF DROP OVER 18 + @ 1 = >R LAST? R> AND EXIT THEN  NIP SWAP @ SWAP
  DUP 6 = IF DROP DUP NEXT-OF 1- = EXIT THEN  DUP 7 = IF DROP CHECKED? EXIT THEN  DUP A = IF DROP S" =f" HAS-ATTR? EXIT THEN
  DUP B = IF DROP -1 VALID? EXIT THEN  DUP C = IF DROP 0 VALID? EXIT THEN  DUP F = IF DROP SHOWN? EXIT THEN
  DUP D = IF DROP NEEDED? EXIT THEN  DUP E = IF DROP DUP TAG-OF IN{ input select textarea button } SWAP NEEDED? 0= AND EXIT THEN
  >R S" disabled" HAS-ATTR? R> 9 = XOR ;
: ATTR-FITS? ( sel n -- f ) OVER 1+ COUNT ATTR-OF IF ROT VALUE-FITS? ELSE DROP 0 THEN ;
VARIABLE M-REC   VARIABLE M-DEPTH   VARIABLE ITS-KIND?
: PLACE-BY ( how -- i ) \ see 9 at the top
  DUP 2 AND ITS-KIND? !  M-REC @ @ M-DEPTH @ 1- REC  ROT 1 AND IF 4 + @ ELSE @ 1+ SWAP 1+ THEN  0 >R                ( from to ; i )
  BEGIN 2DUP < WHILE OVER TAG-OF 3 > IF ITS-KIND? @ IF OVER TAG-HASH M-REC @ 8 + @ = ELSE -1 THEN R> SWAP - >R THEN SWAP NEXT-OF SWAP REPEAT 2DROP R> ;
: ONE-FITS? ( sel op -- sel' f )
  DUP 1 = IF DROP DUP @ M-REC @ 8 + @ = SWAP 4 + SWAP EXIT THEN  DUP 2 = IF DROP DUP @ M-REC @ C + @ = SWAP 4 + SWAP EXIT THEN
  DUP 3 = IF DROP DUP @ M-REC @ HAS-CLASS? SWAP 4 + SWAP EXIT THEN
  DUP 4 = IF DROP DUP M-REC @ @ ATTR-FITS? SWAP 1+ COUNT + COUNT + SWAP EXIT THEN
  DUP 5 = IF DROP COUNT M-REC @ M-DEPTH @ ROT PSEUDO? EXIT THEN
  DUP 6 = IF DROP >R M-DEPTH @ PLACED M-REC @ 18 + @ R@ @ R@ 4 + @ NTH? R> 8 + SWAP EXIT THEN
  DUP 9 = IF DROP M-DEPTH @ PLACED COUNT PLACE-BY SWAP >R R@ @ R@ 4 + @ NTH? R> 8 + SWAP EXIT THEN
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
  >R OVER PLACED R>  #BESIDE @ 7 > IF 2DROP 2DROP 0 EXIT THEN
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
    2DUP 10 + @ = IF DUP MAY-FIT? ELSE 0 THEN IF DUP 4 + @ DEPTH# @ DUP REC SWAP FITS IF
      DUP >R  R@ E + W@  R@ 8 + @  R@  R> C + W@ CAME-FROM THEN THEN REPEAT DROP ;

\ --- settings to a style ---
CREATE KINDS-OF /STYLE ALLOT          \ 0 a byte, 1 color, 2 size of letters, 3 height of a line, 4 width of a border, 5 pixels, 6 a length, 7 the number itself
CREATE INITIAL /STYLE ALLOT
: OF-KIND  ( kind from to -- ) BEGIN 2DUP < WHILE >R 2DUP KINDS-OF + C! 1+ R> REPEAT 2DROP DROP ;
KINDS-OF /STYLE ERASE  1 .INK .SIZE OF-KIND  2 .SIZE .LEAD OF-KIND  3 .LEAD .FACE OF-KIND  5 .GRID .SHOW OF-KIND  1 .BACK .MARGIN OF-KIND
6 .MARGIN .BORDER OF-KIND  4 .BORDER .TINT OF-KIND  1 .TINT .WIDE OF-KIND  6 .WIDE .GROW OF-KIND  6 .BASIS .GAP OF-KIND
5 .GAP .INSET OF-KIND  6 .INSET .ZED OF-KIND  7 .ZED .MOVE OF-KIND  6 .MOVE .COLUMNS OF-KIND  7 .COLUMNS .AT OF-KIND  5 .GAP-Y .ROUND OF-KIND  6 .ROUND .IMAGE OF-KIND  7 .IMAGE .SELF OF-KIND
6 .BACK-X .MOVE OF-KIND  6 .BACK-Y .GROUND OF-KIND  7 .RATIO .BACK-W OF-KIND  6 .BACK-W /STYLE OF-KIND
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
    SWAP V-NUM DUP 0< IF 9 >V COLOR-CELL ELSE DUP 0= IF DROP DUP .INK = IF ABOVE @ @ ELSE FF000000 THEN ELSE
    2 = IF FE000000 ELSE DUP .INK = IF ABOVE @ @ ELSE DUP .BACK = IF .INK STY @ + @ ELSE FF000000 THEN THEN THEN THEN THEN THEN
  SWAP STY @ + ! ;
: BITS>    ( v prop -- ) STY @ + >R  DUP FF AND SWAP 8 RSHIFT FF AND  R@ C@ SWAP FF XOR AND OR R> C! ;
: SET-ONE  ( v prop -- )
  DUP PROP-RATIO = IF DROP .RATIO THEN  DUP PROP-ROWS = IF DROP .ROWS THEN
  DUP PROP-BACK-W = IF DROP .BACK-W THEN  DUP PROP-BACK-H = IF DROP .BACK-H THEN
  OVER V-UNIT B = IF SWAP V-NUM ?DUP 0= IF ABOVE @ ELSE 1 = IF INITIAL ELSE DUP .SHOW < IF ABOVE @ ELSE INITIAL THEN THEN THEN SWAP COPY-PROP EXIT THEN
  OVER V-UNIT F = IF BITS> EXIT THEN
  DUP KINDS-OF + C@  DUP 1 = IF DROP COLOR> EXIT THEN  DUP 2 = IF 2DROP SIZE> EXIT THEN  DUP 3 = IF 2DROP LEAD> EXIT THEN
  DUP 4 = IF DROP STY @ + >R  DUP AS-PX SWAP V-NUM 0 > 1 AND MAX 0 MAX 7F MIN  R@ C@ 80 AND OR R> C! EXIT THEN
  DUP 7 = IF DROP SWAP V-NUM SWAP SW! EXIT THEN
  5 = IF SWAP DUP V-UNIT 3 = IF DROP 4000 ELSE AS-PX 4000 + THEN ELSE SWAP LENGTH> THEN SWAP SW! ;
VARIABLE SIZES?   VARIABLE LOUDER?    \ what APPLY takes: only the size of letters, or all but that; only what is !important, or not
VARIABLE LOUD-MOVE
VARIABLE VAR-POOL   VARIABLE VAR-POOL>   VARIABLE VAR-END
: BIND-VAR ( addr -- )
  VAR-POOL> @ DUP 10 + VAR-END @ U< 0= IF 2DROP EXIT THEN
  >R  VARS @ R@ !  DUP @ R@ 4 + !  DUP 4 + @ R@ 8 + !  8 + @ R@ C + !
  R@ VARS !  R> 10 + VAR-POOL> ! ;
: APPLY-VARS ( settings -- )
  BEGIN COUNT DUP FF = 0= WHILE
    DUP 7F AND DUP PROP-VAR = IF DROP 80 AND LOUDER? @ = IF DUP BIND-VAR THEN C + ELSE
    PROP-DEFER = IF DROP C + ELSE DROP 4 + THEN THEN REPEAT 2DROP ;
: APPLY-ALL-VARS ( loud -- ) LOUDER? !  CAME-FROMS #SOURCES @ FOR DUP 8 + @ APPLY-VARS 10 + NEXT DROP ;
: APPLY-PROP ( v prop -- )
  LOUDER? @ IF DUP .MOVE .MOVE 4 + WITHIN IF IMPORTANT-MOVE-BIT LOUD-MOVE ! THEN THEN SET-ONE ;
: APPLY-PLAIN ( settings -- )
  BEGIN COUNT DUP FF = 0= WHILE
    DUP 80 AND LOUDER? @ = IF 7F AND DUP .SIZE = SIZES? @ = IF OVER @ SWAP APPLY-PROP ELSE DROP THEN ELSE DROP THEN 4 + REPEAT 2DROP ;
: APPLY-DEFER ( addr -- )
  DUP @  SIZES? @ IF DUP 4 + @ DUP ['] FONT-SIZE = SWAP ['] FONT-OF = OR 0= IF 2DROP EXIT THEN THEN
  PROP !  LAID> @ >R  LAID> @ >R
  LOUDER? @ IMPORTANT !  DUP 4 + @ SWAP 8 + @ ['] SET-PROP READING-IT  0 IMPORTANT !  10 ROOM? FF B,
  R> APPLY-PLAIN  R> LAID> ! ;
: APPLY    ( settings -- )
  BEGIN COUNT DUP FF = 0= WHILE
    DUP 7F AND DUP PROP-VAR = IF 2DROP C + ELSE
    DUP PROP-DEFER = IF DROP 80 AND LOUDER? @ = IF DUP APPLY-DEFER THEN C + ELSE
    SWAP 80 AND LOUDER? @ = IF DUP .SIZE = SIZES? @ = IF OVER @ SWAP APPLY-PROP ELSE DROP THEN ELSE DROP THEN 4 +
    THEN THEN REPEAT 2DROP ;
: APPLY-ALL ( sizes? loud -- ) LOUDER? ! SIZES? !  CAME-FROMS #SOURCES @ FOR DUP 8 + @ APPLY 10 + NEXT DROP ;
: CASCADE  ( -- )
  ALL-WHAT @ 8 AND IF 0 APPLY-ALL-VARS  ALL-WHAT @ 2 AND IF 80 APPLY-ALL-VARS THEN THEN
  0 LOUD-MOVE !
  ALL-WHAT @ 1 AND IF -1 0 APPLY-ALL  ALL-WHAT @ 2 AND IF -1 80 APPLY-ALL THEN THEN
  0 0 APPLY-ALL  ALL-WHAT @ 2 AND IF 0 80 APPLY-ALL THEN
  .LINED S@ IMPORTANT-MOVE-BIT FF XOR AND LOUD-MOVE @ OR STY @ .LINED + C! ;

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
: SUM-OF   ( a -- n ) 0 /STYLE 2 RSHIFT FOR DUP 5 LSHIFT + OVER @ + SWAP 4 + SWAP NEXT NIP  DUP 11 RSHIFT XOR DUP B RSHIFT XOR ;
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
  AUTO INITIAL .BASIS + W!  4000 INITIAL .GAP + W!  4 FOR AUTO INITIAL .INSET + R@ 1- 2* + W! NEXT  40004000 INITIAL .MOVE + !  FF INITIAL .OPAQUE + C!  4000 INITIAL .GRID + W!  4000 INITIAL .INDENT + W!
  4000 INITIAL .GAP-Y + W!  4000 INITIAL .ROUND + W!  80 INITIAL .ORDER + C!
  4000 INITIAL .BACK-X + W!  4000 INITIAL .BACK-Y + W!  AUTO INITIAL .BACK-W + W!  AUTO INITIAL .BACK-H + W!  FFFFFF INITIAL .GROUND + ! ;
: INHERITED ( -- ) INITIAL .SHOW + STY @ .SHOW + /STYLE .SHOW - CELLS>  ABOVE @ STY @ .SHOW CELLS>  ABOVE @ .GROUND + @ STY @ .GROUND + ! ;
: AS-BLOCK ( -- ) .SHOW S@ DUP C = IF DROP B ELSE DUP D = IF DROP 5 ELSE DUP 2 4 WITHIN OVER 6 9 WITHIN OR IF DROP 1 THEN THEN THEN STY @ .SHOW + C! ;
: OUT?     ( -- f ) .PLACE S@ 2 4 WITHIN ;           \ absolute or fixed: not in the flow
: THROUGH  ( color -- alpha ) 18 RSHIFT DUP FE < IF FF SWAP - ELSE DROP 0 THEN ;       \ how much of it one sees
: GRAD-AT?   ( a -- a | 0 ) DUP @ DUP 1 = SWAP 3 = OR AND ;
: A-GRADIENT ( -- a | 0 )
  .IMAGE SW@ DUP 0= IF EXIT THEN  LONG DUP @ 4 = IF
    DUP 4 + @ FOR DUP R@ 1- 4 * 8 + + @ FFFF AND LONG GRAD-AT? ?DUP IF NIP R> DROP EXIT THEN NEXT DROP 0 EXIT
  THEN  GRAD-AT? ;
: MID-STOP ( a -- color ) DUP 8 + @ 2 / 8 * + 10 + @ ;
: UNDER,   ( color -- ) DUP FE000000 U< 0= IF DROP EXIT THEN  DUP FFFFFF AND STY @ .GROUND + @ ROT THROUGH BLENDED STY @ .GROUND + ! ;        \ the ground gets this color
VARIABLE REACH                     \ how far shadows go out of their boxes at most
: SHADE-AT ( addr i -- pixels ) 4 * + @ AS-PX ;
: ONE-REACH ( addr -- n )
  DUP 14 + @ IF DROP 0 EXIT THEN
  DUP 0 SHADE-AT ABS OVER 1 SHADE-AT ABS MAX OVER 2 SHADE-AT 0 MAX + SWAP 3 SHADE-AT 0 MAX + 200 MIN ;
: ITS-REACH ( -- n )
  0  .SHADOW SW@ LONG DUP 4 - @ 18 / FOR DUP ONE-REACH ROT MAX SWAP 18 + NEXT DROP ;
: GROUNDS  ( -- )
  .SHADOW SW@ IF ITS-REACH REACH @ MAX REACH ! THEN
  .PICTURED S@ 10 AND IF  0 STY @ .PICTURED + C!  FF000000 STY @ .BACK + @                    \ letters filled with a gradient: with its middle
      A-GRADIENT ?DUP IF NIP MID-STOP 0 .IMAGE SW! THEN  DUP FE000000 U< IF STY @ .INK + ! STY @ .BACK + ! ELSE 2DROP  .INK STY @ + @ FE000000 AND FE000000 = IF ABOVE @ @ STY @ .INK + ! THEN THEN THEN
  STY @ .BACK + @ UNDER,  A-GRADIENT ?DUP IF MID-STOP UNDER, THEN ;
: BOX-ABOVE ( depth -- style ) \ nearest ancestor not display: contents
  BEGIN DUP 0 > WHILE DUP REC 30 + DUP .SHOW + C@ @CONTENTS = WHILE DROP 1- REPEAT NIP EXIT THEN DROP INITIAL ;
: FINISH   ( -- )
  .SHOW S@ 12 = IF @BLOCK STY @ .SHOW + C! .FLEX S@ 20 OR STY @ .FLEX + C! THEN  \ flow-root
  .SHOW S@ 10 - DUP 2 U< IF @FLEX + STY @ .SHOW + C!  .FLEX S@ 10 AND 8 OR STY @ .FLEX + C! ELSE DROP THEN           \ a grid
  .SHOW S@ @CONTENTS = IF DEPTH# @ 1 = IF @BLOCK STY @ .SHOW + C! ELSE EXIT THEN THEN
  OUT? IF .SHOW S@ DUP @INLINE = OVER @INLINE-BLOCK = OR SWAP B > OR 4 AND STY @ .CLEAR + C!  0 STY @ .FLOAT + C! THEN
  .HOW S@ DUP 80 AND IF 2 OR THEN  DEPTH# @ REC @ TAG-OF IN{ html body } IF 39 AND THEN STY @ .HOW + C!       \ that of the page is for the window
  .FLOAT S@ OUT? OR DEPTH# @ 1- BOX-ABOVE .SHOW + C@ B D WITHIN OR DEPTH# @ 1 = OR IF AS-BLOCK THEN

  OUT? IF \ what is only for screen readers, or put away to be shown by a program
    .WIDE SW@ 4000 ZOOM @ + 1+ < .HIGH SW@ 4000 ZOOM @ + 1+ < AND  .HIDDEN S@ OR IF 0 STY @ .SHOW + C! THEN THEN  GROUNDS ;

\ --- many elements look alike and lie in others that do. SHARES: 400 records of 20: 0 a sum of LOOKS# and of KIN of the element
\ around it, 4 that KIN, 8 its own, C the style, 10 BY-PLACE, 14 the node there, 18 where in MADE its own begin, 1C how many (2),
\ 1E for cells of this table ---
400 CONSTANT MADE#   VARIABLE MADE   VARIABLE #MADE     \ of ::before and ::after, 10 bytes: 0 node, 4 1 first in it, 2 last in it; 8 style, C number of the text
VARIABLE SHARES   VARIABLE KINS    \ KIN, at 2C of a record: the same number for those with the same looks in the same surroundings
VARIABLE SHARED                    \ is it so with the last ELEMENT?
VARIABLE SHARE   VARIABLE SUM#     \ its record there, and what goes into it
: ALIKE?   ( -- f ) \ was there one before it? LOOKS# is for the node in the record at DEPTH#
  DEPTH# @ REC DUP 18 + @ 1 = 1 AND  OVER DEPTH# @ LAST? 2 AND OR  SWAP @ DUP NEXT-OF 1- = 4 AND OR +LOOKS      \ :first-child, :last-child, :empty
  DEPTH# @ 1- REC 2C + @  LOOKS# @ OVER 1000193 * XOR DUP A RSHIFT XOR DUP SUM# !       ( kin sum )
  3FF AND 5 LSHIFT SHARES @ + DUP SHARE ! >R
  R@ 4 + @ =  R@ @ SUM# @ = AND  R@ 8 + @ 0= 0= AND IF R@ 10 + @ DUP IF REC @ THEN R@ 14 + @ = ELSE 0 THEN R> DROP ;
: NOTED    ( style# made -- ) \ those that look like it get this style, too; not if it counted where it is among those beside it
  DEPTH# @ REC C0 + @  DEPTH# @ 1- REC C0 + @ = 0= IF
    2DROP  1 KINS +!  KINS @ DEPTH# @ REC 2C + ! EXIT THEN
  SHARE @ >R  SUM# @ R@ !  DEPTH# @ 1- REC 2C + @ R@ 4 + !  1 KINS +!  KINS @ DEPTH# @ REC 2C + !
  KINS @ R@ 8 + !  BY-PLACE @ DUP R@ 10 + !  DUP IF REC @ THEN R@ 14 + !
  DUP R@ 18 + !  #MADE @ SWAP - R@ 1C + W!  DEPTH# @ REC 24 + @ R@ 1E + W!  R> C + ! ;
: NEXT-REC ( n -- n rec ) \ one deeper, with what the one around it knows of those before it
  DEPTH# @ REC >R  1 R@ 1C + +!  1 DEPTH# +!
  DEPTH# @ REC  R@ 1C + @ OVER 18 + !  R@ 20 + @ OVER 28 + !  R@ 10 + @ R@ 14 + @ 4 * + OVER 10 + !  0 OVER 1C + ! 0 OVER 20 + ! 0 OVER 24 + !
  OVER R> 20 + ! ;
: ANC      ( n hash -- ) 3FF AND 4 * ANCS @ + +! ;
: ANC-REC  ( n rec -- )
  >R  DUP R@ 8 + @ ANC  R@ C + @ ?DUP IF OVER SWAP ANC THEN  R@ 10 + @ R> 14 + @ FOR 2DUP @ ANC 4 + NEXT 2DROP ;
: ANCS-NOW ( -- ) \ for a child of the one at DEPTH#; the records of those before it are not written over yet
  BEGIN ANC# @ DEPTH# @ > WHILE -1 ANC# @ REC ANC-REC  -1 ANC# +! REPEAT
  BEGIN ANC# @ DEPTH# @ < WHILE 1 ANC# +!  1 ANC# @ REC ANC-REC REPEAT ;
: ELEMENT  ( n -- ) \ its record and its style
  ANCS-NOW  NEXT-REC  DEPTH# @ 1- REC 30 + ABOVE !  DUP 30 + STY !
  VAR-POOL> @ OVER C4 + !  DEPTH# @ 1- REC C0 + @ OVER C0 + !
  OVER >R READ-NODE  ALIKE? DUP SHARED ! IF
    R> DROP  SHARE @ C + @ STYLE# STY @ /STYLE CELLS>  SHARE @ 8 + @ DEPTH# @ REC 2C + !  SHARE @ 1E + W@ DEPTH# @ REC 24 + ! EXIT THEN
  0 BY-PLACE !  INHERITED  R@ TAG-OF T table = QUIRKS @ AND IF INITIAL .SIZE + STY @ .SIZE + 8 CELLS> THEN
  0 #SOURCES !  0 ALL-WHAT !  2000 PATIENCE !
  LAID> @ DUP R> ATTRS, 10 ROOM? FF B,  DUP WHAT-IN SWAP 0 7FFF CAME-FROM
  ITS-STYLE# @ IF ITS-STYLE @ ITS-STYLE# @ ['] DECLARATIONS READING-IT DUP WHAT-IN SWAP 0 10000 CAME-FROM THEN
  DEPTH# @ REC >R  0 FROM-RULES  R@ 8 + @ FROM-RULES  R@ C + @ ?DUP IF FROM-RULES THEN
  R@ 10 + @ R> 14 + @ FOR DUP @ FROM-RULES 4 + NEXT DROP
  DEPTH# @ 1- REC C0 + @ VARS !  CASCADE  VARS @ DEPTH# @ REC C0 + !  LAID> !  FINISH ;

VARIABLE 'CLASSES   0 'CLASSES !     \ ( -- ) sheets that a page gets from a script, see classes.fth
VARIABLE BY-CLASSES                \ the page names that script

CREATE SHEET-LIST 200 ALLOT   VARIABLE #SHEETS
: SHEET,   ( a u -- ) #SHEETS @ 40 < OVER AND IF #SHEETS @ 8 * SHEET-LIST + SWAP OVER 4 + ! !  1 #SHEETS +! ELSE 2DROP THEN ;
: FOR-US?  ( n -- f ) S" media" ATTR-OF IF DUP IF 0 #READERS ! ['] MEDIA-LIST READING-IT EXIT THEN 2DROP THEN -1 ;
: FIND-SHEETS ( -- )
  0 #SHEETS !  0 BY-CLASSES !  1 BEGIN DUP #NODES @ < WHILE  BREATH
    DUP TAG-OF T template = IF NEXT-OF ELSE  DUP TAG-OF T style = IF DUP FOR-US? IF DUP CHILD OVER NEXT-OF
      HANDLES @ IF SWAP BEGIN 2DUP > WHILE DUP TEXT-OF SHEET, 1+ REPEAT 2DROP ELSE                \ a program may have made the text
        2DUP < IF 1- TEXT-OF + SWAP PLACE-OF TUCK - SHEET, ELSE 2DROP THEN THEN THEN NEXT-OF ELSE
    DUP TAG-OF T script = IF DUP S" src" ATTR-OF IF S" tailwind" CONTAINS? IF -1 BY-CLASSES ! THEN THEN THEN
    DUP TAG-OF T link = IF DUP S" rel" ATTR-OF IF S" stylesheet" IS? ELSE 0 THEN IF DUP FOR-US? IF
      DUP S" href" ATTR-OF IF 'SHEET @ EXECUTE SHEET, THEN THEN THEN THEN 1+ THEN THEN REPEAT DROP ;
: ALL-SHEETS ( -- ) 0 #BEEN !  #SHEETS @ FOR #SHEETS @ R@ - 8 * SHEET-LIST + DUP @ SWAP 4 + @ SHEET NEXT ;
: BLANK-NODE? ( n -- f ) TEXT-OF FOR COUNT WHITE? 0= IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: OF-TEXT  ( n -- i ) \ the style of the element around it; straight in a flex box a text is a block of its own
  DEPTH# @ REC DUP 30 + ABOVE !  DEPTH# @ BOX-ABOVE .SHOW + C@ B D WITHIN IF OVER TAG-OF T #text = ELSE 0 THEN IF OVER BLANK-NODE? 0= ELSE 0 THEN
  IF DROP  DEPTH# @ 1+ REC 30 + STY !  INHERITED  @BLOCK STY @ .SHOW + C!  DROP STY @ NUMBER-OF
  ELSE @ NODE 2 + W@ NIP THEN ;
\ --- ::before and ::after: two nodes of the tree with flag 40, an element and its text. They go in when all have a style ---
VARIABLE M-SIDE
: MADE-RULES ( key -- ) DUP 3FF AND MADE-KEYS @ + C@ 0= IF DROP EXIT THEN  M-SIDE @ MADE-KEY FROM-RULES ;
: MADE,    ( -- ) \ the style is that of a new one
  .CONTENT SW@ 0= .SHOW S@ 0= OR IF EXIT THEN  #MADE @ 10 * MADE @ + >R  DEPTH# @ REC @ R@ !  M-SIDE @ R@ 4 + !  STY @ NUMBER-OF R@ 8 + !
  .CONTENT SW@ R> C + !  1 #MADE +! ;
: MADE-IN  ( side -- ) \ for the element whose style was made last
  M-SIDE !  0 #SOURCES !  0 ALL-WHAT !  2000 PATIENCE !
  DEPTH# @ REC >R  R@ 8 + @ MADE-RULES  R@ C + @ ?DUP IF MADE-RULES THEN  R@ 10 + @ R> 14 + @ FOR DUP @ MADE-RULES 4 + NEXT DROP
  ALL-WHAT @ 4 AND 0=  #MADE @ 1+ MADE# < 0= OR IF EXIT THEN  0 MADE-RULES
  STY @ ABOVE @ >R >R  VARS @ >R VAR-POOL> @ >R  DEPTH# @ REC C0 + @ VARS !
  STY @ ABOVE !  DEPTH# @ 1+ REC 30 + STY !  INHERITED CASCADE FINISH MADE,
  R> VAR-POOL> ! R> VARS !  R> R> ABOVE ! STY ! ;
: MAKES?   ( n -- f ) \ can it have them?
  DUP FOREIGN-NODE? IF DROP 0 EXIT THEN  TAG-OF IN{ img br hr input textarea select option iframe object embed svg canvas } 0= ;
: MAKE     ( n style# -- )
  #MADE @ >R  ANY-MADE @ .SHOW S@ 0= 0= AND IF OVER MAKES? IF 1 MADE-IN 2 MADE-IN THEN THEN  R> NOTED DROP ;
: MAKE-TOO ( n -- ) \ what the one in SHARE has
  SHARE @ DUP 18 + @ SWAP 1C + W@ FOR                                                ( n m )
    #MADE @ 1+ MADE# < IF DUP 10 * MADE @ +  #MADE @ 10 * MADE @ +  DUP >R 10 CELLS>  OVER R> !  1 #MADE +! THEN  1+ NEXT 2DROP ;
VARIABLE OLD-NODES   VARIABLE M>   VARIABLE OPENED   VARIABLE #OPENED   \ of C bytes: 0 the node behind it, 4 its new number, 8 what is last in it
: OLD-NODE ( n -- a ) C * OLD-NODES @ + ;
: OUT-NODE ( first place -- n )
  #NODES @ DUP NODE >R  SWAP R@ 4 + !  DUP 1+ R@ 8 + !  SWAP R> !  1 #NODES +! ;
: OUT-MADE ( m -- )
  DUP 8 + @ 10 LSHIFT 4000 OR T span OR 0 OUT-NODE SWAP                            ( n m )
  DUP C + @ DUP LONG @ IF SWAP 8 + @ 10 LSHIFT 4100 OR T #text OR SWAP OUT-NODE DROP ELSE 2DROP THEN  #NODES @ SWAP NODE 8 + ! ;
: SHUT-ONE ( -- ) -1 #OPENED +!  #OPENED @ C * OPENED @ + >R  R@ 8 + @ ?DUP IF OUT-MADE THEN  #NODES @ R> 4 + @ NODE 8 + ! ;
: SHUT-TO  ( n -- ) BEGIN #OPENED @ DUP IF 1- C * OPENED @ + @ OVER > 0= THEN WHILE SHUT-ONE REPEAT DROP ;
: TREE-AGAIN ( -- ) \ with those of MADE, without the ones it had
  DEEPEST 20 + C * BORROW OPENED !  0 #OPENED !  MADE @ M> !  -1 #MADE @ 10 * MADE @ + !
  #KEPT @ FOR R@ 1- 8 * KEPT + DUP @ @ SWAP 4 + ! NEXT
  #NODES @ 0 #NODES !  0 BEGIN 2DUP > WHILE  BREATH  DUP SHUT-TO                           ( all n )
    DUP OLD-NODE DUP 1+ C@ 40 AND IF DROP ELSE
      DUP @ OVER 4 + @ ROT 8 + @ >R OUT-NODE  2DUP KEEP-UP  #OPENED @ C * OPENED @ +  R> OVER !  TUCK 4 + !  0 SWAP 8 + !  1 #OPENED +!
      BEGIN M> @ @ OVER = WHILE  M> @ DUP 4 + @ 1 = IF OUT-MADE ELSE #OPENED @ 1- C * OPENED @ + 8 + ! THEN  10 M> +! REPEAT
    THEN 1+ REPEAT  SHUT-TO DROP ;
: OLD-TREE ( -- ) \ as PARSE left it
  EXTRA @ 0= IF EXIT THEN  0 EXTRA !  0 #MADE !  10 BORROW MADE !  NODES @ OLD-NODES !  TREE-AGAIN ;
: NEW-TREE ( -- )
  #MADE @ 0= IF EXIT THEN  #NODES @ C *  DUP DEEPEST 60 + C * + #MADE @ 18 * + TREE-END + ROOF @ U< 0= IF DROP  TWIN @ 2 = IF FULL THROW THEN EXIT THEN
  DUP BORROW DUP OLD-NODES !  NODES @ SWAP ROT CELLS>  TREE-AGAIN  -1 EXTRA ! ;
: MADE-TEXTS ( -- ) \ now their texts have a place
  EXTRA @ IF #NODES @ FOR R@ 1- NODE DUP 1+ C@ 41 = IF 4 + DUP @ LONG SWAP ! ELSE DROP THEN NEXT THEN ;
: POP-DEPTH ( -- ) DEPTH# @ REC C4 + @ VAR-POOL> !  -1 DEPTH# +! ;
: TREE-STYLES ( -- )
  0 DEPTH# !  0 ANC# !  ANCS @ DUP 1000 NAUGHTS 1 SWAP !  RECORDS @ /REC ERASE  #NODES @ 0 REC 4 + !  RECORDS @ /REC DEEPEST 4 + * + 0 REC 10 + !
  VAR-POOL @ 0 REC C4 + !  0 0 REC C0 + !
  INITIAL 0 REC 30 + /STYLE CELLS>  INITIAL NUMBER-OF DROP  INITIAL .SIZE + W@ ROOT-SIZE !
  1 BEGIN DUP #NODES @ < WHILE  BREATH
    BEGIN DUP DEPTH# @ REC 4 + @ < 0= WHILE POP-DEPTH REPEAT
    DUP TAG-OF 4 < IF DEPTH# @ IF DUP OF-TEXT OVER NODE 2 + W! THEN 1+ ELSE
      DUP ELEMENT  SHARED @ IF SHARE @ C + @ ELSE STY @ NUMBER-OF THEN  2DUP SWAP NODE 2 + W!
      DEPTH# @ 1 = IF .SIZE SW@ ROOT-SIZE ! THEN  SHARED @ IF DROP DUP MAKE-TOO ELSE OVER SWAP MAKE THEN
      DUP UNSEEN? .SHOW S@ 0= OR DEPTH# @ DEEPEST > OR IF NEXT-OF POP-DEPTH ELSE 1+ THEN THEN REPEAT DROP ;
: ALWAYS-NAMED ( -- ) \ ATTR, sees those, and :checked and the like
  S" width height bgcolor align valign color size border cellpadding cellspacing nowrap type text clear leftmargin topmargin checked disabled required placeholder =c =f =i "
  OVER + SWAP BEGIN 2DUP > WHILE DUP BEGIN COUNT 20 = UNTIL SWAP  OVER OVER - 1- LOW-HASH AS-ATTR NAMES REPEAT 2DROP ;
: STYLES   ( -- )
  TREE-END LAID> !  WEB-END -4 AND ROOF !  OLD-TREE  TREE-END LAID> !  WEB-END -4 AND ROOF !  FIND-SHEETS
  0 VARS !  0 ANY-MADE !  0 #MADE !  0 REACH !  0 #STYLES !  0 #BESIDE !  0 IMPORTANT !
  400 BORROW DUP BUCKETS ! 400 NAUGHTS  400 BORROW DUP MADE-KEYS ! 400 NAUGHTS  2000 BORROW DUP ALIKES ! 2000 NAUGHTS
  MADE# 10 * BORROW MADE !  LONGS# BORROW DUP LONGS ! 1000 NAUGHTS  1000 LONGS> !
  8000 BORROW DUP SHARES ! 8000 NAUGHTS  0 KINS !  0 NAMED-FOR !  NAMED-BY 4000 NAUGHTS  0 #TESTS !  ALWAYS-NAMED
  0 NEST !  FIRST-STYLE  4000 BORROW 4000 + CLASSES-END !  /REC DEEPEST 4 + * BORROW RECORDS !  1000 BORROW ANCS !
  4000 BORROW DUP VAR-POOL ! DUP VAR-POOL> ! 4000 + VAR-END !  ROOF @ STYLES-TOP !
  0 HEAVIER ! OWN-SHEET SHEET  8000 HEAVIER !  BY-CLASSES @ 'CLASSES @ AND IF 'CLASSES @ EXECUTE THEN  ALL-SHEETS
  TREE-STYLES  NEW-TREE
  #STYLES @ /STYLE * STYLES-TOP @ OVER - TREE-END ROT 2DUP + DUP STYLES-TOP ! LAID> ! CELLS>
  LONGS @ 1000 +  LAID> @  LONGS> @ 1000 -  OVER 1000 - LONGS !  DUP LAID> +!  CELLS>  MADE-TEXTS  TREE# @ NAMED-FOR !  41 #TESTS !  WEB-END -4 AND ROOF ! ;
NATIVE-OFF
0 OF-PAGE !
DECIMAL
