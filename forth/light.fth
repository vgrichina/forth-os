\ light.fth: what the second power chip of the Nexus 5X has besides charging: the
\ torch, the coloured notification light, and the battery's gauge.
\     3E8 TORCH         a second of light, 1388 (5 seconds) at most
\     FF8000 3E8 LED     orange, as long
\     .BATTERY          how full, volts, current, temperature; only reads
\ From Linux's leds-qpnp-flash.c, leds-qpnp.c, pwm-qpnp.c and qpnp-fg.c, with the
\ settings of msm-pmi8994.dtsi. Nothing here touches the charger.
HEX

\ --- registers ---
\ TICK may read the buttons over the same bus, between two of our words. It does so
\ only when nobody has asked for input for 4 ticks, so we say that we just did.
: PMI-OK ( ok? -- ) 0= IF S" the power chip does not answer" ERROR THEN ;
: PMI@   ( register -- c ) 0 STALE ! PMIC@ DUP 0< 0= PMI-OK ;
: PMI!   ( c register -- ) 0 STALE ! PMIC! ARB 8 + @ 1 = PMI-OK ;
: PMI-SET ( bits mask register -- ) >R -1 XOR R@ PMI@ AND OR R> PMI! ;
: PMI-IS ( bits mask register -- ) \ an error if it is not
  DUP >R PMI@ AND = R> SWAP IF DROP ELSE . S" this setting of the power chip does not hold" ERROR THEN ;
: PMI-PUT ( bits mask register -- ) >R 2DUP R@ PMI-SET R> PMI-IS ;

\ --- torch ---
\ Two LEDs. The level is in 200/15 mA for each; stock Android's torch is 9, 120 mA.
VARIABLE TORCH-LEVEL  3 TORCH-LEVEL !
VARIABLE TORCH-MS
: TORCH-REG ( n -- register ) 3D300 + ;
: TORCH-PUT ( bits mask n -- ) TORCH-REG PMI-PUT ;
: TORCH-MODE ( bits -- ) A5 D0 TORCH-REG PMI!  3 E4 TORCH-REG PMI-SET ;  \ A5 unlocks one write
: TORCH-DOWN ( -- )
  0 C0 47 TORCH-PUT  3 MS  1 81 5C TORCH-REG PMI-SET  1 81 5D TORCH-REG PMI-SET
  3 TORCH-MODE  60 E0 46 TORCH-PUT  0 7F 42 TORCH-REG PMI-SET  0 7F 43 TORCH-REG PMI-SET ;
: TORCH-OFF ( -- )                \ insists
  5 FOR ['] TORCH-DOWN CATCH 0= IF R> DROP EXIT THEN NEXT
  S" the torch may still be on! Hold the power button" ERROR ;
: TORCH-READY ( -- )
  60 E0 46 TORCH-PUT  0 C0 47 TORCH-PUT  0 3 48 TORCH-PUT     \ off, no strobe
  3 3 4A TORCH-PUT  3 3 4B TORCH-PUT  F 7F 44 TORCH-PUT       \ 500 mV spare, starts in 128 us, 200 mA clamp
  40 C0 4F TORCH-PUT  80 80 51 TORCH-PUT  20 E0 4C TORCH-PUT  \ watches for short circuits
  A2 BF 52 TORCH-PUT  AD BF 54 TORCH-PUT  D1 F3 5A TORCH-PUT  \ less when it is hot, ramps, less when the battery sags
  81 81 5C TORCH-PUT  81 81 5D TORCH-PUT ;
: TORCH-RUN ( -- )
  TORCH-READY  0 TORCH-MODE  TORCH-LEVEL @ 1 MAX 9 MIN
  DUP 7F 42 TORCH-PUT  7F 43 TORCH-PUT  F 7F 41 TORCH-PUT
  80 E0 46 TORCH-PUT  C0 C0 47 TORCH-PUT
  TICKS BEGIN A MS  C0 C0 47 TORCH-REG PMI-IS  TICKS OVER - TORCH-MS @ HZ 3E8 / * U< 0= UNTIL DROP ;
: TORCH   ( ms -- ) \ 5 seconds at most; off after any error and after Ctrl-C
  32 MAX 1388 MIN TORCH-MS !  ['] TORCH-RUN CATCH TORCH-OFF THROW ;

\ --- notification light: three LEDs, each with a pulse width of its own ---
\ 0 blue 1 green 2 red. 9 bits at 19.2 MHz / 5 / 8: 938 a second. Stock never
\ goes over 24 % of the time, 7A of 1FF.
VARIABLE LED-RGB   VARIABLE LED-MS
: LED-REG ( colour n -- register ) SWAP 100 * + 3B100 + ;
: LED-KIND ( colour -- kind ) 5 LED-REG PMI@ ;
: LED-DUTY ( duty colour -- )
  2DUP 44 LED-REG PMI!  SWAP 8 RSHIFT 1 ROT DUP >R 45 LED-REG PMI-SET
  R@ LED-KIND 11 = IF 1 R@ 47 LED-REG PMI! THEN R> DROP ;
: LED-CHANNEL ( duty colour -- )
  DUP LED-KIND DUP 2 = SWAP 11 = OR 0= IF S" not the dimmer we know" ERROR THEN
  2DUP LED-DUTY  33 OVER 41 LED-REG PMI!  43 OVER 42 LED-REG PMI!
  20 2F ROT DUP >R 43 LED-REG PMI-SET  4 C6 R@ 46 LED-REG PMI-SET
  20 R@ LSHIFT DUP 3D046 PMI-PUT
  E4 C6 R@ LED-KIND 2 = IF 20 OR ELSE SWAP 20 - SWAP THEN R@ 46 LED-REG PMI-SET
  R> LED-DUTY ;                  \ again: the chip misses the first
: LED-DOWN ( -- )
  0 E0 3D046 PMI-PUT  3 FOR 4 C6 R@ 1- LED-KIND 2 = IF 20 OR THEN R@ 1- 46 LED-REG PMI-SET NEXT ;
: LED-OFF ( -- )
  5 FOR ['] LED-DOWN CATCH 0= IF R> DROP EXIT THEN NEXT  S" the light may still be on" ERROR ;
: LED-RUN ( -- )
  1 3 3D045 PMI-PUT              \ fed by the phone's main supply
  3 FOR LED-RGB @ R@ 1- 8 * RSHIFT FF AND 7A * FF /  ?DUP IF R@ 1- LED-CHANNEL THEN NEXT
  LED-MS @ MS ;
: LED      ( rgb ms -- )
  1 MAX 1388 MIN LED-MS ! LED-RGB !  ['] LED-RUN CATCH LED-OFF THROW ;

\ --- battery ---
\ The gauge is a small computer. How full is in a register; the rest is in its memory,
\ which it lends us while we ask for it: we only ever read there.
VARIABLE GAUGE-AT   VARIABLE GAUGE-CELL
: GAUGE-REG ( n -- register ) 24400 + ;
: GAUGE-WAIT ( -- )
  1388 FOR 10 GAUGE-REG PMI@ 1 AND IF R> DROP EXIT THEN 1 MS NEXT  S" the gauge is busy" ERROR ;
: GAUGE-READ ( -- )
  80 80 40 GAUGE-REG PMI-SET  GAUGE-WAIT  0 41 GAUGE-REG PMI!  0 STALE !
  GAUGE-AT @ ARB 10 + !  1 42 GAUGE-REG PMIC PMI-OK          \ two bytes at once
  8000003 4C GAUGE-REG PMIC PMI-OK  ARB 18 + @ GAUGE-CELL ! ; \ four
: GAUGE-DONE ( -- ) 0 80 40 GAUGE-REG PMI-PUT ;
: GAUGE@  ( address -- n )       \ 4 bytes of its memory
  DUP 400 800 WITHIN 0= OVER 3 AND OR IF S" not in the gauge's memory" ERROR THEN
  GAUGE-AT !  ['] GAUGE-READ CATCH GAUGE-DONE THROW  GAUGE-CELL @ ;
: GAUGE-SIGN  ( n -- n ) DUP 8000 AND IF 10000 - THEN ;
: GAUGE-MILLI ( n -- n ) \ a unit is 152.587 uV or uA
  DUP ABS 2540B UM* F4240 UM/MOD NIP SWAP 0< IF NEGATE THEN ;
: BATTERY-FULL ( -- percent )
  5 FOR 0 STALE !  8000001 24009 PMIC PMI-OK  ARB 18 + @ DUP FF AND SWAP 8 RSHIFT FF AND
    OVER = IF R> DROP  64 * FE + FF / EXIT THEN DROP NEXT  S" the gauge is not sure" ERROR ;
: BATTERY-VOLTS ( -- mV ) 5CC GAUGE@ 8 RSHIFT FFFF AND GAUGE-MILLI ;
: BATTERY-AMPS ( -- mA )
  5CC GAUGE@ 18 RSHIFT FF AND  5D0 GAUGE@ FF AND 8 LSHIFT OR  GAUGE-SIGN GAUGE-MILLI ;
: BATTERY-HEAT ( -- n )          \ in 1/10 degree Celsius
  550 GAUGE@ 10 RSHIFT 271 * 3E8 / AAA - ;
: .BATTERY ( -- )
  BATTERY-FULL BATTERY-VOLTS BATTERY-AMPS BATTERY-HEAT DECIMAL
  ." battery " >R ROT . ." % "  SWAP . ." mV " . ." mA "
  R> DUP 0< IF 2D EMIT ABS THEN A /MOD 0 U.R ." ." 0 U.R ."  C" CR HEX ;

\ --- the display's light ---
\ 1 to FFF, as in Android; the bootloader leaves 666. Two strings of LEDs. After qpnp-wled.c:
\ the new value counts once the sync bits were up.
: BACKLIGHT  ( -- n ) 3D957 PMI@ 3D958 PMI@ F AND 8 LSHIFT OR ;
: BACKLIGHT! ( n -- ) \ never so dark that nobody finds the way back
  20 MAX FFF MIN
  2 FOR DUP FF AND 3D947 R@ 10 * + PMI!  DUP 8 RSHIFT 3D948 R@ 10 * + PMI! NEXT DROP
  7 3D947 PMI!  0 3D947 PMI! ;
: BRIGHTER  ( up? -- ) \ a step, and how bright of what there is
  BACKLIGHT SWAP IF 7 * 5 / 2 + ELSE 5 * 7 / THEN BACKLIGHT!
  BACKLIGHT 64 * FFF / DECIMAL . ." %" HEX ;
