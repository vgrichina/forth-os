\ data.fth: files that belong to others, as the levels of Doom and Quake, are not on this disk. The page fetches
\ them from where it comes from itself, when the game starts; tools/web.js takes them from build/ if they are there.
HEX
10B0B0 CONSTANT FETCHED            \ bytes, or -1: not there
CODE FETCH-TO  a most z n -- { const f = String.fromCharCode(...B.slice(z, z + n)); put(0x10B0B0, 0);
  tell(`fetch('${f}').then(f => f.ok ? f.arrayBuffer() : 0).catch(() => 0).then(b => { const n = b?.byteLength; if (n <= ${most}) U.set(new Uint8Array(b), ${a});
    I[0x10B0B0 >> 2] = n <= ${most} ? n : -1; })`) } ;
: DATA-FILE ( a most z n -- ) \ to a
  2DUP TYPE 2DUP >R >R FETCH-TO  BEGIN FETCHED @ 0= WHILE 14 MS REPEAT
  FETCHED @ 0< IF R> R> ."  is not here" CR ERROR ELSE SPACE R> R> 2DROP THEN ;
DECIMAL
