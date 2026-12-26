\ Load before SHOW-APP on the Nexus 5X. At the visible viewer prompt:
\ DECIMAL 1 1 MINE-TAP HEX   (column row, 1..8, plays the cell)
\ MINE-TIMES   (up, queue drained, first changed panel pixel in ms, paints)
\ Fullscreen winmine_wep at 1080x1920. Sample the white left bevel
\ independently of the timer and of the cursor at the cell center.
HEX
VARIABLE MI-X VARIABLE MI-Y VARIABLE MI-BEGIN VARIABLE MI-STAGE
VARIABLE MI-UP VARIABLE MI-DRAIN VARIABLE MI-PIXEL VARIABLE MI-PAINTS
VARIABLE MI-TOUCH VARIABLE MI-GLASS VARIABLE MI-OLD
0 MI-STAGE !
: MI-MS TICKS MI-BEGIN @ - HZ 3E8 / / ;
: MI-SAMPLE FB @ STRIDE @ MI-Y @ * + MI-X @ 32 - 3 * + C@ ;
: MI-STOP MI-STAGE @ IF
    MI-TOUCH @ S" 'TOUCH" WEB-RUN ! MI-GLASS @ S" 'TO-GLASS" WEB-RUN !
    0 MI-STAGE ! THEN ;
: MI-SHOW MI-GLASS @ EXECUTE
  MI-STAGE @ 2 < IF EXIT THEN 1 MI-PAINTS +!
  MI-PIXEL @ 0< MI-SAMPLE MI-OLD @ = 0= AND IF MI-MS MI-PIXEL ! THEN ;
: MI-POLL
  MI-STAGE @ 1 = IF
    MI-SAMPLE MI-OLD ! TICKS MI-BEGIN !
    MI-X @ S" TOUCHES" WEB-RUN ! MI-Y @ S" TOUCHES" WEB-RUN 4 + !
    2 MI-STAGE ! 1 EXIT THEN
  MI-STAGE @ 2 = IF MI-MS MI-UP ! 3 MI-STAGE ! 0 EXIT THEN
  MI-DRAIN @ 0< IF S" PAGE-TOUCH?" WEB-RUN 0= IF MI-MS MI-DRAIN ! THEN THEN
  MI-PIXEL @ 0< 0= MI-MS 2710 > OR IF MI-STOP THEN
  MI-TOUCH @ EXECUTE ;
: MINE-TAP ( column row -- )
  MI-STAGE @ IF S" probe active" ERROR THEN
  2DUP 1- 8 U< SWAP 1- 8 U< AND 0= IF 2DROP S" outside board" ERROR THEN
  S" VIEW-BOX" WEB-RUN @ 0= IF 2DROP S" no page" ERROR THEN
  1- 70 * 31A + MI-Y ! 1- 70 * A4 + MI-X !
  -1 MI-UP ! -1 MI-DRAIN ! -1 MI-PIXEL ! 0 MI-PAINTS !
  S" 'TOUCH" WEB-RUN @ MI-TOUCH ! S" 'TO-GLASS" WEB-RUN @ MI-GLASS !
  1 MI-STAGE ! ['] MI-SHOW S" 'TO-GLASS" WEB-RUN ! ['] MI-POLL S" 'TOUCH" WEB-RUN ! ;
: MINE-TIMES BASE @ >R DECIMAL MI-UP @ . MI-DRAIN @ . MI-PIXEL @ . MI-PAINTS @ . R> BASE ! ;
