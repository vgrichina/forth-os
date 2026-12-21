\ guard.fth: the x86 machinery behind Ctrl-C, CPU faults and the read-only core.

\ --- timer ---
\ The interrupt only makes the VM's next (1000C0 in vm/x86.hex) jump to spare
\ room at 1000DF. DETOUR, copied there, undoes that and has the VM call TICK,
\ so no word is ever cut in half. Both write to the VM through a second
\ mapping of it at 101000, as 100000 is read-only.
\ push eax; mov al,20; out 20,al; mov word [next],jmp 1000DF; pop eax; iret
CODE TIMER 50 B020 E620 66C705C0101000EB1D 58 CF ;
CODE SPURIOUS CF ;
\ mov word [next],its first two bytes; mov eax,TICK; jmp call
CODE DETOUR 66C705C01010008B04 B800000000 EBE6 ;
CODE EI FB ;
CODE DI FA ;

\ --- faults become errors ---
10A000 CONSTANT GDT         \ then the task states at 80 and 100,
10A200 CONSTANT BAD         \ and the address a page fault was about
: DEEP?   ( page -- f ) \ is it where a stack ran out? Those from 120 on are of tasks.fth
  DUP E0 = OVER F1 = OR  OVER 120 140 WITHIN ROT 3 AND 0= AND OR ;
: FAULT
  BAD @ ?DUP IF
    200000 - DUP C RSHIFT DEEP?
    IF DROP ." Stack overflow" ELSE ." CPU fault: write to " U. THEN
  ELSE ." CPU fault" THEN FAIL ;
\ mov edi,200000; lea esp,[edi+E8000]; lea ebp,[edi+F8000] (spare stacks, as
\ THROW restores the real ones); mov eax,cr2; mov [BAD],eax; xor eax,eax;
\ mov cr2,eax; both tasks are free again; push 2; popfd; clts; mov eax,18;
\ ltr ax; mov ecx,next; cld; mov esi,FAULT; sti
CODE OOPS BF00002000 8DA700800E00 8DAF00800F00 0F20D0 898700A21000 31C0 0F22D0
  C7871CA0100030890000 C78724A0100030890000 6A02 9D 0F06 B818000000 0F00D8
  B9C0001000 FC BE00000000 FB ;

\ --- tables ---
\ Flat code 8 and data 10. A fault on a full stack has nowhere to push, so
\ it switches from task 18 to task 20, which is OOPS with a stack.
CREATE SEGMENTS 0 , 0 , FFFF , CF9A00 , FFFF , CF9200 ,
  A0800067 , 8930 , A1000067 , 8930 ,
CREATE IDT 140 ALLOT
: TABLE,  ( a limit -- ) DUP C, 8 RSHIFT C, 200000 + , ;
CREATE GDTR GDT 27 TABLE,
CREATE IDTR IDT 13F TABLE,
\ ( gdtr idtr -- ) pop eax; lgdt [edi+eax]; lidt [edi+ebx]; push 8; call +0;
\ add dword [esp],5; retf; mov ax,10; mov ds,ax; mov es,ax; mov ss,ax;
\ mov ax,18; ltr ax; pop ebx
CODE TABLES 58 0F011407 0F011C1F 6A08 E800000000 83042405 CB
  66B81000 8ED8 8EC0 8ED0 66B81800 0F00D8 5B ;
: GATE    ( xt vector -- )
  8 * IDT + >R  4 + 200000 +
  DUP FFFF AND 80000 OR R@ !  FFFF0000 AND 8E00 OR R> 4 + ! ;
: TASK!   ( n offset -- ) GDT 100 + + ! ;
: TASKS
  SEGMENTS GDT 28 MOVE  GDT 80 + 180 ERASE
  3FE000 1C TASK!  ['] OOPS 200004 + 20 TASK!  2 24 TASK!  2E8000 38 TASK!
  10 48 TASK!  8 4C TASK!  10 50 TASK!  10 54 TASK!  680000 64 TASK!
  200000 IDT 40 + !  8500 IDT 44 + ! ;

\ --- pages: address = memory, 4 KB each in the first 4 MB, then 4 MB each ---
1FE000 CONSTANT BIG         \ page directory
: PAGE!   ( entry page -- ) 2* 2* 1FF000 + ! ;
\ mov eax,cr0; and eax,7FFEFFFF; mov cr0,eax
CODE UNGUARD 0F20C0 25FFFFFE7F 0F22C0 ;
\ mov eax,cr4; or al,10; mov cr4,eax; mov eax,3FE000; mov cr3,eax;
\ mov eax,cr0; or eax,80010000 (paging, and read-only counts); mov cr0,eax
CODE GUARD 0F20E0 0C10 0F22E0 B800E03F00 0F22D8 0F20C0 0D00000180 0F22C0 ;
VARIABLE OPEN-AT   VARIABLE OPEN#   0 OPEN# !
: STAY-OPEN ( a u -- ) C RSHIFT OPEN# ! C RSHIFT OPEN-AT ! ;  \ pages SEAL leaves writable, see source.fth
: PAGES
  400 FOR
    R@ 1- DUP 16 LSHIFT 83 OR SWAP 2* 2* BIG + !
    R@ 1- DUP C LSHIFT 3 OR SWAP PAGE!
  NEXT  3FF003 BIG !
  100001 100 PAGE!  100003 101 PAGE!        \ the VM, and a way to write to it
  0 2E0 PAGE!  0 2F1 PAGE!                  \ where the two stacks run out
  8 FOR 0 R@ 4 * 31C + PAGE! NEXT           \ and those of tasks.fth
  3FE001 3FE PAGE!  3FF001 3FF PAGE!        \ these tables
  SEALED @ C RSHIFT FOR R@ 1FF + DUP C LSHIFT 1 OR SWAP PAGE! NEXT
  OPEN# @ FOR R@ 1FF + OPEN-AT @ + DUP C LSHIFT 3 OR SWAP PAGE! NEXT ;
: INTERRUPTS
  DI UNGUARD  0 IN> ! 0 OUT> ! 0 CTL ! 0 HOLD ! 0 LATE !
  ['] DETOUR 4 + 1000DF PHYS 10 MOVE  ['] TICK 1000E9 PHYS !
  ['] FAULT ['] OOPS 4B + !  20 FOR ['] OOPS R@ 1- GATE NEXT
  ['] TIMER 20 GATE  ['] SPURIOUS 27 GATE  TASKS PAGES GDTR IDTR TABLES
  11 20 PC! 20 21 PC! 4 21 PC! 1 21 PC!   \ IRQ 0 is vector 20
  FE 21 PC! FF A1 PC! GUARD EI ;          \ and the only one enabled
INTERRUPTS

: SEAL    \ make every word so far read-only, once
  SEALED @ 0= IF
    VP @ 109000 > IF S" TOO MANY VARIABLES" ERROR THEN
    HERE FFF + -1000 AND DUP DP ! SEALED !  0 VP !
    DI UNGUARD PAGES GUARD EI
  THEN ;

\ From now on old does what new does, also where it is compiled already; except in machine code into which
\ the stitcher has copied a short old. new must live as long as old. In machine code: jmp new
: REPLACE ( new old -- )
  DUP @ 5 = IF
    OVER @ 5 = 0= IF S" NOT NATIVE" ERROR THEN
    DI UNGUARD  E9 OVER 4 + C!  SWAP OVER - 5 - SWAP 5 + !
  ELSE DI UNGUARD  SWAP OVER !  0 SWAP 4 + ! THEN  GUARD EI ;
