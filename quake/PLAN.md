# Quake for forth-os: the contract between the parts

Goal: the shareware episode on the Nexus 5X, drawn by the Adreno 418 as GLQuake did, started
with `fastboot boot` alone. Everything in Forth; machine code only as hex CODE words with the
assembly in a comment. Short and clever: the game's rules are NOT rewritten, they are in the
PAK as QuakeC bytecode (progs.dat), so write that small VM and the engine's builtins.

Data: PAK0.PAK of shareware 1.06, fetched by tools/getpak.sh into build/quake/ with a checksum,
never committed. Reference: id's GPL 2 source (WinQuake, its gl_*.c files), in build/quake/ref,
never committed. quake/ is GPL 2 like doom/ and says so (LICENSE).

| part | owner | files |
|---|---|---|
| driver: depth, two textures, batches, texture memory | GPU | forth/gpu.fth |
| engine | QUAKE | quake/*.fth, tools/getpak.sh, test/quake* |

## What GPU gives: forth/gpu.fth (the interface; all numbers hex; shown on the phone unless it says otherwise)
A picture:  `rrggbb CLEAR`  then state, meshes and batches in any order, then `NEXT-SHOWN ( -- ok? )`.
All of it inside a word that `OWN ( xt -- )` runs, after `GPU-OPEN ( -- ok? )`. Nothing waits for the GPU
but NEXT-SHOWN. Today's words (COLORED TEXTURE TRIANGLES MATRIX, CUBE-DEMO, gpudoom) stay and may be mixed in.

State. CLEAR sets: color, depth to the far end, DEPTH 0, BLEND 0, HOLES 0, DEPTHS 0 to 1, all of the panel, FFFFFFFF TINT, backs drawn.
    DEPTH   ( mode -- )     0 off, 1 test (nearer or equal) and write, 2 test only
    BLEND   ( mode -- )     0 none, 1 by alpha, 2 multiply what is there by the color, 3 add
    HOLES   ( f -- )        leave out pixels whose alpha is under 80
    BACKS   ( f -- )        draw triangles turned away? The front is where the corners go clockwise, as in Quake
    DEPTHS  ( near far -- ) IEEE floats, 0 to 1.0: the part of the depth buffer to use; 0 and 0.3 for the weapon
    WINDOW  ( x y w h -- )  part of the panel in its pixels, 438 x 780, 0 0 top left as the phone stands upright
    PLACE   ( a -- )        matrix: 10 IEEE floats, 4 columns of x y z w, as OpenGL keeps them; -w..w is visible in
                            x (right), y (up), z (far); the GPU clips. Any number of times a picture. The panel is upright: the engine turns the picture in its matrix
    TINT    ( aabbggrr -- ) multiplies each vertex's color
Shaders for the float vertices, color = vertex color * TINT:
    LIGHTMAPPED ( -- )      rgb = texture * light * 2 * color, alpha = texture's * color's; so light 80 is "as painted"
    SHADED      ( -- )      texture * color
    PLAIN       ( -- )      color
Vertices, 20 bytes:         x y z   u v   s t   color      7 IEEE floats, then bytes r g b a (a cell aabbggrr);
                            FFFFFFFF if you do not need it: then the shade comes from the lightmap alone
                            u v: place in the texture, 1.0 is its whole size; s t: the same in the lightmap
    MESH    ( a -- )        vertices from here on
    BATCH   ( a n -- )      draw n/3 triangles; at a are n indices into the mesh, a cell each
Images:
    IMAGE   ( w h levels kind -- image | 0 )  takes room in the arena. kind 0: 4 bytes r g b a a pixel; 1: one byte,
                            for light; +10: do not repeat; +20: no smoothing. levels: 1, or with smaller ones (4 in the PAK)
    LEVEL   ( n image -- a w h bytes-a-line )  where to write its pixels. Lines have gaps: see bytes-a-line
    PIXELS! ( from n image -- )  fill a level from pixels without gaps
    INKED   ( from colors n image -- )  the same from 1 byte a pixel through 100 cells aabbggrr (Quake's palette; a
                            color of 0 for number FF makes holes)
    USE     ( image -- )    the texture                 LIGHTS ( image -- )  the lightmap
Memory that both see; the CPU writes it with ! C! MOVE, not cached: write in order, whole cells where you can, do not read back:
    ROOM-FOR ( bytes -- a | 0 )  in the arena, stays. `ARENA> @` ... `ARENA> !` forgets all that came between (level change)
    FRESH    ( bytes -- a | 0 )  for this picture only: moving vertices, the indices of visible faces. 7 MB a picture
Images (the lightmap too: any rectangle, with C! or MOVE at LEVEL's address) and meshes may be changed after NEXT-SHOWN and
before the first BATCH of the next picture that uses them. No flush is needed: CLEAR makes the GPU forget its caches.
    POUR     ( from to bytes -- )  a fast MOVE. Reading this memory is slow (40 MB/s): keep what you copy from elsewhere
Measured at 180 MHz, all of the panel, lightmapped, depth on: 200 batches with 32000 triangles of 200 textures: 1.8 ms of CPU,
done after 6.5 ms; 512 batches, 82000 triangles: 4.4 and 11.4 ms. Load gpu.fth after NATIVE-ON: 4 times as fast for the CPU.
Orientation as seen on the glass: y up is toward the upper edge (row 0), x to the right, front is clockwise.
Not tried yet: the place for the PAK below.

Memory, physical; the stock kernel has ordinary RAM from 10000000 to 1FF00000 (reserved: 3400000..4000000, 5000000..F400000,
1FF00000 crash log, 75000000 up):
    10000000 1000000  two pictures (not mapped for the CPU)      11800000  800000  commands, FRESH
    11000000  800000  depth buffer (not mapped)                  12000000 2000000  the arena, 32 MB
PAK (18 MB, 11D2CD3 bytes): NOT as ramdisk: from 2A00000 it would end at 3BD2CD3, over the screen (3400000) and the drivers'
buffers. Proposal, not tried yet: part of the kernel image, as that is gzipped and unpacked to 80000 by the bootloader: pad
the .bin so that the PAK is at offset 800000 (physical 881000..1A53CD3, below the device tree at 1E00000). It is then in
cached memory with no copying: use the BSP in place. The ramdisk stays for the sources.

QUAKE, in this order, each shown working before the next
1. PAK, palette, WAD2, BSP; a map with lightmaps from a free camera
2. PVS, sky, water, animated and flickering light, alias models, sprites, particles
3. QuakeC VM with builtins, server physics, collision hulls: start map, then e1m1 playable
4. status bar, menu, touch controls and USB keys as in doom/main.fth; level changes, e1m1..e1m8
5. sound: quake/sound.fth, through forth/mix64.fth (tested in QEMU only, not yet heard on the phone)
No network, demos or savegames.

Proportions. The view is as high as the original's 90 degrees on a 4 by 3 screen, 74, which makes 106 across on this panel; nothing is
stretched. `90 FOV`, typed while it runs, is a narrower one, nearer; the gun keeps its size. Status bar, menu and letters have square pixels as
in GLQuake. test/quake.js measures a square at several angles.

Sound. PLAY calls SPEAKER, which calls SFX-ON once until the phone restarts; without a speaker, or if the driver gives up, the
game goes on in silence. SOUNDS runs once a picture after NEXT-SHOWN, with Ctrl-C held back.
- WAVs are used in their place in the PAK. The first use makes them signed and marks them, so PAK-SUM is right only before that.
  Two have 16 bits at 22050 Hz and become 8 at 11025. A cue mark makes a loop.
- Voices 0 to 5: what happens, chosen as in the original (it had 8): a channel that is not 0 takes the entity's own voice again,
  else the one that ends first, but never the player's for somebody else. Volume by distance, again for each picture; mono.
- Voice 6: water or wind, from the numbers in the leaf where the eye is. Voice 7: only the loudest kind of torch or machine; the
  original plays all kinds at once.
- Drivers: forth/watchdog.fth first (`0 VP !`), then NATIVE-OFF, rpm emmc ext4 files adsp sound64 mix64, NATIVE-ON, gpu: so the
  stitcher leaves the sound drivers as they were proven. CODE takes no ( ) after the name from a ramdisk: quakebox.js removes them.
- Memory, physical: PAK 881000..1A53CD3, HUNK to 29F1000, firmware list 3AC0000, ADSP 7400000..8800000, GPU 10000000..14000000,
  ring of the ADSP 15000000..15400000. Nothing overlaps.

Numbers: the files and QuakeC use IEEE floats, so CODE words for float arithmetic (arm64, and
x86 where cheap) are right; the stitcher (forth/stitch*.fth) makes ordinary words fast.

Testing without the phone: QEMU has no Adreno, so keep all drawing behind a few words and give
them a second, small software version that renders to memory (test only), to compare pictures in
QEMU. Compare QuakeC and collision with the reference where it is cheap.

Rules of doom/PLAN.md (language) and build/hw/PLAN.md (safety, phone lock, second opinions,
`0 VP !`, GUARD) hold. Phone lock names: GPU and QUAKE. WIFI and SOUND go first on the phone.
The Mac's disk has 12 GB left: be frugal. Commit nothing.

## From the commander: phone/quake.fth
Opens /quake.fth on the disk of phone/build.sh; Quit, the last line of the menu, or Ctrl-C goes back to the panels.
- Memory, as offsets: the PAK is used where it lies on the disk (DISK, offset 2FF7F000, in one piece), words from 800000,
  SCRATCH 600000, HUNK 19E0000..2970000. Nothing at 200000..400000, where the panels are. quake/memory.fth has the
  same four constants for Quake's own image.
- The words of Quake do not see those of the commander: LATEST goes back to what is older than the disk.
- What is written into the PAK: the signed samples, once, with a mark in each file; so they survive the next start.
- test/quakenc.js opens it by finger in QEMU, several times and after the beer, the tracker and Doom.
