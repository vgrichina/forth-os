\ net.fth: the internet, small: ARP, DHCP, ping, UDP, names, one TCP connection as a client.
\ Needs wpa.fth (BE@ BYTES>) and a driver with DATA[ T, T,, T,S MAC, ]DATA TX-AT OUR-MAC
\ ON-PACKET WLAN-DO: wlan.fth. An address is one number: C0A80001 is 192.168.0.1.
HEX

VARIABLE OUR-IP   VARIABLE GATEWAY   VARIABLE NETMASK   VARIABLE NAME-SERVER
: BE2@     ( a -- n ) COUNT 8 LSHIFT SWAP C@ OR ;
: BE2!     ( n a -- ) 2DUP 1+ C! SWAP 8 RSHIFT SWAP C! ;
: T4,      ( n -- ) DUP 10 RSHIFT T,, T,, ;
: SOON?    ( xt ms -- f ) \ does xt ( -- f ) say yes in that time?
  FOR WLAN-DO DUP EXECUTE IF R> 2DROP -1 EXIT THEN 1 MS NEXT DROP 0 ;

\ --- ARP: who has that address ---
CREATE NEIGHBORS 80 ALLOT   VARIABLE NEIGHBOR#    \ 8 times: address, MAC address
NEIGHBORS 80 BLANK
: NEIGHBOR ( ip -- entry | 0 )
  NEIGHBORS 8 FOR 2DUP @ = IF NIP R> DROP EXIT THEN 10 + NEXT 2DROP 0 ;
: MEET     ( ip mac -- )
  OVER NEIGHBOR ?DUP 0= IF NEIGHBOR# @ 7 AND 10 * NEIGHBORS + 1 NEIGHBOR# +! THEN
  ROT OVER ! 4 + 6 BYTES> ;
CREATE EVERYONE -1 , -1 ,
: ARP      ( to kind ip -- ) \ kind: 1 asks, 2 answers
  >R >R DUP 806 DATA[ 1 T,, 800 T,, 604 T,, R> T,, OUR-MAC MAC, OUR-IP @ T4, MAC, R> T4, ]DATA ;
: ARP-IN   ( a n -- )
  1C < IF DROP EXIT THEN  DUP 18 + BE@ OUR-IP @ = 0= OUR-IP @ 0= OR IF DROP EXIT THEN
  DUP E + BE@ OVER 8 + MEET
  DUP 6 + BE2@ 1 = IF DUP 8 + SWAP 2 SWAP E + BE@ ARP ELSE DROP THEN ;
: NEXT-HOP ( ip -- ip ) DUP OUR-IP @ XOR NETMASK @ AND IF DROP GATEWAY @ THEN ;
VARIABLE SOUGHT   : MET? ( -- f ) SOUGHT @ NEIGHBOR ;
: ETHER-OF ( ip -- mac ) \ asks five times; everyone's, if nobody has it
  DUP -1 = IF DROP EVERYONE EXIT THEN
  NEXT-HOP SOUGHT !
  5 FOR MET? ?DUP IF 4 + R> DROP EXIT THEN
    EVERYONE 1 SOUGHT @ ARP  ['] MET? C8 SOON? DROP NEXT EVERYONE ;

\ --- IP ---
VARIABLE IP-AT   VARIABLE IP-ID                   \ the one we write
: SUM+     ( sum a n -- sum )
  BEGIN DUP 1 > WHILE >R DUP BE2@ ROT + SWAP 2 + R> 2 - REPEAT
  IF C@ 8 LSHIFT + ELSE DROP THEN ;
: FOLDED     ( sum -- n ) 2 FOR DUP 10 RSHIFT SWAP FFFF AND + NEXT FFFF XOR ;
: IP[      ( ip protocol -- )
  OVER ETHER-OF 800 DATA[ TX-AT @ IP-AT !  4500 T,, 0 T,, IP-ID @ T,, 1 IP-ID +!
  4000 T,, 40 T, T, 0 T,, OUR-IP @ T4, T4, ;
: IP#      ( -- n ) TX-AT @ IP-AT @ - ;
: ]IP      ( -- )
  IP# IP-AT @ 2 + BE2!  0 IP-AT @ 14 SUM+ FOLDED IP-AT @ A + BE2! ]DATA ;
: SUM!     ( offset -- ) \ where the sum of UDP or TCP goes: over both addresses too
  >R IP-AT @ 9 + C@ IP# + 14 -  IP-AT @ C + IP# C - SUM+ FOLDED  IP-AT @ 14 + R> + BE2! ;
VARIABLE FROM-IP                                  \ who sent the one at hand

\ --- ping ---
VARIABLE PONG   VARIABLE PING#
: ICMP[    ( ip type -- ) SWAP 1 IP[ 8 LSHIFT T,, 0 T,, ;
: ]ICMP    ( -- ) 0 IP-AT @ 14 + IP# 14 - SUM+ FOLDED IP-AT @ 16 + BE2! ]IP ;
: ICMP-IN  ( a n -- )
  DUP 8 < IF 2DROP EXIT THEN  OVER C@
  DUP 0= IF DROP DROP 6 + BE2@ PONG ! EXIT THEN
  8 = OVER 5C1 < AND FROM-IP @ NEXT-HOP NEIGHBOR AND
  IF FROM-IP @ 0 ICMP[ 4 - SWAP 4 + SWAP T,S ]ICMP ELSE 2DROP THEN ;
: PONG?    ( -- f ) PONG @ PING# @ = ;
: PING     ( ip -- ms | -1 )
  1 PING# +! -1 PONG !  DUP ETHER-OF DROP  8 ICMP[ F0 T,, PING# @ T,, 38 FOR R@ T, NEXT ]ICMP
  TICKS ['] PONG? 7D0 SOON? IF TICKS SWAP - HZ 3E8 / / ELSE DROP -1 THEN ;

\ --- UDP: one port of ours, one answer at a time ---
VARIABLE UDP-PORT   CREATE UDP-IN-BUF 600 ALLOT   VARIABLE UDP#
: UDP?     ( -- n ) UDP# @ ;
: UDP-IN   ( a n -- )
  DUP 8 < IF 2DROP EXIT THEN  OVER 2 + BE2@ UDP-PORT @ = UDP# @ 0= AND 0= IF 2DROP EXIT THEN
  8 - 600 MIN DUP UDP# ! SWAP 8 + SWAP UDP-IN-BUF SWAP BYTES> ;
: UDP[     ( ip port -- ) 0 UDP# ! SWAP 11 IP[ UDP-PORT @ T,, T,, 0 T4, ;
: ]UDP     ( -- ) IP# 14 - IP-AT @ 18 + BE2! 6 SUM! ]IP ;

\ --- DHCP: an address for us ---
VARIABLE DHCP-ID   VARIABLE OFFERED   VARIABLE DHCP-SERVER
: DHCP[    ( kind -- )
  44 UDP-PORT !  -1 43 UDP[ 1010600 T4, DHCP-ID @ T4, 5 FOR 0 T4, NEXT
  OUR-MAC MAC, CA FOR 0 T, NEXT 63825363 T4,  3501 T,, T,  3703 T,, 103 T,, 6 T, ;
: ]DHCP    ( -- ) FF T, 20 FOR 0 T, NEXT ]UDP ;
: OPTION   ( number -- a | 0 ) \ first its length
  UDP-IN-BUF F0 + BEGIN DUP UDP-IN-BUF UDP# @ + 2 - U< WHILE
    2DUP C@ = IF NIP 1+ EXIT THEN
    DUP C@ FF = IF 2DROP 0 EXIT THEN  DUP C@ IF 1+ COUNT + ELSE 1+ THEN REPEAT 2DROP 0 ;
VARIABLE DHCP-KIND
: DHCP?    ( -- f ) \ the answer we wait for?
  UDP# @ DUP IF F0 > UDP-IN-BUF 4 + BE@ DHCP-ID @ = AND 35 OPTION DUP IF 1+ C@ DHCP-KIND @ = THEN AND
    DUP 0= IF 0 UDP# ! THEN THEN ;
: OPTION@  ( number -- ip ) OPTION DUP IF 1+ BE@ THEN ;
: DHCP     ( -- ok? )
  0 OUR-IP ! 0 NETMASK !  TICKS OUR-MAC 2 + @ XOR DHCP-ID !
  10 FOR 2 DHCP-KIND !  1 DHCP[ ]DHCP ['] DHCP? 1F4 SOON? IF
    UDP-IN-BUF 10 + BE@ OFFERED !  36 OPTION@ DHCP-SERVER !
    5 DHCP-KIND !  3 DHCP[ 3204 T,, OFFERED @ T4, 3604 T,, DHCP-SERVER @ T4, ]DHCP
    ['] DHCP? 7D0 SOON? IF
      1 OPTION@ NETMASK !  3 OPTION@ GATEWAY !  6 OPTION@ NAME-SERVER !  OFFERED @ OUR-IP !
      R> DROP -1 EXIT THEN THEN NEXT 0 ;

\ --- names ---
VARIABLE NAME-AT                                    \ where the length of the part goes
: LABEL[   ( -- ) TX-AT @ NAME-AT ! 0 T, ;
: ]LABEL   ( -- ) TX-AT @ NAME-AT @ - 1- NAME-AT @ C! ;
: LABELS,  ( a n -- ) \ each part of the name after its length
  LABEL[ FOR COUNT DUP 2E = IF DROP ]LABEL LABEL[ ELSE T, THEN NEXT DROP ]LABEL 0 T, ;
: PAST-NAME ( a -- a ) BEGIN COUNT DUP C0 < WHILE DUP 0= IF DROP EXIT THEN + REPEAT DROP 1+ ;
: ANSWER-IP ( -- ip | 0 )
  UDP-IN-BUF C + PAST-NAME 4 +  UDP-IN-BUF 6 + BE2@ FOR
    DUP UDP-IN-BUF UDP# @ + U< 0= IF R> 2DROP 0 EXIT THEN
    PAST-NAME DUP BE2@ 1 = IF A + BE@ R> DROP EXIT THEN  8 + DUP BE2@ + 2 + NEXT DROP 0 ;
: RESOLVE   ( name n -- ip | 0 )
  3 FOR C000 TICKS FFF AND + UDP-PORT !
    NAME-SERVER @ 35 UDP[ 1 T,, 100 T,, 1 T,, 0 T,, 0 T4, 2DUP LABELS, 1 T,, 1 T,, ]UDP
    ['] UDP? 7D0 SOON? IF 2DROP R> DROP ANSWER-IP EXIT THEN NEXT 2DROP 0 ;

\ --- TCP: one connection that we open. We send a piece and wait until it has arrived ---
VARIABLE TCP-STATE                                \ 0 closed, 1 asked, 2 open, 3 they are done
VARIABLE TCP-IP   VARIABLE TCP-PORT   VARIABLE TCP-OURS
VARIABLE TCP-SEQ   VARIABLE TCP-SEEN              \ number of our next byte; they have all before
VARIABLE TCP-ACK   VARIABLE ACK-DUE               \ number of their next one
4000 CONSTANT TCP-ROOM   CREATE TCP-BUF TCP-ROOM ALLOT   VARIABLE TCP#
: TCP[     ( flags -- )
  TCP-IP @ 6 IP[ TCP-OURS @ T,, TCP-PORT @ T,, TCP-SEQ @ T4, TCP-ACK @ T4,
  5000 + T,, TCP-ROOM TCP# @ - T,, 0 T4, 0 ACK-DUE ! ;
: ]TCP     ( -- ) 10 SUM! ]IP ;
VARIABLE SEG   VARIABLE SEG#
: TCP-FLAGS ( -- n ) SEG @ D + C@ ;
: TCP-DATA ( a n -- ) \ in order only; the rest they send again
  SEG @ 4 + BE@ TCP-ACK @ = 0= IF 2DROP TCP-FLAGS 3 AND SEG# @ 14 > OR IF -1 ACK-DUE ! THEN EXIT THEN
  DUP IF -1 ACK-DUE ! THEN
  DUP TCP-ROOM TCP# @ - > IF 2DROP EXIT THEN
  >R TCP-BUF TCP# @ + R@ BYTES>  R@ TCP# +!  R> TCP-ACK +!
  TCP-FLAGS 1 AND IF 1 TCP-ACK +! -1 ACK-DUE ! 3 TCP-STATE ! THEN ;
: TCP-IN   ( a n -- )
  DUP 14 < IF 2DROP EXIT THEN  2DUP SEG# ! SEG !
  OVER BE2@ TCP-PORT @ = FROM-IP @ TCP-IP @ = AND SEG @ 2 + BE2@ TCP-OURS @ = AND TCP-STATE @ AND
  0= IF 2DROP EXIT THEN
  2DUP DUP 6 + FROM-IP @ DUP FFFF AND SWAP 10 RSHIFT + + OUR-IP @ DUP FFFF AND SWAP 10 RSHIFT + + ROT ROT SUM+ FOLDED
  IF 2DROP EXIT THEN                              \ damaged
  TCP-FLAGS 4 AND IF 2DROP 0 TCP-STATE ! EXIT THEN
  TCP-FLAGS 10 AND IF SEG @ 8 + BE@ TCP-SEEN ! THEN
  TCP-STATE @ 1 = IF 2DROP TCP-FLAGS 12 AND 12 = TCP-SEEN @ TCP-SEQ @ 1+ = AND
    IF SEG @ 4 + BE@ 1+ TCP-ACK ! 1 TCP-SEQ +! 2 TCP-STATE ! -1 ACK-DUE ! THEN EXIT THEN
  OVER C + C@ 4 RSHIFT 4 *  2DUP < IF DROP 2DROP EXIT THEN  DUP >R - SWAP R> + SWAP TCP-DATA ;
: TCP-DO   ( -- ) WLAN-DO ACK-DUE @ TCP-STATE @ AND IF 10 TCP[ ]TCP THEN ;
: ARRIVED? ( -- f ) TCP-DO TCP-SEEN @ TCP-SEQ @ = TCP-STATE @ 0= OR ;
: OPENED?  ( -- f ) TCP-STATE @ 1 = 0= ;
: TCP-OPEN ( ip port -- ok? )
  TCP-PORT ! TCP-IP !  TICKS 7 * TCP-SEQ !  0 TCP-ACK ! 0 TCP# !  C000 TICKS 3FFF AND + TCP-OURS !
  1 TCP-STATE !
  4 FOR 1002 TCP[ 20405B4 T4, ]TCP ['] OPENED? 3E8 SOON? IF R> DROP TCP-DO TCP-STATE @ 2 = EXIT THEN
  NEXT 0 TCP-STATE ! 0 ;
: PIECE-OUT ( a n flags -- ok? ) \ until they say they have it
  6 FOR
    DUP TCP[ >R 2DUP T,S ]TCP R>
    OVER OVER 1 AND + TCP-SEQ +!  ['] ARRIVED? 1F4 SOON?
    IF R> 2DROP 2DROP TCP-STATE @ 0= 0= EXIT THEN
    OVER OVER 1 AND + NEGATE TCP-SEQ +!
  NEXT DROP 2DROP 0 TCP-STATE ! 0 ;
: TCP-SEND ( a n -- ok? )
  BEGIN DUP WHILE 2DUP 500 MIN DUP >R 18 PIECE-OUT 0= IF R> DROP 2DROP 0 EXIT THEN
    R@ - SWAP R> + SWAP REPEAT 2DROP -1 ;
: GOT?     ( -- f ) TCP-DO TCP# @ TCP-STATE @ 2 = 0= OR ;
: TCP-READ ( a max -- n ) \ 0: no more comes
  ['] GOT? 2710 SOON? DROP  TCP# @ MIN >R  TCP-BUF SWAP R@ BYTES>
  TCP-BUF R@ + TCP-BUF TCP# @ R@ - DUP TCP# ! BYTES>  R> ;
: TCP-CLOSE ( -- ) TCP-STATE @ IF 0 0 11 PIECE-OUT DROP 0 TCP-STATE ! THEN ;

\ --- all that comes in ---
: IP-IN    ( a n -- )
  DUP 14 < IF 2DROP EXIT THEN  OVER 2 + BE2@ 2DUP < IF 2DROP DROP EXIT THEN NIP   ( a length )
  OVER 10 + BE@ DUP OUR-IP @ = SWAP -1 = OR OUR-IP @ 0= OR
  0= IF 2DROP EXIT THEN
  OVER 6 + BE2@ 3FFF AND IF 2DROP EXIT THEN
  OVER C + BE@ FROM-IP !
  OVER 9 + C@ >R  OVER C@ F AND 4 *  2DUP < IF R> 2DROP 2DROP EXIT THEN
  DUP >R - SWAP R> + SWAP  R>
  DUP 1 = IF DROP ICMP-IN EXIT THEN  DUP 6 = IF DROP TCP-IN EXIT THEN
  11 = IF UDP-IN ELSE 2DROP THEN ;
: NET-IN   ( a n type -- ) DUP 800 = IF DROP IP-IN EXIT THEN 806 = IF ARP-IN ELSE 2DROP THEN ;

: .IP      ( ip -- ) BASE @ >R DECIMAL 4 FOR DUP R@ 1- 3 LSHIFT RSHIFT FF AND 0 U.R R@ 1 > IF 2E EMIT THEN NEXT DROP R> BASE ! ;
CREATE WEB-BUF 400 ALLOT
VARIABLE WEB#
: WEB,     ( c -- ) WEB# @ 3FF AND WEB-BUF + C! 1 WEB# +! ;
: WEB+     ( a n -- ) \ | is the end of a line
  FOR COUNT DUP 7C = IF DROP D WEB, A THEN WEB, NEXT DROP ;
: WEB      ( name n -- ) \ shows http://name/
  0 WEB# ! S" GET / HTTP/1.0" WEB+ S" |Host: " WEB+ 2DUP WEB+ S" ||" WEB+
  RESOLVE ?DUP 0= IF ." no such name" CR EXIT THEN
  50 TCP-OPEN 0= IF ." no answer" CR EXIT THEN
  WEB-BUF WEB# @ TCP-SEND DROP
  BEGIN WEB-BUF 400 TCP-READ DUP WHILE WEB-BUF SWAP TYPE REPEAT DROP TCP-CLOSE ;
: NET-ON   ( -- ok? ) ['] NET-IN ON-PACKET ! DHCP ;

\ --- all of it: WIFI asks which network and its password, on the phone's own keyboard ---
CREATE PASSWORD 40 ALLOT
VARIABLE UP?
: WIFI-UP  ( -- ok? ) \ the chip, with the firmware of the phone's Android
  UP? @ IF WELL? IF WLAN-LEAVE -1 EXIT THEN THEN  0 JOINING !
  ANDROID-PARTS 0= IF 0 EXIT THEN  RPM-ON 0= IF 0 EXIT THEN
  WIFI-BOOT IF WLAN-ON ELSE 0 THEN  DUP UP? ! ;
: ONLINE?  ( -- f ) \ if we had an address: still there? If not, joins again with the same key
  OUR-IP @ 0= IF 0 EXIT THEN
  JOINING @ IF WELL? IF GATEWAY @ PING 0< 0= IF -1 EXIT THEN THEN THEN
  WIFI-UP 0= IF 0 EXIT THEN  2 FOR WLAN-AGAIN 0= IF R> DROP NET-ON EXIT THEN NEXT 0 ;
: ASK      ( a max -- n ) \ typed, but neither shown nor sent over USB
  OVER + OVER >R BEGIN KEY DUP D = OVER A = OR 0= WHILE               ( a end c )
    DUP 8 = OVER 7F = OR IF DROP OVER R@ SWAP U< IF SWAP 1- SWAP 8 EMIT SPACE 8 EMIT THEN
    ELSE >R 2DUP U< R@ 20 7F WITHIN AND IF OVER R@ SWAP C! SWAP 1+ SWAP 2A EMIT THEN R> DROP THEN
  REPEAT 2DROP R> - ;
: .WHY     ( step -- )
  DUP 3 = OVER 4 = OR IF ." it does not answer; try nearer to it" ELSE DUP 6 = IF ." perhaps a wrong password" ELSE
  DUP 9 = IF ." not WPA2 with a password" ELSE ." failed" THEN THEN THEN ."  (step " . ." )" CR ;
: TWICE    ( n net -- why ) \ with PASSWORD; a message can get lost
  2 FOR 2DUP PASSWORD ROT ROT WLAN-JOIN DUP 0= R@ 1 = OR IF R> DROP NIP NIP EXIT THEN DROP NEXT ;
: JOIN     ( i -- ok? )
  ECHO @ >R  0 ECHO !  NET DUP 34 + @ 2 AND IF ." Password: " PASSWORD 40 ASK CR ELSE 0 THEN
  SWAP TWICE  PASSWORD 40 BLANK  R> ECHO !
  DUP IF .WHY 0 EXIT THEN DROP
  NET-ON DUP IF ." joined. A ping to the gateway takes " GATEWAY @ PING . ." ms" CR THEN ;
: CHOSEN   ( -- i | -1 ) \ -1 unless it is the number of one that we heard
  PASSWORD 4 ACCEPT CR  DUP 0= IF 1- EXIT THEN
  PASSWORD SWAP UNUMBER 0= IF DROP -1 EXIT THEN
  DUP #NETS U< IF DUP NET 3C + @ IF EXIT THEN THEN DROP -1 ;
: WIFI     ( -- )
  HEX WIFI-UP 0= IF ." no Wi-Fi" CR EXIT THEN  WIFI-SCAN . ." networks" CR .NETS
  ." Which? Only Enter: none. " CHOSEN DUP 0< IF DROP ." none" CR ELSE STRONGEST JOIN DROP THEN ;
