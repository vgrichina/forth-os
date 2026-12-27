\ macOS terminal board. The VM provides host operations, including
\ the SYNC word used when compiling CODE. There are no device registers.
: PLATFORM S" forth-os arm64 macOS" ;
: SERIAL   19 EXECUTE ;
: DEVICE   1A EXECUTE ;
: BYE      1B EXECUTE ;
\ A hosted instance only switches at cooperative pauses.
: DI ;
: EI ;
118000 CONSTANT VGA
: CRTC     2DROP ;

: CURSOR   1D EXECUTE ;
