\ Outer Nexus REPL. Load after /web.fth, tools/show-app.fth and tools/webgl-times.fth.
\ Start with an online phone and no foreground page or prepared page.
HEX
: AW-VIEW S" VIEW-BOX" WEB-RUN @ ;
: AW-NEW S" NEW-BOX" WEB-RUN @ ;
: AW-PAGE ( url n -- )
  S" OPEN-TYPED" WEB-RUN 0= IF S" Page unavailable" ERROR THEN
  S" USUAL" WEB-RUN S" ZOOM" WEB-RUN !
  S" DOC#" WEB-RUN @ DUP S" APP-DOC" WEB-RUN ! S" BOX-FOR" WEB-RUN !
  S" MAKE-ONE" WEB-RUN AW-NEW BOX? 0= IF S" Page creation failed" ERROR THEN ;
: AW-OPEN ( url n eager? -- )
  AW-VIEW AW-NEW OR IF S" Close the current page first" ERROR THEN
  S" GL-OPEN" WEB-RUN 0= IF S" No WebGL" ERROR THEN
  >R AW-PAGE WPON
  R> IF S" HEX -1 WBA-MODE !" ELSE S" HEX 0 WBA-MODE !" THEN
  AW-NEW S" GIVE" WEB-RUN ;
: AW-GIVE ( a n -- )
  AW-VIEW DUP BOX? 0= IF DROP S" No visible page" ERROR THEN
  DUP AWAIT-INSIDE 1 = 0= IF DROP S" Page busy" ERROR THEN S" GIVE" WEB-RUN ;
: AW-INFO
  S" HEX WF-FUNC# @ U. WF-NF @ U. WF-SCANNED @ U. WF-AOT# @ U. WB-WORDS @ U. WB-DECODED @ U. CODE-END @ CODE> @ - U. ERRS @ U." AW-GIVE ;
: AW-CALLS
  S" HEX WB-CALLS @ U. WB-RUNS @ U. WB-NATIVES @ U. WB-HOSTS @ U. ERRS @ U." AW-GIVE ;
: AW-AOT S" HEX WBA-REPORT" AW-GIVE ;
: AW-CLOSE WPOFF -1 S" LEAVING" WEB-RUN ! ;
