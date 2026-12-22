\ init.fth: runs at boot on the phone
INCLUDE sys/write.fth
HEX : DIM ( -- ) \ 20% light; whatever fails, the boot goes on
  S" sys/light.fth" ['] INCLUDED CATCH IF 2DROP EXIT THEN  S" BACKLIGHT!" FIND ?DUP IF 333 SWAP 4 + @ CATCH IF DROP THEN THEN ;
DIM DECIMAL
INCLUDE sys/keep.fth
INCLUDE sys/cp.fth
INCLUDE sys/see.fth
INCLUDE sys/nc.fth
INCLUDE sys/tap.fth
NC
