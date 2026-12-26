\ assist-live.fth: a voice assistant, built at the phone's prompt. Tap, speak, tap: the phone hears it (tiny-eco),
\ asks Claude over https, runs the Forth that comes back in a small sandbox of its own, and says the answer.
\ Needs the browser's house (net, http, tls) and joined Wi-Fi. The key is never in a file: type it at the prompt,
\   ( tool ) S" sk-..." KEY!
\ ASK" what time is it"  asks with typed text; ASSIST starts the voice screen.
INCLUDE /sys/voice.fth
INCLUDE /sys/say.fth
INCLUDE /sys/matmul.fth
INCLUDE /sys/nn.fth
HEX
\ --- the browser's house: its words by name ---
: IN2      ( a u -- xt | 0 ) LATEST @ >R DISK 48 + @ LATEST ! -1 SEEN ! FIND R> LATEST ! -1 SEEN ! DUP IF 4 + @ THEN ;
: NET'     ( "name" -- xt ) PARSE-NAME 2DUP IN2 ?DUP IF NIP NIP ELSE TYPE S"  is not in the browser's house" ERROR THEN ;
NET' HTTP[ CONSTANT 'HTTP[       NET' +HEAD CONSTANT '+HEAD      NET' ]HTTP CONSTANT ']HTTP
NET' HTTP-CODE CONSTANT 'CODE    NET' WHY CONSTANT 'WHY          NET' HTTP-FIELD CONSTANT 'FIELD
NET' ONLINE? CONSTANT 'ONLINE?   NET' TODAY CONSTANT 'TODAY    \ TODAY: the date for certificates

\ --- the key, only in memory ---
: OLD-KEY  ( -- ) S" KEY$" FIND -1 SEEN ! ?DUP IF 4 + @ EXECUTE 100 ERASE THEN ;   OLD-KEY   \ when loaded again
CREATE KEY$ 100 ALLOT   VARIABLE KEY#   0 KEY# !
: KEY!     ( a u -- ) 100 MIN DUP KEY# ! KEY$ SWAP MOVE ;
: NO-KEY   ( -- ) KEY$ 100 ERASE 0 KEY# ! ;

\ --- buffers: length, room, bytes ---
: BUF:     ( size -- ) CREATE 0 , DUP , ALLOT ;
: B$       ( b -- a u ) DUP 8 + SWAP @ ;
: B0       ( b -- ) 0 SWAP ! ;
VARIABLE OVERFULL   VARIABLE TO-B
: BC       ( c b -- ) DUP @ OVER 4 + @ < IF DUP >R B$ + C! 1 R> +! ELSE 2DROP -1 OVERFULL ! THEN ;
: B+       ( a u b -- ) TO-B ! FOR COUNT TO-B @ BC NEXT DROP ;
: Q        ( a u -- a u ) \ ` becomes ", in place: for JSON in S" "
  2DUP FOR DUP C@ 60 = IF 22 OVER C! THEN 1+ NEXT DROP ;
: HEXD     ( n -- c ) DUP A < IF 30 ELSE 57 THEN + ;
: ESC1     ( c -- ) \ into TO-B, as inside a JSON string
  DUP 22 = OVER 5C = OR IF 5C TO-B @ BC TO-B @ BC EXIT THEN
  DUP A = IF DROP 5C TO-B @ BC 6E TO-B @ BC EXIT THEN
  DUP 20 < IF 5C TO-B @ BC 75 TO-B @ BC 30 TO-B @ BC 30 TO-B @ BC DUP 4 RSHIFT HEXD TO-B @ BC F AND HEXD THEN TO-B @ BC ;
: BE       ( a u b -- ) TO-B ! FOR COUNT ESC1 NEXT DROP ;

10000 BUF: REQ     20000 BUF: HIST    10000 BUF: RESP    1000 BUF: TEXT$    1000 BUF: CODE$    1000 BUF: OUT$
: TAKE-IN  ( a u -- ) RESP B+ ;

\ --- reading JSON: enough for the answers of the Messages API ---
VARIABLE PAT   VARIABLE PAT#
: AFTER    ( a u pat u -- a' u' | a 0 ) \ just behind the first place of pat
  PAT# ! PAT !  BEGIN DUP PAT# @ < 0= WHILE
    OVER PAT @ PAT# @ SAME? IF PAT# @ - SWAP PAT# @ + SWAP EXIT THEN  1- SWAP 1+ SWAP REPEAT DROP 0 ;
: STR      ( a u -- a n ) \ a: inside a string; n: up to its closing quote
  OVER >R BEGIN DUP 0 > WHILE OVER C@ DUP 22 = IF 2DROP R> SWAP OVER - EXIT THEN
    5C = IF 1- SWAP 1+ SWAP THEN 1- SWAP 1+ SWAP REPEAT DROP R> SWAP OVER - ;
: HEXV     ( c -- n ) 20 OR DUP 3A < IF 30 ELSE 57 THEN - ;
: UTF8     ( n -- )
  DUP 80 < IF TO-B @ BC EXIT THEN
  DUP 800 < IF DUP 6 RSHIFT C0 OR TO-B @ BC ELSE DUP C RSHIFT E0 OR TO-B @ BC DUP 6 RSHIFT 3F AND 80 OR TO-B @ BC THEN
  3F AND 80 OR TO-B @ BC ;
: ESC>     ( a n c -- a n )
  DUP 75 = IF DROP 0 4 FOR >R 1- SWAP 1+ SWAP OVER C@ HEXV R> 4 LSHIFT + NEXT UTF8 EXIT THEN
  DUP 6E = IF DROP A ELSE DUP 74 = IF DROP 9 ELSE DUP 72 = IF DROP D THEN THEN THEN TO-B @ BC ;
: UN       ( a n b -- ) \ a JSON string's inside, unescaped, added to b
  TO-B ! BEGIN DUP 0 > WHILE OVER C@ DUP 5C = IF DROP 1- SWAP 1+ SWAP OVER C@ ESC> ELSE TO-B @ BC THEN
    1- SWAP 1+ SWAP REPEAT 2DROP ;
VARIABLE JP   VARIABLE JE   VARIABLE JDEPTH
: C>       ( -- c ) JP @ C@ 1 JP +! ;
: SKIP-STR ( -- ) BEGIN JP @ JE @ < WHILE C> DUP 5C = IF DROP 1 JP +! ELSE 22 = IF EXIT THEN THEN REPEAT ;
: OPENS?   ( c -- f ) DUP 5B = SWAP 7B = OR ;
: CLOSES?  ( c -- f ) DUP 5D = SWAP 7D = OR ;
: SPAN     ( a u -- a n ) \ a at [ or {: through the one that closes it
  OVER + JE !  DUP JP !  0 JDEPTH !
  BEGIN JP @ JE @ < WHILE C>  DUP 22 = IF SKIP-STR THEN  DUP OPENS? IF 1 JDEPTH +! THEN
    CLOSES? IF -1 JDEPTH +! JDEPTH @ 0= IF JP @ OVER - EXIT THEN THEN REPEAT JP @ OVER - ;
: STRING-OF ( a u pat u -- a n | a 0 ) \ the raw inside of "pat":"..."
  AFTER DUP IF STR THEN ;
: RESP-STR ( pat u -- a n | a 0 ) RESP B$ 2SWAP STRING-OF ;
: CONTENT  ( -- a n ) \ the whole content array, raw
  RESP B$ S" `content`:" Q AFTER DUP IF SPAN THEN ;
VARIABLE BLK-P   VARIABLE BLK-E   VARIABLE BLK-XT
: EACH-BLOCK ( a n xt -- ) \ xt ( a n -- ) for each {..} in the array
  BLK-XT !  OVER + 1- BLK-E !  1+ BLK-P !
  BEGIN BLK-P @ BLK-E @ < WHILE BLK-P @ C@ 7B = IF BLK-P @ BLK-E @ OVER - SPAN 2DUP + BLK-P ! BLK-XT @ EXECUTE
    ELSE 1 BLK-P +! THEN REPEAT ;

\ --- asking ---
: HDR      ( value u name u -- ) '+HEAD EXECUTE ;
VARIABLE FALLBACKS   0 FALLBACKS !
: POST     ( -- ok? )
  'TODAY EXECUTE  RESP B0  S" POST" S" https://api.anthropic.com/v1/messages" 'HTTP[ EXECUTE
  S" application/json" S" content-type" HDR  KEY$ KEY# @ S" x-api-key" HDR  S" 2026-10-21" S" anthropic-version" HDR
  FALLBACKS @ IF S" server-side-fallback-2026-07-01" S" anthropic-beta" HDR THEN
  REQ B$ ['] TAKE-IN ']HTTP EXECUTE ;
: CODE@    ( -- n ) 'CODE EXECUTE @ ;
: .WHY     ( -- ) 'WHY EXECUTE TYPE ;

\ --- the sandbox: the model's Forth never reaches the system's. Its own words, its own stack of 32, decimal
\ numbers, nothing that reads or writes memory; strings only point into its code. Output goes into OUT$ ---
CREATE SST 80 ALLOT   VARIABLE SD   VARIABLE FAILED   100 BUF: WHY$
: FAIL     ( a u -- ) FAILED @ IF 2DROP EXIT THEN  WHY$ B0 WHY$ B+  -1 FAILED ! ;
: PUSH     ( n -- ) SD @ 20 < IF SST SD @ 4 * + ! 1 SD +! ELSE DROP S" stack overflow" FAIL THEN ;
: POP      ( -- n ) SD @ IF -1 SD +! SST SD @ 4 * + @ ELSE S" stack underflow" FAIL 0 THEN ;
: >OUT     ( a u -- ) OUT$ B+ ;
: UD>OUT   ( u -- ) A U/MOD ?DUP IF RECURSE THEN 30 + OUT$ BC ;
: N>OUT    ( n -- ) DUP 0< IF 2D OUT$ BC NEGATE THEN UD>OUT ;
VARIABLE CODE-A   VARIABLE CODE-E                 \ the code being run: strings must lie inside
: SB-+     POP POP + PUSH ;
: SB--     POP POP SWAP - PUSH ;
: SB-*     POP POP * PUSH ;
: DIVISOR  ( -- n f ) POP DUP 0= IF S" division by zero" FAIL 0 ELSE -1 THEN ;
: SB-/     DIVISOR IF POP SWAP / PUSH ELSE DROP THEN ;
: SB-MOD   DIVISOR IF POP SWAP MOD PUSH ELSE DROP THEN ;
: SB-DUP   POP DUP PUSH PUSH ;
: SB-DROP  POP DROP ;
: SB-SWAP  POP POP SWAP PUSH PUSH ;
: SB-OVER  POP POP DUP PUSH SWAP PUSH PUSH ;
: SB-.     POP N>OUT 20 OUT$ BC ;
: SB-EMIT  POP DUP 20 7F WITHIN IF OUT$ BC ELSE DROP THEN ;
: SB-SPACE 20 OUT$ BC ;
: SB-CR    A OUT$ BC ;
: SB-SAY   POP POP SWAP  OVER CODE-A @ CODE-E @ WITHIN OVER 101 U< AND >R  2DUP + CODE-E @ 1+ U< R> AND
  IF SAY ELSE 2DROP S" SAY wants a string made by S`" Q FAIL THEN ;
: .00>OUT  ( n -- ) A /MOD 30 + OUT$ BC 30 + OUT$ BC ;
: SB-HOUR  4 DIAL PUSH ;
: SB-MINUTE 2 DIAL PUSH ;
: SB-TIME  TIME-FROM IF 4 DIAL .00>OUT 3A OUT$ BC 2 DIAL .00>OUT 20 OUT$ BC ELSE S" the time is not known" FAIL THEN ;
: SB-DATE  TIME-FROM IF 14 .00>OUT 9 DIAL .00>OUT 2D OUT$ BC 8 DIAL .00>OUT 2D OUT$ BC 7 DIAL .00>OUT 20 OUT$ BC
  ELSE S" the date is not known" FAIL THEN ;
: SYS'     ( a u -- xt | 0 ) FIND DUP IF 4 + @ THEN ;
: SB-BATTERY S" BATTERY-FULL" SYS' ?DUP IF CATCH IF S" the battery gauge does not answer" FAIL 0 THEN PUSH THEN ;
: SB-BACKLIGHT S" BACKLIGHT" SYS' ?DUP IF CATCH IF 0 THEN PUSH THEN ;
: SB-BACKLIGHT! POP 20 MAX FFF MIN S" BACKLIGHT!" SYS' ?DUP IF CATCH IF DROP S" the light does not answer" FAIL THEN ELSE DROP THEN ;
CREATE SB-TABLE 400 ALLOT   VARIABLE SB#   0 SB# !
CREATE NAME-BUF C ALLOT
: >NAME    ( a u -- ) \ upper case, blank-padded, into NAME-BUF
  NAME-BUF C FOR 20 OVER C! 1+ NEXT DROP  C MIN NAME-BUF SWAP FOR OVER C@ DUP 61 7B WITHIN IF 20 - THEN OVER C! 1+ SWAP 1+ SWAP NEXT 2DROP ;
: SB:      ( xt "name" -- ) SB-TABLE SB# @ 10 * + DUP >R !  PARSE-NAME >NAME NAME-BUF R> 4 + C MOVE  1 SB# +! ;
' SB-+ SB: +   ' SB-- SB: -   ' SB-* SB: *   ' SB-/ SB: /   ' SB-MOD SB: MOD   ' SB-DUP SB: DUP   ' SB-DROP SB: DROP
' SB-SWAP SB: SWAP   ' SB-OVER SB: OVER   ' SB-. SB: .   ' SB-EMIT SB: EMIT   ' SB-SPACE SB: SPACE   ' SB-CR SB: CR
' SB-SAY SB: SAY   ' SB-HOUR SB: HOUR   ' SB-MINUTE SB: MINUTE   ' SB-TIME SB: TIME   ' SB-DATE SB: DATE
' SB-BATTERY SB: BATTERY   ' SB-BACKLIGHT SB: BACKLIGHT   ' SB-BACKLIGHT! SB: BACKLIGHT!
: SB-FIND  ( a u -- xt | 0 ) DUP C > IF 2DROP 0 EXIT THEN  >NAME
  SB# @ FOR SB-TABLE R@ 1- 10 * + DUP 4 + NAME-BUF C SAME? IF @ R> DROP EXIT THEN DROP NEXT 0 ;
: SB-NUMBER ( a u -- n f ) \ decimal, a - in front
  DUP 0= IF 2DROP 0 0 EXIT THEN  OVER C@ 2D = DUP >R IF 1- SWAP 1+ SWAP THEN
  DUP 0= IF R> DROP 2DROP 0 0 EXIT THEN
  0 ROT ROT FOR COUNT 30 - DUP A U< 0= IF DROP 2DROP R> R> 2DROP 0 0 EXIT THEN ROT A * + SWAP NEXT DROP
  R> IF NEGATE THEN -1 ;
VARIABLE SP-AT                                    \ where the reading is in the code
: WHITE?   ( c -- f ) 21 < ;
: SB-TOKEN ( -- a u ) \ u 0 at the end
  BEGIN SP-AT @ CODE-E @ < IF SP-AT @ C@ WHITE? ELSE 0 THEN WHILE 1 SP-AT +! REPEAT
  SP-AT @ BEGIN SP-AT @ CODE-E @ < IF SP-AT @ C@ WHITE? 0= ELSE 0 THEN WHILE 1 SP-AT +! REPEAT  SP-AT @ OVER - ;
: UNTIL-CHAR ( c -- a u ) \ after the blank behind the word, up to c, which is skipped
  1 SP-AT +!  SP-AT @ SWAP BEGIN SP-AT @ CODE-E @ < IF SP-AT @ C@ OVER = 0= ELSE 0 THEN WHILE 1 SP-AT +! REPEAT
  DROP SP-AT @ OVER -  1 SP-AT +! ;
: TOKEN=   ( a u a2 u2 -- f ) ROT OVER = IF SAME? ELSE DROP 2DROP 0 THEN ;
: SB-ONE   ( a u -- )
  2DUP S" .`" Q TOKEN= IF 2DROP 22 UNTIL-CHAR >OUT EXIT THEN
  2DUP S" S`" Q TOKEN= IF 2DROP 22 UNTIL-CHAR SWAP PUSH PUSH EXIT THEN
  2DUP S" (" TOKEN= IF 2DROP 29 UNTIL-CHAR 2DROP EXIT THEN
  2DUP S" \" TOKEN= IF 2DROP A UNTIL-CHAR 2DROP EXIT THEN
  2DUP SB-FIND ?DUP IF NIP NIP EXECUTE EXIT THEN
  2DUP SB-NUMBER IF NIP NIP PUSH EXIT THEN DROP
  S" unknown word: " FAIL  1F MIN WHY$ B+ ;
: SANDBOXED ( a u -- ) \ runs it: what it printed in OUT$, FAILED and WHY$ say if it went wrong
  OVER + CODE-E !  DUP CODE-A ! SP-AT !  OUT$ B0  0 SD !  0 FAILED !  0 OVERFULL !
  800 BEGIN FAILED @ 0= WHILE SB-TOKEN DUP 0= IF 2DROP DROP EXIT THEN SB-ONE 1- DUP 0= IF S" too many words" FAIL THEN REPEAT DROP ;
: SUMMED   ( -- ) \ for the model: behind the output what is left on the stack, and the error
  SD @ IF S"  [stack:" >OUT SD @ FOR SST SD @ R@ - 4 * + @ 20 OUT$ BC N>OUT NEXT S" ]" >OUT THEN
  FAILED @ IF S"  error: " >OUT WHY$ B$ >OUT THEN  OUT$ @ 0= IF S" (no output)" >OUT THEN ;
: RUN-CODE ( a u -- ) SANDBOXED SUMMED ;

\ --- the conversation: HIST holds the messages, the model's content arrays byte for byte ---
: SYSTEM   ( -- ) \ the prompt, into REQ inside a JSON string
  S" You are a voice assistant on a Nexus 5X phone that runs forth-os, a tiny Forth system without Android. " REQ BE
  S" The user speaks; a small offline recognizer turns it into text and often gets words wrong, so guess what " REQ BE
  S" was meant from how it sounds: spreen or spring may be screen, driver brighter, doctor or daughter darker, " REQ BE
  S" fowis full is. Do harmless lookups on your best guess; before a change " REQ BE
  S" you are unsure of, ask back in a few words. Each request stands alone unless it is clearly a follow-up. " REQ BE
  S" Write no text beside a run_forth call: only your final answer is shown and spoken. " REQ BE
  S" Answer in one or two short sentences of plain spoken English: no markdown, no lists, no emoji, no code. " REQ BE
  S" Your final text is spoken aloud by the phone. To find something out or to act on the phone, call run_forth. " REQ BE
  S" Only these words exist there, numbers are decimal: + - * / MOD DUP DROP SWAP OVER . EMIT SPACE CR " REQ BE
  S" .` text` prints text, S` text` gives a string for SAY, SAY speaks it, TIME prints the local time, DATE the date, " Q REQ BE
  S" HOUR and MINUTE give numbers, BATTERY gives the charge in percent, BACKLIGHT gives the screen light and " REQ BE
  S" BACKLIGHT! sets it, 32 dark to 4095 brightest. ( comments ) and \ comments work. " REQ BE
  S" There are no definitions, loops, variables or memory access; any other word is an unknown word." REQ BE ;
: TOOLS    ( -- )
  S" `tools`:[{`name`:`run_forth`,`description`:`Run Forth code on the phone; returns its printed output or an error`," Q REQ B+
  S" `input_schema`:{`type`:`object`,`properties`:{`code`:{`type`:`string`}},`required`:[`code`]," Q REQ B+
  S" `additionalProperties`:false},`strict`:true}]," Q REQ B+ ;
: REQUEST  ( -- )
  REQ B0  S" {`model`:`claude-opus-5-5`,`max_tokens`:4096,`output_config`:{`effort`:`low`}," Q REQ B+
  FALLBACKS @ IF S" `fallbacks`:`default`," Q REQ B+ THEN
  S" `system`:`" Q REQ B+ SYSTEM S" `," Q REQ B+  TOOLS  S" `messages`:[" Q REQ B+  HIST B$ REQ B+  S" ]}" REQ B+ ;
: HIST,    ( -- ) HIST @ IF S" ," HIST B+ THEN ;
: SAID     ( a u -- ) HIST, S" {`role`:`user`,`content`:`" Q HIST B+ HIST BE S" `}" Q HIST B+ ;
: ANSWERED ( content n -- ) HIST, S" {`role`:`assistant`,`content`:" Q HIST B+ HIST B+ S" }" HIST B+ ;
VARIABLE FIRST-RESULT
: RESULTS[ ( -- ) HIST, S" {`role`:`user`,`content`:[" Q HIST B+ -1 FIRST-RESULT ! ;
: RESULT   ( id n -- ) \ OUT$, FAILED
  FIRST-RESULT @ 0= IF S" ," HIST B+ THEN 0 FIRST-RESULT !
  S" {`type`:`tool_result`,`tool_use_id`:`" Q HIST B+ HIST B+ S" `,`content`:`" Q HIST B+ OUT$ B$ HIST BE S" `" Q HIST B+
  FAILED @ IF S" ,`is_error`:true" Q HIST B+ THEN S" }" HIST B+ ;
: ]RESULTS ( -- ) S" ]}" HIST B+ ;

\ --- what is shown: a line for each step, kept for the screen ---
2000 BUF: STEPS                                    \ not SHOWN: sys/vga.fth clears the text screen's SHOWN by name
: NO-SHOW  ( -- ) ;
VARIABLE 'SHOW   ' NO-SHOW 'SHOW !               \ ( -- ) draws STEPS again, for the screen
VARIABLE ON-SCREEN   0 ON-SCREEN !               \ 0: at the prompt, steps are typed
: STEP     ( a u color -- ) \ one line of SHOWN: its color, its length, the text
  >R 0FF MIN  ON-SCREEN @ 0= IF CR 2DUP TYPE THEN
  STEPS @ OVER + 2 + STEPS 4 + @ < 0= IF STEPS B0 THEN  R> STEPS BC  DUP STEPS BC  STEPS B+  'SHOW @ EXECUTE ;

\ --- the loop ---
: STOP?    ( a u -- f ) >R >R S" `stop_reason`:`" Q RESP-STR R> R> TOKEN= ;
: KIND?    ( a n kind u -- a n f ) >R >R 2DUP R> R> AFTER NIP 0= 0= ;
: RUN-TOOL ( a n -- )
  CODE$ B0  2DUP S" `code`:`" Q STRING-OF CODE$ UN  CODE$ B$ 0B STEP
  CODE$ B$ RUN-CODE  OUT$ B$ FAILED @ IF 0C ELSE 0A THEN STEP
  S" `id`:`" Q STRING-OF RESULT ;
: ON-BLOCK ( a n -- )
  S" `type`:`text`" Q KIND? IF TEXT$ @ IF 20 TEXT$ BC THEN S" `text`:`" Q STRING-OF TEXT$ UN EXIT THEN
  S" `type`:`tool_use`" Q KIND? IF RUN-TOOL EXIT THEN 2DROP ;
: RETRY?   ( -- f ) CODE@ DUP 0= OVER 1AD = OR OVER 211 = OR SWAP 1F4 258 WITHIN OR ;
: PAUSE-MS ( try -- ms ) \ retry-after, or 1 2 4 8 s
  S" retry-after" 'FIELD EXECUTE SB-NUMBER IF NIP 1 MAX 14 MIN 3E8 * EXIT THEN DROP  1 SWAP LSHIFT 3E8 * ;
VARIABLE TRY#   VARIABLE MS-API
\ the Wi-Fi goes away now and then, and once the gateway's address was wrong: ONLINE? pings it and, if it
\ does not answer, joins again and asks DHCP anew
: REJOINED ( -- f ) 'ONLINE? EXECUTE ;
\ a link kept open since the last question has mostly been closed by the server meanwhile: that cost 3 s
NET' USE-LINK CONSTANT 'USE-LINK   NET' HANG-UP CONSTANT 'HANG-UP   VARIABLE LAST-CALL
\ once the gateway's address held HERE's value: who wrote it is not found yet, so it is watched. GW-WHEN: 1 it
\ changed during a POST, 2 between questions
NET' GATEWAY CONSTANT 'GATEWAY   VARIABLE GW   VARIABLE GW-WHEN   0 GW-WHEN !
: GW@      ( -- n ) 'GATEWAY EXECUTE @ ;
: GW?      ( why -- ) GW @ IF GW@ GW @ = 0= IF GW-WHEN ! GW@ GW ! S" the gateway's address changed" 0C STEP EXIT THEN THEN
  DROP GW@ GW ! ;
: FRESH    ( -- ) TICKS LAST-CALL @ - HZ A * U< IF EXIT THEN  6 FOR R@ 1- 'USE-LINK EXECUTE 'HANG-UP EXECUTE NEXT ;
CREATE CALL-MS 40 ALLOT   VARIABLE CALLS#      \ ms of each call for this question, 16 at most
: CALL     ( -- ok? ) \ the request from HIST
  REQUEST OVERFULL @ IF 0 EXIT THEN  0 TRY#  !  ['] FRESH CATCH IF 0 LAST-CALL ! THEN
  2 GW?  ['] REJOINED CATCH IF 0 THEN DROP      \ the first packets after a pause often got lost: a ping first
  0 GW !  2 GW?
  BEGIN TICKS POST DROP 1 GW? TICKS DUP LAST-CALL ! SWAP - HZ 3E8 / / DUP MS-API !
    CALLS# @ 10 < IF CALLS# @ 4 * CALL-MS + ! 1 CALLS# +! ELSE DROP THEN
    CODE@ C8 = IF -1 EXIT THEN  RETRY? TRY# @ 4 < AND WHILE
    CODE@ IF S" busy, again in a moment" 7 STEP TRY# @ PAUSE-MS MS
    ELSE S" no connection: checking Wi-Fi" 7 STEP  1F4 MS  ['] REJOINED CATCH IF 0 THEN DROP THEN
    1 TRY# +! REPEAT 0 ;
VARIABLE MARK
: GONE-WRONG ( -- ) \ the question is forgotten; what happened is the answer
  MARK @ HIST !  TEXT$ B0  S" Sorry, no answer. " TEXT$ B+
  CODE@ ?DUP IF S" Error " TEXT$ B+ 0 OUT$ ! UD>OUT OUT$ B$ TEXT$ B+ S" . " TEXT$ B+ THEN
  S" `message`:`" Q RESP-STR TEXT$ UN  'WHY EXECUTE TEXT$ B+ ;
: ONE-TURN ( -- 1 done | 0 again | -1 failed )
  CALL 0= IF -1 EXIT THEN  TEXT$ B0
  S" refusal" STOP? IF MARK @ HIST !  S" Sorry, I can't help with that." TEXT$ B+ 1 EXIT THEN
  CONTENT DUP 0= IF 2DROP -1 EXIT THEN  2DUP ANSWERED
  S" tool_use" STOP? IF RESULTS[ ['] ON-BLOCK EACH-BLOCK ]RESULTS
    TEXT$ @ IF TEXT$ B$ 0E STEP THEN OVERFULL @ IF -1 ELSE 0 THEN EXIT THEN
  ['] ON-BLOCK EACH-BLOCK 1 ;
: LIVE-ASK ( a u -- ) \ the answer into TEXT$, the steps into STEPS
  HIST @ HIST 4 + @ 1 RSHIFT > IF HIST B0 THEN  0 OVERFULL !  HIST @ MARK !
  STEPS B0  0 CALLS# !  2DUP 0F STEP  SAID
  8 BEGIN DUP WHILE ONE-TURN DUP IF 0< IF GONE-WRONG THEN DROP TEXT$ B$ 0E STEP EXIT THEN DROP 1- REPEAT DROP
  MARK @ HIST !  TEXT$ B0  S" Sorry, that took too many steps." TEXT$ B+  TEXT$ B$ 0E STEP ;
: ASK ( a u -- ) LIVE-ASK ;  \ keep the original prompt command
CREATE TYPED 100 ALLOT   VARIABLE TYPED#   0 TYPED# !
: TYPED!   ( a u -- ) 0FF MIN DUP TYPED# ! TYPED SWAP MOVE ;
: ASK"     ( "text" -- ) 22 PARSE 0FF MIN TYPED SWAP DUP >R MOVE TYPED R> ASK ;
: NEW-TALK ( -- ) HIST B0 ;

\ --- the voice screen, as phone/listen.fth: the microphone is on only between the user's two taps ---
DISK C000000 + CONSTANT NET-AT
DISK FD00000 + CONSTANT TAKE       \ the recording
75300 CONSTANT TAKE#               \ samples: 30 s
VARIABLE HAVE   VARIABLE HEARD-AT   VARIABLE HEARD#
VARIABLE DOING                     \ 0 waits, 1 records, 2 finds the words, 3 asks Claude, 4 speaks
VARIABLE SECOND   VARIABLE MS-HEAR   VARIABLE MS-SAY
: INKED    ( color col line -- ) AT ATTR ! ;
: WORD-LONG ( a u -- n ) 0 BEGIN 2DUP > WHILE >R OVER R@ + C@ 20 = IF 2DROP R> EXIT THEN R> 1+ REPEAT NIP NIP ;
: WRAPPED  ( a u -- ) \ no word over the edge, and not into the buttons
  BEGIN DUP POS @ 50 / F < AND WHILE  2DUP WORD-LONG 1+ OVER MIN  POS @ 50 MOD OVER + 4F > IF CR 2 SPACES THEN
    >R OVER R@ TYPE  R@ - SWAP R> + SWAP REPEAT 2DROP ;
: .MS      ( ms -- ) 64 / A /MOD 0 U.R 2E EMIT 0 U.R ."  s" ;
VARIABLE B-COL
: BUTTON   ( a u color col -- ) B-COL ! ATTR !  3 FOR B-COL @ 15 R@ - AT 18 SPACES NEXT  B-COL @ 2 + 13 AT TYPE ;
: TOP-LINE ( -- )
  DOING @ 1 = IF 4F ELSE 70 THEN 0 0 INKED 50 SPACES  2 0 AT
  DOING @ DUP 1 = IF ." THE MICROPHONE IS ON. Speak, then tap" ELSE DUP 2 = IF ." Listening to it" ELSE
  DUP 3 = IF ." Asking Claude" ELSE DUP 4 = IF ." Speaking" ELSE ." ASSISTANT" THEN THEN THEN THEN DROP ;
: .STEPS   ( -- ) \ SHOWN, line by line
  STEPS B$ OVER + SWAP BEGIN 2DUP > POS @ 50 / F < AND WHILE
    COUNT ATTR !  COUNT  2DUP + >R  POS @ 50 MOD IF CR THEN
    ATTR @ 0B = IF ." > " ELSE ATTR @ 0A = ATTR @ 0C = OR IF ." = " THEN THEN  WRAPPED R> REPEAT 2DROP ;
: ALL-TEXT ( -- )
  PAGE TOP-LINE  F 0 2 INKED
  STEPS @ IF .STEPS ELSE DOING @ 0= IF ." Tap SPEAK, ask something, tap again." THEN THEN
  7 2 10 INKED  DOING @ 0= TEXT$ @ AND IF MS-HEAR @ ?DUP IF ." heard in " .MS ." , " THEN ." Claude's last answer in " MS-API @ .MS THEN
  DOING @ 1 = IF S" STOP" 4F ELSE S" SPEAK" 2F THEN 1 BUTTON  S" SAY AGAIN" TEXT$ @ DOING @ 0= AND IF 1F ELSE 8 THEN 1B BUTTON
  S" LEAVE" 70 35 BUTTON  7 0 16 INKED ." space: speak, stop   S: say again   Q: leave.  Nothing is kept." ;
: SHOW-ALL ( -- ) ALL-TEXT TEXT-SHOWN ;
: .SECOND  ( -- ) HAVE @ 3E80 / DUP SECOND @ = IF DROP EXIT THEN  DUP SECOND !  4F 48 0 INKED 1E SWAP - 2 U.R ."  s" ;
: KEEP-IT  ( a n -- ) TAKE# HAVE @ - MIN  DUP IF 2DUP 2* HAVE @ 2* TAKE + SWAP CARRY  DUP HAVE +! THEN 2DROP ;
: SPOKEN   ( -- ) TEXT$ @ IF 4 DOING ! SHOW-ALL TICKS >R TEXT$ B$ SAY TICKS R> - HZ 3E8 / / MS-SAY ! -1 TAP-CELL ! THEN 0 DOING ! SHOW-ALL ;
: ASKED    ( -- ) \ the heard text to Claude, the answer aloud
  HEARD# @ 0= IF STEPS B0 S" (no words heard)" 7 STEP 0 DOING ! SHOW-ALL EXIT THEN
  3 DOING !  ['] SHOW-ALL 'SHOW !  HEARD-AT @ HEARD# @ ASK  ['] NO-SHOW 'SHOW !  SPOKEN ;
: READ-IT  ( -- )
  2 DOING !  0 HEARD# !  STEPS B0  SHOW-ALL  TICKS >R  TAKE HAVE @ HEAR  HEARD# ! HEARD-AT !
  TICKS R> - HZ 3E8 / / MS-HEAR !  TAKE HAVE @ 2* ERASE  ASKED ;   \ the sound is gone at once
: BEGINS   ( -- )
  0 HAVE !  -1 SECOND !  2 DOING !  STEPS B0  TEXT$ B0  SHOW-ALL
  ['] KEEP-IT VOICE-ON IF 1 DOING ! SHOW-ALL ELSE 0 DOING ! S" no microphone" ERROR THEN ;
: ENDS     ( -- ) VOICE-OFF READ-IT ;

\ --- a test without people: the phone says the question while it records itself, with the user's leave.
\ The microphone is on only while it speaks, and a second after. say.fth's own calls cannot be changed, but the sound's waits ask PCM-ROOM? and PCM-DONE? by EXECUTE: so meanwhile
\ the microphone gets its turn there ---
NATIVE-ON
VARIABLE LOOPING   0 LOOPING !
: ROOM-TAP ( -- f ) LOOPING @ IF VOICE-DO THEN  PAUSE  PCM-LEFT PIECES-MAX < ;   \ PAUSE: a picture may move meanwhile
: DONE-TAP ( -- f ) LOOPING @ IF VOICE-DO THEN  PAUSE  AUDIO-GET DROP SILENT @ ;
NATIVE-OFF
' ROOM-TAP ' PCM-ROOM? REPLACE   ' DONE-TAP ' PCM-DONE? REPLACE
: SELF-SAID ( a u -- ) \ records while it says it
  0 HAVE !  -1 SECOND !  STEPS B0  TEXT$ B0
  ['] KEEP-IT VOICE-ON 0= IF 2DROP S" no microphone" ERROR THEN  1 DOING ! SHOW-ALL
  -1 LOOPING !  ['] SAY CATCH  0 LOOPING !  ?DUP IF VOICE-OFF THROW THEN
  TICKS BEGIN VOICE-DO 28 MS TICKS OVER - HZ U< 0= UNTIL DROP  VOICE-OFF READ-IT ;
: SELF-TEST ( -- ) DOING @ TYPED# @ 0= OR IF EXIT THEN  TYPED TYPED# @ SELF-SAID ;
: SAY-AGAIN ( -- ) DOING @ 0= TEXT$ @ AND IF SPOKEN THEN ;
: TYPED-ASK ( -- ) \ key a: asks what S" ..." TYPED! put there, as if heard: to try it without speaking
  DOING @ TYPED# @ 0= OR IF EXIT THEN  STEPS B0 TEXT$ B0  TYPED HEARD-AT !  TYPED# @ HEARD# !  0 MS-HEAR !  ASKED ;
: ACT      ( button -- leave? ) DUP 2 = IF 0< 0= EXIT THEN  IF SAY-AGAIN ELSE DOING @ IF ENDS ELSE BEGINS THEN THEN 0 ;
: PRESSED  ( key -- leave? )
  DUP BB = IF DROP TAP-CELL @ -1 TAP-CELL !  DUP 0< IF EXIT THEN
    50 U/MOD 10 > IF 1A / 2 MIN ELSE DROP 0 THEN ACT EXIT THEN
  DUP 20 = IF DROP 0 ACT EXIT THEN  DUP 61 = IF DROP TYPED-ASK 0 EXIT THEN  DUP 74 = IF DROP SELF-TEST 0 EXIT THEN  DUP 1B = SWAP 20 OR  DUP 73 = IF 2DROP 1 ACT EXIT THEN  71 = OR ;
: STEPS-ON ( -- ) DOING @ 1 = IF VOICE-DO .SECOND  HAVE @ TAKE# < 0= IF ENDS THEN THEN ;
: SESSION  ( -- )
  S" tiny-eco" MODEL 0= IF S" no tiny-eco in the store. On the computer: node tools/put.js build/speech/eco.fwts=tiny-eco" ERROR THEN
  KEY# @ 0= IF S" no key: ( tool ) S quote sk-... quote KEY!" ERROR THEN
  0 DOING !  0 HAVE !  0 HEARD# !  0 MS-HEAR !  -1 TAP-CELL !  -1 ON-SCREEN !  STEPS B0  TEXT$ B0
  NET-AT NET-MEMORY !  LOAD-NET  3 FOR R@ CORE-ON DROP NEXT  SHOW-ALL
  BEGIN STEPS-ON INKEY PRESSED UNTIL ;
: FINISH   ( -- ) \ whatever happens: the microphone off, then all that was heard erased
  ['] VOICE-END CATCH DROP  0 DOING !  0 ON-SCREEN !  ['] NO-SHOW 'SHOW !
  HEARD-AT @ ?DUP IF HEARD# @ ERASE THEN  0 HEARD# !  TAKE TAKE# 2* ERASE  NET-AT 3E00000 ERASE ;
: ON-NET   ( -- ) 'ONLINE? EXECUTE 0= IF S" no network: join Wi-Fi first" ERROR THEN ;
: TLS-SESSION ( -- ) ['] SESSION S" BY-ITSELF" IN2 EXECUTE ;   \ one TLS for all of it, as the browser's prompt words
: ASSIST   ( -- )
  0 ECHO !  0 HEARD-AT !  ON-NET  ['] TLS-SESSION CATCH  ['] FINISH SAFELY  7 ATTR !  PAGE  THROW ;
DECIMAL
