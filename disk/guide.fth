\ guide.fth: what this system is and how it works, in nine short chapters, each with a demo that runs here.
\ Keys: 1-9 a chapter, n and p (or arrows) turn pages, t or Enter tries it, q or Esc goes back. Fingers and clicks
\ press the buttons (F1 and TAP-CELL, see forth/nctap.fth). The same file runs on the phone, the PC and in web-os.
DECIMAL
LATEST @ CONSTANT BELOW-GUIDE        \ what a file that a demo loads may see: not our words, whose names it might mean

\ --- words that only some machines have ---
VARIABLE NOWHERE   -1 NOWHERE !      \ in place of TAP-CELL: no finger, no mouse
VARIABLE SPARE                       \ in place of SEEN, the phone's cache of FIND
: OR-MINE  ( a u xt -- xt' ) >R FIND ?DUP IF 4 + @ R> DROP ELSE R> THEN ;
S" TAP-CELL" ' NOWHERE OR-MINE CONSTANT 'TAP-CELL
S" SEEN" ' SPARE OR-MINE CONSTANT 'SEEN
: TAPPED   ( -- cell | -1 ) 'TAP-CELL EXECUTE DUP @ -1 ROT ! ;   \ -1 again: else a volume key would tap there once more
: HAS?     ( a u -- f ) FIND 0= 0= ;
: RENEW-FIND ( -- ) -1 'SEEN EXECUTE ! ;

\ --- the screen: colours, rows, and buttons that a finger or a key presses ---
: INK      ( attr -- ) ATTR ! ;
: ROW      ( x y w -- ) >R AT R> FOR 32 PUT NEXT ;
: BAR      ( a u y -- ) 112 INK 0 OVER 80 ROW 1 SWAP AT TYPE 7 INK ;
CREATE ZONES 16 20 * ALLOT   VARIABLE #ZONES     \ x y w h key
VARIABLE TX   VARIABLE TY
: ZONE     ( key x y w h -- )
  #ZONES @ 16 < 0= IF 2DROP 2DROP DROP EXIT THEN
  #ZONES @ 20 * ZONES + >R  R@ 12 + ! R@ 8 + ! R@ 4 + ! R@ ! R> 16 + !  1 #ZONES +! ;
: ZONE-AT  ( cell -- key | 0 )
  80 /MOD TY ! TX !  0 #ZONES @ FOR R@ 1- 20 * ZONES + >R
    TX @ R@ @ - R@ 8 + @ U<  TY @ R@ 4 + @ - R@ 12 + @ U< AND IF DROP R@ 16 + @ THEN R> DROP NEXT ;
VARIABLE BX   VARIABLE BY   VARIABLE BW
: BUTTON   ( a u key x y w -- ) \ two rows high, the label in the first
  BW ! BY ! BX !  BX @ BY @ BW @ 2 ZONE
  31 INK  BX @ BY @ 1+ BW @ ROW  BX @ BY @ BW @ ROW
  BW @ OVER - 2 / BX @ + BY @ AT TYPE 7 INK ;
: FRESH    ( a u -- ) 0 #ZONES ! 7 INK PAGE 0 BAR ;
: LOWER    ( c -- c ) DUP 65 91 WITHIN 32 AND + ;
: MEANING  ( c -- c ) \ arrows and the like as the letters of the buttons
  DUP 205 = OVER 209 = OR OVER 32 = OR IF DROP 110 EXIT THEN    \ Right PgDn space: n
  DUP 203 = OVER 201 = OR IF DROP 112 EXIT THEN                 \ Left PgUp: p
  DUP 13 = IF DROP 116 EXIT THEN  DUP 27 = IF DROP 113 EXIT THEN  LOWER ;   \ Enter: t, Esc: q
: ASKED    ( -- c ) \ the next key, or the key of the button a finger pressed; F1 alone turns the page
  BEGIN KEY DUP 187 = IF DROP TAPPED DUP 0< IF DROP 110 ELSE ZONE-AT THEN THEN ?DUP UNTIL MEANING ;

\ --- the book: for each chapter its demo, its title, what the demo does, and its lines ---
CREATE BOOK 12 4 * ALLOT   VARIABLE #CHAPTERS   0 #CHAPTERS !
: STR,     ( a u -- ) DUP C, HERE SWAP DUP ALLOT MOVE ;
: END,     ( -- ) 255 C, ;
: |        ( "line" -- ) PEEK 10 = IF 0 C, EXIT THEN 10 PARSE STR, ;   \ PARSE would skip the end of an empty one
: TRYING   ( "line" -- ) 10 PARSE STR, ;
: CHAPTER  ( xt "title" -- ) #CHAPTERS @ IF END, THEN ALIGN
  HERE #CHAPTERS @ 4 * BOOK + !  1 #CHAPTERS +!  ,  10 PARSE STR, ;
: TITLE    ( n -- a ) 4 * BOOK + @ 4 + ;
: SKIP     ( a -- a' ) COUNT + ;
: .LINE    ( a -- ) COUNT DUP IF OVER C@ 42 = IF 14 INK SWAP 2 + SWAP 2 - THEN THEN TYPE 7 INK ;   \ * a heading
: LINES    ( a y -- ) \ from row y on, up to the end mark
  BEGIN OVER C@ 255 = 0= WHILE 2 OVER AT OVER .LINE 1+ SWAP SKIP SWAP REPEAT 2DROP ;

\ --- a demo: a screen of its own, words that are forgotten after it, and no error that leaves the guide ---
: DEMO-TOP ( a u -- ) FRESH  S" Back" 113 68 23 12 BUTTON  0 2 AT ;
: SHOWN    ( a -- ) POS @ 80 MOD IF CR THEN 14 INK ." > " .LINE CR ;
: RUN-TEXT ( a u -- ) ['] EVALUATE CATCH IF 2DROP 0 STATE ! 12 INK ."  (that was an error)" 7 INK THEN ;
: SCRIPT   ( a -- ) BEGIN DUP C@ 255 = 0= WHILE DUP SHOWN DUP COUNT RUN-TEXT SKIP REPEAT DROP ;
: HIDDEN   ( xt -- ) \ run it where the words of the guide cannot be seen
  LATEST @ >R  BELOW-GUIDE LATEST !  RENEW-FIND  CATCH  R> LATEST !  RENEW-FIND  THROW ;
: WAIT     ( -- ) 7 INK BEGIN ASKED 113 = UNTIL ;
: TRY      ( xt -- )
  LATEST @ >R DP @ >R  CATCH IF 0 STATE ! 12 INK CR ."  The demo stopped. q goes back." WAIT THEN
  R> DP ! R> LATEST !  RENEW-FIND  NATIVE-OFF DECIMAL 0 ECHO ! ;

\ --- 1: this machine ---
: .HEX     ( n -- ) BASE @ >R HEX U. R> BASE ! ;
: #WORDS   ( -- n ) 0 LATEST @ BEGIN ?DUP WHILE SWAP 1+ SWAP @ REPEAT ;
: MACHINE-NOW ( -- )
  S" Try it: this machine, now" DEMO-TOP
  CR ."   PLATFORM says           " PLATFORM TYPE
  CR ."   HERE, the next word at  " HERE .HEX
  CR ."   read-only up to         " SEALED @ .HEX  SEALED @ 0= IF ." (nothing is sealed here)" THEN
  CR ."   words in the dictionary " #WORDS .
  CR ."   the newest six:         " LATEST @ 6 FOR DUP .ID @ NEXT DROP
  CR CR ."   They are the guide's own: a program's words go on top, and go when it ends."
  CR ."   Numbers in hex are offsets from the image base." WAIT ;

\ --- 2: Forth ---
CREATE EXAMPLE
| : SQUARE ( n -- n*n ) DUP * ;   7 SQUARE .   2 3 + 4 * .
| : STARS ( n -- ) FOR 42 EMIT NEXT ;   5 STARS  10 STARS
END,
CREATE TYPED 80 ALLOT                \ not TIB: that may hold the line that opened the guide
: OWN-LINE ( -- ) \ on the phone the volume key shows the keyboard
  CR ."   Type a line of Forth and Enter:" CR 14 INK ." > " 7 INK
  1 ECHO !  TYPED 78 ACCEPT  0 ECHO !  CR TYPED SWAP RUN-TEXT ;
: FORTH-NOW ( -- )
  S" Try it: Forth" DEMO-TOP  S" Run the example" 101 2 20 24 BUTTON  S" Type my own" 121 28 20 24 BUTTON
  0 2 AT ."   e runs the example, y lets you type, q goes back." CR
  BEGIN ASKED DUP 101 = IF EXAMPLE SCRIPT THEN  DUP 121 = IF OWN-LINE THEN  113 = UNTIL ;

\ --- 3: the live system ---
CREATE LIVE
| SOURCE-OF INCLUDED
| SOURCE-OF MEANING
END,
CREATE SWAPPED
| : HELLO ." hello " ;   : TWICE HELLO HELLO ;   TWICE
| : HI ." hi, swapped in place " ;   ' HI ' HELLO REPLACE   TWICE
| CHANGES
END,
: MORE     ( -- ) CR CR 11 INK ."   Any key goes on." 7 INK ASKED DROP ;
: LIVE-NOW ( -- ) S" Try it: the source of every word" DEMO-TOP LIVE SCRIPT MORE
  S" Try it: a word swapped in place, and what changed" DEMO-TOP SWAPPED SCRIPT WAIT ;

\ --- 4: screen and fingers ---
: COLOURS  ( -- ) \ the 16 colours as backgrounds, with their numbers
  2 2 AT ." ATTR is background * 16 + letters. The 16 colours:"
  16 FOR 16 R@ - DUP 16 * OVER 7 < 15 AND OR INK  DUP 4 * 2 + 4 AT SPACE DUP 10 < IF SPACE THEN . DROP NEXT 7 INK ;
: MARK     ( cell -- ) DUP 80 / 2 21 WITHIN IF 80 /MOD AT 79 INK 43 PUT 7 INK ELSE DROP THEN ;
: SAY-KEY  ( c -- ) 2 21 AT 11 INK ." key " DUP . DUP 32 127 WITHIN IF 39 EMIT EMIT 39 EMIT ELSE DROP THEN 30 SPACES 7 INK ;
: SAY-TAP  ( cell -- ) 2 21 AT 11 INK ." finger or click at column " 80 /MOD SWAP . ." row " . 20 SPACES 7 INK ;
: SCREEN-NOW ( -- )
  S" Try it: text, colours, fingers and keys" DEMO-TOP  COLOURS
  2 7 AT ." Tap or click anywhere, or press keys: each shows where or what. q goes back."
  BEGIN KEY DUP 187 = IF DROP TAPPED DUP ZONE-AT 113 = IF DROP 113 ELSE DUP 0< IF DROP ELSE DUP MARK SAY-TAP THEN 0 THEN
    ELSE DUP SAY-KEY MEANING THEN  113 = UNTIL ;

\ --- 5: commander and files ---
: FIRST-LINES ( a u n -- ) \ of a text
  >R BEGIN DUP 0 > R@ 0 > AND WHILE OVER C@ DUP 10 = IF 13 EMIT R> 1- >R THEN EMIT 1- SWAP 1+ SWAP REPEAT 2DROP R> DROP ;
: FILES-NOW ( -- )
  S" Try it: a file of the disk, read by fat.fth" DEMO-TOP
  14 INK ." > S" 34 EMIT ."  /readme.txt" 34 EMIT ."  RESOLVE FETCH" 7 INK CR
  S" /readme.txt" RESOLVE FETCH  ."   It has " DUP . ." bytes. Its first lines:" CR CR  15 FIRST-LINES
  CR 11 INK ."   Nothing was written. WRITE and RM at the prompt change the disk." WAIT ;

\ --- 6: drivers ---
CREATE DRIVERS \ a word that the driver defines, and what it is
| GPU-OPEN gpu.fth: the Adreno 418
| SOUND-ON sound64.fth: the speaker, through the audio DSP
| VOICE-ON voice.fth: the microphone
| ACCEL sensors.fth: tilt, compass, pressure, light
| BUZZ buzz.fth: the vibration motor
| ON-CORE cores.fth: work for the other CPU cores
| LOAD-FILE files.fth: Android's storage, read only
| START-INSIDE inside.fth: boxes at EL0
| RUN-TASK tasks.fth: tasks on one core
| SFX mix64.fth: sounds mixed for games
END,
: SPLIT    ( a u -- rest u' word u" ) \ at the first blank
  2DUP BEGIN DUP IF OVER C@ 32 = 0= ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT  ROT OVER - >R ROT R> ;
: DRIVERS-NOW ( -- )
  S" Try it: which drivers this machine has loaded now" DEMO-TOP
  DRIVERS BEGIN DUP C@ 255 = 0= WHILE
    DUP COUNT SPLIT 2DUP HAS? IF 10 INK ."   here     " ELSE 8 INK ."   not here " THEN TYPE 7 INK TYPE CR SKIP
  REPEAT DROP
  CR ."   Only names were looked up: nothing was turned on." CR
  ."   On the phone hardware.fth has a button for each part." WAIT ;

\ --- 7: the browser ---
CREATE WEB-SCRIPT
| INCLUDE /web/html.fth
| S" /web/start.htm" RESOLVE FETCH PARSE
| S" h1" SELECT EACH .TEXT CR
| S" a" SELECT EACH .HREF
END,
: WEB-NOW  ( -- )
  S" Try it: the browser's HTML parser on a page of this disk" DEMO-TOP
  0 WD ! S" web" FOUND 0= IF ."   This disk has no /web: the phone and web-os have it." WAIT EXIT THEN
  WEB-SCRIPT ['] SCRIPT HIDDEN
  CR 11 INK ."   That was stage one of BROWSER.md; browser.fth and pixels.fth do them all." WAIT ;

\ --- 8: design patterns ---
VARIABLE FOUND#   VARIABLE BIGGEST   VARIABLE TURNS   VARIABLE JOB
: PRIME?   ( n -- f ) 2 BEGIN 2DUP DUP * < 0= WHILE 2DUP MOD 0= IF 2DROP 0 EXIT THEN 1+ REPEAT 2DROP -1 ;
: PRIMES   ( -- ) \ the task: PAUSE after each number
  2 BEGIN DUP PRIME? IF 1 FOUND# +! DUP BIGGEST ! THEN 1+ PAUSE DUP 20000 > UNTIL DROP ;
: .PRIMES  ( -- ) 2 13 AT 10 INK ." the task found " FOUND# @ . ." primes, the newest " BIGGEST @ .
  ." ; the guide had " TURNS @ . ." turns" 7 INK ;
: MEANWHILE ( -- ) \ the guide's turn: it shows, and a key stops the task
  1 TURNS +!  TURNS @ 15 AND 0= IF .PRIMES THEN  INKEY IF JOB @ ASK-STOP THEN ;
: CORE-WRITE ( -- ) ['] DUP @ ['] DUP ! ;    \ the same value back: nothing changes, even where nothing guards it
: PATTERNS-NOW ( -- )
  S" Try it: the read-only core, and a task beside the guide" DEMO-TOP
  14 INK ." > ' DUP @ ' DUP !      into the core, the same value back" 7 INK CR
  ['] CORE-WRITE CATCH IF CR 10 INK ."   Refused, and the error was caught: the core is read-only here."
  ELSE 11 INK ."   Nothing stopped it: this machine does not guard its core." THEN 7 INK CR CR
  14 INK ." > ' PRIMES S" 34 EMIT ."  primes" 34 EMIT ."  RUN-TASK" 7 INK CR
  0 TURNS !  0 FOUND# !  0 BIGGEST !  0 JOB !  ['] MEANWHILE 'MEANWHILE !       \ web-os: the task runs to its end on top of us
  ['] PRIMES S" primes" RUN-TASK JOB !  CR .TASKS
  BEGIN JOB @ TASK? WHILE MEANWHILE PAUSE REPEAT  0 'MEANWHILE !  .PRIMES
  2 15 AT ." The task is over. A key meanwhile would have stopped it (ASK-STOP)." WAIT ;

\ --- 9: small demos ---
VARIABLE SEED
: RANDOM   ( n -- 0..n-1 ) SEED @ 1103515245 * 12345 + DUP SEED ! 16 RSHIFT 32767 AND SWAP MOD ;
: DISTANCE ( dx dy -- d ) ABS SWAP ABS 2DUP MAX >R MIN 2 / R> + ;    \ roughly, and without a root
: RIPPLES  ( -- ) \ rings that run out of the middle, until a key or a tap
  0 TX !  BEGIN 1 TX +!
    23 FOR 23 R@ - TY !  80 FOR 80 R@ -
      DUP 40 - TY @ 11 - 2* DISTANCE TX @ - 31 AND
      DUP 2 RSHIFT 7 AND 16 * 15 OR INK  SWAP TY @ 1+ AT  3 AND DUP IF 175 + ELSE 32 + THEN PUT NEXT NEXT
    7 INK 40 MS INKEY UNTIL ;
VARIABLE STAR-X   VARIABLE STAR-Y   VARIABLE STAR-KEY   VARIABLE CAUGHT   VARIABLE TIME
: STAR     ( -- ) 76 RANDOM 2 + STAR-X !  19 RANDOM 3 + STAR-Y !  26 RANDOM 97 + STAR-KEY !
  STAR-X @ STAR-Y @ AT 79 INK 42 PUT STAR-KEY @ PUT 7 INK ;
: HIT?     ( c -- f ) \ a finger near the star, or its letter
  DUP 187 = 0= IF STAR-KEY @ = EXIT THEN DROP
  TAPPED DUP 0< IF DROP 0 EXIT THEN 80 /MOD STAR-Y @ - 1+ 3 U< SWAP STAR-X @ - 2 + 6 U< AND ;
: CATCH-STAR ( -- )
  0 CAUGHT !  0 TIME !  10 FOR  S" Catch the star: tap it, or press its letter. Esc ends." FRESH STAR
    BEGIN 10 MS 1 TIME +! INKEY ?DUP UNTIL
    DUP 27 = IF DROP R> DROP 1 >R ELSE HIT? IF 1 CAUGHT +! THEN THEN NEXT
  S" Catch the star" DEMO-TOP  2 4 AT ." You caught " CAUGHT @ . ." of 10 in about " TIME @ 100 / . ." seconds." WAIT ;
: COUNTER  ( -- ) \ each tap or key counts
  S" A counter: tap or press keys; q or Back ends it" DEMO-TOP
  0 BEGIN 2 4 AT 14 INK ." taps and keys: " DUP . 7 INK  2 6 76 ROW 2 6 AT DUP 76 MOD FOR 219 PUT NEXT
    KEY DUP 187 = IF DROP TAPPED ZONE-AT ELSE MEANING THEN 113 = 0= WHILE 1+ REPEAT DROP ;
: DEMOS-NOW ( -- )
  BEGIN S" Try it: small demos" DEMO-TOP
    S" Ripples" 114 2 4 22 BUTTON  S" Catch the star" 115 27 4 22 BUTTON  S" Counter" 99 52 4 22 BUTTON
    2 8 AT ." r ripples (a key or a tap ends them), s catch the star, c a counter, q back."
    ASKED DUP 114 = IF RIPPLES THEN  DUP 115 = IF CATCH-STAR THEN  DUP 99 = IF COUNTER THEN  113 =
  UNTIL ;

\ --- the text ---
' MACHINE-NOW CHAPTER What this is, how one image boots
TRYING Shows this machine: its name, where HERE is, its newest words.
| * One small system in Forth, on four kinds of machine
| A Nexus 5X phone, started from RAM: nothing is flashed. A PC and an ARM board
| in QEMU. A web page or Node, where the "CPU" is JavaScript. A Kindle port is
| beginning. Everything from the boot loader up is in this repository.
|
| * How one image boots
| vm/<cpu>.hex is the boot loader and a virtual machine of 24 opcodes, written
| as hex with the assembly in comments. It has no drivers at all.
| forth/core.fth is the dictionary, compiler and interpreter, the same on all.
| tools/cross.js puts core.fth and a boot text into one image. At start the
| core compiles the boot text: CODE words, the language, console, screen,
| keys, disk. Then sys/init.fth on the disk loads the rest and the commander.
|
| * Memory, as offsets from the image base (the PC; DESIGN.md has the phone's)
|   0 header      40 core and boot text, then HERE; read-only up to SEALED
|   F0000 data stack   100000 return stack   108000 system variables
|   120000 tasks   200000, 300000 the two panels   400000 files being read
| Below each stack is a missing page: a runaway stack is an error, no crash.
' FORTH-NOW CHAPTER Forth in two minutes
TRYING Runs an example line, or one that you type.
| * The stack
| Numbers go on a stack. Words take theirs from it and leave results there.
|   2 3 + .        2 and 3 go on it, + adds them, . prints 5
|   7 DUP * .      DUP copies the top: 49
| SWAP OVER DROP ROT move things around; @ and ! read and write memory.
| HEX and DECIMAL say how numbers are read and printed.
|
| * Words
| Everything is a word in the dictionary, + and . as much as the commander.
| A line is read word by word: a word that is found runs, anything else has
| to be a number. A colon makes a new word, a semicolon ends it:
|   : SQUARE ( n -- n*n ) DUP * ;      7 SQUARE .
| ( ... ) is a comment: by custom what the word takes and what it leaves.
| IF ELSE THEN, BEGIN UNTIL, BEGIN WHILE REPEAT, n FOR .. NEXT are control.
|
| * Compiled
| A word is a list of cells: a number below 64 is an opcode of the VM, any
| other is a word to call. After NATIVE-ON, stitch.fth pastes ready pieces of
| machine code together, 10 to 50 times as fast.
' LIVE-NOW CHAPTER The live system
TRYING Shows the source of two words, swaps a word in place, then CHANGES.
| * The prompt is always there
| On the phone a line typed over USB runs whenever the running program asks
| for input: a game can be looked at and changed while it plays. No program
| may take the serial line for its own keys. Ctrl-C stops any program.
|
| * The system keeps the source of every word (source.fth)
|   SOURCE-OF X           the text of X with its comments, and where it is from
|   CHANGES               what was typed or replaced since the start
|   PUT-BACK X            writes the new X into the file it came from
|   SAVE-CHANGES /my.fth  all of them, as text that loads
|   ' NEW ' OLD REPLACE   OLD does what NEW does, for all its callers
|
| * So the way to work is
| Try a word at the prompt, look at what it did, change it in place, then
| PUT-BACK and fetch the file into git. A restart throws away state that
| somebody may be using: boot again only when the boot system changed.
' SCREEN-NOW CHAPTER Screen, text and touch
TRYING Shows the 16 colours, and where your finger, click or key lands.
| * One text screen everywhere
| Programs write to an 80 x 25 text screen in memory, a letter and a colour
| for each cell, as on a PC: AT ( x y ) moves, ATTR is the colour, PUT and
| TYPE write, PAGE clears. Each machine shows it its own way: VGA on the PC;
| on the phone glass.fth draws the cells that changed and FRAME sends the
| picture to the panel; web-os draws it in the page.
|
| * Fingers and keys
| touch.fth reads the touch chip. For programs that turn ECHO off, nctap.fth
| makes a tap the key F1 and keeps its cell in TAP-CELL: this guide works so.
| web-os does the same for a click. keys.fth draws a keyboard on the glass,
| the volume keys show it.
|
| * Pixels and tiles
| Games draw pixels with the CPU, or on the phone with the GPU (gpu.fth). The
| browser can paint a page into tiles on the GPU (web/tiles.fth): scrolling
| and zooming then only move tiles that were painted once.
' FILES-NOW CHAPTER Commander, files and the RAM disk
TRYING Reads /readme.txt with the words of fat.fth and shows its start.
| * The commander (disk/sys/nc.fth)
| Two panels, as Norton Commander had. Enter, or a second tap, opens a file:
| a .fth file runs on a clear screen and its words are forgotten when it ends,
| anything else is shown. F5 copies, F6 moves, F10 or Ctrl-O gives the REPL.
| Forth can be typed below the panels at any time:
|   INCLUDE x.fth   runs a file and keeps its words
|   WRITE a.txt hi  makes a file, RM deletes one, CP and MV copy and move
|
| * Files
| fat.fth reads and writes FAT16 and FAT32 with long names. The boot image
| holds just what is needed to read a disk. The PC has disk.img; the phone a
| FAT disk of 64 MB in memory, gone after a restart; web-os a disk in the
| page's memory that stays in that browser. The phone's own storage is read
| with emmc.fth and ext4.fth, and never written.
|
| * Editing
| There is no text editor: words are changed at the prompt (SOURCE-OF,
| REPLACE, PUT-BACK). tracker.fth has an editor for the patterns of a song.
' DRIVERS-NOW CHAPTER Drivers on the phone
TRYING Looks up a word of each driver: which are loaded on this machine.
| * Every driver is Forth, written from the source of Linux, Mesa and others
| Display, touch, buttons and the USB serial line are in the boot image. The
| others load one by one; one that fails is left out (parts.fth, SAFE-MODE.md).
|   GPU        Adreno 418: triangles, textures, depth; Doom, Quake, a cube
|   Wi-Fi      QCA6174 on PCIe: joins WPA2, then DHCP, DNS and TCP
|   Bluetooth  starts the chip and lists what is near; no connections
|   Camera     both cameras live on the screen; dark and pale in a dim room
|   Sound      speaker through the audio DSP and codec, a mixer for games,
|              the microphone at 16 kHz, the vibration motor
|   Speech     say.fth speaks what you type, like a robot (SPEECH.md: more)
|   Sensors    tilt, compass, pressure, light, nearness, through the sensor hub
|   Cores      the four small cores run Forth jobs; the two big ones stay off
|   Storage    eMMC, ext4 and FAT, read only by design
| Firmware comes from the phone's own Android partitions. Stock voltages and
| clocks; nothing is ever flashed.
' WEB-NOW CHAPTER The web browser
TRYING Loads web/html.fth, parses /web/start.htm, lists its links.
| * A line of stages; each leaves plain data in memory (BROWSER.md)
|   fetch: TCP, TLS 1.3, HTTP, gzip -> HTML parser -> nodes -> CSS -> styles
|   -> layout in pixels or letter cells -> paint list -> pixels or GPU tiles
| It can stop at any stage: the tree at the prompt, text with links, pixels
| drawn by the CPU, or tiles on the GPU. Pictures: PNG, JPEG, GIF, WebP, SVG.
|
| * Scripts (JS.md)
| JavaScript is compiled to Forth: a function becomes a colon definition
| without a name, which the stitcher turns into machine code like any word.
| Pages of this disk use the DOM, canvas and WebGL, whose shaders are compiled
| too. ISOLATION.md: a script can run in a box at EL0, with a page table of
| its own, so that a bug in a compiler hurts only the box.
|
| browser.fth shows pages as text, pixels.fth with colours and fonts.
' PATTERNS-NOW CHAPTER Design patterns
TRYING Writes into the core, then a task finds primes beside the guide.
| * One read-only core, and copies of your own
| SEAL makes all up to HERE read-only: a write there is an error that names
| the address, and nothing changes. A box (inside.fth) shares the pages of
| the one it was copied from until it writes to one.
| * Tasks that take turns (tasks.fth)
| The turn goes on only in PAUSE, so between two PAUSEs nobody needs a lock.
| KEY and the network say PAUSE. ' JOB S" name" RUN-TASK, .TASKS, STOP-TASK.
| Other cores get words through ON-CORE and EVERYWHERE (cores.fth).
| * Words swapped in place
| REPLACE changes a running program; houses of words (reside.fth) keep Wi-Fi
| and the browser loaded between programs.
| * Machine code as hex with comments: no assembler, no C, no Python
| * Tests
| test/*.js run each part in QEMU or Node and play the hardware they lack.
| Canvas, WebGL, shaders and pictures are compared with what Chrome draws.
' DEMOS-NOW CHAPTER Small demos
TRYING Ripples of colour, a game of catching stars, and a counter.
| * Three small programs, a few lines each
| Ripples    rings of colour from the middle of the text screen
| Catch      ten stars: tap each one, or press the letter beside it
| Counter    counts taps and keys
|
| They use only the text screen, KEY and INKEY, MS and a random number,
| so they run the same on the phone, the PC and in web-os. Their source is in
| guide.fth: F3 on it in the commander shows it, and on the phone
| SOURCE-OF RIPPLES over USB, while the guide runs.
|
| More, from the commander: paint.fth, mandel.fth, teapot.fth, orbs.fth, the
| games, and on the phone the beer, the compass, Doom and Quake.
END,

\ --- contents and pages ---
VARIABLE SHOWING                     \ a chapter; -1 the contents, -2 leave
: CONTENTS ( -- ) S" GUIDE to forth-os" FRESH
  #CHAPTERS @ FOR #CHAPTERS @ R@ - >R  R@ TITLE COUNT R@ 49 +  R@ 2 MOD 40 *  R@ 2 / 3 * 2 +  39 BUTTON
    R@ 2 MOD 40 * 1+ R@ 2 / 3 * 2 + AT 30 INK R> 49 + PUT NEXT 7 INK
  2 18 AT 14 INK ." Tap a chapter, or press its number." 7 INK
  2 19 AT ." Each has a page of text and a demo that runs here: t or Try it."
  2 20 AT ." Keys: n and p turn pages, q goes back. Fingers and clicks press buttons."
  S" Leave" 113 60 23 20 BUTTON
  ASKED DUP 49 58 WITHIN IF 49 - DUP #CHAPTERS @ < IF SHOWING ! EXIT THEN THEN
  DUP 110 = IF 0 SHOWING ! THEN  113 = IF -2 SHOWING ! THEN ;
: CHAPTER-PAGE ( -- )
  SHOWING @ >R  S" GUIDE" FRESH  7 0 AT 112 INK R@ 1+ . ." of " #CHAPTERS @ . ." : " R@ TITLE COUNT TYPE 7 INK
  R@ TITLE SKIP SKIP 2 LINES  2 21 AT 11 INK ." Try it: " R@ TITLE SKIP COUNT TYPE 7 INK
  S" < Back" 112 0 23 19 BUTTON  S" Try it" 116 20 23 19 BUTTON  S" Next >" 110 40 23 19 BUTTON  S" Contents" 113 60 23 20 BUTTON
  ASKED  DUP 116 = IF R@ 4 * BOOK + @ @ TRY THEN
  DUP 110 = IF R@ 1+ DUP #CHAPTERS @ = IF DROP -1 THEN SHOWING ! THEN
  DUP 112 = IF R@ 1- SHOWING ! THEN  113 = IF -1 SHOWING ! THEN  R> DROP ;
: GUIDE    ( -- ) 0 ECHO !  PIT SEED !  -1 SHOWING !
  BEGIN SHOWING @ -1 = IF CONTENTS ELSE CHAPTER-PAGE THEN  SHOWING @ -2 = UNTIL  7 INK PAGE 1 ECHO ! ;
GUIDE
