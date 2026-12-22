\ jsinside.fth: the JavaScript engine behind the wall of forth/inside.fth: page scripts reach nothing of ours, even if the
\ compiler has a bug. See ISOLATION.md. ARM64 only. The engine is the one of js.fth, as it is; it need not be loaded here.
\     n ENGINE-INSIDE ( -- box | 0 )       once: an inside that has the engine, opened, with n bytes of heap (1000000 or more)
\     SCRIPT-BOX ( -- box | 0 )            a copy of it, for one page. Each message to it is a script; what it says is printed
\     a u box RUN-SCRIPT ( -- state )      1 it is ready for the next, 3 it died, see .INSIDE; others have their turn meanwhile
\ Its machine code has to lie below C00000, there an inside may run what it has written. JS-OPEN begins with its stacks, then
\ comes the code: so all code is there if the heap begins at 740000, and all the rest lies above.
HEX
740000 CONSTANT ENGINE-HEAP
VARIABLE THE-ENGINE   0 THE-ENGINE !
VARIABLE OPENED
: READY     ( x y box -- r ) 2DROP OPENED ! 0 ;
: GIVE      ( a u box -- ) \ a text of Forth
  DUP >R TELL-INSIDE  R> SWAP IF AWAIT-INSIDE 1 = ELSE DROP 0 THEN 0= IF S" the engine cannot be loaded inside" ERROR THEN ;
VARIABLE FOR-BOX   VARIABLE NAME   VARIABLE NAME#
: OLDEST    ( a u -- xt | 0 ) \ the first word of that name: RESOLVE of fat.fth, not that of the engine
  NAME# ! NAME !  0 LATEST @ BEGIN ?DUP WHILE
    DUP 8 + COUNT 3F AND NAME# @ = IF NAME @ NAME# @ SAME? IF NIP DUP 4 + @ SWAP THEN ELSE DROP THEN @ REPEAT ;
: FILE>     ( a u -- ) S" RESOLVE" OLDEST EXECUTE FETCH FOR-BOX @ GIVE ;
: FROM-DISK ( box -- ) \ the files of the engine, in their order, see js.fth
  FOR-BOX ! S" /web/js64.fth" FILE> S" /web/jsheap.fth" FILE> S" /web/jsnum.fth" FILE> S" /web/jsval.fth" FILE> S" /web/jslex.fth" FILE>
  S" /web/jsparse.fth" FILE> S" /web/jsrun.fth" FILE> S" /web/jscoro.fth" FILE> S" /web/jsgen.fth" FILE> S" /web/jslib.fth" FILE>
  S" /web/jspre.fth" FILE> S" /web/jshost.fth" FILE> S" /web/jsmath.fth" FILE> S" /web/jstext.fth" FILE> S" /web/jsbytes.fth" FILE>
  S" /web/jsjson.fth" FILE> S" /web/jsdate.fth" FILE> S" /web/jsasync.fth" FILE> S" /web/jsmaps.fth" FILE> S" /web/jsproxy.fth" FILE>
  S" /web/jsuni.fth" FILE> S" /web/jsregexp.fth" FILE> S" /web/jsuri.fth" FILE>
  S" /web/jsbig.fth" FILE> S" /web/jsintl.fth" FILE> S" /web/jsiter.fth" FILE> S" /web/js.fth" FILE> S" /web/jsmods.fth" FILE> ;
VARIABLE 'ENGINE-TEXT   ' FROM-DISK 'ENGINE-TEXT !      \ ( box -- ) gives it the engine
: OPEN-IT   ( box -- )
  DUP 'ENGINE-TEXT @ EXECUTE  >R  ['] READY 4 R@ PORT  0 OPENED !
  S" HEX 1 INSIDE? !  2710 JS-LIMIT  740000 MEMORY + OVER - JS-OPEN  JCTX @ 0 4 ASK DROP" R@ GIVE  0 4 R@ PORT
  OPENED @ 0= IF S" the engine does not open inside" ERROR THEN
  S" : SCRIPTS BEGIN 200000 DUP 100000 HEAR ['] JS. CATCH IF BYE THEN AGAIN ; SCRIPTS" R> GIVE ;
: ENGINE-INSIDE ( n -- box | 0 )
  THE-ENGINE @ BOX? IF DROP THE-ENGINE @ EXIT THEN
  2000000 MIN ENGINE-HEAP +  MOULD DUP IF LARGER-INSIDE ELSE NIP THEN  DUP THE-ENGINE !  DUP 0= IF EXIT THEN
  DUP ['] OPEN-IT CATCH ?DUP IF THE-ENGINE @ KILL-INSIDE  0 THE-ENGINE !  THROW THEN ;
: SCRIPT-BOX ( -- box | 0 ) THE-ENGINE @ COPY-INSIDE ;
: RUN-SCRIPT ( a u box -- state ) DUP >R TELL-INSIDE IF R> AWAIT-INSIDE ELSE R> I-STATE @ THEN ;
