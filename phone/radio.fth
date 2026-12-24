\ Tap a station, tap again to stop. Uses the phone's Wi-Fi and audio processor.
INCLUDE /web.fth
INCLUDE /sys/radio.fth
DECIMAL NATIVE-OFF
: STATION-NAME ( n -- a u )
  DUP 1 = IF DROP S" Radio Paradise   /   Main Mix" EXIT THEN
  2 = IF S" FIP              /   Eclectic" ELSE S" France Musique   /   Classical" THEN ;
: STATION-URL ( n -- a u )
  DUP 1 = IF DROP S" https://stream.radioparadise.com/mp3-128" EXIT THEN
  2 = IF S" https://icecast.radiofrance.fr/fip-midfi.mp3" ELSE S" https://icecast.radiofrance.fr/francemusique-midfi.mp3" THEN ;
: RADIO-HEADER
  PAGE  4 1 AT 15 ATTR ! ." F O R T H    /    R A D I O"  61 1 AT 11 ATTR ! ." MP3   LIVE" 7 ATTR ! ;
: RADIO-MENU
  RADIO-HEADER  4 3 AT ." Tap a station to listen"
  3 FOR 4 R@ - DUP 4 * 2 + 4 SWAP AT 31 ATTR ! 2 SPACES DUP . 3 SPACES STATION-NAME TYPE 8 SPACES 7 ATTR ! NEXT
  4 18 AT ." Tap anywhere during playback to stop."
  4 22 AT 11 ATTR ! ." [ Exit ]" 7 ATTR ! ;
: RADIO-CHOICE ( -- n )
  BEGIN INKEY DUP 27 = IF DROP 0 EXIT THEN
    DUP 187 = IF DROP TAP-CELL @ 80 / DUP 20 < 0= IF DROP 0 EXIT THEN 1- 4 /
    ELSE 48 - THEN DUP 1 4 WITHIN IF EXIT THEN DROP PAUSE AGAIN ;
: RADIO-LISTEN ( n -- )
  RADIO-HEADER 6 7 AT 15 ATTR ! DUP STATION-NAME TYPE 7 ATTR !
  6 10 AT ." Connecting over Wi-Fi..." 6 18 AT ." Tap to stop"
  STATION-URL RADIO-PLAY ;
: RADIO-APP
  -1 RADIO-DISPLAY ! RADIO-MENU
  BEGIN RADIO-CHOICE ?DUP WHILE
    R-IP @ IF ['] RADIO-LISTEN CATCH RADIO-MENU 4 20 AT
      IF DROP ." Playback interrupted. Check Wi-Fi and try again." ELSE R-WHY EXECUTE TYPE THEN
    ELSE DROP 4 20 AT ." Open wifi.fth to join a network first." THEN
  REPEAT 0 RADIO-DISPLAY ! 7 ATTR ! PAGE ;
: OPEN-RADIO ECHO @ >R 0 ECHO ! ['] RADIO-APP CATCH R> ECHO ! THROW ;
OPEN-RADIO
