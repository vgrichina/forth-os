\ gl.fth: the words of gpu.fth that tiles.fth needs, under names of their own: css.fth, layout.fth and others use LEVEL, USE
\ and FLOAT again for something else. To be loaded before all other files of the browser.
HEX  NATIVE-ON
: GL-OPEN   ( -- ok? ) GPU-OPEN ;              : GL-OWN    ( xt -- ) OWN ;
: GL-IMAGE  ( w h levels kind -- image ) IMAGE ;
: GL-LEVEL  ( n image -- a w h line ) LEVEL ;  : GL-USE    ( image -- ) USE ;
: GL-FRESH  ( bytes -- a ) FRESH ;             : GL-FLOAT  ( n -- float ) FLOAT ;
: GL-MESH   ( corners -- ) MESH ;              : GL-BATCH  ( indices n -- ) BATCH ;
: GL-PLACE  ( matrix -- ) PLACE ;              : GL-SHADED ( -- ) SHADED ;
: GL-CLEAR  ( rgb -- ) CLEAR ;                 : GL-SHOWN  ( -- ok? ) NEXT-SHOWN ;
: GL-BLEND  ( mode -- ) BLEND ;
NATIVE-OFF
