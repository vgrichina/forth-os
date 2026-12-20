\ Quake, the shareware: arrows or W A S D, the mouse turns where it is pulled on the right half; F or Ctrl fires,
\ Space jumps, 1 to 8 take a weapon, Esc is the menu, and Quit in it ends it. The same sources as on the phone;
\ quake/js.fth is the machine code. The PAK is not on this disk, see sys/data.fth.
INCLUDE /sys/data.fth
HEX
VARIABLE BEGAN   VARIABLE OLDEST
: FILES    ( -- a u ) S" js math pak bsp world model vm space rules physics sound client hud main fly menu " ;
: WORD-END ( a -- a' ) BEGIN COUNT 20 = UNTIL 1- ;
CREATE PATH$ 20 ALLOT                \ /quake/NAME.fth
: ADD      ( a u to -- to' ) 2DUP + >R SWAP MOVE R> ;
: LOAD-ONE ( a u -- )
  2DUP TYPE SPACE  PATH$ >R  S" /quake/" R> ADD ADD  S" .fth" ROT ADD  PATH$ SWAP OVER - INCLUDED ;
: LOAD-ALL ( -- )
  FILES OVER + SWAP BEGIN 2DUP > WHILE
    DUP WORD-END 2DUP OVER - LOAD-ONE  NIP 1+ REPEAT 2DROP ;
\ The words go to 800000, above what the commander uses, and the PAK above all. Quake must not see the words
\ of the commander, as many mean something else there: only what is older
\ The words of quake/js.fth read whole cells, but a file in the PAK may begin at any byte, as all levels do
CODE IN-CELLS pak -- { const at = a => D.getInt32(a, true), list = at(pak + 4), n = at(pak + 8), all = B.slice(pak, pak + at(0x10B0B0)), old = new DataView(all.buffer);
  let to = 12; const copy = (from, n) => { B.set(all.subarray(from, from + n), pak + to); const at = to; to += n + 3 & -4; return at; };
  for (let i = list; i < list + n; i += 64) old.setInt32(i + 56, copy(old.getInt32(i + 56, true), old.getInt32(i + 60, true)), true);
  put(pak + 4, copy(list, n)); } ;
: PLAY-IT  ( -- )
  ." Quake is loading: "  TICKS BEGAN !  8000000 2000000 S" pak0.pak" DATA-FILE  8000000 IN-CELLS
  800000 DP !  OLDEST @ LATEST !  NATIVE-ON
  S" 8000000 CONSTANT PAK  600000 CONSTANT SCRATCH  19E0000 CONSTANT HUNK  2970000 CONSTANT HUNK-END" EVALUATE
  LOAD-ALL  NATIVE-OFF  TICKS BEGAN @ - HZ 3E8 / / DECIMAL . ." ms " HEX
  S" PLAY" FIND 4 + @ EXECUTE ;
: PLAY-SAFE
  S" DRIVERS-END" FIND OLDEST !  DP @ >R LATEST @ >R  BUF> @ >R
  ['] PLAY-IT CATCH
  NATIVE-OFF  PCM-LIVE @ IF PCM-OFF THEN
  R> BUF> !  R> LATEST ! R> DP !  DECIMAL THROW ;
PLAY-SAFE
