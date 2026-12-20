\ page.fth: what phone/wifi.fth shows
HEX
CREATE SITE 40 ALLOT
: NET-KEY  ( -- c ) CURSOR BEGIN WLAN-DO INKEY ?DUP UNTIL ; \ and answers the network meanwhile
: SITE-IN  ( -- n ) \ as ACCEPT
  0 BEGIN NET-KEY DUP D = OVER A = OR 0= WHILE
    DUP 8 = OVER 7F = OR IF DROP DUP IF 1- 8 EMIT SPACE 8 EMIT THEN
    ELSE OVER 40 < OVER 20 7F WITHIN AND IF DUP EMIT OVER SITE + C! 1+ ELSE DROP THEN THEN REPEAT DROP ;
: BROWSE   ( -- )
  BEGIN CR ." Web site, such as example.com (only Enter: leave): " SITE-IN CR
  ?DUP WHILE ONLINE? IF SITE SWAP WEB ELSE DROP ." The network is gone." CR THEN REPEAT ;
: CHOOSE   ( -- ) 0 OUR-IP !  WIFI ;
: WIFI-TALK ( -- )
  ONLINE? IF ." Joined. Our address is " OUR-IP @ .IP ." . Another network, y or n? " NET-KEY DUP EMIT CR
    79 = IF CHOOSE THEN ELSE CHOOSE THEN
  OUR-IP @ IF BROWSE THEN ;
: WIFI-PAGE ( -- )
  0 ECHO !  0 NET-TALK !  EDGES EDGE !                 \ not over USB; the keyboard
  ['] WIFI-TALK CATCH  PASSWORD 40 BLANK  WLAN-LEAVE \ nobody will listen to the chip
  7D0 EDGE !  THROW ;
