\ crypto86.fth: random numbers from a PC's own instruction, for crypto.fth. Load it right after that.
\ A CPU without RDRAND, as QEMU's usual one, leaves RANDOM saying no.
HEX
\ HAS-RDRAND ( -- 0|1 ) push ebx; push ecx; push 1; pop eax; cpuid; mov ebx,ecx; pop ecx; shr ebx,30; and ebx,1
CODE HAS-RDRAND 53 51 6A01 58 0FA2 89CB 59 C1EB1E 83E301 ;
\ RDRAND ( -- n ok? ) push ebx; rdrand ebx; sbb eax,eax; push ebx; mov ebx,eax
CODE RDRAND 53 0FC7F3 19C0 53 89C3 ;
: CHIP-RANDOM ( -- n ok? ) A FOR RDRAND IF R> DROP -1 EXIT THEN DROP NEXT 0 0 ;     \ it may be out of them for a moment
: RANDOM-ON ( -- ) HAS-RDRAND IF ['] CHIP-RANDOM 'RANDOM ! THEN ;
RANDOM-ON
