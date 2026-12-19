\ ide.fth: ATA disk (primary master, polled).

: DISK?   ( -- f ) E0 1F6 PC! 1F7 PC@ C0 AND 40 = ;
: DRQ     BEGIN 1F7 PC@ DUP 21 AND IF S" DISK" ERROR THEN 88 AND 8 = UNTIL ;
: ATA     ( lba command -- ) \ start a one sector transfer
  SWAP 1 1F2 PC!  DUP 1F3 PC!  DUP 8 RSHIFT 1F4 PC!  DUP 10 RSHIFT 1F5 PC!
  18 RSHIFT E0 OR 1F6 PC!  1F7 PC!  DRQ ;
: SECTOR  ( lba a -- )
  1 HOLD +!  SWAP 20 ATA  80 FOR 1F0 P@ OVER ! 4 + NEXT DROP  RELEASE ;
