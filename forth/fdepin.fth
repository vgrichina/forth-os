\ fdepin.fth: local touchscreen & masked-keyboard PIN prompt for Android FDE unlock.
\ After console.fth, touch.fth (optional), fdecryp.fth, qsee.fth, fde.fth.
\ Security rules:
\   - Never echoes PIN digits over USB serial (forces 0 ECHO ! & 0 TALKING ! while active).
\   - Displays only '*' bullets locally; wipes PIN-BUF with WIPE64 in CATCH cleanup.
\   - Keeps Dev Mode USB REPL untouched before/after prompt.
HEX

40 BUFFER PIN-BUF                  \ up to 64-byte PIN/passphrase (always wiped)
VARIABLE PIN#                      \ current digit count
VARIABLE PIN-DONE                  \ 0=entering, 1=submit, -1=cancel
VARIABLE PIN-DOWN                  \ touch debounce state (0=up, 1=down)

: PIN-WIPE  ( -- ) PIN-BUF 40 WIPE64  0 PIN# ! ;

\ 3x4 keypad grid (cols 0..2, rows 0..3): '1'..'9', Backspace (8), '0', Enter (0x0D)
CREATE PIN-KEYS
  31 C, 32 C, 33 C,
  34 C, 35 C, 36 C,
  37 C, 38 C, 39 C,
  08 C, 30 C, 0D C,

: PIN-PUSH ( c -- )
  DUP 8 = OVER 7F = OR IF DROP PIN# @ IF -1 PIN# +!  0 PIN-BUF PIN# @ + C! THEN EXIT THEN
  DUP D = OVER A = OR IF DROP  PIN# @ IF 1 PIN-DONE ! THEN EXIT THEN
  DUP 1B = OVER 3 = OR IF DROP  -1 PIN-DONE ! EXIT THEN
  DUP 20 7F WITHIN  PIN# @ 3F < AND IF
    PIN-BUF PIN# @ + C!  1 PIN# +!
  ELSE DROP THEN ;

: PIN-SHOW ( -- )
  PAGE
  ." === Forth OS Hardware FDE Unlock ===" CR
  ." Mode: " FDE-SEALED @ IF ." Sealed" ELSE ." Dev (USB REPL active)" THEN CR CR
  ."   [ 1 ]   [ 2 ]   [ 3 ]" CR
  ."   [ 4 ]   [ 5 ]   [ 6 ]" CR
  ."   [ 7 ]   [ 8 ]   [ 9 ]" CR
  ."   [Del]   [ 0 ]   [ OK]" CR CR
  ." PIN: " PIN# @ FOR 2A EMIT NEXT CR
  ." (Tap grid or type locally; Enter=unlock, Esc=cancel)" CR ;

\ Map Nexus 5X Synaptics touch coordinates (x: 0..1080 bottom-up, y: 0..1920 left-to-right)
\ to keypad key in rows 3..6, cols 0..2; returns 0 if no new press.
: PIN-TOUCH-KEY ( -- c | 0 )
  S" LOOKING" FIND ?DUP 0= IF 0 EXIT THEN  4 + @ EXECUTE @ EXECUTE 0= IF 0 EXIT THEN
  S" FINGERS" FIND ?DUP 0= IF 0 EXIT THEN  4 + @ EXECUTE
  DUP C@ 3 AND 0= IF DROP 0 PIN-DOWN ! 0 EXIT THEN
  PIN-DOWN @ IF DROP 0 EXIT THEN  1 PIN-DOWN !
  DUP 1+ W@  437 SWAP -  4 * 438 /  0 MAX 3 MIN       ( fingers row 0..3 )
  SWAP 3 + W@  3 * 780 /  0 MAX 2 MIN                 ( row col 0..2 )
  SWAP 3 * + PIN-KEYS + C@ ;

: PIN-KEY ( -- c | 0 )
  PIN-TOUCH-KEY ?DUP IF EXIT THEN
  S" EVENT" FIND ?DUP IF
    4 + @ EXECUTE
    DUP 100 AND IF FF AND EXIT THEN                   \ ASCII key event
    DROP
  THEN 0 ;

: PIN-LOOP ( -- submitted? )
  PIN-WIPE  0 PIN-DONE !  0 PIN-DOWN !
  PIN-SHOW
  BEGIN PIN-DONE @ 0= WHILE
    S" PET" FIND ?DUP IF 4 + @ EXECUTE THEN
    FDE-TICK
    PIN-KEY ?DUP IF PIN-PUSH PIN-SHOW THEN
  REPEAT
  PIN-DONE @ 1 = ;

: FDE-PROMPT ( -- ok? )
  S" ECHO" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  S" TALKING" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  ['] PIN-LOOP CATCH IF 0 THEN
  R> S" TALKING" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  R> S" ECHO" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  IF
    ." Unlocking via TrustZone Keymaster..." CR
    PIN-BUF PIN# @  ['] FDE-UNLOCK CATCH IF 2DROP 0 THEN
    PIN-WIPE
    DUP IF ." Unlocked (read-only)." CR ELSE ." Unlock failed." CR THEN
  ELSE PIN-WIPE ." Cancelled." CR 0 THEN ;
