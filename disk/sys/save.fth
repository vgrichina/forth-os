\ save.fth: SAVE dumps the whole system, with every word and variable you
\ have added, to sys/system.img. The next boot resumes from it instead of
\ running init.fth. RM sys/system.img goes back to a fresh start, and Esc
\ at boot skips it once. The dump has the format of the boot image itself.
HEX
: WAKE    PAGE MOUNT HOME NC ;
: RESUME  \ stacks, devices and buffers start afresh
  8 @ 1000 - SYS 1000 MOVE  18 ARCH 8 MOVE  \ variables; what the VM found
  S0 SP! R0 RP!  0 HANDLER ! INTERRUPTS
  0 STATE ! 0 CWD ! 0 TAP ! 0 UNGET ! 0 SHIFT ! 0 CTRL !
  400000 BUF> !  2 HINT !  7 ATTR !  DECIMAL  ['] WAKE CATCH DROP QUIT ;
: DUMP    \ write a copy, as writing changes variables
  HERE 7F000 > IF S" TOO BIG" ERROR THEN
  0 BUF HERE MOVE  SYS BUF HERE + 1000 MOVE  \ the variables go last
  ['] RESUME BUF 4 + !  HERE 1000 + BUF 8 + !
  BUF HERE 1000 + DUP BUF> +!  S" /sys/system.img" WRITE-FILE ;
: SAVE    BUF >R ['] DUMP CATCH R> BUF> ! THROW ;
DECIMAL
