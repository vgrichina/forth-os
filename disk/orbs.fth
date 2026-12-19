\ orbs.fth: sample scene for the ray tracer. The words are listed in sys/ray.fth.
\ Any key stops it or leaves.
INCLUDE /sys/ray.fth

SCENE
  0 2.3 -8.5 EYE    0 1.65 0 TARGET    1.9 ZOOM
  -5 5 -4 SUN       1.5 1.2 .85 SUNLIGHT
  .04 .12 .45 ZENITH    .95 .5 .3 HORIZON

  MATERIAL PEARL    .75 .72 .68 RGB   .5 GLOSS
  MATERIAL NIGHT    .03 .04 .09 RGB   .9 GLOSS   .12 MIRROR
  MATERIAL CHROME   .9 .93 1 RGB      1 GLOSS    .85 METAL
  MATERIAL GOLD     1 .62 .16 RGB     1 GLOSS    .7 METAL
  MATERIAL CRYSTAL  .93 .98 1 RGB     1 GLOSS    1.5 GLASS
  MATERIAL CANDY    1 GLOSS

  PEARL 0 FLOOR   NIGHT TILES

  \ a chrome ball on a stepped plinth
  NIGHT   0 0 0    2.6 .25 2.6 BOX
  GOLD    0 .25 0  2 .12 2 BOX
  CHROME  0 1.42 0  1.05 SPHERE

  \ a rainbow spiral climbing around it
  : SPIRAL
    30 FOR
      CANDY PAINT  R@ 12 * RAINBOW
      R@ 28 * 1.75 POLAR                    ( x z )
      R@ S>F .105 F* 0.2 F+ SWAP             ( x y z )
      .19 SPHERE
    NEXT ;
  SPIRAL

  CRYSTAL  -2.5 .75 -2.1  .75 SPHERE
  GOLD      2.5 .6 -1.9   .6 SPHERE
  CRYSTAL   1.15 .3 -3.2  .3 SPHERE
  CANDY PAINT .8 .05 .08 RGB   -1 .28 -3.1  .28 SPHERE

  \ pillars behind
  : PILLARS
    5 FOR
      PEARL  R@ 3 - 3 *  0 6  .7 R@ 3 - ABS 1+ .7 BOX
      GOLD   R@ 3 - 3 *  R@ 3 - ABS 1+ S>F .4 F+ 6  .4 SPHERE
    NEXT ;
  PILLARS
RENDER
