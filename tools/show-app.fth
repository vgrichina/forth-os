\ At the phone REPL, after MAKE-ONE and the app's startup turns.
\ SHOW-APP attaches the prepared page to the visible, touchable viewer.
\ VIEWER numbers the current document again before its first DOM turn.
\ Hand the box back at that point, as when returning to a browser tab.
VARIABLE APP-FIRST-TURN
: APP-RESTORE APP-FIRST-TURN @ S" 'DOM-TURN" WEB-RUN ! ;
: APP-GL-RESUME ( box -- )
  S" BG-OWNER" IN-WEB 0= IF DROP EXIT THEN
  S" BG-OWNER" WEB-RUN @ = IF
    S" BG-DOC" WEB-RUN @ S" APP-DOC" WEB-RUN @ = IF
      S" DOC#" WEB-RUN @ S" BG-DOC" WEB-RUN !
    THEN
  THEN ;
: APP-RESUME
  APP-RESTORE
  S" NEW-BOX" WEB-RUN DUP @ 0 ROT ! DUP APP-GL-RESUME
  S" BOX-BACK" WEB-RUN
  S" DOC#" WEB-RUN @ S" APP-DOC" WEB-RUN !
  APP-FIRST-TURN @ EXECUTE ;
: SHOW-APP
  S" NEW-BOX" WEB-RUN @ 0= IF S" No prepared page" ERROR THEN
  S" DOC#" WEB-RUN @ DUP S" APP-DOC" WEB-RUN @ = 0=
  SWAP S" NEW-DOC" WEB-RUN @ = 0= OR IF S" Wrong document" ERROR THEN
  S" 'DOM-TURN" WEB-RUN DUP @ APP-FIRST-TURN ! ['] APP-RESUME SWAP !
  ['] BROWSE-FB CATCH APP-RESTORE THROW ;
