\ change.fth: a page that a program changes: its tree, and the layout after that. See ../BROWSER.md. Needs view.fth's files up to get.fth.
\ For web/dom.fth, which gives scripts their document. All words for it begin with D-. This is what they do; all numbers are hex.
\
\ A NODE HERE IS A HANDLE: a number from 1 on that stays the same while the tree changes, not the number that html.fth has for it.
\ 0 is "no such node". Any other cell is taken for a bad handle and does nothing or gives 0; none of these words ever throws, but
\ D-UPDATE when it is stopped (CANNOT-GO, as in LAYOUT). Texts are UTF-8 as a u, without entities; those that come back are good only
\ until the next word of this file: copy them. Names of elements and attributes come back in lower case. Upper case works, too.
\
\   D-ON      ( -- f )               the page at hand (THE-PAGE) can be changed from now on; its nodes get their handles. Say it
\                                    before the first script, after the first LAYOUT or without any. 0: no room, or no page
\   D-OFF     ( -- )                 all handles are over. Whoever opens another page says it by himself (ARRIVED, SHOW-PAGE)
\   D-ON?     ( -- f )               D-BUSY? ( -- f ) see below
\ the tree
\   D-DOC     ( -- node )            the document, 1.  D-ROOT D-HEAD D-BODY ( -- node | 0 ) those elements
\   D-KIND    ( node -- n )          0 a bad handle, 1 element, 3 text, 8 comment, 9 document, A doctype: as nodeType
\   D-UP D-FIRST D-LAST D-NEXT D-PREV ( node -- node | 0 )
\   D-IN?     ( node above -- f )    is it in there, or the same?
\   D-NAME    ( node -- a u )        "div"; #text and so on for the others.  D-SPACE ( node -- n ) 0 HTML, 8 SVG, 10 MathML
\   D-OWN     ( node -- a )          a cell for the caller, first 0: his object, and whether somebody listens
\ new ones: they are nowhere until D-PUT, and stay after D-OUT until D-FREE
\   D-NEW     ( name u space -- node | 0 )      0: a bad name, or no room
\   D-TEXT    ( a u -- node | 0 )    D-COMMENT ( a u -- node | 0 )
\   D-COPY    ( node deep? -- node | 0 )
\   D-PUT     ( node parent before -- f )       before: a child of that parent, or 0 for the end. It leaves the place it had.
\                                    0: it cannot be (into itself, into a text ..)
\   D-OUT     ( node -- )            out of its parent
\   D-FREE    ( node -- )            it and all in it, if it has no parent: the handles may be given to others
\ texts
\   D-TEXT@   ( node -- a u )        of a text or comment.  D-TEXT! ( a u node -- f )
\   D-TEXTS   ( node xt -- )         xt ( a u -- ) for each piece of text in it: textContent. Set it with D-EMPTY and D-TEXT
\   D-EMPTY   ( node -- )            all children out; they are not freed
\ attributes
\   D-ATTR@   ( node name u -- a u -1 | 0 )
\   D-ATTR!   ( a u node name u -- f )          class, id, style, href .. all the same way
\   D-ATTR-   ( node name u -- )     away with it
\   D-ATTR#   ( node i -- name u a u -1 | 0 )   the i-th, from 0
\   D-STYLE@  ( node name u -- a u -1 | 0 )     one property of its style="..", as written there
\   D-STYLE!  ( a u node name u -- f )          and set; u = 0: away with it
\ what a field shows, apart from its attributes. D-AS-HTML and D-ATTR# do not show it, D-COPY copies it; selectors see :checked and :focus
\   D-VALUE!  ( a u node -- )        input, textarea, select: this text and not value=".." or what is in it.  D-VALUE@ ( node -- a u -1 | 0 ) if set
\   D-CHECK!  ( f node -- )          a box to check
\   D-FOCUS!  ( node | 0 -- )        that one has it now, and nobody else
\ as HTML
\   D-HTML!   ( a u node -- f )      innerHTML: what was in it is out, and freed where D-OWN is 0
\   D-AS-HTML ( node self? xt -- )   xt ( a u -- ) for each piece of it as HTML; self?: outerHTML. xt must not use this file
\ find
\   D-BY-ID   ( a u -- node | 0 )
\   D-SELECT  ( a u -- f )           a selector as in a style sheet, for the next two; 0: we do not know such
\   D-FIND    ( node after -- node | 0 )        the next one inside node that fits, after that one; after = 0 or node: the first
\   D-FITS?   ( node -- f )
\ the layout. Nothing is laid out again by the words above; they only note what has changed
\   D-CHANGED? ( -- f )
\   D-UPDATE  ( -- )                 lays out what has changed, as little as is right; says PAUSE all the time. In view.fth the loop
\                                    calls it by itself before a picture is shown; call it before D-BOX if that has to be exact now
\   D-BOX     ( node -- x y w h f )  in CSS's pixels, 1/40 each, from the top of the page; f = 0: it has no box
\   D-SEEN    ( node prop u -- a u -1 | 0 )     getComputedStyle: display color width padding-left border-top-width .. the ones that D-SEEN has in its
\                                    list. 0: another, or it is in something that is not shown. margin-..: 0px if it is auto
\   D-AT      ( x y -- node )        what is there, in pixels of the glass from the top of the page, or 0
\
\ While D-UPDATE is under way and lets others have their turn (D-BUSY?), there are no nodes: all words above do nothing then.
\ What is in a <template> is neither found nor laid out, but with that element, or one in it, as the node of D-FIND.
\ Handles lie, with the texts that scripts make, in 4 MB behind the text of the page (up to 7FF0 nodes, 1.8 MB of text): tree, styles
\ and boxes move up for them, D-ON.
HEX
-1 OF-PAGE !
VARIABLE D#                        \ so many handles have been given out
VARIABLE D-SPARE                   \ those of them that can be given again, by >NEXT
VARIABLE D-TEXT>                   \ the next text goes here
VARIABLE D-DIRTY                   \ 0 all is laid out, 1 only places in the text changed, 2 and texts, 3 the rest
VARIABLE D-TOP                     \ this one and all in it are in the flat copy; 0: none is
VARIABLE D-FLAT#                   \ so many there
VARIABLE D-SEEK                    \ RECORDS stand before this one of the flat copy; 0: nowhere
VARIABLE D-LAYS                    \ LAYOUTS when the handles got their numbers in the tree that is laid out
VARIABLE D-FOCUSED                 \ the node that has :focus, or 0
VARIABLE D-JOINED                  \ two texts of that tree have become one
0 OF-PAGE !
NATIVE-ON
\ --- a handle's record: 1C bytes as the tree has them while it grows, then 1C the cell of D-OWN, 20 its number in the flat copy,
\ 24 its number in the tree that is laid out or -1, 28 is it given out?
\ 0 free, 1 in use, 2 in use with no on* attributes, 3 in use with at least one ---
2C CONSTANT /HAND   7FF0 CONSTANT D-MOST
: D-BACK   ( n -- a ) 4 * HANDLES @ + 160000 + ;           \ from a number in the flat copy to the record
: D-FLAT   ( n -- a ) C * HANDLES @ + 180000 + ;           \ the flat copy: like the tree of html.fth, of the page or what a selector is for
: D-RECS   ( -- a ) HANDLES @ 1E0000 + ;                   \ for RECORDS, and 18000 behind it for classes
: D-IDS    ( -- a ) HANDLES @ 1FC000 + ;                   \ 100 times the sum of an id and who had it
: D-SELS   ( -- a ) HANDLES @ 1FC800 + ;                   \ 20 cells: the selectors of D-SELECT, 0 the end; then these
: D-MISSES ( -- a ) HANDLES @ 1FF000 + ;                   \ after the selector arena, 40 counted id strings
: FORGET-MISSES ( -- ) D-MISSES 1000 RAM-ERASE ;
: D-PAD    ( i -- a ) 10000 * HANDLES @ + 200000 + ;       \ 0 what we give back, 1 a tag that is made, 2 a style=".."
: D-TEXTS0 ( -- a ) HANDLES @ 230000 + ;
: D-END    ( -- a ) HANDLES @ 3FFFF0 + ;
: >FLAT    ( a -- a ) 20 + ;
: >LAID    ( a -- a ) 24 + ;
: >PLACE   ( a -- a ) 4 + ;
: HAND#    ( i -- a ) /HAND * HANDLES @ + ;
: HAND     ( node -- a | 0 ) \ nobody has to be sure of a node
  HANDLES @ 0= TWIN @ 2 = OR IF DROP 0 EXIT THEN  DUP 1- D# @ U< 0= IF DROP 0 EXIT THEN  HAND# DUP 28 + @ 0= IF DROP 0 THEN ;
: NUM      ( a | 0 -- node | 0 ) DUP IF HANDLES @ - /HAND / THEN ;
: ELEMENT? ( a | 0 -- f ) DUP IF C@ 3 > THEN ;
: NEW-HAND ( place flags tag -- a | 0 )
  D-SPARE @ ?DUP IF DUP >NEXT @ D-SPARE ! ELSE
    D# @ D-MOST < 0= IF 2DROP DROP 0 EXIT THEN  1 D# +!  D# @ HAND# THEN
  DUP B FOR 0 OVER ! 4 + NEXT DROP  >R  R@ C! R@ 1+ C! R@ >PLACE !  -1 R@ >LAID !  1 R@ 28 + !  R> ;
: IN-IT?   ( a above -- f ) SWAP BEGIN 2DUP = IF 2DROP -1 EXIT THEN  >UP @ DUP 0= UNTIL 2DROP 0 ;
: TOPMOST-OF ( a -- a' ) BEGIN DUP >UP @ ?DUP WHILE NIP REPEAT ;
: IN-PAGE? ( a -- f ) TOPMOST-OF 1 HAND# = ;
: PAST-IT  ( a top -- a' | 0 ) \ the next one inside top that is not in a, in the order of the page
  BEGIN 2DUP = IF 2DROP 0 EXIT THEN  OVER >NEXT @ ?DUP IF NIP NIP EXIT THEN  SWAP >UP @ SWAP OVER 0= UNTIL 2DROP 0 ;
: AFTER-IT ( a top -- a' | 0 ) OVER >FIRST @ ?DUP IF NIP NIP ELSE PAST-IT THEN ;

\ --- what has changed ---
: D-LAID   ( -- ) \ the handles get their numbers in the tree that is laid out, if they have not. The flat copy is that of the page
  LAYOUTS @ D-LAYS @ = IF EXIT THEN  LAYOUTS @ D-LAYS !
  D# @ FOR -1 R@ HAND# >LAID ! NEXT
  0 0 BEGIN DUP #NODES @ < WHILE                                                   ( flat laid )
    DUP FLAGS-OF 40 AND IF NEXT-OF ELSE
      OVER D-FLAT# @ < IF 2DUP SWAP D-BACK @ >LAID ! THEN  SWAP 1+ SWAP 1+ THEN REPEAT 2DROP ;
: FLAT,    ( a -- ) \ the next one in the flat copy
  D-FLAT# @ D-FLAT >R  DUP C@ OVER 1+ C@ 8 LSHIFT OR R@ !  DUP >PLACE @ R@ 4 + !  D-FLAT# @ 1+ R> 8 + !
  D-FLAT# @ OVER >FLAT !  D-FLAT# @ D-BACK !  1 D-FLAT# +! ;
: FLATTENED ( top -- ) \ as FLATTEN of html.fth does it
  DUP D-TOP @ = IF DROP EXIT THEN  DUP D-TOP !  0 D-SEEK !  0 D-FLAT# !
  DUP C@ IF 0 0 D-FLAT !  0 0 D-FLAT 4 + !  0 0 D-BACK !  1 D-FLAT# ! THEN          \ no page: then something like one around it
  0 SWAP                                                                           ( depth a )
  BEGIN DUP FLAT,  DUP >FIRST @ ?DUP IF NIP SWAP 1+ SWAP ELSE
    BEGIN DUP D-TOP @ = IF 0 ELSE DUP >NEXT @ 0= THEN WHILE
      >UP @ SWAP 1- SWAP  OVER DEEPEST < IF D-FLAT# @ OVER >FLAT @ D-FLAT 8 + ! THEN REPEAT
    DUP D-TOP @ = IF 2DROP D-FLAT# @ 0 D-FLAT 8 + ! EXIT THEN  >NEXT @ THEN AGAIN ;
: PAGE-FLAT ( -- ) 1 HAND# FLATTENED ;
: D-SURE   ( -- ) LAYOUTS @ D-LAYS @ = 0= D-DIRTY @ 3 < AND IF PAGE-FLAT D-LAID THEN ;
: TOUCH    ( a level -- ) \ said before a is changed so
  0 D-SEEK !  OVER IN-PAGE? 0= IF 3 = IF TOPMOST-OF D-TOP @ = IF 0 D-TOP ! THEN ELSE DROP THEN EXIT THEN  NIP
  D-SURE  DUP 3 = IF 0 D-TOP ! THEN  D-DIRTY @ MAX D-DIRTY ! ;
: NEW-PLACE ( place flags a -- ) \ of its tag or text, in the flat copy too
  >R  1 R@ 28 + !  R@ 1+ C!  R@ >PLACE !  D-TOP @ IF R@ >FLAT @ DUP D-FLAT# @ U< IF
    DUP D-BACK @ R@ = IF D-FLAT  R@ 1+ C@ OVER 1+ C!  R@ >PLACE @ OVER 4 + ! THEN THEN DROP THEN R> DROP ;

\ --- texts of our own: whose, how long with these 8 bytes, the text. When there is no more room the living ones move together ---
: OURS?    ( a -- f ) >PLACE @ D-TEXTS0 D-TEXT> @ WITHIN ;
: SQUEEZED ( -- )
  D-SURE  3 D-DIRTY !  0 D-TOP !                      \ addresses in the styles are over, too
  D-TEXT> @ >R  D-TEXTS0 DUP D-TEXT> !                                             ( from )
  BEGIN DUP R@ U< WHILE  DUP 4 + @ SWAP                                            ( size from )
    DUP @ DUP 28 + @ IF >PLACE @ OVER 8 + = ELSE DROP 0 THEN IF
      D-TEXT> @ 8 + OVER @ >PLACE !  2DUP D-TEXT> @ ROT CELLS>  OVER D-TEXT> +! THEN  + REPEAT R> 2DROP ;
: FITS-IN? ( bytes -- f ) D-TEXT> @ + 10 + D-END U< ;
: TEXT-ROOM? ( bytes -- f ) DUP 1E0000 U< 0= IF DROP 0 EXIT THEN  DUP FITS-IN? IF DROP -1 EXIT THEN  SQUEEZED FITS-IN? ;
VARIABLE S-A   VARIABLE S-U   VARIABLE S-H   VARIABLE S-CELL
: STORED   ( a u handle text? -- f ) \ a tag, or a text with its length before it; 0: no room
  4 AND S-CELL !  S-H !  S-U !  S-A !  S-U @ 1E0000 U< 0= IF 0 EXIT THEN  S-U @ S-CELL @ +  ( bytes )
  S-H @ OURS? IF S-H @ >PLACE @ 4 - @ 8 - OVER < 0= ELSE 0 THEN IF DROP S-H @ >PLACE @ ELSE
    DUP TEXT-ROOM? 0= IF DROP 0 EXIT THEN
    B + -4 AND  S-H @ D-TEXT> @ !  DUP D-TEXT> @ 4 + !  D-TEXT> @ 8 + SWAP D-TEXT> +! THEN   ( place )
  S-A @ OVER S-CELL @ + S-U @ RAM-MOVE  S-CELL @ IF S-U @ OVER ! THEN
  S-CELL @ IF 21 ELSE S-H @ 1+ C@ THEN S-H @ NEW-PLACE  -1 ;
VARIABLE D-TO   VARIABLE D-ENDS    \ where letters go
: >D       ( c -- ) D-TO @ D-ENDS @ U< IF D-TO @ C! 1 D-TO +! ELSE DROP THEN ;
: >D-UTF   ( c -- ) ['] >D UTF, ;
: >DS      ( a u -- ) FOR COUNT >D NEXT DROP ;
: PAD-ON   ( i -- ) D-PAD DUP D-TO !  FFFF + D-ENDS ! ;
: PAD-OFF  ( i -- a u ) D-PAD D-TO @ OVER - ;
: TEXT-ON  ( bytes -- f ) TEXT-ROOM? DUP IF D-TEXT> @ C + D-TO !  D-END D-ENDS ! THEN ;
: TEXT-OFF ( handle -- )
  D-TEXT> @ >R  DUP R@ !  D-TO @ R@ - C - R@ 8 + !  D-TO @ R@ - 3 + -4 AND DUP R@ 4 + ! D-TEXT> +!  R> 8 + 21 ROT NEW-PLACE ;
: SIMPLE?  ( a u -- f ) \ no &, no end of line to be changed
  FOR COUNT DUP 26 = OVER D = OR SWAP 0= OR IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: TEXT@    ( a -- a u ) \ of a text or comment. What has to be decoded is ours from then on
  DUP C@ T #comment = OVER 1+ C@ 20 AND 0= AND IF >PLACE @ COMMENT-AT DROP EXIT THEN
  >R  R@ >PLACE @ R@ 1+ C@ TEXT-AT  R@ 1+ C@ 1 AND IF R> DROP EXIT THEN
  2DUP SIMPLE? IF R> DROP EXIT THEN  DUP TEXT-ON 0= IF R> DROP EXIT THEN
  0 ['] >D-UTF DECODED  R@ TEXT-OFF  R> >PLACE @ DUP 4 + SWAP @ ;
: UNCODED  ( a u -- a u ) 2DUP SIMPLE? IF EXIT THEN  0 PAD-ON 2 ['] >D-UTF DECODED 0 PAD-OFF ;      \ the value of an attribute
: VALUE-OF ( a name u -- a u -1 | 0 )
  >R >R DUP ELEMENT? IF >PLACE @ ELSE DROP 0 THEN  ?DUP 0= IF R> R> 2DROP 0 EXIT THEN
  R> R> ATTR-AT DUP IF DROP UNCODED -1 THEN ;

\ --- a tree of html.fth becomes handles: that of the page, with its texts where they are, or a piece of HTML ---
VARIABLE G-AT   VARIABLE G-OWN     \ what we are in; its >FLAT is where that ends. Do we need the texts for ourselves?
: OWN-TAG  ( a -- f ) \ the text does not stay
  DUP C@ T #comment = IF DUP TEXT@ ROT -1 STORED EXIT THEN  G-OWN @ 0= OVER C@ 4 < OR OVER >PLACE @ 0= OR IF DROP -1 EXIT THEN
  DUP >R >PLACE @ DUP NAME-AT + BEGIN ATTR+ WHILE REPEAT 1+ OVER -  R> 0 STORED ;
: ONE-IN   ( i -- i' f )
  DUP PLACE-OF OVER FLAGS-OF ROT >R R@ TAG-OF NEW-HAND  R> SWAP DUP 0= IF EXIT THEN       ( i a )
  DUP G-AT @ APPEND  2DUP >LAID !  DUP OWN-TAG 0= IF DROP 0 EXIT THEN
  DUP ELEMENT? IF OVER DUP NEXT-OF SWAP 1+ > IF OVER NEXT-OF OVER >FLAT ! DUP G-AT ! THEN THEN DROP 1+ -1 ;
: TEXT-IN  ( i -- i' f ) \ neighbours are one: html.fth ends a text at each <
  DUP 1+ BEGIN DUP G-AT @ >FLAT @ < IF DUP TAG-OF T #text = OVER FLAGS-OF 40 AND 0= AND ELSE 0 THEN WHILE 1+ REPEAT      ( i j )
  2DUP 1- = G-OWN @ 0= AND  OVER 1- TEXT-OF + TXT-END @ = DUP >R 0= AND 0= IF
    2DUP 0 ROT ROT SWAP BEGIN 2DUP > WHILE DUP TEXT-OF NIP >R ROT R> + ROT ROT 1+ REPEAT 2DROP  TEXT-ON IF
      R> DROP  0 0 T #text NEW-HAND DUP 0= IF NIP EXIT THEN >R                     ( i j ; handle )
      OVER R@ >LAID !  R@ G-AT @ APPEND  2DUP 1- < IF -1 D-JOINED ! THEN
      SWAP BEGIN 2DUP > WHILE DUP ['] >D-UTF FOR-TEXT 1+ REPEAT DROP  R> TEXT-OFF -1 EXIT THEN
    G-OWN @ R@ OR IF R> 2DROP 0 EXIT THEN THEN  R> 2DROP
  DUP PLACE-OF OVER FLAGS-OF T #text NEW-HAND DUP 0= IF EXIT THEN  2DUP >LAID !  G-AT @ APPEND 1+ -1 ;
: GRAFTED  ( first a own? -- f ) \ from that node on all goes into a; 0: there was no room for all
  G-OWN !  DUP G-AT !  #NODES @ SWAP >FLAT !
  BEGIN DUP #NODES @ < WHILE
    BEGIN DUP G-AT @ >FLAT @ < 0= WHILE G-AT @ >UP @ G-AT ! REPEAT
    DUP FLAGS-OF 40 AND IF NEXT-OF -1 ELSE DUP TAG-OF T #text = IF TEXT-IN ELSE ONE-IN THEN THEN
    0= IF DROP 0 EXIT THEN REPEAT DROP -1 ;
: D-ON?    ( -- f ) HANDLES @ 0= 0= ;
: D-BUSY?  ( -- f ) TWIN @ 2 = ;
: LIVE?    ( -- f ) D-ON? D-BUSY? 0= AND ;
: D-ON     ( -- f )
  HANDLES @ IF -1 EXIT THEN  #NODES @ 2 < TWIN @ OR OPENING? @ OR IF 0 EXIT THEN
  PAINT-END @ IF LISTS @ ELSE TREE-END THEN 580000 + WEB-END U< 0= IF 0 EXIT THEN
  TXT-END @ >R  NODES @ >R  PAINT-END @ IF R@ TWIN-AT !  R@ 400000 + TWIN-TO !  2 TWIN !  SETTLED ELSE R@ DUP 400000 + #NODES @ C * UP-THERE THEN
  R@ 400000 + DUP NODES !  WEB> !  R> HANDLES !  R> TXT-END !     \ the text stays: its end is where the tree was, not moved with it
  0 D# !  0 D-SPARE !  0 D-FOCUSED !  D-TEXTS0 D-TEXT> !  0 D-TOP !  0 D-JOINED !  0 D-DIRTY !  0 D-FLAT# !  0 D-SEEK !  LAYOUTS @ D-LAYS !  D-IDS 800 RAM-ERASE  FORGET-MISSES  0 D-SELS !
  0 0 0 NEW-HAND 0 OVER >LAID !  1 SWAP 0 GRAFTED 0= IF 0 HANDLES ! 0 EXIT THEN
  D-END TXT-END !  PAINT-END @ 0= IF 3 D-DIRTY ! THEN  -1 ;
: D-OFF    ( -- ) 0 HANDLES ! ;

\ --- the tree ---
: D-DOC    ( -- node ) 1 ;
: D-KIND   ( node -- n )
  HAND DUP 0= IF EXIT THEN  C@ DUP 3 > IF DROP 1 EXIT THEN  DUP 0= IF DROP 9 EXIT THEN  1- DUP 0= IF DROP 3 ELSE 1 = IF 8 ELSE A THEN THEN ;
: LINKED-BY ( node offset -- node ) SWAP HAND DUP IF + @ NUM ELSE NIP THEN ;
: D-UP     ( node -- node ) 10 LINKED-BY ;
: D-FIRST  ( node -- node ) 14 LINKED-BY ;
: D-LAST   ( node -- node ) 18 LINKED-BY ;
: D-NEXT   ( node -- node ) 8 LINKED-BY ;
: D-PREV   ( node -- node ) C LINKED-BY ;
: CHILD-SO ( node tag -- node | 0 ) SWAP HAND DUP IF >FIRST @ BEGIN DUP IF 2DUP C@ = 0= ELSE 0 THEN WHILE >NEXT @ REPEAT THEN NIP NUM ;
: D-ROOT   ( -- node ) 1 T html CHILD-SO ;
: D-HEAD   ( -- node ) D-ROOT T head CHILD-SO ;
: D-BODY   ( -- node ) D-ROOT DUP T body CHILD-SO ?DUP IF NIP ELSE T frameset CHILD-SO THEN ;
: D-IN?    ( node above -- f ) HAND SWAP HAND SWAP 2DUP 0= SWAP 0= OR IF 2DROP 0 ELSE IN-IT? THEN ;
: D-LOW    ( a u -- a u ) 1 PAD-ON FF MIN FOR COUNT LOW >D NEXT DROP 1 PAD-OFF ;
: NAME>    ( a -- a u ) DUP C@ FF = OVER 1+ C@ 18 AND OR IF >PLACE @ NAME-AT ELSE C@ TAG-NAME THEN ;
: D-NAME   ( node -- a u )
  HAND DUP 0= IF 0 EXIT THEN  DUP C@ T #doctype = IF >PLACE @ DOCTYPE-AT D-LOW EXIT THEN
  DUP 1+ C@ 18 AND IF NAME> ELSE NAME> D-LOW THEN ;
: D-SPACE  ( node -- n ) HAND DUP IF 1+ C@ 18 AND THEN ;
CREATE NOBODYS 8 ALLOT             \ the cell of a bad handle
: D-OWN    ( node -- a ) HAND DUP IF 1C + ELSE DROP NOBODYS 0 OVER ! THEN ;
: NAME-FITS? ( a u -- f ) \ can it stand in a tag?
  DUP 1- FF U< 0= IF 2DROP 0 EXIT THEN
  FOR COUNT DUP 21 < OVER 22 = OR OVER 27 = OR OVER 2F = OR OVER 3C = OR SWAP 3D 3F WITHIN OR IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: GIVEN-BACK ( a -- ) \ one handle
  0 OVER 28 + !  0 OVER >PLACE !  -1 OVER >LAID !  D-SPARE @ OVER >NEXT !  D-SPARE ! ;
: ALL-BACK ( a -- ) \ and all in it; nothing holds it
  DUP D-TOP @ = IF 0 D-TOP ! THEN  0 D-SEEK !
  DUP BEGIN DUP >FIRST @ ?DUP IF NIP ELSE                                          ( top a )
    2DUP = IF GIVEN-BACK DROP EXIT THEN
    DUP >NEXT @ OVER >UP @ ROT GIVEN-BACK  2DUP >FIRST ! SWAP ?DUP IF NIP THEN THEN AGAIN ;
: D-FREE   ( node -- ) HAND DUP 0= IF DROP EXIT THEN  DUP >UP @ OVER C@ 0= OR IF DROP EXIT THEN  ALL-BACK ;
: STORED?  ( a u handle text? -- node | 0 ) OVER >R STORED R> SWAP IF NUM ELSE GIVEN-BACK 0 THEN ;
: D-NEW    ( name u space -- node | 0 )
  LIVE? 0= IF 2DROP DROP 0 EXIT THEN
  >R  2DUP NAME-FITS? IF OVER C@ LETTER? ELSE 0 THEN 0= IF R> DROP 2DROP 0 EXIT THEN
  2DUP >TAG R@ 18 AND IF R@ 18 AND SWAP FOREIGN-TAG ELSE DUP HTML-TAGS < 0= IF DROP FF THEN 0 SWAP THEN   ( name u flags tag ; space )
  OVER OVER FF = OR R> DROP  >R  0 ROT ROT NEW-HAND  R>                            ( name u handle text? )
  OVER 0= IF 2DROP 2DROP 0 EXIT THEN  0= IF NUM NIP NIP EXIT THEN
  >R  1 PAD-ON 3C >D >DS 3E >D 1 PAD-OFF R> 0 STORED? ;
: WITH-TEXT ( a u tag -- node | 0 )
  LIVE? 0= IF 2DROP DROP 0 EXIT THEN  0 21 ROT NEW-HAND DUP IF -1 STORED? ELSE NIP NIP THEN ;
: D-TEXT   ( a u -- node | 0 ) T #text WITH-TEXT ;
: D-COMMENT ( a u -- node | 0 ) T #comment WITH-TEXT ;
VARIABLE C-NEW   VARIABLE C-TOP   VARIABLE C-ALL
: COPIED   ( a -- a' | 0 ) \ without what is in it
  >R  R@ OURS? IF R@ >PLACE @ 4 - @ TEXT-ROOM? 0= IF R> DROP 0 EXIT THEN THEN
  0 R@ 1+ C@ R@ C@ NEW-HAND DUP C-NEW ! 0= IF R> DROP 0 EXIT THEN
  R@ >PLACE @  R@ OURS? 0= IF C-NEW @ >PLACE ! R> DROP C-NEW @ EXIT THEN
  R> 1+ C@ 20 AND IF DUP 4 + SWAP @ -1 ELSE DUP 4 - @ 8 - 0 THEN
  C-NEW @ SWAP STORED IF C-NEW @ ELSE C-NEW @ GIVEN-BACK 0 THEN ;
: D-COPY   ( node deep? -- node | 0 )
  SWAP HAND DUP IF DUP C@ 0= IF DROP 0 THEN THEN  DUP 0= IF NIP EXIT THEN          ( deep? a )
  DUP COPIED DUP 0= IF NIP NIP EXIT THEN  ROT 0= IF NIP NUM EXIT THEN  OVER C-TOP !  DUP C-ALL !      ( a copy )
  BEGIN OVER >FIRST @ ?DUP IF ROT DROP SWAP ELSE
      BEGIN OVER C-TOP @ = IF 2DROP C-ALL @ NUM EXIT THEN  OVER >NEXT @ 0= WHILE >UP @ SWAP >UP @ SWAP REPEAT
      >UP @ SWAP >NEXT @ SWAP THEN                                                 ( next where )
    OVER COPIED DUP 0= IF 2DROP DROP C-ALL @ ALL-BACK 0 EXIT THEN  DUP ROT APPEND AGAIN ;
VARIABLE PUT-N   VARIABLE PUT-UP   VARIABLE PUT-AT
\ A rolling log can append text and remove its oldest text without
\ changing element positions or :empty. Require another nonempty text
\ node and a known display:none parent. Rebuild before the next layout.
: HIDDEN-TEXT? ( parent changed -- f )
  D-DIRTY @ PAINT-END @ 0= OR LAYOUTS @ D-LAYS @ = 0= OR IF 2DROP 0 EXIT THEN
  DUP C@ T #text = 0= IF 2DROP 0 EXIT THEN
  OVER C@ T div = 0= IF 2DROP 0 EXIT THEN
  OVER >LAID @ DUP 0 > 0= IF DROP 2DROP 0 EXIT THEN
  DISPLAY-OF IF 2DROP 0 EXIT THEN
  SWAP >FIRST @ 2DUP = IF >NEXT @ THEN NIP
  DUP IF DUP C@ T #text = IF TEXT@ NIP 0= 0= ELSE DROP 0 THEN THEN ;
: HIDDEN-APPEND? ( -- f )
  PUT-AT @ PUT-N @ >UP @ OR IF 0 EXIT THEN PUT-UP @ PUT-N @ HIDDEN-TEXT? ;
: TEXT-JOINED 0 D-SEEK ! 0 D-TOP ! -1 D-JOINED ! ;
: D-PUT    ( node parent before -- f )
  DUP IF HAND DUP 0= IF DROP 2DROP 0 EXIT THEN THEN PUT-AT !  HAND PUT-UP !  HAND PUT-N !
  PUT-N @ DUP IF C@ THEN 0=  PUT-UP @ 0= OR IF 0 EXIT THEN                          \ nobody, or the page
  PUT-UP @ C@ DUP 0= SWAP 3 > OR 0=  PUT-UP @ C@ 0= PUT-N @ C@ T #text = AND OR IF 0 EXIT THEN
  PUT-AT @ ?DUP IF >UP @ PUT-UP @ = 0= IF 0 EXIT THEN THEN  PUT-UP @ PUT-N @ IN-IT? IF 0 EXIT THEN
  PUT-AT @ PUT-N @ = IF PUT-N @ >NEXT @ PUT-AT ! THEN
  PUT-N @ >UP @ PUT-UP @ =  PUT-N @ >NEXT @ PUT-AT @ = AND IF -1 EXIT THEN          \ there it is
  HIDDEN-APPEND? IF
    TEXT-JOINED PUT-N @ PUT-UP @ APPEND -1 EXIT
  THEN
  PUT-N @ ELEMENT? IF FORGET-MISSES THEN
  PUT-N @ 3 TOUCH  PUT-UP @ 3 TOUCH  PUT-N @ TAKE-OUT  PUT-N @ PUT-AT @ ?DUP IF PUT-BEFORE ELSE PUT-UP @ APPEND THEN  -1 ;
: D-OUT ( node -- )
  HAND ?DUP IF DUP >UP @ ?DUP IF
    OVER HIDDEN-TEXT? IF TEXT-JOINED -1 OVER >LAID ! ELSE DUP 3 TOUCH THEN
    TAKE-OUT ELSE DROP THEN THEN ;
: D-EMPTY  ( node -- ) HAND ?DUP 0= IF EXIT THEN  DUP >FIRST @ IF DUP 3 TOUCH THEN  BEGIN DUP >FIRST @ ?DUP WHILE TAKE-OUT REPEAT DROP ;

\ --- texts and attributes ---
VARIABLE T-H   VARIABLE T-NM   VARIABLE T-NM#   VARIABLE T-VAL   VARIABLE T-VAL#   VARIABLE T-SET       \ of what is being set
: EXACTLY?   ( a u a u -- f ) \ SAME? does not mind upper case
  ROT OVER = 0= IF 2DROP DROP 0 EXIT THEN  FOR OVER C@ OVER C@ = 0= IF R> 2DROP DROP 0 EXIT THEN 1+ SWAP 1+ SWAP NEXT 2DROP -1 ;
: BLANKS?  ( a u -- f ) FOR COUNT WHITE? 0= IF R> 2DROP 0 EXIT THEN NEXT DROP -1 ;
: D-TEXT@  ( node -- a u ) HAND DUP IF DUP C@ IN{ #text #comment } IF TEXT@ EXIT THEN THEN DROP 0 0 ;
: TEXT-LEVEL ( -- level ) \ what does another text in T-H change?
  T-H @ C@ T #comment = IF 1 EXIT THEN  T-H @ >UP @ DUP 0= IF EXIT THEN
  C@ DUP T style = IF DROP 3 EXIT THEN  IN{ script template title noscript noframes noembed iframe } IF 1 EXIT THEN
  T-H @ TEXT@ BLANKS? T-VAL @ T-VAL# @ BLANKS? = IF 2 ELSE 3 THEN ;
: D-TEXT!  ( a u node -- f )
  HAND DUP IF DUP C@ IN{ #text #comment } ELSE 0 THEN 0= IF DROP 2DROP 0 EXIT THEN  T-H !  T-VAL# !  T-VAL !
  T-H @ TEXT@ T-VAL @ T-VAL# @ EXACTLY? IF -1 EXIT THEN
  T-H @ TEXT-LEVEL TOUCH  T-VAL @ T-VAL# @ T-H @ -1 STORED ;
: D-TEXTS  ( node xt -- ) \ xt ( a u -- )
  >R HAND DUP IF DUP BEGIN DUP WHILE DUP C@ T #text = IF DUP TEXT@ R@ EXECUTE THEN OVER AFTER-IT REPEAT DROP THEN DROP R> DROP ;
: D-ATTR@  ( node name u -- a u -1 | 0 ) >R >R HAND R> R> VALUE-OF ;
: ON-ATTR? ( place -- f ) \ script dispatch checks many event names on the same path
  DUP 0= IF EXIT THEN NAME-AT + BEGIN ATTR+ WHILE
    AN# @ 2 > IF AN @ DUP C@ 20 OR 6F = SWAP 1+ C@ 20 OR 6E = AND IF DROP -1 EXIT THEN THEN
  REPEAT DROP 0 ;
: D-HANDLERS? ( node -- f )
  HAND DUP ELEMENT? 0= IF DROP 0 EXIT THEN
  DUP 28 + @ DUP 1 = IF DROP DUP >PLACE @ ON-ATTR? 2 SWAP - 2DUP SWAP 28 + ! THEN NIP 3 = ;
: NEXT-ATTR ( a -- a' f ) BEGIN ATTR+ DUP IF AN @ C@ 3D = ELSE 0 THEN WHILE DROP REPEAT ;       \ not those of D-VALUE! and so on
: D-ATTR#  ( node i -- name u a u -1 | 0 )
  SWAP HAND DUP ELEMENT? IF >PLACE @ ELSE DROP 0 THEN  DUP 0= IF NIP EXIT THEN  NAME-AT +          ( i a )
  BEGIN NEXT-ATTR WHILE OVER 0= IF 2DROP AN @ AN# @ D-LOW AV @ AV# @ UNCODED -1 EXIT THEN SWAP 1- SWAP REPEAT 2DROP 0 ;
: UNNAMED? ( a u -- f ) \ does no selector know these classes?
  BEGIN BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT DUP WHILE
    2DUP BEGIN DUP IF OVER C@ WHITE? 0= ELSE 0 THEN WHILE STEP REPEAT              ( a u rest u )
    >R NIP DUP >R  OVER - NAME-HASH NAMED? IF R> R> 2DROP 0 EXIT THEN  R> R> REPEAT 2DROP -1 ;
: ITS-NAME? ( str u -- f ) T-NM @ T-NM# @ 2SWAP IS? ;
: ITS-START? ( str u -- f ) T-NM @ T-NM# @ 2SWAP STARTS-SO? ;
: ATTR-LEVEL ( -- level )
  BY-CLASSES @  NAMED-FOR @ TREE# @ = 0= OR IF 3 EXIT THEN
  T-NM @ T-NM# @ LOW-HASH AS-ATTR NAMED? IF 3 EXIT THEN  T-H @ S" style" VALUE-OF IF 2DROP 3 EXIT THEN
  S" class" ITS-NAME? S" id" ITS-NAME? OR IF
    T-SET @ IF T-VAL @ T-VAL# @ UNNAMED? ELSE -1 THEN  T-H @ T-NM @ T-NM# @ VALUE-OF IF UNNAMED? AND THEN IF 1 ELSE 3 THEN EXIT THEN
  S" =v" ITS-NAME? IF T-H @ C@ IN{ input textarea select } IF 3 ELSE 1 THEN EXIT THEN
  S" data-" ITS-START? S" aria-" ITS-START? OR S" on" ITS-START? OR S" title" ITS-NAME? OR S" role" ITS-NAME? OR S" tabindex" ITS-NAME? OR IF 1 ELSE 3 THEN ;
VARIABLE Q-ALL
: QUOTED,  ( a u all? -- ) \ ="..": is an & only that, or, in what was there, the start of something?
  Q-ALL !  3D >D 22 >D  FOR COUNT DUP 22 = IF DROP S" &quot;" >DS ELSE DUP 26 = Q-ALL @ AND IF DROP S" &amp;" >DS ELSE >D THEN THEN NEXT DROP  22 >D ;
: NEW-ATTR, ( -- ) T-SET @ IF 20 >D T-NM @ T-NM# @ >DS T-VAL @ T-VAL# @ -1 QUOTED, 0 T-SET ! THEN ;
: TAGGED-AT ( level -- f ) \ the tag of T-H is written anew
  T-H @ SWAP TOUCH  1 PAD-ON  3C >D  T-H @ NAME> >DS
  T-H @ >PLACE @ ?DUP IF NAME-AT + BEGIN ATTR+ WHILE
      AN @ AN# @ T-NM @ T-NM# @ IS? IF NEW-ATTR, ELSE 20 >D AN @ AN# @ >DS AV @ AV# @ 0 QUOTED, THEN REPEAT DROP THEN
  NEW-ATTR, 3E >D  D-TO @ D-ENDS @ = IF 0 EXIT THEN                                \ more than 64 KB
  1 PAD-OFF T-H @ 0 STORED ;
: TAGGED ATTR-LEVEL TAGGED-AT ;
: FOR-ATTR ( node name u -- f ) T-NM# ! T-NM !  HAND DUP T-H !  ELEMENT? ;
: D-ATTR-  ( node name u -- ) FOR-ATTR IF T-H @ T-NM @ T-NM# @ VALUE-OF IF 2DROP 0 T-SET ! TAGGED DROP THEN THEN ;
: ATTR-SET ( a u node name u -- f )
  FOR-ATTR 0= IF 2DROP 0 EXIT THEN  T-VAL# ! T-VAL !
  T-H @ T-NM @ T-NM# @ VALUE-OF IF T-VAL @ T-VAL# @ EXACTLY? IF -1 EXIT THEN THEN
  T-NM @ T-NM# @ S" id" IS? IF D-IDS 800 RAM-ERASE FORGET-MISSES THEN  -1 T-SET !  TAGGED ;
: D-ATTR!  ( a u node name u -- f )
  2DUP NAME-FITS? 0= IF 2DROP DROP 2DROP 0 EXIT THEN  ATTR-SET ;

: D-VALUE! ( a u node -- ) S" =v" ATTR-SET DROP ;
: D-VALUE@ ( node -- a u -1 | 0 ) S" =v" D-ATTR@ ;
: D-CHECK! ( f node -- ) SWAP IF S" 1" ELSE S" 0" THEN ROT S" =c" ATTR-SET DROP ;
: D-FOCUS! ( node | 0 -- )
  DUP D-FOCUSED @ = IF DROP EXIT THEN  D-FOCUSED @ S" =f" D-ATTR-  DUP D-FOCUSED !  ?DUP IF 0 0 ROT S" =f" ATTR-SET DROP THEN ;

\ --- one property of style=".." ---
VARIABLE ST>   VARIABLE ST-END   VARIABLE DN   VARIABLE DN#   VARIABLE DV   VARIABLE DV#     \ where we are; a name and its value
VARIABLE ST-Q   VARIABLE ST-IN     \ the quote we are in, how many brackets
: TRIMMED  ( a u -- a u )
  BEGIN DUP IF OVER C@ WHITE? ELSE 0 THEN WHILE STEP REPEAT  BEGIN DUP IF 2DUP + 1- C@ WHITE? ELSE 0 THEN WHILE 1- REPEAT ;
: TO-SEMI  ( a -- a' ) \ to the next ; that ends a value, or the end
  0 ST-Q !  0 ST-IN !  BEGIN DUP ST-END @ < WHILE
    DUP C@  ST-Q @ ?DUP IF = IF 0 ST-Q ! THEN ELSE
      DUP 22 = OVER 27 = OR IF ST-Q ! ELSE
        DUP 28 = IF 1 ST-IN +! THEN  DUP 29 = IF ST-IN @ 1- 0 MAX ST-IN ! THEN  3B = ST-IN @ 0= AND IF EXIT THEN THEN THEN 1+ REPEAT ;
: DECL?    ( -- f ) \ the next one, into DN and DV
  BEGIN ST> @ ST-END @ < 0= IF 0 EXIT THEN
    ST> @ DUP TO-SEMI  DUP 1+ ST> !  OVER -  0                                     ( a u n )
    BEGIN 2DUP > IF >R OVER R@ + C@ R> SWAP 3A = 0= ELSE 0 THEN WHILE 1+ REPEAT
    2DUP > IF >R OVER R@ TRIMMED DN# ! DN !  R@ - 1- SWAP R> + 1+ SWAP TRIMMED DV# ! DV !  -1 EXIT THEN  2DROP DROP AGAIN ;
: DECLS-OF ( a -- ) S" style" VALUE-OF 0= IF 0 0 THEN  OVER + ST-END ! ST> ! ;
: D-STYLE@ ( node name u -- a u -1 | 0 ) \ the last one counts
  T-NM# ! T-NM !  HAND DUP 0= IF EXIT THEN DECLS-OF  0 T-VAL !
  BEGIN DECL? WHILE DN @ DN# @ T-NM @ T-NM# @ IS? IF DV @ T-VAL ! DV# @ T-VAL# ! THEN REPEAT
  T-VAL @ DUP IF T-VAL# @ -1 THEN ;
: DECL,    ( name u value u -- ) 2SWAP >DS 3A >D 20 >D >DS 3B >D 20 >D ;
: NEW-DECL, ( -- ) T-SET @ IF T-NM @ T-NM# @ T-VAL @ T-VAL# @ DECL, 0 T-SET ! THEN ;
\ Setting pointer-events to none, querying the element underneath, and
\ restoring the old style needs no new boxes. Keep a single override on
\ a leaf, leaving interned styles shared. Fall back to the cascade for
\ inheritance, priority, style selectors, or another pending change.
VARIABLE ST-REPLACED
: PASS-CHANGE ( node -- laid|-1|0 )
  S" pointer-events" ITS-NAME? 0= IF DROP 0 EXIT THEN
  D-DIRTY @ PAINT-END @ 0= OR TWIN @ OR LAYOUTS @ D-LAYS @ = 0= OR
  BY-CLASSES @ OR NAMED-FOR @ TREE# @ = 0= OR IMPORTANT-POINTERS @ TREE# @ = OR
  S" style" LOW-HASH AS-ATTR NAMED? OR IF DROP 0 EXIT THEN
  HAND DUP >FIRST @ OVER IN-PAGE? 0= OR IF DROP 0 EXIT THEN
  >LAID @ DUP 0 > 0= IF DROP 0 EXIT THEN
  DUP NEXT-OF OVER 1+ = 0= IF DROP 0 EXIT THEN
  T-VAL# @ 0= IF PASS-ONE @ = EXIT THEN
  PASS-ONE @ -1 = 0= ST-REPLACED @ OR T-VAL @ T-VAL# @ S" none" IS? 0= OR IF DROP 0 THEN ;
: PATCH-PLACE ( hand node-address -- )
  OVER 1+ C@ OVER 1+ C! SWAP >PLACE @ SWAP 4 + ! ;
: PASS-STYLE! ( a u node laid|-1 -- f )
  >R S" style" FOR-ATTR DROP T-VAL# ! T-VAL ! -1 T-SET !
  0 TAGGED-AT DUP D-DIRTY @ 0= AND IF
    T-H @ DUP >LAID @ NODE PATCH-PLACE R@ PASS-ONE !
  THEN R> DROP ;
VARIABLE SHIFT-DECL-BLOCK   VARIABLE SHIFT-REQUEST
VARIABLE SHIFT-TEXT   VARIABLE SHIFT-TEXT#
VARIABLE SHIFT-NEW-X   VARIABLE SHIFT-NEW-Y   VARIABLE SHIFT-LAID
: SHIFT-PX? ( a u -- n -1 | 0 )
  TRIMMED DUP 3 8 WITHIN 0= IF 2DROP 0 EXIT THEN
  2DUP + 2 - S" px" SAME? 0= IF 2DROP 0 EXIT THEN 2 -
  DUP 1 = OVER 0= OR IF OVER C@ 2D = IF 2DROP 0 EXIT THEN THEN
  BASE @ >R A BASE ! NUMBER R> BASE !
  IF ZOOM @ * DUP -4000 4000 WITHIN IF -1 EXIT THEN DROP ELSE DROP THEN 0 ;
: SHIFT-XY? ( a u -- x y -1 | 0 )
  2DUP S" translate(" STARTS-SO? 0= IF 2DROP 0 EXIT THEN
  DUP B U< IF 2DROP 0 EXIT THEN 2DUP + 1- C@ 29 = 0= IF 2DROP 0 EXIT THEN
  SWAP A + SHIFT-TEXT ! B - SHIFT-TEXT# !
  0 BEGIN DUP SHIFT-TEXT# @ < IF DUP SHIFT-TEXT @ + C@ 2C = 0= ELSE 0 THEN WHILE 1+ REPEAT
  DUP SHIFT-TEXT# @ = IF DROP 0 EXIT THEN
  DUP SHIFT-TEXT @ SWAP SHIFT-PX? 0= IF DROP 0 EXIT THEN
  SWAP 1+ DUP SHIFT-TEXT @ + SWAP SHIFT-TEXT# @ SWAP -
  SHIFT-PX? IF -1 ELSE DROP 0 THEN ;
: SHIFT-CHANGE? ( node -- f )
  S" transform" ITS-NAME? 0= IF DROP 0 EXIT THEN
  D-DIRTY @ PAINT-END @ 0= OR TWIN @ OR LAYOUTS @ D-LAYS @ = 0= OR
  BY-CLASSES @ OR NAMED-FOR @ TREE# @ = 0= OR
  S" style" LOW-HASH AS-ATTR NAMED? OR SHIFT-DECL-BLOCK @ OR IF DROP 0 EXIT THEN
  HAND DUP >FIRST @ OVER IN-PAGE? 0= OR IF DROP 0 EXIT THEN
  >LAID @ DUP 0 > 0= IF DROP 0 EXIT THEN
  DUP NEXT-OF OVER 1+ = 0= OVER REPLACED? 0= OR IF DROP 0 EXIT THEN
  DUP STYLE-AT .PLACE S@ 3 = 0= .LINED S@ IMPORTANT-MOVE-BIT AND OR IF DROP 0 EXIT THEN SHIFT-LAID !
  T-VAL @ T-VAL# @ SHIFT-XY? 0= IF 0 EXIT THEN SHIFT-NEW-Y ! SHIFT-NEW-X !
  SHIFT-LAID @ SHIFT-BOX? IF SHIFT-NEW-X @ SHIFT-NEW-Y @ SHIFT-LAID @ SHIFT-TO? ELSE 0 THEN ;
VARIABLE MOVE-PAINT?  0 MOVE-PAINT? !
: SHIFT-STYLE! ( a u node -- f )
  S" style" FOR-ATTR DROP T-VAL# ! T-VAL ! -1 T-SET !
  0 TAGGED-AT DUP D-DIRTY @ 0= AND IF
    T-H @ SHIFT-LAID @ NODE PATCH-PLACE
    SHIFT-NEW-X @ SHIFT-NEW-Y @ SHIFT-LAID @ SHIFT-APPLY
    SHIFT-DX @ SHIFT-DY @ OR 0= 0= MOVE-PAINT? !
  THEN ;
: D-STYLE! ( a u node name u -- f )
  0 MOVE-PAINT? !
  2DUP NAME-FITS? 0= IF 2DROP DROP 2DROP 0 EXIT THEN  T-NM# ! T-NM !  DUP >R HAND DUP ELEMENT? 0= IF R> 2DROP 2DROP 0 EXIT THEN
  ROT ROT TRIMMED T-VAL# ! T-VAL !  T-VAL @ T-VAL# @ + ST-END !  T-VAL @ TO-SEMI ST-END @ = ST-Q @ 0= AND 0= IF R> 2DROP 0 EXIT THEN
  DECLS-OF  T-VAL# @ T-SET !  0 ST-REPLACED !  0 SHIFT-DECL-BLOCK !
  S" transform" ITS-NAME? SHIFT-REQUEST !  2 PAD-ON
  BEGIN DECL? WHILE
    SHIFT-REQUEST @ IF
      DN @ DN# @ S" translate" IS?
      DN @ DN# @ S" /*" CONTAINS? OR  DN @ DN# @ S" \" CONTAINS? OR IF -1 SHIFT-DECL-BLOCK ! THEN
    THEN
    DN @ DN# @ T-NM @ T-NM# @ IS? IF -1 ST-REPLACED ! NEW-DECL, ELSE DN @ DN# @ DV @ DV# @ DECL, THEN
  REPEAT NEW-DECL,
  D-TO @ D-ENDS @ = IF R> DROP 0 EXIT THEN  2 PAD-OFF DUP 0= 0= + R>          \ without the last blank
  DUP SHIFT-CHANGE? IF SHIFT-STYLE! EXIT THEN  DUP PASS-CHANGE ?DUP IF PASS-STYLE! ELSE S" style" D-ATTR! THEN ;

\ --- as HTML ---
: HELD?    ( a -- f ) \ does the caller know it, or something in it?
  DUP BEGIN DUP WHILE DUP 1C + @ IF 2DROP -1 EXIT THEN  OVER AFTER-IT REPEAT NIP ;
VARIABLE H-AT   VARIABLE H-FROM    \ whose HTML it is, and where there is room for a tree
: D-HTML!  ( a u node -- f )
  HAND DUP ELEMENT? TWIN @ 0= AND 0= IF DROP 2DROP 0 EXIT THEN  H-AT !
  PAINT-END @ IF LISTS @ 80000 + ELSE TREE-END 1000 + THEN F + -10 AND DUP H-FROM !  90000 + WEB-END U< 0= IF 2DROP 0 EXIT THEN
  D-SURE  H-AT @ 3 TOUCH  NODES @ >R #NODES @ >R TXT-END @ >R
  H-AT @ C@  H-AT @ 1+ C@ 18 AND  H-FROM @  WEB-END 80000 -  ['] FRAGMENT CATCH IF 2DROP 2DROP 2DROP  R> TXT-END ! R> #NODES ! R> NODES ! 0 EXIT THEN
  BEGIN H-AT @ >FIRST @ ?DUP WHILE DUP TAKE-OUT  DUP HELD? IF DROP ELSE ALL-BACK THEN REPEAT
  FORGET-MISSES  H-AT @ -1 GRAFTED  R> TXT-END ! R> #NODES ! R> NODES ! ;
VARIABLE H-XT   VARIABLE H-SELF    \ where the letters go; is the node itself wanted?
VARIABLE E-FROM   VARIABLE E-ATTR
: PIECE,   ( a u -- ) DUP IF H-XT @ EXECUTE ELSE 2DROP THEN ;
: UP-TO,   ( a -- ) E-FROM @ TUCK - PIECE, ;
: MARKUP   ( c -- a u | 0 )
  DUP 26 = IF DROP S" &amp;" EXIT THEN  DUP 3C = IF DROP S" &lt;" EXIT THEN  DUP 3E = IF DROP S" &gt;" EXIT THEN
  22 = E-ATTR @ AND IF S" &quot;" ELSE 0 THEN ;
: ESCAPED, ( a u attribute? -- )
  E-ATTR !  OVER E-FROM !  OVER + SWAP  BEGIN 2DUP > WHILE                          ( end a )
    DUP C@ C2 = IF 2DUP 1+ > IF DUP 1+ C@ A0 = ELSE 0 THEN IF DUP UP-TO, 1+ S" &nbsp;" ELSE 0 THEN ELSE
      DUP C@ MARKUP DUP IF >R >R DUP UP-TO, R> R> THEN THEN
    ?DUP IF PIECE, DUP 1+ E-FROM ! THEN  1+ REPEAT  UP-TO, DROP ;
: BARE?    ( tag -- f ) IN{ area base basefont bgsound br col embed frame hr img input keygen link meta param source track wbr } ;
: OPENED,  ( a -- ) \ its tag, or all of a text
  DUP C@ T #text = IF DUP TEXT@ ROT >UP @ DUP IF C@ IN{ style script xmp iframe noembed noframes plaintext } THEN IF PIECE, ELSE 0 ESCAPED, THEN EXIT THEN
  DUP C@ T #comment = IF S" <!--" PIECE, TEXT@ PIECE, S" -->" PIECE, EXIT THEN
  DUP C@ T #doctype = IF S" <!DOCTYPE " PIECE, >PLACE @ DOCTYPE-AT D-LOW PIECE, S" >" PIECE, EXIT THEN
  DUP C@ 0= IF DROP EXIT THEN
  S" <" PIECE, DUP NUM D-NAME PIECE,
  >PLACE @ ?DUP IF NAME-AT + BEGIN NEXT-ATTR WHILE
    S"  " PIECE, AN @ AN# @ D-LOW PIECE, S" =" PIECE, 22 1 D-PAD C! 1 D-PAD 1 PIECE,  AV @ AV# @ UNCODED -1 ESCAPED,  1 D-PAD 1 + 22 OVER C! 1 PIECE, REPEAT DROP THEN  S" >" PIECE, ;
: SHUT,    ( a -- )
  DUP ELEMENT? 0= IF DROP EXIT THEN  DUP C@ BARE? IF DROP EXIT THEN  S" </" PIECE, NUM D-NAME PIECE, S" >" PIECE, ;
: D-AS-HTML ( node self? xt -- ) \ xt ( a u -- ); it must not use this file
  H-XT !  H-SELF !  HAND DUP 0= IF DROP EXIT THEN  DUP                              ( top a )
  BEGIN 2DUP = H-SELF @ 0= AND 0= IF DUP OPENED, THEN
    DUP >FIRST @ ?DUP IF NIP ELSE
      BEGIN 2DUP = H-SELF @ 0= AND 0= IF DUP SHUT, THEN  2DUP = IF 2DROP EXIT THEN
        DUP >NEXT @ ?DUP IF NIP -1 ELSE >UP @ 0 THEN UNTIL THEN AGAIN ;

\ --- to find nodes: rules.fth does it, in the flat copy ---
VARIABLE F-FROM   VARIABLE F-END   VARIABLE F-IN
: AS-TREE  ( xt -- ) \ the flat copy is the tree for it
  NODES @ >R #NODES @ >R  0 D-FLAT NODES !  D-FLAT# @ #NODES !  -1 UNPAUSED !  CATCH  0 UNPAUSED !  R> #NODES ! R> NODES !  THROW ;
: RECORDED ( n -- n ) \ RECORDS go on to this element, that of the element it is in is there
  DUP NEXT-OF F-FROM @ > IF DUP NEXT-REC READ-NODE ELSE DEPTH# @ REC 1 OVER 1C + +! OVER SWAP 20 + ! THEN ;
: SOUGHT?  ( -- f ) \ does one of the selectors fit the element at DEPTH#?
  D-SELS BEGIN DUP @ ?DUP WHILE
    2000 PATIENCE !  0 #BESIDE !  DEPTH# @ DUP REC SWAP FITS IF DROP -1 EXIT THEN 4 + REPEAT DROP 0 ;
VARIABLE F-FOUND
: TAG-QUERY? ( -- f ) \ one tag, optionally followed by attribute tests, and no combinator
  D-SELS @ DUP 0= IF EXIT THEN  D-SELS 4 + @ IF DROP 0 EXIT THEN
  COUNT 1 = 0= IF DROP 0 EXIT THEN  4 +
  BEGIN COUNT DUP 4 = WHILE DROP 1+ COUNT + COUNT + REPEAT
  SWAP C@ OR 0= ;
: QUERY-ATTRS? ( n -- f )
  D-SELS @ 5 + BEGIN COUNT WHILE
    2DUP SWAP ATTR-FITS? 0= IF 2DROP 0 EXIT THEN  1+ COUNT + COUNT +
  REPEAT 2DROP -1 ;
: SEEK-TAG ( -- ) \ No ancestor records or classes are needed. Leave D-SEEK and its records intact.
  D-SELS @ 1+ @ >R  F-FROM @ BEGIN DUP F-END @ < WHILE
    DUP TAG-OF 3 > IF DUP TAG-HASH R@ = IF DUP QUERY-ATTRS? IF F-FOUND ! R> DROP EXIT THEN THEN THEN
    DUP TAG-OF T template = IF NEXT-OF ELSE 1+ THEN
  REPEAT DROP R> DROP 0 F-FOUND ! ;
: SEEK     ( -- ) \ F-FOUND: the first that fits from F-FROM on, before F-END; or 0
  TAG-QUERY? IF SEEK-TAG EXIT THEN
  D-RECS RECORDS !  D-RECS 1C000 + CLASSES-END !  0 F-FOUND !
  D-SEEK @ DUP 0= SWAP F-FROM @ > OR IF
    1 D-SEEK !  0 DEPTH# !  RECORDS @ /REC RAM-ERASE  #NODES @ 0 REC 4 + !  D-RECS 18000 + 0 REC 10 + ! THEN
  D-SEEK @ BEGIN DUP F-END @ < WHILE
    BEGIN DUP DEPTH# @ REC 4 + @ < 0= WHILE -1 DEPTH# +! REPEAT
    DUP TAG-OF 4 < IF 1+ ELSE  RECORDED  DUP NEXT-OF F-FROM @ > IF
        DUP F-FROM @ < 0= IF SOUGHT? IF DUP F-FOUND ! 1+ D-SEEK ! EXIT THEN
          DUP TAG-OF T template = IF NEXT-OF ELSE 1+ THEN ELSE 1+ THEN ELSE NEXT-OF THEN THEN REPEAT  D-SEEK ! ;
: SELECTORS-IN ( -- ) \ F-FOUND: all were understood
  0 F-FOUND !  D-SELS >R  BEGIN PAST-BLANKS A-SELECTOR 0= IF R> DROP EXIT THEN
    K-MADE @ 0= IF R@ D-SELS 7C + = IF R> DROP EXIT THEN  SELECTOR, R@ !  R> 4 + >R  0 R@ ! THEN
    PAST-BLANKS P@ 2C = WHILE P+ REPEAT  R> DROP  P@ 0= F-FOUND ! ;
: D-SELECT ( a u -- f ) \ for D-FIND and D-FITS?
  LIVE? 0= IF 2DROP 0 EXIT THEN  0 D-SELS !
  LAID> @ >R ROOF @ >R  D-SELS 80 + LAID> !  D-SELS 2800 + ROOF !
  ['] SELECTORS-IN ['] READING-IT CATCH IF 2DROP DROP 0 F-FOUND ! THEN  R> ROOF ! R> LAID> !  F-FOUND @ DUP 0= IF 0 D-SELS ! THEN ;
: FOUND-FROM ( from end -- node | 0 ) F-END !  F-FROM !  ['] SEEK AS-TREE  F-FOUND @ DUP IF D-BACK @ NUM THEN ;
: D-FIND   ( node after -- node | 0 ) \ the next one in it that fits; after: 0 or the one before
  HAND SWAP HAND DUP 0= IF 2DROP 0 EXIT THEN  DUP TOPMOST-OF FLATTENED  DUP F-IN !                    ( after a )
  OVER IF 2DUP IN-IT? 0= IF 2DROP 0 EXIT THEN DROP ELSE NIP THEN
  DUP F-IN @ = 0= OVER C@ T template = AND SWAP >FLAT @ SWAP IF D-FLAT 8 + @ ELSE 1+ THEN  F-IN @ >FLAT @ D-FLAT 8 + @ FOUND-FROM ;
: D-FITS?  ( node -- f ) HAND DUP ELEMENT? 0= IF DROP 0 EXIT THEN  DUP TOPMOST-OF FLATTENED  >FLAT @ DUP 1+ FOUND-FROM 0= 0= ;
: SHOWN-IN? ( a -- f ) \ is it in the page, and in no <template>?
  BEGIN >UP @ DUP 0= IF EXIT THEN  DUP C@ T template = IF DROP 0 EXIT THEN  DUP C@ 0= UNTIL DROP -1 ;
: HAS-ID?  ( a -- f ) S" id" VALUE-OF IF T-VAL @ T-VAL# @ EXACTLY? ELSE 0 THEN ;
: MISS-SLOT ( hash -- a ) 3F AND 40 * D-MISSES + ;
: ID-MISSED ( hash -- )
  T-VAL# @ 40 < IF MISS-SLOT T-VAL# @ OVER C! 1+ T-VAL @ SWAP T-VAL# @ RAM-MOVE ELSE DROP THEN ;
: D-BY-ID  ( a u -- node | 0 ) \ of two that have it, the one we found once stays the one
  LIVE? 0= OVER 0= OR IF 2DROP 0 EXIT THEN  2DUP T-VAL# ! T-VAL !  NAME-HASH DUP FF AND 8 * D-IDS + >R     ( sum ; its place )
  DUP R@ @ = IF R@ 4 + @ HAND DUP IF DUP HAS-ID? IF DUP SHOWN-IN? ELSE 0 THEN IF R> DROP NIP NUM EXIT THEN THEN DROP THEN
  \ Window property probes often repeat the same absent name. Compare
  \ all bytes since even unrelated names can share the same NAME-HASH.
  DUP MISS-SLOT COUNT T-VAL @ T-VAL# @ EXACTLY? IF R> 2DROP 0 EXIT THEN
  1 HAND# BEGIN 1 HAND# OVER C@ T template = IF PAST-IT ELSE AFTER-IT THEN DUP WHILE DUP HAS-ID? IF NUM DUP R@ 4 + ! SWAP R> ! EXIT THEN REPEAT
  R> DROP SWAP ID-MISSED ;

\ --- the layout after that ---
CREATE HOLDS 20 ALLOT              \ who the nodes in KEPT are
VARIABLE 'RELAY                    \ ( -- ) LAYOUT of the tree there is, as wide as it was
: SAME-WIDTH ( -- ) VW @ LAYOUT ;   ' SAME-WIDTH 'RELAY !
VARIABLE 'ANCHOR   0 'ANCHOR !             \ ( -- ) the page on the glass is going to be another: what is at the top?
: OF-LAID  ( n -- a | 0 ) D# @ FOR R@ HAND# 2DUP >LAID @ = OVER 28 + @ AND IF NIP R> DROP EXIT THEN DROP NEXT DROP 0 ;
: HOLD     ( -- ) #KEPT @ FOR R@ 1- DUP KEEPER @ DUP @ ?DUP IF OF-LAID ROT 4 * HOLDS + !  0 SWAP ! ELSE 2DROP THEN NEXT ;
: LET-GO   ( -- ) #KEPT @ FOR R@ 1- DUP 4 * HOLDS + @ DUP IF >LAID @ 0 MAX THEN  SWAP KEEPER @ ! NEXT ;
: PATCHED  ( -- ) \ the tree that is laid out gets the places of the flat copy
  D-FLAT# @ FOR R@ 1- D-BACK @ DUP >LAID @ DUP 0 > OVER #NODES @ < AND IF
    NODE PATCH-PLACE ELSE 2DROP THEN NEXT ;
VARIABLE UP-BY
: STYLES-TOO ( -- ) \ tree and styles once more, beside the old page
  NODES @ TWIN-AT @ BOXES @ NODES @ - CELLS>  TWIN-AT @ NODES @ - DUP UP-BY !  DUP NODES +!  DUP STYLES-TOP +!  DUP LONGS +!  BOXES +!
  EXTRA @ IF #NODES @ FOR R@ 1- NODE DUP 1+ C@ 40 AND IF UP-BY @ SWAP 4 + +! ELSE DROP THEN NEXT THEN ;
: RELAID   ( level beside? -- )
  OVER 3 < IF BOXES @ NODES @ - ELSE D-FLAT# @ C * THEN  400000 + SWAP IF BESIDE? ELSE DROP 0 THEN      ( level beside? )
  IF NODES @ TWIN-TO !  DUP 3 < IF STYLES-TOO ELSE TWIN-AT @ NODES ! THEN THEN
  3 < IF PATCHED -1 STYLED ! ELSE 0 D-FLAT NODES @ D-FLAT# @ DUP #NODES ! C * CELLS>  0 EXTRA ! THEN  'RELAY @ EXECUTE ;
: BOTH-WAYS ( level -- ) \ beside the old page, if there is room
  DUP -1 ['] RELAID CATCH ?DUP 0= IF DROP EXIT THEN  >R 2DROP R>
  DUP FULL = D-BUSY? AND IF DROP NO-TWIN 0 RELAID ELSE THROW THEN ;
: D-CHANGED? ( -- f ) HANDLES @ DUP IF DROP D-DIRTY @ 0= 0= THEN ;
: D-UPDATE ( -- )
  D-CHANGED? D-BUSY? 0= AND 0= IF EXIT THEN  PAGE-FLAT D-SURE
  PAINT-END @ 0= D-JOINED @ OR BOXES @ TREE-END = OR PASS-ONE @ -1 = 0= OR SHIFT-ONE @ -1 = 0= OR IF 3 ELSE D-DIRTY @ THEN
  DUP 1 = IF DROP PATCHED 0 D-DIRTY ! EXIT THEN
  OPENING? @ 0= UNPAUSED !  HOLDS 20 RAM-ERASE  PAINT-END @ IF 'ANCHOR @ ?DUP IF EXECUTE THEN THEN  HOLD
  ['] BOTH-WAYS CATCH  0 UNPAUSED !  ?DUP IF NIP D-BUSY? IF NO-TWIN THEN LET-GO THROW THEN
  D-BUSY? IF TRADE 'ANCHOR @ ?DUP IF EXECUTE THEN TRADE HOLD THEN                               \ it was moved meanwhile
  SETTLED  PAGE-FLAT D-LAID LET-GO  0 D-DIRTY !  0 D-JOINED ! ;
: D-AGAIN  ( -- ) 3 D-DIRTY !  0 D-TOP !  D-UPDATE  0 UNMADE ! ;             \ a layout was stopped, and there was no old page beside it

\ --- where things are, and how they look ---
VARIABLE U-LEFT   VARIABLE U-TOP   VARIABLE U-RIGHT   VARIABLE U-DOWN      \ around some records
: AROUND,  ( rec -- )
  DUP X-OF DUP U-LEFT @ MIN U-LEFT !  OVER W-OF + U-RIGHT @ MAX U-RIGHT !  DUP Y-OF U-TOP @ MIN U-TOP !  REC-END U-DOWN @ MAX U-DOWN ! ;
: LAID-AT  ( node -- n | -1 ) HAND DUP IF >LAID @ ELSE 1- THEN  PAINT-END @ 0= IF DROP -1 THEN ;
: D-BOUNDS?   ( from to texts? -- f ) \ all records of these nodes into U-LEFT and so on
  >R  -1 LAST-NODE !  7FFFFFFF DUP U-LEFT ! U-TOP !  -80000000 DUP U-RIGHT ! U-DOWN !
  BOXES @ BEGIN DUP CHUNKS @ < WHILE                                               ( from to rec ; texts? )
    DUP KIND-OF 3 <  OVER KIND-OF 1 = R@ 0= AND 0= AND IF >R 2DUP R@ NODE-AT ROT ROT WITHIN R> SWAP IF DUP AROUND, THEN THEN 14 + REPEAT
  R> 2DROP 2DROP  U-RIGHT @ U-LEFT @ < 0= ;
: IN-CSS   ( n -- n' ) 40 * ZOOM @ / ;
: D-BOX    ( node -- x y w h f )
  D-UPDATE  LAID-AT DUP 0 > 0= IF DROP 0 0 0 0 0 EXIT THEN
  DUP DUP 1+ 0 D-BOUNDS? IF DROP ELSE DUP NEXT-OF -1 D-BOUNDS? 0= IF 0 0 0 0 0 EXIT THEN THEN          \ its own box, or that of all in it
  U-LEFT @ IN-CSS U-TOP @ IN-CSS  U-RIGHT @ U-LEFT @ - IN-CSS  U-DOWN @ U-TOP @ - IN-CSS  -1 ;
: D-AT     ( x y -- node | 0 )
  D-UPDATE  PAINT-END @ 0= IF 2DROP 0 EXIT THEN  -1 ALL-NODES !  LINK-AT-XY  0 ALL-NODES !
  BEGIN DUP 0 > WHILE DUP OF-LAID ?DUP IF NIP DUP C@ T #text = IF >UP @ THEN NUM EXIT THEN 1- REPEAT DROP 0 ;     \ what ::before made is of the node before it
: >D#      ( n -- ) DUP 0< IF 2D >D NEGATE THEN  A /MOD ?DUP IF RECURSE THEN 30 + >D ;
: >D.      ( thousandths -- )
  DUP 0< IF 2D >D NEGATE THEN  3E8 /MOD >D#  ?DUP IF 2E >D 64 BEGIN OVER WHILE 2DUP /MOD 30 + >D ROT DROP SWAP A / REPEAT DROP DROP THEN ;
: >D-PX    ( pixels of the glass -- ) 3E8 * ZOOM @ / >D. S" px" >DS ;
: >D-COLOR ( color -- )
  DUP 18 RSHIFT DUP FE < IF FF SWAP - ELSE 2DROP 0 0 THEN  SWAP                     ( alpha color )
  OVER FF = IF S" rgb(" ELSE S" rgba(" THEN >DS  DUP 10 RSHIFT FF AND >D# S" , " >DS  DUP 8 RSHIFT FF AND >D# S" , " >DS  FF AND >D#
  DUP FF = IF DROP ELSE S" , " >DS 3E8 * FF / >D. THEN 29 >D ;
: >D-WORD  ( i list u -- ) \ the i-th word of the list, each has a blank behind it
  ROT FOR BEGIN DUP IF OVER C@ 20 = 0= ELSE 0 THEN WHILE STEP REPEAT DUP IF STEP THEN NEXT
  BEGIN DUP IF OVER C@ 20 = 0= ELSE 0 THEN WHILE OVER C@ >D STEP REPEAT 2DROP ;
VARIABLE HIGH?
: >AROUND  ( node -- ) \ CW and HOST-H as they were for this one: percent are of the inside of what it is in
  VW @ ZOOM @ * CW !  VH ZOOM @ * HOST-H !
  HAND DUP IF >UP @ NUM THEN  DUP LAID-AT DUP 0 > 0= IF 2DROP EXIT THEN  STYLE-OF STY !            ( around )
  D-BOX 0= IF 2DROP 2DROP EXIT THEN
  ZOOM @ * 40 /  0 RIM - 2 RIM - 0 MAX ?DUP IF HOST-H ! THEN
  ZOOM @ * 40 /  1 RIM - 3 RIM - 0 MAX CW !  2DROP ;
: >INNER   ( node -- ) \ how wide or high it is inside, but with box-sizing: border-box all of it
  D-BOX 0= IF 2DROP 2DROP S" auto" >DS EXIT THEN  HIGH? @ IF NIP ELSE DROP THEN NIP NIP  ZOOM @ * 40 /
  .HOW S@ 1 AND 0= IF HIGH? @ IF PADS-Y ELSE PADS-X THEN - 0 MAX THEN >D-PX ;
: >LEAD    ( -- ) \ line-height
  .LEAD SW@ DUP 0= IF DROP S" normal" >DS EXIT THEN
  DUP 8000 < IF >D-PX ELSE 7FFF AND .SIZE SW@ * 3E8 ZOOM @ C LSHIFT U*/ >D. S" px" >DS THEN ;
: >BOUND-LEN ( prop high? max? -- )
  ROT SW@ DUP AUTO = IF DROP NIP IF S" none" ELSE S" auto" THEN >DS EXIT THEN
  NIP  DUP FFFE = IF 2DROP S" fit-content" >DS EXIT THEN
  DUP E000 AND E000 = IF E000 - SWAP IF HOST-H @ ELSE CW @ THEN 640 SCALE ELSE NIP 4000 - THEN 0 MAX >D-PX ;
: >SEEN2   ( which -- ) \ 0 margin, 4 padding, 8 border: top, right, bottom, left
  DUP 4 < IF 2* .MARGIN + LEN >D-PX EXIT THEN  DUP 8 < IF 4 - 2* .PADDING + LEN 0 MAX >D-PX EXIT THEN  DUP C < IF 8 - BORDER-W >D-PX EXIT THEN
  DUP C = IF >LEAD THEN  DUP D = IF .ZED SW@ ?DUP IF 8000 - >D# ELSE S" auto" >DS THEN THEN
  DUP E = IF .FLOAT S@ S" none left right " >D-WORD THEN  F = IF .CAPITALS S@ S" none uppercase lowercase capitalize " >D-WORD THEN ;
: >SEEN3   ( which -- )
  DUP 0= IF DROP .MIN-WIDE 0 0 >BOUND-LEN EXIT THEN
  DUP 1 = IF DROP .MIN-HIGH -1 0 >BOUND-LEN EXIT THEN
  DUP 2 = IF DROP .MAX-WIDE 0 -1 >BOUND-LEN EXIT THEN
  DUP 3 = IF DROP .MAX-HIGH -1 -1 >BOUND-LEN EXIT THEN
  DROP .HOW S@ DUP 40 AND IF DROP S" hidden" ELSE 80 AND IF S" auto" ELSE S" visible" THEN THEN >DS ;
: UNSHOWN? ( a -- f ) \ in something that is not shown: it has no style
  BEGIN >UP @ DUP WHILE DUP >LAID @ DUP 0 > IF STYLE-OF .SHOW + C@ 0= ELSE DROP 0 THEN IF DROP -1 EXIT THEN REPEAT ;
: >SEEN    ( node which -- )
  DUP 1 = IF .SHOW S@ @FLEX = .FLEX S@ 8 AND AND IF S" grid" >DS ELSE
    .SHOW S@ S" none block inline inline-block list-item table table-row-group table-row table-cell table-caption table-column flex inline-flex inline-table " >D-WORD THEN THEN
  DUP 2 = IF .INK STY @ + @ >D-COLOR THEN  DUP 3 = IF .BACK STY @ + @ >D-COLOR THEN
  DUP 4 = IF .OPAQUE S@ 3E8 * FF / >D. THEN  DUP 5 = IF .HIDDEN S@ 0= 0= 1 AND S" visible hidden " >D-WORD THEN
  DUP 6 = IF .PLACE S@ S" static relative absolute fixed sticky " >D-WORD THEN
  DUP 7 = IF .SIZE SW@ 3E8 * ZOOM @ 10 * / >D. S" px" >DS THEN
  DUP 8 A WITHIN IF 2DUP 9 = HIGH? ! >INNER THEN
  DUP A = IF .FACE S@ 1 AND S" 400 700 " >D-WORD THEN  DUP B = IF .FACE S@ 2 / 1 AND S" normal italic " >D-WORD THEN
  DUP D = IF .LINED S@ 4 AND IF S" none" ELSE S" auto" THEN >DS THEN
  C = IF .ALIGN S@ S" left right center center " >D-WORD THEN DROP ;
: D-SEEN   ( node prop u -- a u -1 | 0 )
  T-NM# ! T-NM !  D-UPDATE  DUP >AROUND  DUP HAND DUP ELEMENT? IF UNSHOWN? 0= IF DUP LAID-AT ELSE -1 THEN ELSE DROP -1 THEN
  DUP 0 > 0= IF 2DROP 0 EXIT THEN  T-NM @ T-NM# @                                  ( node laid )
  S" display1 color2 background-color3 opacity4 visibility5 position6 font-size7 width8 height9 font-weightA font-styleB text-alignC pointer-eventsD" MAPPED IF
    OVER PASS-ONE @ = OVER D = AND IF 2DROP DROP S" none" -1 EXIT THEN
    SWAP STYLE-OF STY !  0 PAD-ON  >SEEN  0 PAD-OFF -1 EXIT THEN
  NIP T-NM @ T-NM# @ S" margin-top0 margin-right1 margin-bottom2 margin-left3 padding-top4 padding-right5 padding-bottom6 padding-left7 border-top-width8 border-right-width9 border-bottom-widthA border-left-widthB line-heightC z-indexD floatE text-transformF"
  MAPPED IF SWAP STYLE-OF STY !  0 PAD-ON  >SEEN2  0 PAD-OFF -1 EXIT THEN
  T-NM @ T-NM# @ S" min-width0 min-height1 max-width2 max-height3 overflow-y4" MAPPED 0= IF DROP 0 EXIT THEN
  SWAP STYLE-OF STY !  0 PAD-ON  >SEEN3  0 PAD-OFF -1 ;
NATIVE-OFF
0 OF-PAGE !
DECIMAL
