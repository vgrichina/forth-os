\ defs.fth: what the parts of Doom share. Addresses are offsets from the VM's
\ base, cells are 4 bytes. This Doom is written from id Software's source
\ (linuxdoom-1.10, GPL version 2), so doom/ is under the GPL version 2 too.
HEX

\ --- memory ---
200000  CONSTANT SCREEN#           \ the picture: 200 rows of SCREENW bytes, colors of PLAYPAL
220000  CONSTANT SCRATCH           \ the renderer's tables, up to
400000  CONSTANT CODE-SPACE        \ the dictionary while Doom is loaded, up to
800000  CONSTANT ZONE              \ ALLOC takes from here, up to
1C00000 CONSTANT ZONE-END
\ The WAD is where the bootloader puts the ramdisk: 1F7F000 in QEMU, 297F000 on the phone
: IWAD    ( -- a ) 1F7F000 BEGIN DUP @ 44415749 = 0= WHILE
  1000 + DUP 337F000 U< 0= IF S" no WAD" ERROR-HOOK THEN REPEAT ;
IWAD CONSTANT WAD

\ --- arithmetic: fixed point is 16.16, angles are full cells: 80000000 = half a turn.
\ The words for it are in arm64.fth and x86.fth ---
10000 CONSTANT FRACUNIT
10    CONSTANT FRACBITS

\ --- structures ---
\ Every field is a cell, also where the C source has a short, a flag or a fixed_t.
\ References are addresses, 0 for NULL. `a S.FLOOR @` reads the field.
: FIELD ( offset "name" -- offset+4 ) HEADER COMPILE LIT DUP , COMPILE + COMPILE EXIT 4 + ;
: FIELDS ( offset n "name" -- offset' ) OVER HEADER COMPILE LIT , COMPILE + COMPILE EXIT 4 * + ;

\ Anything with a thinker starts with it. 0 FN: to be removed, as (actionf_v)-1
0 FIELD T.PREV FIELD T.NEXT FIELD T.FN CONSTANT /THINKER

0 FIELD V.X FIELD V.Y CONSTANT /VERTEX

0 FIELD S.FLOOR FIELD S.CEIL       \ heights
  FIELD S.FLOORPIC FIELD S.CEILPIC \ flat numbers
  FIELD S.LIGHT FIELD S.SPECIAL FIELD S.TAG
  FIELD S.SOUNDTRAVERSED FIELD S.SOUNDTARGET
  FIELD S.SX FIELD S.SY            \ middle, where sounds come from
  4 FIELDS S.BLOCKBOX              \ top bottom left right, in blocks
  FIELD S.VALID FIELD S.THINGS     \ first mobj in it, see M.SNEXT
  FIELD S.SPECIALDATA              \ thinker that moves it
  FIELD S.#LINES FIELD S.LINES     \ to an array of line addresses
CONSTANT /SECTOR

0 FIELD D.XOFF FIELD D.YOFF FIELD D.TOP FIELD D.BOTTOM FIELD D.MID \ texture numbers
  FIELD D.SECTOR CONSTANT /SIDE

0 FIELD L.V1 FIELD L.V2 FIELD L.DX FIELD L.DY FIELD L.FLAGS FIELD L.SPECIAL FIELD L.TAG
  2 FIELDS L.SIDES                 \ side numbers, -1 for none
  4 FIELDS L.BOX                   \ top bottom left right
  FIELD L.SLOPE                    \ 0 horizontal, 1 vertical, 2 positive, 3 negative
  FIELD L.FRONT FIELD L.BACK       \ sectors
  FIELD L.VALID CONSTANT /LINE

0 FIELD SS.SECTOR FIELD SS.#SEGS FIELD SS.FIRST CONSTANT /SUBSECTOR \ first: a seg's address
0 FIELD G.V1 FIELD G.V2 FIELD G.OFFSET FIELD G.ANGLE FIELD G.SIDE FIELD G.LINE
  FIELD G.FRONT FIELD G.BACK CONSTANT /SEG
0 FIELD N.X FIELD N.Y FIELD N.DX FIELD N.DY
  8 FIELDS N.BOX                   \ 2 of top bottom left right
  2 FIELDS N.KIDS                  \ number, with 8000 set for a subsector
CONSTANT /NODE

\ A thing in the level. The first three are its thinker
0 FIELD M.PREV FIELD M.NEXT FIELD M.FN
  FIELD M.X FIELD M.Y FIELD M.Z
  FIELD M.SNEXT FIELD M.SPREV      \ others in the sector
  FIELD M.ANGLE FIELD M.SPRITE FIELD M.FRAME
  FIELD M.BNEXT FIELD M.BPREV      \ others in the block
  FIELD M.SUBSECTOR FIELD M.FLOOR FIELD M.CEIL FIELD M.RADIUS FIELD M.HEIGHT
  FIELD M.MOMX FIELD M.MOMY FIELD M.MOMZ FIELD M.VALID
  FIELD M.TYPE FIELD M.INFO FIELD M.TICS FIELD M.STATE FIELD M.FLAGS FIELD M.HEALTH
  FIELD M.MOVEDIR FIELD M.MOVECOUNT FIELD M.TARGET FIELD M.REACTION FIELD M.THRESHOLD
  FIELD M.PLAYER FIELD M.LASTLOOK  5 FIELDS M.SPAWN  FIELD M.TRACER
CONSTANT /MOBJ

0 FIELD PS.STATE FIELD PS.TICS FIELD PS.X FIELD PS.Y CONSTANT /PSPRITE

\ One tic of input. Angles as in C: a 16 bit number, turned by TURN 10 LSHIFT
0 FIELD C.FORWARD FIELD C.SIDE FIELD C.TURN FIELD C.BUTTONS CONSTANT /CMD

0 FIELD P.MO FIELD P.STATE         \ 0 alive, 1 dead, 2 to be reborn
  /CMD 4 / FIELDS P.CMD
  FIELD P.VIEWZ FIELD P.VIEWHEIGHT FIELD P.DELTAVIEW FIELD P.BOB
  FIELD P.HEALTH FIELD P.ARMOR FIELD P.ARMORTYPE
  6 FIELDS P.POWERS  6 FIELDS P.CARDS  FIELD P.BACKPACK
  FIELD P.READY FIELD P.PENDING    \ weapons
  9 FIELDS P.OWNED  4 FIELDS P.AMMO  4 FIELDS P.MAXAMMO
  FIELD P.ATTACKDOWN FIELD P.USEDOWN FIELD P.CHEATS FIELD P.REFIRE
  FIELD P.KILLS FIELD P.ITEMS FIELD P.SECRETS
  FIELD P.MESSAGE                  \ counted string, or 0
  FIELD P.DAMAGE FIELD P.BONUS FIELD P.ATTACKER
  FIELD P.EXTRALIGHT FIELD P.FIXEDCOLORMAP
  /PSPRITE 2 * 4 / FIELDS P.PSPRITES
CONSTANT /PLAYER
CREATE PLAYER /PLAYER ALLOT
CREATE CMD /CMD ALLOT              \ input for the next tic

\ --- the level, filled in by LOAD-MAP: arrays and their lengths ---
VARIABLE VERTEXES  VARIABLE #VERTEXES    VARIABLE SECTORS VARIABLE #SECTORS
VARIABLE SIDES     VARIABLE #SIDES       VARIABLE LINES   VARIABLE #LINES
VARIABLE SUBSECTORS VARIABLE #SUBSECTORS VARIABLE SEGS    VARIABLE #SEGS
VARIABLE NODES     VARIABLE #NODES
VARIABLE THINGS    VARIABLE #THINGS      \ as in the WAD: 5 shorts each
VARIABLE BLOCKMAP                        \ as in the WAD: shorts, from its header on
VARIABLE BMAPORGX  VARIABLE BMAPORGY  VARIABLE BMAPW  VARIABLE BMAPH
VARIABLE BLOCKLINKS                      \ first mobj of each block, see M.BNEXT
VARIABLE REJECT
VARIABLE VALIDCOUNT
VARIABLE LEVELTIME                       \ tics
VARIABLE EPISODE   VARIABLE GAMEMAP   VARIABLE SKILL  \ skill 0..4
VARIABLE SKYFLAT                         \ flat number of F_SKY1

\ --- zone: a stack, with a level on top of what stays ---
VARIABLE ZP  ZONE ZP !
VARIABLE KEEP                            \ LOAD-MAP goes back to here
: ALLOC   ( n -- a ) ZP @ SWAP 3 + -4 AND OVER + DUP ZONE-END U< 0= IF S" zone full" ERROR-HOOK THEN ZP !
  ZP @ OVER - 2DUP 0 FILL DROP ;
