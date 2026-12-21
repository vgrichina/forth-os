\ Read-only Android 8.1 hardware FDE unlock (TrustZone Keymaster 1.0 + ARMv8 CE ESSIV).
\ Masked local touchscreen/keyboard PIN prompt; Dev Mode USB REPL stays reachable.
HEX
: FDE-LOAD ( -- )
  S" FDE-PROMPT" FIND IF DROP EXIT THEN
  S" /sys/crypto.fth" INCLUDED
  S" /sys/crypto64.fth" INCLUDED
  S" /sys/fdecryp.fth" INCLUDED
  S" /sys/qsee.fth" INCLUDED
  S" /sys/rpmbro.fth" INCLUDED
  S" /sys/fde.fth" INCLUDED
  S" /sys/fdepin.fth" INCLUDED
  S" /sys/hwrng.fth" INCLUDED ;
: FDE-APP ( -- )
  FDE-LOAD  FDE-META  FDE-PROMPT IF
    FDE-STATUS  CR ." Top-level userdata (read-only):" CR  S" userdata" FILES
    CR ." Browse userdata/... with FILES or LOAD-FILE; run FDE-LOCK when done." CR
  THEN ;
FDE-APP
