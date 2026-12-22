\ Wi-Fi: choose a network, type its password, then see web pages as text.
\ Password and names stay in here: neither is sent over USB nor written to a disk.
INCLUDE /sys/reside.fth
S" wifi pcie wifi wpa wlan net time gzip url http page fetch " 0 HOUSE-IN
S" WIFI-PAGE" 0 HOUSE-CALL
