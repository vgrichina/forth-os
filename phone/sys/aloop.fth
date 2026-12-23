\ The API dialogue. The transport and screen are supplied by the caller.
\ AS-POST-XT ( body-a body-u -- status ) appends response pieces via AS-PIECE.
\ AS-NOTE-XT ( a u -- ) displays progress; AS-SAY-XT ( a u -- ) displays and speaks the answer.
DECIMAL
512 CONSTANT AS-KEY-MAX
CREATE AS-KEY AS-KEY-MAX ALLOT VARIABLE AS-KEY#
: KEY$ AS-KEY AS-KEY# @ ;
: AS-KEY-CLEAR AS-KEY AS-KEY-MAX ERASE 0 AS-KEY# ! ;
: AS-SECRET? ( a u -- f ) AS-KEY# @ 0= IF 2DROP 0 EXIT THEN
  AS-KEY# @ - 1+ 0 MAX FOR DUP AS-KEY AS-KEY# @ SAME? IF R> 2DROP -1 EXIT THEN 1+ NEXT DROP 0 ;
: AS-REDACT ( a u -- a u ) 2DUP AS-SECRET? IF 2DROP S" Response contained the API key." THEN ;
CREATE AS-HISTORY 524288 ALLOT VARIABLE AS-H#
CREATE AS-BODY 786432 ALLOT
CREATE AS-PREFIX 16384 ALLOT VARIABLE AS-P#
CREATE AS-REPLY 131072 ALLOT VARIABLE AS-R#
CREATE AS-ANSWER 32768 ALLOT VARIABLE AS-A#
CREATE AS-ID 512 ALLOT VARIABLE AS-ID#
VARIABLE AS-POST-XT VARIABLE AS-NOTE-XT VARIABLE AS-SAY-XT VARIABLE AS-WAIT-XT VARIABLE AS-CHECK-XT
VARIABLE AS-DELAY VARIABLE AS-TRY VARIABLE AS-BASE#
VARIABLE AS-ERROR VARIABLE AS-TOOLS
VARIABLE AS-W-SAVE VARIABLE AS-L-SAVE
: AS-SAVE-W AJ-W @ AS-W-SAVE ! AJ-LIMIT @ AS-L-SAVE ! ;
: AS-BACK-W AS-W-SAVE @ AJ-W ! AS-L-SAVE @ AJ-LIMIT ! ;
: AS-NOTE AS-REDACT AS-NOTE-XT @ EXECUTE ;
: AS-SAY AS-REDACT AS-SAY-XT @ EXECUTE ;
: AS-CHECK AS-CHECK-XT @ ?DUP IF EXECUTE THEN ;
: AS-WIPE ( -- ) AS-HISTORY 524288 ERASE AS-BODY 786432 ERASE AS-REPLY 131072 ERASE
  AS-ANSWER 32768 ERASE AS-ID 512 ERASE AJ-TEXT 131072 ERASE
  0 AS-H# ! 0 AS-R# ! 0 AS-A# ! 0 AS-ID# ! ;
: AS-PIECE ( a u -- ) AS-R# @ OVER + 131072 > IF 2DROP AJ-FAIL THEN
  DUP >R AS-REPLY AS-R# @ + SWAP MOVE R> AS-R# +! ;
: AS-PROMPT ( -- ) \ computed once by session; its bytes are reused for all calls
  AS-PREFIX 16384 AJ-OPEN
  AJ" {"model":"claude-opus-5-5","max_tokens":4096,"output_config":{"effort":"low"},"fallbacks":"default","system":[{"type":"text","text":| AJ-RAW
  34 AJ-BYTE
  S" You are a voice assistant on a phone running a tiny Forth OS; answer briefly, in one or two spoken sentences, no markdown. The text may come from an imperfect speech recognizer and contain sound-alikes. Ask the user to clarify before making uncertain changes; to act or to find something out, call run_forth with Forth code; the words you may use are: " AJ-RAW
  \ ASSIST-HELP can contain arbitrary Unicode and punctuation. Escape its contents without the surrounding quotes.
  ASSIST-HELP AJ-CONTENTS
  AJ" ; the result of each call comes back as output text or an error."| AJ-RAW
  AJ" ,"cache_control":{"type":"ephemeral"}}],"tools":[{"name":"run_forth","description":"Run permitted Forth code and return its output or error.","input_schema":{"type":"object","properties":{"code":{"type":"string"}},"required":["code"],"additionalProperties":false},"strict":true}],"messages":[| AJ-RAW
  AJ-W @ AS-PREFIX - AS-P# ! ;
: AS-HOPEN AS-HISTORY AS-H# @ + 524288 AS-H# @ - AJ-OPEN ;
: AS-HSTART AS-HOPEN AS-H# @ IF 44 AJ-BYTE THEN ;
: AS-HEND AJ-W @ AS-HISTORY - AS-H# ! ;
: AS-USER ( a u -- ) AS-HSTART AJ" {"role":"user","content":| AJ-RAW AJ-STRING 125 AJ-BYTE AS-HEND ;
: AS-ASSISTANT ( a u -- ) AS-HSTART AJ" {"role":"assistant","content":| AJ-RAW AJ-RAW 125 AJ-BYTE AS-HEND ;
: AS-REQUEST ( -- a u ) AS-BODY 786432 AJ-OPEN AS-PREFIX AS-P# @ AJ-RAW
  AS-HISTORY AS-H# @ AJ-RAW AJ" ]}| AJ-RAW AS-BODY AJ-W @ OVER - ;
: AS-FIELD ( key-a key-u -- a u ) AS-REPLY AS-R# @ ROT >R ROT R> AJ-FIELD ;
: AS-CONTENT S" content" AS-FIELD ;
: AS-DECODED AJ-FIELD AJ-DECODE ;
: AS-TOOL? ( a u -- f ) S" type" AS-DECODED S" tool_use" AJ-EQUAL ;
: AS-TEXT? ( a u -- f ) S" type" AS-DECODED S" text" AJ-EQUAL ;
: AS-TOOL-FIELDS ( block-a block-u -- code-a code-u )
  2DUP S" name" AS-DECODED S" run_forth" AJ-EQUAL 0= IF AJ-FAIL THEN
  2DUP S" id" AS-DECODED DUP 1 < OVER 512 > OR IF AJ-FAIL THEN DUP AS-ID# ! AS-ID SWAP MOVE
  S" input" AJ-FIELD S" code" AJ-FIELD DUP 0= IF AJ-FAIL THEN AJ-DECODE ;
: AS-VALID-TOOLS ( -- ) \ validate all tool fields before any tool can act
  0 AS-TOOLS ! AS-CONTENT AJ-ARRAY BEGIN AJ-NEXT DUP WHILE
    2DUP AS-TOOL? IF AS-TOOL-FIELDS 2DROP 1 AS-TOOLS +! ELSE 2DROP THEN REPEAT 2DROP 2DROP
  AS-TOOLS @ 0= IF AJ-FAIL THEN ;
: AS-TOOL ( block-a block-u -- )
  AS-CHECK AS-SAVE-W AS-TOOL-FIELDS
  S" Forth code:" AS-NOTE 2DUP AS-NOTE
  ['] SANDBOXED CATCH ?DUP IF DUP 1777 = OVER -1 = OR IF THROW THEN DROP 2DROP S" Forth sandbox failed" -1 THEN AS-ERROR !
  S" Output:" AS-NOTE 2DUP AS-NOTE AS-REDACT
  AS-BACK-W AS-TOOLS @ IF 44 AJ-BYTE THEN 1 AS-TOOLS +!
  AJ" {"type":"tool_result","tool_use_id":| AJ-RAW AS-ID AS-ID# @ AJ-STRING
  AJ" ,"content":| AJ-RAW AJ-STRING AS-ERROR @ IF AJ" ,"is_error":true| AJ-RAW THEN 125 AJ-BYTE ;
: AS-RUN-TOOLS ( -- ) AS-VALID-TOOLS AS-HSTART AJ" {"role":"user","content":[| AJ-RAW
  0 AS-TOOLS ! AS-CONTENT AJ-ARRAY BEGIN AJ-NEXT DUP WHILE
    AS-SAVE-W 2DUP AS-TOOL? AS-BACK-W IF AS-TOOL ELSE 2DROP THEN REPEAT 2DROP 2DROP
  AJ" ]}| AJ-RAW AS-HEND ;
: AS-TEXTS ( -- a u ) 0 AS-A# ! AS-CONTENT AJ-ARRAY BEGIN AJ-NEXT DUP WHILE
  2DUP AS-TEXT? IF S" text" AS-DECODED DUP IF
    AS-A# @ IF 10 AS-ANSWER AS-A# @ + C! 1 AS-A# +! THEN
    DUP AS-A# @ + 32767 > IF AJ-FAIL THEN DUP >R AS-ANSWER AS-A# @ + SWAP MOVE R> AS-A# +!
    ELSE 2DROP THEN ELSE 2DROP THEN REPEAT 2DROP 2DROP AS-ANSWER AS-A# @ ;
: AS-RETRIABLE? ( status -- f ) DUP 0= OVER 429 = OR SWAP 500 600 WITHIN OR ;
: AS-POST ( -- status ) 0 AS-TRY ! BEGIN
  AS-CHECK 0 AS-R# ! 0 AS-DELAY ! AS-REQUEST AS-POST-XT @ EXECUTE
  DUP AS-RETRIABLE? 0= IF EXIT THEN 1 AS-TRY +! AS-TRY @ 3 = IF EXIT THEN
  IF S" Server busy; retrying" ELSE S" No connection, trying again." THEN AS-NOTE AS-DELAY @ ?DUP 0= IF 1000 AS-TRY @ 1- LSHIFT THEN AS-WAIT-XT @ EXECUTE
  AGAIN ;
: AS-API-ERROR ( -- ) S" error" AS-FIELD S" message" AS-DECODED DUP IF AS-SAY ELSE 2DROP S" API request failed." AS-SAY THEN ;
: AS-ROLLBACK AS-HISTORY AS-BASE# @ + AS-H# @ AS-BASE# @ - ERASE AS-BASE# @ AS-H# ! ;
: AS-DIALOGUE ( a u -- ) AS-H# @ AS-BASE# ! AS-USER
  8 FOR AS-CHECK S" Thinking..." AS-NOTE AS-POST
    DUP 0= IF DROP AS-ROLLBACK S" No connection." AS-SAY R> DROP EXIT THEN 200 = 0= IF AS-API-ERROR AS-ROLLBACK R> DROP EXIT THEN
    AS-REPLY AS-R# @ AJ-DOCUMENT
    AS-REPLY AS-R# @ AS-SECRET? IF AS-ROLLBACK S" Response contained the API key." AS-SAY R> DROP EXIT THEN
    S" stop_reason" AS-FIELD AJ-DECODE
    2DUP S" end_turn" AJ-EQUAL IF 2DROP AS-CONTENT AS-ASSISTANT AS-TEXTS DUP 0= IF 2DROP S" No answer text." THEN AS-SAY R> DROP EXIT THEN
    2DUP S" refusal" AJ-EQUAL IF 2DROP AS-ROLLBACK S" I can't help with that." AS-SAY R> DROP EXIT THEN
    2DUP S" max_tokens" AJ-EQUAL IF 2DROP AS-ROLLBACK AS-TEXTS AS-NOTE S" Response reached the token limit." AS-SAY R> DROP EXIT THEN
    2DUP S" pause_turn" AJ-EQUAL IF 2DROP AS-CONTENT AS-ASSISTANT ELSE
      S" tool_use" AJ-EQUAL 0= IF AJ-FAIL THEN AS-CONTENT AS-ASSISTANT
      R@ 1 > IF AS-RUN-TOOLS THEN THEN
  NEXT AS-ROLLBACK S" I reached the eight-turn limit." AS-SAY ;
