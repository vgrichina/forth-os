\ heat.fth: the 13 temperature sensors inside the chip (TSENS), read only.
\     HEAT                           shows them; HOTTEST . the highest, degrees Celsius
\ They measure by themselves 16 times a second. A reading is a number of 10 bits; the
\ factory left in fuses what each gives at 30 and what they give at 120 degrees. That is
\ this phone's own data: it stays in memory and nothing prints it.
HEX
FC4A8000 PHYS CONSTANT TSENS         \ 0 bit 0: on; 1044 readings, 4000 set: it is valid
FC4BC000 PHYS CONSTANT FUSES
D CONSTANT #SENSORS
CREATE SENSORS 0 C, 1 C, 2 C, 3 C, 4 C, 5 C, 7 C, 9 C, A C, B C, C C, D C, E C, ALIGN
CREATE AT30 #SENSORS 4 * ALLOT         \ readings
VARIABLE PER90                       \ how much more at 120; 0: unknown
: FUSED    ( i -- n ) \ 4 bits each: 3 in the first cell, 8, 2
  5 + 8 U/MOD 4 * D0 + FUSES + @ SWAP 4 * RSHIFT F AND ;
: CALIBRATE ( -- )                   \ the copy of the fuses (3 at 464) is for a few early chips:
  0 PER90 !                          \ without numbers it counts as too hot
  FUSES 464 + @ 1D RSHIFT 3 =  FUSES D8 + @ 14 RSHIFT 7 AND 3 = 0= OR IF EXIT THEN
  FUSES D0 + @ DUP 3FF AND SWAP A RSHIFT 3FF AND OVER - PER90 !
  #SENSORS FOR DUP R@ 1- FUSED + R@ 1- 4 * AT30 + ! NEXT DROP ;
CALIBRATE
-400 CONSTANT COLD                   \ no reading
: TO-DEGREES  ( reading i -- degrees ) 4 * AT30 + @ - 5A * PER90 @ DUP 1 RSHIFT ROT + SWAP / 1E + ;
: THERM      ( i -- degrees | COLD )
  PER90 @ 0= IF DROP COLD EXIT THEN
  DUP SENSORS + C@ 4 * 1044 + TSENS +  3 FOR
    DUP @ DUP 4000 AND IF NIP 3FF AND SWAP TO-DEGREES R> DROP EXIT THEN DROP
  NEXT 2DROP COLD ;
: HOTTEST  ( -- degrees | COLD ) COLD #SENSORS FOR R@ 1- THERM  MAX NEXT ;
\ The stock kernel slows the CPU down from 60 degrees on, turns cores off at 80 and the
\ phone at 115. We stay below all of it. No or a mad reading counts as hot
VARIABLE HOT-AT  37 HOT-AT !         \ 55
VARIABLE COOL-AT 30 COOL-AT !        \ 48, then it is fine again
VARIABLE WAS-HOT
: HOT?     ( -- f )
  HOTTEST DUP -14 < IF DROP -1 ELSE WAS-HOT @ IF COOL-AT ELSE HOT-AT THEN @ < 0= THEN
  DUP WAS-HOT ! ;
: .SPOT    ( i -- ) THERM  DUP COLD = IF DROP ." ? " ELSE DECIMAL . HEX THEN ;
: HEAT     ( -- )
  PER90 @ 0= IF ." not calibrated" CR EXIT THEN
  ." small cores " 6 .SPOT 7 .SPOT 8 .SPOT  ." big cores " B .SPOT C .SPOT  ." GPU " A .SPOT
  ." others " 6 FOR 6 R@ - .SPOT NEXT 9 .SPOT CR ;
