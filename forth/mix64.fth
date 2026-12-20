\ mix64.fth: mixes sounds for sound64.fth. Load it after that.
\   SFX-ON ( -- ok? )                 22050 Hz, mono; SFX-OFF ends it
\   a u volume channel SFX            signed bytes at 11025 Hz; volume 0 to 100; channel 0 to 7
\   MORE-SOUND                        call it often, once a picture: keeps AHEAD pieces queued
HEX
\ MIX ( buffer frames voice -- ) adds a voice to 16-bit samples, as on the PC but mono. Its cells:
\ 0 position, 4 fraction, 8 step, C step fraction, 10 end, 14 loop length or 0, 18 and 1C volumes,
\ which are added. Samples are signed bytes. What is too loud is cut off, not wrapped around.
\ ldr w1,[x23],#4; ldr w2,[x23],#4; add x2,x20,x2; add x3,x20,x22; ldp w4,w5,[x3];
\ ldp w6,w7,[x3,#8]; ldp w8,w9,[x3,#16]; ldp w10,w11,[x3,#24]; add w10,w10,w11; cbz w1,9f
\ 1: cmp w4,w8; b.lo 2f; cbz w9,9f; sub w4,w4,w9; b 1b
\ 2: ldrsb w12,[x20,w4,uxtw]; ldrsh w13,[x2]; madd w12,w12,w10,w13
\ sxth w13,w12; cmp w13,w12; b.eq 3f; asr w12,w12,#31; eor w12,w12,#7fff
\ 3: strh w12,[x2],#2; adds w5,w5,w7; adc w4,w4,w6; subs w1,w1,#1; b.ne 1b
\ 9: stp w4,w5,[x3]; ldr w22,[x23],#4
CODE MIX
  B84046E1 B84046E2 8B020282 8B160283 29401464 29411C66 29422468 29432C6A 0B0B014A 34000261
  6B08009F 54000083 34000209 4B090084 17FFFFFC
  38E44A8C 79C0004D 1B0A358C 13003D8D 6B0C01BF 54000060 131F7D8C 5200398C
  7800244C 2B0700A5 1A060084 71000421 54FFFDE1 29001464 B84046F6 ;

100 BUFFER SFX-VOICES              \ 8 of 20 bytes
400 BUFFER SFX-PIECE
200 CONSTANT SFX-FRAMES            \ 23 ms
VARIABLE AHEAD  3 AHEAD !          \ fewer: sounds start sooner, but a slow picture makes a gap
: SFX-VOICE ( channel -- voice ) 7 AND 5 LSHIFT SFX-VOICES + ;
: SFX-VOLUME ( volume channel -- ) SFX-VOICE 18 + ! ;
: SFX-STOP  ( channel -- ) SFX-VOICE 20 ERASE ;
: SFX-BUSY? ( channel -- f ) SFX-VOICE DUP @ SWAP 10 + @ U< ;
: SFX       ( a u volume channel -- )
  SFX-VOICE >R  R@ 18 + !  OVER + R@ 10 + !  R@ !
  0 R@ 4 + !  0 R@ 8 + !  80000000 R@ C + !  0 R@ 14 + !  0 R> 1C + ! ;
: SFX-ON    ( -- ok? )
  SFX-VOICES 100 ERASE  SOUND-ON IF 5622 1 PCM-ON ELSE 0 THEN ;
: SFX-OFF   ( -- ) SOUND-OFF ;
: MORE-SOUND ( -- )
  PCM-LIVE @ 0= IF EXIT THEN
  BEGIN PCM-LEFT AHEAD @ < WHILE
    SFX-PIECE 400 ERASE  8 FOR SFX-PIECE SFX-FRAMES R@ 1- SFX-VOICE MIX NEXT
    SFX-PIECE 400 PCM
  REPEAT ;
