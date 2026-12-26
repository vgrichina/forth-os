\ Assist uses the same text-browser/TLS house layout as browser.fth.
INCLUDE /sys/reside.fth
HEX
S" wifi pcie wifi wpa wlan net time gzip url http page fetch " 0 HOUSE-IN
: AS-WEB-GONE?     ( -- f ) \ is the last word there still ours?
  2 NOTE-OF @ 8 + S" BROWSER-PAGE" ROT COUNT 3F AND ROT OVER = IF SAME? 0= ELSE 2DROP DROP -1 THEN ;
: AS-WEB-CHECK     ( -- ) 2 NOTE-OF @ IF AS-WEB-GONE? IF 0 2 NOTE-OF ! THEN THEN ;   AS-WEB-CHECK
\ The words here see all of Wi-Fi's, and below them those of files and fingers, which are newer than the disk
: AS-WEB-LOWEST    ( entry -- entry ) BEGIN DUP @ 0 HOUSE DUP 100000 + WITHIN WHILE @ REPEAT ;
: AS-WEB-ON-WIFI   ( a u -- ) \ a house sees what is older than the newest DISK-AT: that is the one made after this
  S" COMMANDER" FIND 0 NOTE-OF @ AS-WEB-LOWEST !
  LATEST @ @ >R  0 NOTE-OF @ LATEST @ !  -1 SEEN !
  2 ['] HOUSE-IN CATCH  R> LATEST @ !  -1 SEEN !  THROW ;
VARIABLE DISK-AT
S" web html text crypto crypto64 random x509 tls page " AS-WEB-ON-WIFI
