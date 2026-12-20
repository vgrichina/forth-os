\ A web browser: pages as text, with links to tap. It stands on Wi-Fi's house and has one of its own, which
\ stays until hardware.fth needs the place. Passwords and names stay in here, as with wifi.fth.
INCLUDE /sys/reside.fth
HEX
S" wifi pcie wifi wpa wlan net time gzip url http page fetch " 0 HOUSE-IN
: GONE?     ( -- f ) \ is the last word there still ours?
  2 NOTE-OF @ 8 + S" BROWSER-PAGE" ROT COUNT 3F AND ROT OVER = IF SAME? 0= ELSE 2DROP DROP -1 THEN ;
: ?GONE     ( -- ) 2 NOTE-OF @ IF GONE? IF 0 2 NOTE-OF ! THEN THEN ;   ?GONE
\ The words here see all of Wi-Fi's, and below them those of files and fingers, which are newer than the disk
: LOWEST    ( entry -- entry ) BEGIN DUP @ 0 HOUSE DUP 100000 + WITHIN WHILE @ REPEAT ;
: ON-WIFI   ( a u -- ) \ a house sees what is older than the newest DISK-AT: that is the one made after this
  S" COMMANDER" FIND 0 NOTE-OF @ LOWEST !
  LATEST @ @ >R  0 NOTE-OF @ LATEST @ !  -1 SEEN !
  2 ['] HOUSE-IN CATCH  R> LATEST @ !  -1 SEEN !  THROW ;
VARIABLE DISK-AT
S" web html text crypto crypto64 random x509 tls page " ON-WIFI
S" BROWSER-PAGE" 2 HOUSE-CALL
