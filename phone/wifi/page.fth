\ page.fth: what phone/wifi.fth shows
HEX
CREATE SITE 40 ALLOT
: ONLINE?  ( -- f ) \ still, if we were before
  OUR-IP @ DUP IF DROP GATEWAY @ PING 0< 0= THEN ;
: BROWSE   ( -- )
  BEGIN CR ." Web site, such as example.com (only Enter: leave): " SITE 40 ACCEPT CR
  ?DUP WHILE SITE SWAP WEB REPEAT ;
: CHOOSE   ( -- ) 0 OUR-IP !  WIFI ;
: WIFI-TALK ( -- )
  ONLINE? IF ." Joined. Our address is " OUR-IP @ .IP ." . Another network, y or n? " KEY DUP EMIT CR
    79 = IF CHOOSE THEN ELSE CHOOSE THEN
  OUR-IP @ IF BROWSE THEN ;
: WIFI-PAGE ( -- )
  0 ECHO !  0 NET-TALK !  EDGES EDGE !                 \ not over USB; the keyboard
  ['] WIFI-TALK CATCH  PASSWORD 40 BLANK  7D0 EDGE !  THROW ;
