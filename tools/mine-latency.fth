\ Load before SHOW-APP on the Nexus 5X. At the visible viewer prompt:
\ DECIMAL 1 1 MINE-TAP HEX   (column row, 1..8, plays the cell)
\ DECIMAL 1 1 150 MINE-HOLD HEX   (request a hold of at least 150 ms)
\ MINE-TIMES   (up, queue drained, first changed panel pixel in ms, paints)
\ MINE-STATES  (elapsed ms, left bevel, hash of 16x16 cell samples)
\   Initial cell followed by each distinct panel state up to 1 s after
\   release for a hold. The pointer can change the hash as well.
\ MINE-PAINT   (first paint start, total paint and panel ms, paint calls)
\ Paint time includes waiting for tiles. It excludes an already running
\ paint if the tap was sampled between its strips.
\ Fullscreen winmine_wep at 1080x1920. Sample the white left bevel
\ independently of the timer and of the cursor at the cell center.
HEX
VARIABLE MI-X VARIABLE MI-Y VARIABLE MI-BEGIN VARIABLE MI-STAGE
VARIABLE MI-UP VARIABLE MI-DRAIN VARIABLE MI-PIXEL VARIABLE MI-PAINTS
VARIABLE MI-TOUCH VARIABLE MI-GLASS VARIABLE MI-OLD
VARIABLE MI-PAINTER VARIABLE MI-FIRST VARIABLE MI-DRAWN VARIABLE MI-PANEL VARIABLE MI-CALLS
VARIABLE MI-HOLD VARIABLE MI-COUNT CREATE MI-STATES 180 ALLOT
0 MI-STAGE !
: MI-MS TICKS MI-BEGIN @ - HZ 3E8 / / ;
: MI-SAMPLE FB @ STRIDE @ MI-Y @ * + MI-X @ 32 - 3 * + C@ ;
: MI-CELL ( -- hash )
  FB @ STRIDE @ MI-Y @ 35 - * + MI-X @ 35 - 3 * + 811C9DC5
  10 FOR OVER 10 FOR DUP C@ ROT XOR 1000193 * SWAP 15 + NEXT
    DROP SWAP STRIDE @ 7 * + SWAP NEXT NIP ;
: MI-STATE
  MI-HOLD @ 0= MI-COUNT @ 20 U< 0= OR IF EXIT THEN
  MI-COUNT @ C * MI-STATES + >R MI-CELL
  MI-COUNT @ IF DUP R@ 4 - @ = IF DROP R> DROP EXIT THEN THEN
  MI-MS R@ ! MI-SAMPLE R@ 4 + ! R> 8 + ! 1 MI-COUNT +! ;
: MI-DRAW
  MI-STAGE @ 2 < IF MI-PAINTER @ EXECUTE EXIT THEN
  MI-FIRST @ 0< IF MI-MS MI-FIRST ! THEN 1 MI-CALLS +!
  TICKS >R MI-PAINTER @ EXECUTE TICKS R> - MI-DRAWN +! ;
: MI-STOP MI-STAGE @ IF
    MI-TOUCH @ S" 'TOUCH" WEB-RUN ! MI-GLASS @ S" 'TO-GLASS" WEB-RUN !
    S" 'PAINT-TO" WEB-RUN DUP @ ['] MI-DRAW = IF MI-PAINTER @ SWAP ! ELSE DROP THEN
    0 MI-STAGE ! THEN ;
: MI-SHOW TICKS >R MI-GLASS @ EXECUTE
  MI-STAGE @ 2 < IF R> DROP EXIT THEN TICKS R> - MI-PANEL +! 1 MI-PAINTS +!
  MI-PIXEL @ 0< MI-SAMPLE MI-OLD @ = 0= AND IF MI-MS MI-PIXEL ! THEN MI-STATE ;
: MI-POLL
  MI-STAGE @ 1 = IF
    MI-SAMPLE MI-OLD ! TICKS MI-BEGIN ! MI-STATE
    MI-X @ S" TOUCHES" WEB-RUN ! MI-Y @ S" TOUCHES" WEB-RUN 4 + !
    2 MI-STAGE ! 1 EXIT THEN
  MI-STAGE @ 2 = IF MI-MS MI-HOLD @ U< IF 1 EXIT THEN MI-MS MI-UP ! 3 MI-STAGE ! 0 EXIT THEN
  MI-DRAIN @ 0< IF S" PAGE-TOUCH?" WEB-RUN 0= IF MI-MS MI-DRAIN ! THEN THEN
  MI-HOLD @ IF MI-MS MI-UP @ - 3E8 > ELSE MI-PIXEL @ 0< 0= THEN MI-MS 2710 > OR IF MI-STOP THEN
  MI-TOUCH @ EXECUTE ;
: MINE-TAP ( column row -- )
  MI-STAGE @ IF S" probe active" ERROR THEN
  2DUP 1- 8 U< SWAP 1- 8 U< AND 0= IF 2DROP S" outside board" ERROR THEN
  S" VIEW-BOX" WEB-RUN @ 0= IF 2DROP S" no page" ERROR THEN
  1- 70 * 31A + MI-Y ! 1- 70 * A4 + MI-X !
  0 MI-HOLD ! 0 MI-COUNT !
  -1 MI-UP ! -1 MI-DRAIN ! -1 MI-PIXEL ! 0 MI-PAINTS !
  -1 MI-FIRST ! 0 MI-DRAWN ! 0 MI-PANEL ! 0 MI-CALLS !
  S" 'TOUCH" WEB-RUN @ MI-TOUCH ! S" 'TO-GLASS" WEB-RUN @ MI-GLASS !
  S" 'PAINT-TO" WEB-RUN DUP @ MI-PAINTER ! ['] MI-DRAW SWAP !
  1 MI-STAGE ! ['] MI-SHOW S" 'TO-GLASS" WEB-RUN ! ['] MI-POLL S" 'TOUCH" WEB-RUN ! ;
: MINE-HOLD ( column row ms -- ) 1 MAX 1F40 MIN >R MINE-TAP R> MI-HOLD ! ;
: MINE-STATES BASE @ >R MI-COUNT @ FOR MI-COUNT @ R@ - C * MI-STATES +
  DECIMAL DUP @ . HEX DUP 4 + @ . 8 + @ . CR NEXT R> BASE ! ;
: MINE-TIMES BASE @ >R DECIMAL MI-UP @ . MI-DRAIN @ . MI-PIXEL @ . MI-PAINTS @ . R> BASE ! ;
: MINE-PAINT BASE @ >R DECIMAL MI-FIRST @ . MI-DRAWN @ HZ 3E8 / / . MI-PANEL @ HZ 3E8 / / . MI-CALLS @ . R> BASE ! ;
