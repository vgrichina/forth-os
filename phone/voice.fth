\ voice.fth: voice notes. The big button records and stops, a note's name plays it and stops, DEL asks
\ once more. LEAVE, a volume key, Esc or Ctrl-C end it, and a recording is kept then, too. The
\ microphone is on only while the top line is red. Notes are /notes/NOTE01.WAV and so on, in memory:
\ they are gone after a restart. On the computer: node tools/get.js /notes/NOTE01.WAV=note.wav
\ Text is text, on the text screen; button, clock and waves are painted over cells that stay empty.
NATIVE-ON
INCLUDE /sys/voice.fth
HEX
\ --- the files: 2C bytes of head, then samples ---
1800000 CONSTANT WAV               \ room for one, 4 MB, the most that FETCH and so get.js can take
1FFFE0 CONSTANT LONGEST            \ samples: 2 minutes 11 seconds
VARIABLE HAVE   VARIABLE FITS      \ samples recorded, and how many there may be
CREATE NOTE-TAB 320 ALLOT          \ 64 of cluster, size; size 0: no such note
CREATE NEWEST 64 ALLOT   VARIABLE NOTES#                \ the numbers there are, highest first
CREATE NOTE-WAY S" /notes/NOTE00.WAV" S,
: WAY-TO   ( i -- path u ) A U/MOD 30 + NOTE-WAY B + C!  30 + NOTE-WAY C + C!  NOTE-WAY 11 ;
: TALLY    ( entry -- ) \ of a file named NOTEnn.WAV, for EACH
  NAME S" NOTE" SAME?  NAME 6 + S" .WAV" SAME? AND  NAME A + C@ 0= AND IF
    NAME 4 + C@ 30 - A *  NAME 5 + C@ 30 - +  DUP 64 U< IF
      8 * NOTE-TAB +  OVER CLUSTER OVER !  OVER 1C + @ OVER 4 + !  THEN DROP THEN DROP ;
: NOTES-AT ( -- cluster | 0 ) 0 WD !  S" notes" FOUND DUP IF CLUSTER THEN ;
: FIND-NOTES ( -- )
  NOTE-TAB 320 ERASE  NOTES-AT ?DUP IF ['] TALLY EACH THEN  0 NOTES# !
  64 FOR R@ 1- 8 * NOTE-TAB + 4 + @ 2C > IF R@ 1- NEWEST NOTES# @ + C!  1 NOTES# +! THEN NEXT ;
: MAKE-DIR ( -- ) \ a file with . and .. in it, then its entry is made one of a directory
  NOTES-AT IF EXIT THEN                                   \ there is no other word for this
  WAV CLUS# @ 200 * 2DUP ERASE
  S" .          " WAV SWAP MOVE  10 WAV B + C!   S" ..         " WAV 20 + SWAP MOVE  10 WAV 2B + C!
  S" /notes" STORE
  S" notes" FOUND  10 OVER B + C!  0 OVER 1C + !  CLUSTER SAVE-DIR     \ FOUND left the directory in BUF
  DUP WAV 1A + W!  WAV CHAIN! ;
: LOAD-NOTE ( i -- samples ) \ to WAV; 0 if it is not one of ours
  8 * NOTE-TAB + DUP 4 + @ SWAP @  OVER 400000 > IF 2DROP 0 EXIT THEN
  WAV READS
  WAV 14 + @ 10001 =  WAV 18 + @ 3E80 = AND  WAV 22 + W@ 10 = AND  IF 2C - 2 / ELSE DROP 0 THEN ;
: WAV-HEAD ( samples -- )
  S" RIFF    WAVEfmt " WAV SWAP MOVE  S" data" WAV 24 + SWAP MOVE
  2* DUP WAV 28 + !  24 + WAV 4 + !  10 WAV 10 + !                        \ sizes
  10001 WAV 14 + !  3E80 WAV 18 + !  7D00 WAV 1C + !  100002 WAV 20 + ! ; \ PCM, mono; 16000 Hz; 16 bits
: FREE-CLUSTERS ( -- n ) 0 LIMIT @ 2 - FOR R@ 1+ LINK 0= IF 1+ THEN NEXT ;
: ROOM-LEFT ( -- samples ) FREE-CLUSTERS 4 - 0 MAX CLUS# @ 100 * *  16 - 0 MAX ;
: SAVE-NOTE ( i -- ) \ if files have come meanwhile, what still fits
  HAVE @ ROOM-LEFT MIN DUP WAV-HEAD  WAV SWAP 2* 2C + ROT WAY-TO WRITE-FILE ;

\ --- painting: pixels as the phone is held, 1920 x 1080 ---
VARIABLE MID-X   VARIABLE MID-Y   VARIABLE REACH   VARIABLE HALF
: CHORD    ( dx -- ) MID-X @ +  MID-Y @ HALF @ -  1  HALF @ 2* 1+  BOX ;
: DISC     ( x y r -- ) \ from its left and right edge inwards
  REACH ! MID-Y ! MID-X !  0 HALF !  REACH @ 1+ FOR
    BEGIN HALF @ 1+ DUP *  R@ 1- DUP * +  REACH @ DUP * > 0= WHILE 1 HALF +! REPEAT
    R@ 1- CHORD  1 R@ - CHORD NEXT ;

\ --- how loud: peaks of some samples, 80 steps are 1 ---
: PEAK-IN  ( a step n -- c )
  0 SWAP FOR >R  OVER S16@ ABS R> MAX >R  SWAP OVER + SWAP  R> NEXT NIP NIP 7 RSHIFT FF MIN ;
5A CONSTANT #BARS                  \ of a note in the list, 8 pixels each
CREATE BARS-TAB 64 60 * ALLOT      \ the note's cluster, then its bars
VARIABLE B-AT
: CLUSTER-OF ( i -- n ) 8 * NOTE-TAB + @ ;
: BARS-OF  ( i -- a ) \ 40 looks for each bar; from the file only the first time
  DUP 60 * BARS-TAB + DUP B-AT !  @ OVER CLUSTER-OF = IF DROP ELSE
    DUP LOAD-NOTE  SWAP CLUSTER-OF B-AT @ !
    #BARS FOR  DUP R@ 1- * #BARS / 2* WAV 2C + +                           ( samples from )
      OVER #BARS 40 * / 1 MAX 2*  40 PEAK-IN  B-AT @ 3 + R@ + C! NEXT DROP
  THEN B-AT @ 4 + ;
: LOOK-AGAIN ( -- ) FIND-NOTES  NOTES# @ FOR NEWEST R@ 1- + C@ BARS-OF DROP NEXT ;

\ --- what is going on ---
VARIABLE DOING                     \ 0 nothing, 1 recording, 2 playing
VARIABLE FIRST                     \ place in NEWEST of the first note shown
VARIABLE SURE   VARIABLE SURE-AT   \ the note whose DEL was touched, or -1; when
VARIABLE PLAYS   VARIABLE GIVEN   VARIABLE ALL-OF-IT    \ which note; samples given to the speaker
VARIABLE ROOM-NOW                  \ samples that the disk still takes
VARIABLE LIVE#   VARIABLE DRAWN#   CREATE LIVE 2010 ALLOT       \ bars of the recording, 16 ms each
CREATE TOLD 40 ALLOT               \ a message: count and text
: TELL-C   ( c -- ) 20 MAX  TOLD C@ DUP 34 < IF 1+ DUP TOLD C!  TOLD + C! ELSE 2DROP THEN ;
: TELL     ( a u -- ) 0 TOLD C!  FOR COUNT TELL-C NEXT DROP ;
: OVERHEAR ( xt -- f ) \ what a driver prints becomes the message; 0 after an error
  0 TOLD C!  0 A AT  ['] TELL-C TAP !  CATCH 0 TAP !  IF 0 THEN ;

\ --- the screen ---
: INKED    ( color col line -- ) AT ATTR ! ;
: .CLOCK   ( samples -- ) 3E80 / 3C /MOD 0 U.R  3A EMIT  A /MOD 0 U.R 0 U.R ;
: KNOB     ( -- ) \ a red disc: record; all red with a white square: stop
  DOING @ 1 = IF
    FF2020 INK !  150 142 C8 DISC  FFFFFF INK !  108 FA 90 90 BOX
  ELSE
    D0D0D0 INK !  150 142 C8 DISC  0 INK !  150 142 B8 DISC  E01818 INK !  150 142 A6 DISC THEN ;
: DIGIT    ( c col -- ) DOING @ IF F ELSE 8 THEN SWAP D BIG ;
VARIABLE FACE                      \ the second that the large clock shows
: CLOCK!   ( samples -- )
  3E80 / DUP FACE @ = IF DROP EXIT THEN  DUP FACE !
  3C /MOD 30 + 8 DIGIT  3A B DIGIT  A /MOD 30 + E DIGIT  30 + 11 DIGIT ;
VARIABLE ROW   VARIABLE WHO   VARIABLE BARS>   VARIABLE MARK       \ MARK: the bar being heard
: PLAYED?  ( -- f ) WHO @ PLAYS @ =  DOING @ 2 = AND ;
: PLACE    ( n -- ) \ 0 to 5: the one that the next words draw
  DUP 3 * 2 + ROW !  FIRST @ + NEWEST + C@ DUP WHO !  BARS-OF BARS> ! ;
: PLACES   ( -- n ) NOTES# @ FIRST @ - 6 MIN ;
: BAR-     ( bar -- )
  DUP 8 * 3C0 +  ROW @ 1+ 2B *                                             ( bar x y )
  0 INK !  2DUP 28 - 8 51 BOX
  ROT DUP BARS> @ + C@ 2* 5 / 1 MAX 28 MIN  SWAP MARK @ -                  ( x y half place )
  PLAYED? 0= IF DROP 4080C0 ELSE
    DUP 0= IF 2DROP 28 FFFFFF ELSE 0< IF FFA030 ELSE 4080C0 THEN THEN THEN INK !
  SWAP OVER - SWAP 2* 1+ 6 SWAP BOX ;
: NOTE-BARS ( -- ) #BARS FOR R@ 1- BAR- NEXT ;
: NOTE-TEXT ( -- )
  F 1E ROW @ INKED  PLAYED? IF E ATTR ! FE ELSE 10 THEN PUT
  ."  NOTE" WHO @ A /MOD 0 U.R 0 U.R  20 ROW @ 1+ AT WHO @ 8 * NOTE-TAB + 4 + @ 2 / .CLOCK
  WHO @ SURE @ = IF 4F 47 ROW @ INKED ."   SURE?  " 4 ELSE 1F 47 ROW @ INKED ."    DEL   " 1 THEN
  47 ROW @ 1+ INKED 9 FOR DF PUT NEXT ;
: LIST-TEXT ( -- )
  NOTES# @ 0= IF 7 30 A INKED ." no notes yet" EXIT THEN
  PLACES FOR R@ 1- PLACE NOTE-TEXT NEXT
  1F FIRST @ IF 1E 14 AT DUP ATTR ! ."   NEWER  " THEN
  FIRST @ 6 + NOTES# @ < IF 28 14 AT ATTR ! ."   OLDER  " ELSE DROP THEN
  7 34 14 INKED NOTES# @ 0 U.R ."  in all" ;
: ALL-TEXT ( -- )
  PAGE  DOING @ 1 = IF 4F ELSE 70 THEN 0 0 INKED 44 SPACES  2 0 AT
  DOING @ 1 = IF ." RECORDING: the microphone is on" ELSE ." VOICE NOTES" THEN
  1F 44 0 INKED ."    LEAVE    "
  F 7 10 INKED DOING @ 1 = IF ."  tap to stop" ELSE ." tap to record" THEN
  E 1 11 INKED TOLD 1+ TOLD C@ 1A MIN TYPE  1 12 AT TOLD 1B + TOLD C@ 1A - 0 MAX TYPE
  7 1 13 INKED ." a note: " LONGEST .CLOCK ."  at most"  1 14 AT ." the disk: room for " ROOM-NOW @ .CLOCK
  DOING @ 1 = 0= IF LIST-TEXT THEN
  B 1 16 INKED ." The notes are in memory only: A RESTART LOSES THEM. Nothing is sent by itself."
  7 1 17 INKED ." To keep one, with the phone on a computer's USB, type there:"
  F 1 18 INKED ." node tools/get.js "
  NOTES# @ IF NEWEST C@ ELSE 1 THEN WAY-TO TYPE ." =note.wav"  7D0 POS ! ;
: TEXTS    ( -- ) ALL-TEXT TEXT-SHOWN ;
: PICTURES ( -- )
  KNOB  -1 FACE !  0 CLOCK!  DOING @ 1 = 0= IF PLACES FOR R@ 1- PLACE NOTE-BARS NEXT THEN ;
: SHOW     ( -- ) TEXTS ['] PICTURES PAINTED ;
: SHOW-ALL ( -- ) TEXT-WIPES SHOW ;

\ --- recording: the wave runs over the right side again and again, F0 bars ---
: LIVE-BAR ( i -- )
  0 INK !  DUP 8 + F0 MOD 5 * 2D0 + 56 5 331 BOX
  DUP F0 MOD 5 * 2D0 +  SWAP LIVE + C@ 3 * 1 MAX 186 MIN  FF4040 INK !
  1EE OVER - SWAP 2* 1+ 4 SWAP BOX ;
: SWEEP    ( -- )
  HAVE @ CLOCK!  BEGIN DRAWN# @ LIVE# @ < WHILE DRAWN# @ LIVE-BAR 1 DRAWN# +! REPEAT ;
: KEEP-IT  ( a n -- ) \ what VOICE-ON calls
  DROP  FITS @ HAVE @ - 400 MIN DUP 0= IF 2DROP EXIT THEN
  4 FOR OVER 4 R@ - 200 * + 8 40 PEAK-IN  LIVE LIVE# @ + C!  1 LIVE# +! NEXT
  2DUP 2*  HAVE @ 2* WAV 2C + + SWAP CARRY  HAVE +! DROP ;
: LISTENS  ( -- ok? ) MAKE-DIR  0 HAVE ! 0 LIVE# ! 0 DRAWN# !  ['] KEEP-IT VOICE-ON ;
: TRY-IT   ( -- ok? ) ['] LISTENS OVERHEAR ;
: HUSH     ( -- ) DOING @ 2 = IF 0 DOING ! SPEAK-OFF THEN ;
: NEXT-NR  ( -- i ) NOTES# @ IF NEWEST C@ 1+ ELSE 1 THEN ;
: RECORDS  ( -- )
  HUSH  ROOM-LEFT DUP ROOM-NOW !  LONGEST MIN FITS !
  FITS @ 3E80 < IF S" no room: delete a note" TELL SHOW EXIT THEN
  NEXT-NR 63 > IF S" NOTE99 is the last number" TELL SHOW EXIT THEN
  S" one moment" TELL TEXTS
  ['] TRY-IT SAFELY IF 1 DOING ! 0 TOLD C! ELSE TOLD C@ 0= IF S" no microphone" TELL THEN THEN
  SHOW-ALL ;
: KEEPS    ( -- ) \ the microphone goes off first
  VOICE-OFF  0 DOING !  HAVE @ 640 < IF S" too short" TELL 0 HAVE ! EXIT THEN
  NEXT-NR DUP SAVE-NOTE  0 HAVE !  0 SWAP 60 * BARS-TAB + !
  LOOK-AGAIN  0 FIRST !  ROOM-LEFT ROOM-NOW !
  VOICE-GAPS @ IF S" saved, but there are gaps" ELSE S" saved" THEN TELL ;

\ --- playing ---
: MARK-NOW ( -- bar ) GIVEN @ SPEAK-LEFT - 0 MAX  DUP CLOCK!  #BARS * ALL-OF-IT @ / #BARS 1- MIN ;
: ONWARDS  ( -- ) \ the bars between the last place and this one
  MARK @ MARK-NOW DUP MARK !  SWAP OVER SWAP - 1+                          ( new bars )
  PLACES FOR R@ 1- PLACE PLAYED? IF 2DUP FOR DUP R@ 1- - BAR- NEXT DROP THEN NEXT 2DROP ;
: FEED     ( -- )
  BEGIN GIVEN @ ALL-OF-IT @ <  SPEAK-ROOM? AND WHILE
    GIVEN @ 2* WAV 2C + +  ALL-OF-IT @ GIVEN @ - 150 MIN DUP GIVEN +!  SPEAK REPEAT
  GIVEN @ ALL-OF-IT @ =  SPEAK-LEFT 0= AND IF HUSH SHOW ELSE ['] ONWARDS PAINTED THEN ;
: PLAY-IT  ( i -- )
  DUP PLAYS @ = DOING @ 2 = AND IF DROP HUSH SHOW EXIT THEN
  HUSH  0 TOLD C!  DUP PLAYS !  LOAD-NOTE DUP ALL-OF-IT !  0 GIVEN !  0 MARK !
  IF ['] SPEAK-ON OVERHEAR IF 2 DOING ! ELSE TOLD C@ 0= IF S" no sound" TELL THEN THEN
  ELSE S" not 16 kHz, mono, 16 bits" TELL THEN  SHOW ;
: DELETES  ( i -- ) \ the second time
  DUP SURE @ = 0= IF SURE ! TICKS SURE-AT ! TEXTS EXIT THEN
  HUSH  -1 SURE !  0 OVER 60 * BARS-TAB + !  WAY-TO ['] DISCARD SAFELY
  LOOK-AGAIN  FIRST @ NOTES# @ < 0= IF 0 FIRST ! THEN  ROOM-LEFT ROOM-NOW !  S" deleted" TELL SHOW-ALL ;

\ --- fingers ---
: LIST-TOUCHED ( col line -- )
  DUP 14 < IF 2 - 3 /  DUP PLACES < 0= IF 2DROP EXIT THEN
    FIRST @ + NEWEST + C@  SWAP 46 > IF DELETES ELSE -1 SURE ! PLAY-IT THEN EXIT THEN
  16 < 0= IF DROP EXIT THEN
  DUP 1E 27 WITHIN IF DROP FIRST @ 6 - 0 MAX ELSE
    28 31 WITHIN FIRST @ 6 + NOTES# @ < AND IF FIRST @ 6 + ELSE FIRST @ THEN THEN
  DUP FIRST @ = IF DROP ELSE FIRST ! SHOW-ALL THEN ;
: TOUCHED  ( cell -- leave? )
  DUP 0< IF DROP -1 EXIT THEN                           \ no finger: a volume key
  50 U/MOD  DUP 0= IF DROP 43 > EXIT THEN               ( col line )
  OVER 1C < IF NIP 13 < IF -1 SURE !  DOING @ 1 = IF KEEPS SHOW-ALL ELSE RECORDS THEN THEN 0 EXIT THEN
  OVER 1E < OVER 2 < OR DOING @ 1 = OR IF 2DROP ELSE LIST-TOUCHED THEN 0 ;
: STEPS    ( -- )
  DOING @ 1 = IF VOICE-DO  DRAWN# @ LIVE# @ < IF ['] SWEEP PAINTED THEN
    HAVE @ FITS @ < 0= IF KEEPS SHOW-ALL THEN THEN
  DOING @ 2 = IF FEED THEN
  SURE @ 0< 0=  TICKS SURE-AT @ - HZ 4 * U< 0= AND IF -1 SURE ! TEXTS THEN ;
: SESSION  ( -- )
  DECIMAL  0 DOING !  0 HAVE !  0 FIRST !  -1 SURE !  0 TOLD C!  -1 TAP-CELL !
  BARS-TAB 2580 ERASE  LOOK-AGAIN  ROOM-LEFT ROOM-NOW !  SHOW-ALL
  BEGIN STEPS  INKEY DUP BB = IF DROP TAP-CELL @ -1 TAP-CELL ! TOUCHED ELSE 1B = THEN UNTIL ;
: FINISH   ( -- error ) \ each of them whatever the others do, the microphone first
  ['] VOICE-END CATCH  0 DOING !
  HAVE @ 640 < 0= IF 0 TOLD C!  ['] KEEPS CATCH DROP THEN ;
: VOICE-NOTES ( -- )
  0 ECHO !
  ['] SESSION CATCH  ['] FINISH SAFELY
  0 TAP !  TEXT-WIPES  7 ATTR !  OVER 0= IF PAGE THEN
  IF CR ." THE MICROPHONE MAY STILL BE ON. Turn the phone off: hold the power key." CR THEN  THROW ;
NATIVE-OFF
VOICE-NOTES
