\ potcode.fth: the machine code of teapot.fth, for a PC. The phone has its own.
HEX
NEW-PAGE
CODE SAR10 C1FB0A ;                  \ n / 1024, rounding down
CODE SAR12 C1FB0C ;                  \ n / 4096
CODE W! 58 6689043B 5B ;

\ --- CLOUD ( points count mx -- ) draws every point into BUF ---
: FAR,  ( -- a ) HERE 0 , ;
: LAND  ( a -- ) HERE OVER - 4 - SWAP ! ;
HEX
: CELL, ( p m -- ) \ edx = [esi+p] * [ebx+m]; eax += edx
  8B C, 56 C, SWAP C,  0F C, AF C, 53 C, C,  01 C, D0 C, ;
: DOT,  ( p m -- ) \ eax = (vector at esi+p . row at ebx+m) / 4096
  31 C, C0 C,  2DUP CELL,  4 + SWAP 4 + SWAP 2DUP CELL,
  4 + SWAP 4 + SWAP CELL,  C1 C, F8 C, 0C C, ;
\ esi = point, ebx = mx, edi = BUF, ebp = count, ecx = depth from the eye
HEADER CLOUD ' NATIVE ,
  HX 58 5A 56 57 51 55 01FB 8D343A 89C5 8B7B3C ;
  HERE
  C 18 DOT,  HX 3DFA000000 0F8F ; FAR,            \ faces away: skip
  0 18 DOT,  HX 05F82A0000 89C1 ;                 \ depth + 11000
  0 0 DOT,   HX 69C0E4010000 69D1A0000000 01D0 99 F7F9 3D3F010000 0F83 ; FAR,
             HX 894348 ;                          \ column
  0 C DOT,   HX 69C01CFEFFFF 6BD160 01D0 99 F7F9 3DC7000000 0F83 ; FAR,
  HX 69C040010000 034348 8D1487 C1E108 ;
  HX 3B0A 7219 3B4A04 7214 3B8A00050000 720C 3B8A04050000 0F83 ; FAR,
  HX 895348 ;
  C 24 DOT,  HX 85C0 7902 31C0 69C0A9000000 C1F80A 83C016 50 ;  \ diffuse
  C 30 DOT,  HX 2D34030000 7902 31C0 0FAFC0 69C098000000 C1F810 ; \ highlight
  HX 5A 01D0 3DFF000000 7E05 B8FF000000 01C8 8B5348
     3B02 7302 8902  3B4204 7303 894204
     3B8200050000 7306 898200050000  3B8204050000 7306 898204050000 ;
  LAND LAND LAND LAND
  HX 83C618 4D 0F85 ; HERE 4 + - ,
  HX 5D 59 5F 5E 5B FFE1 ; ALIGN
\ ( buf a -- ) low bytes of 64000 cells to the graphics screen
CODE BLIT 5A 56 57 51 8D3417 8D3C1F B9803E0000
  8A660C 8A4608 C1E010 8A6604 8A06 AB 83C610 49 75EB 59 5F 5E 5B ;
NEW-PAGE
: SHOW-BUF ( buf -- ) GRAPH BLIT ;
DECIMAL
