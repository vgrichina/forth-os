\ sdcard.fth: persistent read-only Android /sdcard/forth-os/ storage for Forth OS.
\ Uses Android 8.1 hardware FDE unlock (forth/fde.fth) + ext4 reader (forth/files.fth).
\ Strictly read-only on flash from Forth OS; write files from Android via tools/sdpush.js (adb push).
\
\   INCLUDE /sdcard.fth
\   SD-UNLOCK                                   unlock (auto default_password if un-PIN'd, else FDE-PROMPT)
\   SD-PIN                                      open local masked touchscreen PIN prompt directly
\   SD-LS  |  SD-ALL                            list /sdcard/forth-os/
\   S" hello.fth" SD-INCLUDE                    load & evaluate a Forth script from /sdcard/forth-os/
\   S" disk/doom1.wad" S" /doom/doom1.wad" SD-CP  copy a file into RAM disk C:\
\   SD-SYNC                                     copy all /sdcard/forth-os/disk/* into RAM disk C:\
\   S" models/m.bin" S" my-model" SD-MODEL      load a model into HALL store (forth/store.fth)
\   SD-WEB-ON  |  SD-WEB-OFF  |  SD-STATS       serve cached web apps from /sdcard/forth-os/web/
\   S" hello.txt" SD-BENCH                      measure eMMC + AES-CE read throughput
BASE @  HEX

VARIABLE 'SD-SHA256   0 'SD-SHA256 !
: SD-BIND-SHA ( -- ) S" SHA256" FIND ?DUP IF 4 + @ 'SD-SHA256 ! THEN ;
SD-BIND-SHA

: SD-LOAD-DEPS ( -- )
  S" FDE-UNLOCK" FIND 0= IF
    LATEST @ >R
    S" /sys/crypto.fth" INCLUDED
    S" /sys/crypto64.fth" INCLUDED
    S" /sys/fdecryp.fth" INCLUDED
    S" SHA256" FIND ?DUP IF 4 + @ 'SD-SHA256 ! THEN
    S" /sys/qsee.fth" INCLUDED
    S" /sys/rpmbro.fth" INCLUDED
    S" /sys/armseal.fth" INCLUDED
    S" /sys/fde.fth" INCLUDED
    S" /sys/fdepin.fth" INCLUDED
    S" /sys/hwrng.fth" INCLUDED
    \ Hide ~330 internal crypto/TLS/scrypt helper names so root LATEST stays compact
    R> S" QSEE-SMC" FIND ?DUP IF !  S" SEEN" FIND ?DUP IF 4 + @ EXECUTE -1 SWAP ! THEN ELSE DROP THEN
  THEN
  'SD-SHA256 @ 0= IF S" SHA256" FIND ?DUP IF 4 + @ 'SD-SHA256 ! THEN THEN
  S" WRITE-FILE" FIND 0= IF
    S" /sys/write.fth" ['] INCLUDED CATCH IF 2DROP THEN
  THEN ;

\ --- Unlock Android userdata (/sdcard -> userdata/media/0) read-only ---
: SD-PIN ( -- ok? )
  SD-LOAD-DEPS
  S" FDE-OPEN" FIND ?DUP IF 4 + @ EXECUTE @ IF -1 EXIT THEN THEN
  S" FDE-PROMPT" FIND 4 + @ EXECUTE ;

: SD-UNLOCK ( -- ok? )
  SD-LOAD-DEPS
  S" FDE-OPEN" FIND ?DUP IF 4 + @ EXECUTE @ IF -1 EXIT THEN THEN
  S" FDE-READ-FTR" FIND 4 + @ EXECUTE IF
    S" FDE-FTR" FIND 4 + @ EXECUTE 14 + @ 1 = IF
      S" default_password" S" FDE-UNLOCK" FIND 4 + @ EXECUTE IF
        ." /sdcard unlocked (read-only, default password)." CR -1 EXIT
      THEN
    THEN
  THEN
  ." /sdcard requires PIN/password; enter on phone screen..." CR
  SD-PIN ;

: SD-OPEN? ( -- f )
  S" FDE-OPEN" FIND ?DUP IF 4 + @ EXECUTE @ 0= 0= ELSE 0 THEN ;

\ --- Paths under userdata/media/0/forth-os ---
200 BUFFER SD-PBUF
VARIABLE SD-P#
: SD-P+ ( a u -- )
  DUP SD-P# @ + 1FE SWAP U< IF 2DROP EXIT THEN
  SD-PBUF SD-P# @ + SWAP DUP SD-P# +! MOVE ;
: SD-PATH ( sub u -- full u )
  0 SD-P# !  S" userdata/media/0/forth-os" SD-P+
  BEGIN DUP IF OVER C@ 2F = ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  DUP IF S" /" SD-P+ SD-P+ ELSE 2DROP THEN
  SD-PBUF SD-P# @ ;

\ --- Read-only directory & file access ---
: SD-LS   ( -- ) S" " SD-PATH FILES ;
: SD-ALL  ( -- ) S" " SD-PATH ALL-FILES ;
: SD-DIR  ( sub u -- ) SD-PATH FILES ;
: SD-SIZE ( sub u -- n | -1 ) SD-PATH FILE-SIZE ;
: SD-LOAD ( sub u addr max -- n | -1 )
  >R >R SD-PATH R> R> LOAD-FILE ;

\ Staging buffer for large copies/models: reuse 32 MiB FDE-WORK (unused after FDE-UNLOCK),
\ falling back to a 64 KiB static buffer when FDE-WORK is unset (e.g. host tests).
10000 BUFFER SD-TMP
: SD-STAGE ( -- addr max )
  S" FDE-WORK" FIND ?DUP IF 4 + @ EXECUTE @ ?DUP IF 2000000 EXIT THEN THEN
  SD-TMP 10000 ;

: SD-TYPE ( sub u -- )
  SD-STAGE 10000 MIN SD-LOAD DUP 0< IF DROP ." not found" CR EXIT THEN
  SD-STAGE DROP SWAP TYPE ;

: SD-INCLUDE ( sub u -- )
  2DUP SD-SIZE DUP 0< IF DROP ." not found: " TYPE CR -1 THROW THEN
  DUP 100000 SWAP U< IF DROP ." too large for SD-INCLUDE: " TYPE CR -1 THROW THEN
  >R  BUF R@ SD-LOAD  DUP R> = 0= IF DROP ." read failed" CR -1 THROW THEN
  BUF SWAP EVAL ;

\ --- Copy /sdcard/forth-os/* into Forth OS 64 MiB RAM disk (C:\) ---
VARIABLE SD-CP-A   VARIABLE SD-CP-U
: SD-CP ( sd-sub u ram-path u -- ok? )
  SD-CP-U ! SD-CP-A !
  SD-STAGE SD-LOAD DUP 0< IF DROP 0 EXIT THEN
  SD-STAGE DROP SWAP SD-CP-A @ SD-CP-U @
  S" WRITE-FILE" FIND ?DUP 0= IF 2DROP 2DROP 0 EXIT THEN
  4 + @ CATCH IF 2DROP 2DROP 0 ELSE -1 THEN ;

\ Capture ALL-FILES output for userdata/media/0/forth-os/disk into SD-CAP, then copy each file
4000 BUFFER SD-CAP   VARIABLE SD-CAP#
: SD-CAP-TAP ( c -- )
  SD-CAP# @ 3FFF U< IF SD-CAP SD-CAP# @ + C! 1 SD-CAP# +! ELSE DROP THEN ;
: SD-LINE-NAME ( a u -- a' u' )
  BEGIN DUP IF OVER C@ 20 = ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  BEGIN DUP IF OVER C@ 30 3A WITHIN ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT
  BEGIN DUP IF OVER C@ 20 = ELSE 0 THEN WHILE 1- SWAP 1+ SWAP REPEAT ;
: SD-LINK? ( a u -- f )
  DUP 4 < IF 2DROP 0 EXIT THEN
  BEGIN DUP 3 > WHILE
    OVER S"  -> " DROP 4 SAME? IF 2DROP -1 EXIT THEN 1- SWAP 1+ SWAP
  REPEAT 2DROP 0 ;
: SD-DIR? ( a u -- f ) DUP IF + 1- C@ 2F = ELSE 2DROP 0 THEN ;
: SD-NONE? ( a u -- f ) 4 = IF S" none" DROP 4 SAME? ELSE DROP 0 THEN ;

200 BUFFER SD-SRC-P   VARIABLE SD-SRC#
200 BUFFER SD-DST-P   VARIABLE SD-DST#
VARIABLE SD-SYNC-OK   VARIABLE SD-SYNC-FAIL
: SD-SYNC-ONE ( rel u -- )
  DUP 0= IF 2DROP EXIT THEN
  2DUP SD-NONE? IF 2DROP EXIT THEN
  2DUP SD-DIR? IF 2DROP EXIT THEN
  2DUP SD-LINK? IF 2DROP EXIT THEN
  DUP 1E0 SWAP U< IF 2DROP EXIT THEN
  S" disk/" SD-SRC-P SWAP MOVE  DUP 5 + SD-SRC# !  2DUP SD-SRC-P 5 + SWAP MOVE
  2F SD-DST-P C!  DUP 1+ SD-DST# !  SD-DST-P 1+ SWAP MOVE
  ." sync " SD-DST-P SD-DST# @ TYPE ."  ... "
  SD-SRC-P SD-SRC# @ SD-DST-P SD-DST# @ SD-CP IF
    1 SD-SYNC-OK +! ." ok" CR
  ELSE
    1 SD-SYNC-FAIL +! ." FAIL" CR
  THEN ;

VARIABLE SD-CUR   VARIABLE SD-END
: SD-SYNC ( -- )
  0 SD-CAP# !  0 SD-SYNC-OK !  0 SD-SYNC-FAIL !
  BASE @ >R  DECIMAL
  S" TALKING" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  S" ECHO" FIND ?DUP IF 4 + @ EXECUTE DUP @ >R 0 SWAP ! ELSE 0 >R THEN
  ['] SD-CAP-TAP TAP !
  S" disk" SD-PATH ['] ALL-FILES CATCH IF 2DROP THEN
  0 TAP !
  R> S" ECHO" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  R> S" TALKING" FIND ?DUP IF 4 + @ EXECUTE ! ELSE DROP THEN
  R> BASE !
  SD-CAP DUP SD-CUR !  SD-CAP# @ + SD-END !
  BEGIN SD-CUR @ SD-END @ U< WHILE
    SD-CUR @ BEGIN DUP SD-END @ U< IF DUP C@ DUP D = SWAP A = OR 0= ELSE 0 THEN WHILE 1+ REPEAT
    DUP SD-CUR @ -  SD-CUR @ SWAP SD-LINE-NAME SD-SYNC-ONE
    BEGIN DUP SD-END @ U< IF DUP C@ DUP D = SWAP A = OR ELSE 0 THEN WHILE 1+ REPEAT
    SD-CUR !
  REPEAT
  BASE @ >R DECIMAL ." SD-SYNC done: " SD-SYNC-OK @ . ." copied, " SD-SYNC-FAIL @ . ." failed." CR R> BASE ! ;

\ --- Load a model blob from /sdcard/forth-os/ into HALL (forth/store.fth) ---
20 BUFFER SD-SHA   40 BUFFER SD-HEX
: SD-HEX-NIB ( n -- c ) F AND DUP A < IF 30 ELSE 57 THEN + ;
: SD-TO-HEX ( bin u dst -- )
  SWAP FOR >R DUP C@ DUP 4 RSHIFT SD-HEX-NIB R@ C!  SD-HEX-NIB R@ 1+ C!  1+ R> 2 + NEXT 2DROP ;
VARIABLE SD-MOD-N   VARIABLE SD-MOD-U   VARIABLE SD-MOD-SZ
: SD-MODEL ( sd-sub u name u -- ok? )
  SD-MOD-U ! SD-MOD-N !
  S" NEW-MODEL" FIND 0=  'SD-SHA256 @ 0= OR IF 2DROP 0 EXIT THEN
  SD-STAGE SD-LOAD DUP 1 < IF DROP 0 EXIT THEN  SD-MOD-SZ !
  SD-STAGE DROP SD-MOD-SZ @ SD-SHA 'SD-SHA256 @ EXECUTE
  SD-SHA 20 SD-HEX SD-TO-HEX
  SD-MOD-N @ SD-MOD-U @  SD-MOD-SZ @  SD-HEX 40
  S" NEW-MODEL" FIND 4 + @ CATCH IF 2DROP 2DROP DROP 0 EXIT THEN
  SD-STAGE DROP SD-MOD-SZ @
  S" NEW-ADD" FIND 4 + @ CATCH IF 2DROP 0 EXIT THEN
  S" NEW-DONE" FIND 4 + @ CATCH 0= ;

\ --- Browser /sdcard/forth-os/web/<sha256-16>.web cache hook ---
VARIABLE SD-WEB-ACTIVE   0 SD-WEB-ACTIVE !
VARIABLE SD-WEB-HITS     0 SD-WEB-HITS !
VARIABLE SD-WEB-MISSES   0 SD-WEB-MISSES !
VARIABLE SD-WEB-BYTES    0 SD-WEB-BYTES !
200 BUFFER SD-WPBUF
20  BUFFER SD-WSHA

: SD-STRIP-HASH ( a u -- a u' )
  0 BEGIN 2DUP > WHILE
    >R OVER R@ + C@ 23 = IF DROP R> EXIT THEN R> 1+
  REPEAT DROP ;

: SD-WEB-PATH ( url u -- path u )
  SD-STRIP-HASH
  SD-WSHA 'SD-SHA256 @ EXECUTE
  S" userdata/media/0/forth-os/web/" DUP >R SD-WPBUF SWAP MOVE
  SD-WSHA 8 SD-WPBUF R@ + SD-TO-HEX
  S" .web" SD-WPBUF R@ 10 + + SWAP MOVE
  SD-WPBUF R> 14 + ;

: SD-WEB-FETCH ( url u dst max -- n | -1 )
  SD-OPEN? 0= 'SD-SHA256 @ 0= OR IF 2DROP 2DROP -1 EXIT THEN
  >R >R SD-WEB-PATH R> R> LOAD-FILE
  DUP 0< IF 1 SD-WEB-MISSES +! ELSE 1 SD-WEB-HITS +! DUP SD-WEB-BYTES +! THEN ;

\ Iterative dictionary lookup (no recursion, no SEEN/NAME-TABLE rebuild) for House 0
VARIABLE SD-FA   VARIABLE SD-FU
: SD-FIND-IN ( a u head -- entry | 0 )
  >R SD-FU ! SD-FA ! R>
  BEGIN DUP WHILE
    DUP 8 + C@ DUP 40 AND 0= SWAP 3F AND SD-FU @ = AND IF
      DUP 9 + SD-FA @ SD-FU @ SAME? IF EXIT THEN
    THEN
    @
  REPEAT ;

: SD-SET-HOOK ( xt -- )
  S" 'GET-CACHE" LATEST @ SD-FIND-IN ?DUP IF 4 + @ EXECUTE OVER SWAP ! THEN
  S" DISK" LATEST @ SD-FIND-IN ?DUP IF
    4 + @ EXECUTE 40 + @ ?DUP IF
      S" 'GET-CACHE" ROT SD-FIND-IN ?DUP IF 4 + @ EXECUTE OVER SWAP ! THEN
    THEN
  THEN DROP ;

: SD-WEB-REBIND ( -- )
  SD-WEB-ACTIVE @ IF ['] SD-WEB-FETCH SD-SET-HOOK THEN ;

: SD-WEB-ON ( -- )
  SD-LOAD-DEPS  -1 SD-WEB-ACTIVE !  SD-WEB-REBIND ;

: SD-WEB-OFF ( -- )
  0 SD-WEB-ACTIVE !  0 SD-SET-HOOK ;

: SD-STATS ( -- )
  BASE @ >R DECIMAL
  ." /sdcard open=" SD-OPEN? . ."  web-cache=" SD-WEB-ACTIVE @ .
  ."  hits=" SD-WEB-HITS @ . ."  misses=" SD-WEB-MISSES @ .
  ."  bytes=" SD-WEB-BYTES @ . CR
  R> BASE ! ;

\ --- Read throughput benchmark ---
: SD-BENCH ( sub u -- )
  TICKS >R  SD-STAGE SD-LOAD  TICKS R> -
  OVER 0< IF 2DROP ." not found or too large" CR EXIT THEN
  HZ 3E8 / / 1 MAX                                 ( bytes ms )
  BASE @ >R DECIMAL
  OVER . ." bytes in " DUP . ." ms ("
  SWAP 3E8 UM* ROT UM/MOD NIP 400 / . ." KB/s)" CR
  R> BASE ! ;

." sdcard.fth ready: SD-UNLOCK SD-PIN SD-LS SD-LOAD SD-INCLUDE SD-CP SD-SYNC SD-MODEL SD-WEB-ON SD-STATS SD-BENCH" CR
BASE !
