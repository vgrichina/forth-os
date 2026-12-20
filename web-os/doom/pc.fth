\ pc.fth: the rest is doom/pc.fth of the PC, without what it does to its VGA
HEX
VARIABLE COLORS#                         \ the palette in use, or -1
: BLIT     ( -- )
  PALETTE# DUP COLORS# @ = IF DROP ELSE DUP COLORS# ! 300 * S" PLAYPAL" LUMP# LUMP DROP + PAL! THEN
  SCREEN# SHOWN-PIC FA00 COPY ;

