\ Shared push-to-talk capture and speech recognition for listen and assist.
NATIVE-ON
INCLUDE /sys/voice.fth
INCLUDE /sys/say.fth
INCLUDE /sys/matmul.fth
INCLUDE /sys/nn.fth
NATIVE-ON
HEX
\ The last 62 MB of the store's place, physical 3C000000 to 3FE00000: it is mapped, and the store fills it from below.
\ The network takes 10 MB there, and 33 more for 30 s of sound
DISK C000000 + CONSTANT NET-AT
DISK FD00000 + CONSTANT TAKE       \ the recording
75300 CONSTANT TAKE#               \ samples: 30 s
VARIABLE HAVE                      \ so many are there
: KEEP-IT  ( a n -- ) \ what VOICE-ON calls
  TAKE# HAVE @ - MIN  DUP IF 2DUP 2* HAVE @ 2* TAKE + SWAP CARRY  DUP HAVE +! THEN 2DROP ;
