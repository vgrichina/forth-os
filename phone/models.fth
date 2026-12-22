\ Models for speech and such: fetches them over Wi-Fi into memory, see web/models.txt. They are gone when the phone restarts.
INCLUDE /sys/reside.fth
S" wifi pcie wifi wpa wlan net time gzip url http page fetch " 0 HOUSE-IN
INCLUDE /sys/models.fth
HEX
: ASKING-LOOP ( -- )
  BEGIN CR CATALOG CR ." A name, or the address of a computer nearby, http://.../ (- for none; only Enter: leave): "
  S" SITE-IN" NET: CR ?DUP WHILE
    S" SITE" NET: SWAP  2DUP 7 MIN S" http://" ROT SAME? OVER 7 > AND  OVER 1 = OR IF FROM! ELSE ['] GET-ONE CATCH IF S0 SP! THEN THEN REPEAT ;
S" JOIN-PAGE" 0 HOUSE-CALL  ASKING-LOOP
