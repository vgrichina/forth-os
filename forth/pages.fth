\ pages.fth: what is ready is read-only, as guard.fth does it on the PC: the VM, the words of core.fth and
\ the boot text. So a write through an address that is 0 is an error at once, and says where it was. And both
\ stacks end in a missing page, so do those of tasks.fth. Words that change the core on purpose write through a second view of it, see
\ CORE! in arm64.fth. The words after core.fth are not covered, as their variables lie between them.
HEX
\ dsb sy; tlbi vmalle1; dsb sy; isb
CODE NEW-MAP D5033F9F D508871F D5033F9F D5033FDF ;
: PAGES!  ( kind a n -- ) \ n pages from a. kind: 787 read-only, 707 as usual, 0 missing
  FOR 2DUP ORIGIN + -1000 AND OR 800 OR  OVER ORIGIN + C RSHIFT 1FF AND 8 * 1FD000 + !  1000 + NEXT 2DROP ;
: KEEP    ( -- ) 787 -1000 ROM C RSHIFT 1+ PAGES!  0 E0000 1 PAGES!  0 F1000 1 PAGES!
  8 FOR 0 11C000 R@ 4000 * + 1 PAGES! NEXT  NEW-MAP ;
KEEP
