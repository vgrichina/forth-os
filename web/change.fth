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
\   D-ON?     ( -- f )
\ the tree
\   D-DOC     ( -- node )            the document, 1.  D-HTML D-HEAD D-BODY ( -- node | 0 ) those elements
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
\ as HTML
\   D-HTML!   ( a u node -- f )      innerHTML: what was in it is out, and freed where D-OWN is 0
\   D-HTML    ( node self? xt -- )   xt ( a u -- ) for each piece of it as HTML; self?: outerHTML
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
\   D-SEEN    ( node prop u -- a u -1 | 0 )     getComputedStyle: display color width height .. the ones that D-SEEN has in its list
\   D-AT      ( x y -- node )        what is there, in pixels of the glass from the top of the page, or 0
\
\ Handles, and what they stand for, lie in the last 4 MB before WEB-END (up to 8000 nodes, 2.5 MB of text), so they stay where they are
\ when a page moves.
