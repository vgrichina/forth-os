\ sound.fth: AC97 PCM output (polled DMA, 48 kHz 16-bit stereo), PC speaker.
\   SOUND-INIT ( -- f )   find the card; false = speaker only
\   SLOT ( -- a )         fill this buffer, then  frames SUBMIT
\   QUEUED ( -- n )       buffers not yet played; keep it above 0
\   440 200 BEEP          PC speaker: hz ms
\ QEMU has a card if started with -device AC97. Needs write.fth for P!
HEX
VARIABLE SDEV  VARIABLE NAM  VARIABLE NABM   \ PCI device, port bases; NABM 0 = no card
VARIABLE QHEAD  VARIABLE RUNNING
2400000 CONSTANT BDL                \ 32 descriptors: address, samples; behind Doom's WAD
2410000 CONSTANT PCM                \ their buffers, 4000 bytes each

: PCI@    ( dev reg -- n ) SWAP B LSHIFT + 80000000 OR CF8 P! CFC P@ ;
: AC97?   ( -- f )
  -1 SDEV ! 20 FOR R@ 1- 0 PCI@ 24158086 = IF R@ 1- SDEV ! THEN NEXT
  SDEV @ 0< 0= ;
: PCM-STOP \ also drops what is queued
  NABM @ ?DUP IF 0 OVER 1B + PC!  2 SWAP 1B + PC!  1 MS THEN
  0 QHEAD ! 0 RUNNING ! ;
: SOUND-INIT ( -- f )
  0 NABM !  RAM-KB @ 9C00 < IF 0 ELSE AC97? THEN 0= IF PCM-STOP 0 EXIT THEN
  SDEV @ 4 PCI@ FFFF AND 5 OR CFC P!          \ I/O and bus mastering on
  SDEV @ 10 PCI@ FFFC AND NAM !  SDEV @ 14 PCI@ FFFC AND NABM !
  2 NABM @ 2C + P! 14 MS                      \ leave cold reset
  0 NAM @ PW!  0 NAM @ 2 + PW!  808 NAM @ 18 + PW!   \ volumes
  PCM-STOP -1 ;
: PLAYED  ( -- i ) NABM @ ?DUP IF 14 + PC@ 1F AND ELSE 0 THEN ;  \ current buffer
: QUEUED  ( -- n ) RUNNING @ IF QHEAD @ 1- PLAYED - 1F AND ELSE QHEAD @ THEN ;
: SLOT    ( -- a ) QHEAD @ E LSHIFT PCM + ;
: SUBMIT  ( frames -- )
  NABM @ 0= IF DROP EXIT THEN
  2* QHEAD @ 8 * BDL + SWAP OVER 4 + !  SLOT 200000 + SWAP !
  RUNNING @ QHEAD @ 3 = OR IF QHEAD @ ELSE -1 THEN
  QHEAD @ 1+ 1F AND QHEAD !
  DUP 0< IF DROP EXIT THEN                    \ queue four before starting
  RUNNING @ IF NABM @ 15 + PC! ELSE
    BDL 200000 + NABM @ 10 + P!  NABM @ 15 + PC!
    1 NABM @ 1B + PC!  -1 RUNNING !
  THEN ;

: SPK     ( divisor -- ) \ PC speaker at 1193182/divisor Hz, 0 = off
  ?DUP IF B6 43 PC! DUP 42 PC! 8 RSHIFT 42 PC!  61 PC@ 3 OR 61 PC!
  ELSE 61 PC@ FC AND 61 PC! THEN ;
: BEEP    ( hz ms -- ) SWAP 1234DE SWAP / SPK
  ['] MS CATCH 0 SPK THROW ;

\ --- fast memory words ---
\ pop eax; push ecx edi; lea edi,[edi+eax]; mov ecx,ebx; xor eax,eax; rep stosd
CODE ZERO  58 51 57 8D3C07 89D9 31C0 F3AB 5F 59 5B ;      \ ( a cells -- )
\ the same with esi for rep movsb
CODE BMOVE 58 5A 51 56 57 8D3417 8D3C07 89D9 F3A4 5F 5E 59 5B ;  \ ( from to u -- )

\ MIX ( buffer frames voice -- ) adds one voice to a buffer. Its cells:
\ 0 position, 4 fraction, 8 step, C step fraction, 10 end, 14 loop length
\ or 0, 18 left and 1C right volume. Samples are signed bytes.
CODE MIX
  5A 58 51 56 55 01FB 8D2C07 89D1 8B33
  3B7310 720B 8B4314 85C0 7429 29C6 EBF0
  0FBE0437 89C2 0FAF4318 0FAF531C 66014500 66015502 83C504
  8B430C 014304 137308 49 75CB
  8933 5D 5E 59 5B ;
DECIMAL

