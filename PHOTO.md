# Better pictures in dim light: a design

Nothing here has run on the phone yet. **Measured** means on the Mac, with public pictures and noise added as our sensors
make it; **on the phone** is said where a number comes from there; **estimate** means counted, not tried.

## Choice

Take many pictures, move each to where the first one was, and average them, but only where they agree. That is
what Google's HDR+ and Night Sight do; we do the same with a much simpler average.

| | preview | still |
|---|---|---|
| picture | 1014 x 760 cells (R G G B each) | the same, then 2028 x 1520 |
| light | one picture time, 33 ms | 8 x 33 ms; 8 x 67 ms if the phone is held steadily |
| moved by | one shift and turn for the whole picture | the same; later a shift for each tile of 16 x 16 cells |
| average | never ending, up to 16 pictures deep | the 8, around the sharpest of the first 3 |
| gain, measured | 1 to 5 dB over camera.fth's average while the hand moves, 4 in the middle | 5.5 to 7 dB over one picture |
| time, estimate | 55 ms on one core, 15 ms on four | 0.3 s to take, 0.3 to 0.4 s to compute on four cores |

3 dB is half the noise power; from 6 dB on anybody sees it.

**Motion sensors.** The gyro is worth having, the accelerometer is not, for this. The gyro makes alignment three times
cheaper and tells how long the light may be. It hardly makes the picture better: the picture itself says how it moved, and more exactly.
So the first version does without.

**Why ours is darker than Android's.** Not measured on the phone. Two reasons are certain from the code: we light each
picture for 33 ms at most (Night Sight up to 333 ms in the hand), and one curve serves the whole picture, with nothing that lifts dark places.

## Measurements

Simulated burst: a [sharp public picture](https://hdrplusdata.org/), moved by a hand's shake (recorded by a gyro, scaled; plus 5 mm/s sideways,
scene 1.5 m away), blurred by the light time, noise from an IMX377's own DNG files. 8 x 33 ms. PSNR in dB, as seen on the screen; more is better.

    light, shake        one   plain  trusted  gyro +   one shift  tiles +  gyro + tiles  gyro as we read
                      picture  mean   mean     trust   + trust     trust     + trust     it today, + trust
    30 lux  0.5 deg/s   31.2   31.3   36.4     35.3     37.8       37.9       37.9          33.5
    30 lux  5 deg/s     31.3   25.4   34.1     36.7     36.4       36.9       36.9          34.6
    10 lux  0.5 deg/s   25.2   29.1   30.9     30.7     32.2       32.5       32.5          28.7
    10 lux  5 deg/s     25.3   24.8   29.2     32.5     32.0       32.3       32.3          30.0
     3 lux  5 deg/s     18.9   22.5   23.8     26.6     26.1       26.2       26.2          24.9
     1 lux  5 deg/s     13.1   18.3   18.6     20.9     20.4       20.5       20.5          19.9

- *Trusted*: a picture counts less where it differs from the first by more than noise. A plain mean gets worse than one picture as soon as the hand moves.
- *Gyro* here has no error left in it. *As we read it today*: 50 times a second, 1 deg/s of error never taken away. That does harm.
- Below 3 lux tiles no longer see through the noise, and a perfect gyro wins by half a dB.

How to average (another picture, 10 lux, 7 pictures added to the first, time on one Mac core):

| | PSNR | time |
|---|---|---|
| **trusted mean**: 5 x 5 differences against the noise we expect | 32.1 | 0.24 s |
| HDR+: Fourier transform of 16 x 16, each wave weighed by itself | 30.8 | 2.4 s |
| the same with a Walsh transform (only plus and minus) | 30.4 to 30.6 | 0.7 to 0.9 s |

This is our own copy of HDR+'s average with one setting (c = 8), not Google's code.

How many, how long (10 lux, against a sharp picture, so blur counts):

| pictures x light | total | 0.3 deg/s | 1 deg/s | 3 deg/s |
|---|---|---|---|---|
| 1 x 33 ms | 33 ms | 25.2 | 25.1 | 24.0 |
| 4 x 33 ms | 133 ms | 30.2 | 29.8 | 27.8 |
| **8 x 33 ms** | 0.27 s | 32.0 | 31.7 | **29.0** |
| 16 x 33 ms | 0.53 s | 33.8 | 32.2 | 29.6 |
| **8 x 67 ms** | 0.53 s | **35.7** | 31.8 | 28.4 |
| 4 x 133 ms | 0.53 s | 35.7 | 31.8 | 26.2 |

So longer light helps only a steady hand: +1.9 dB for the same half second. That is what the gyro must decide.

The preview after it has run for a while:

| light, shake | one | average as in camera.fth | history moved along | **new picture moved**, bilinear | bicubic |
|---|---|---|---|---|---|
| 30 lux, still | 31.1 | 40.6 | 41.1 | 41.7 | 41.7 |
| 30 lux, 0.5 deg/s | 31.0 | 32.6 | 35.7 | 33.8 | 35.2 |
| 30 lux, 3 deg/s | 31.1 | 32.3 | 35.3 | 36.3 | 36.4 |
| 5 lux, still | 21.5 | 29.0 | 29.6 | 30.1 | 30.1 |
| 5 lux, 0.5 deg/s | 21.5 | 26.8 | 29.1 | 29.4 | 29.2 |
| 5 lux, 3 deg/s | 21.5 | 25.9 | 29.1 | 30.4 | 29.2 |
| 5 lux, 12 deg/s | 21.6 | 23.9 | 26.7 | 29.4 | 28.6 |

"As in camera.fth" is a copy of its average made while that file was being changed; its newest rules may do a little better.

Real bursts, so real hands. Eight daylight pictures of a tree and walking people, with the noise of 10 lux added, against the first without it: one picture 23.2,
plain mean 26.9, trusted 27.8, **one shift + trust 29.9**, tiles + trust 29.8, HDR+'s average 28.0 to 28.8. So here one shift did as well as tiles.
In a [dim room](https://hdrplusdata.org/) (Nexus 6, 8 x 100 ms) there is no truth to measure against; by eye the plain mean smears
hair and wrinkles, the trusted one keeps them, HDR+'s average leaves more noise. Left over after one shift and turn: typically
0.2 to 1.8 cells, in the worst tenth 0.5 to 6, because people move and are near. Trust leaves
those places out, so they stay noisy instead of smeared. Tiles gave 0 to 1.3 dB more than one shift: the still starts with one shift too, tiles come after.

**Finishing.** One curve for all against a local one (64 x 48 x 8 grid of how bright the surroundings are, dark ones up at most 2
times, black stays black). By eye on the tulips: the garden behind the window and the curtain become visible, skin stays; the noise there
comes up too. A small step, after the average. Four numbers a cell must be mixed from the grid; the GPU's bilinear texture can do most of it.

Pictures, in `build/live/photo/shots` (not in git): `still-tulips.jpg`, `preview-5lux.jpg`, `finish-tulips.jpg`.
The middle one is the synthetic 5 lux, 3 deg/s.
From the HDR+ dataset, CC BY-SA, Google.

## What else there is

| what | gives | costs | for us |
|---|---|---|---|
| [HDR+](https://research.google/pubs/burst-photography-for-high-dynamic-range-and-low-light-imaging-on-mobile-cameras/) 2016; free copy [hdr-plus](https://github.com/timothybrooks/hdr-plus), MIT | the idea: many equal, short, dark pictures; tiles on 4 sizes; careful average | 24 ms a megapixel to align, 4 s for a dim 12 megapixel shot, on a 2016 phone | tiles: yes. Its average: no, see above |
| [Night Sight](https://google.github.io/night-sight/) 2019 | light time by how steady hand and scene are; 6 to 13 pictures, up to 6 s; color of light learned; dark places lifted | under 2 s, 400 MB | the rule for the light time, and how much to lift |
| [Super-resolution from a shaking hand](https://arxiv.org/abs/1905.03277) 2019 | no demosaicing, the shake fills the missing colors; over 3 dB better than a network | 15 ms + 8 ms a megapixel and picture on an Adreno 630; 22 MB a megapixel | later, if sharpness is what we miss |
| [Recursive average for video](https://patents.google.com/patent/US10049436B1/en), a Google patent | each block fades into the history if it fits | a few operations a pixel | preview is of this family. Only for ourselves; look at the patent before anybody sells it |
| [V-BM4D](https://boracchi.faculty.polimi.it/docs/2012_08_VBM4D-TIP.pdf) 2012 | the best without a network then | [156 s for one 960 x 540 picture](https://arxiv.org/pdf/1906.11890) | no |
| [Exposure fusion](https://doi.org/10.1109/PG.2007.17), [local Laplacian](https://hal.science/hal-01063419), [bilateral grid](https://groups.csail.mit.edu/graphics/bilagrid/) | local tone | pyramids; the grid is the cheapest | grid |
| [HDRnet](https://groups.csail.mit.edu/graphics/hdrnet/) 2017, Apache 2.0 | a network fills such a grid | 14 ms at 1080p on a Pixel's GPU | the grid by rule, no network |
| [Malvar](https://www.microsoft.com/en-us/research/publication/high-quality-linear-interpolation-for-demosaicing-of-bayer-patterned-color-images/) 2004 | 5 x 5 demosaicing, its authors say 5.5 dB over bilinear; [another test](https://www.ipol.im/pub/art/2011/g_mhcd/article.pdf) found 0.2 and 5.5 on two pictures | about 10 additions a pixel | stills. AHD is slower and shows noise as patterns |
| [FFCC](https://github.com/google/ffcc) 2017, Apache 2.0 | color of the light, learned | under 1 ms, but needs pictures of our sensor with a grey card | grey world, as now, until colors bother us |

Networks, 2020 to 2026. We have no NPU. An Adreno 418 at 180 MHz and four A53 at about 600 MHz give perhaps 4 to 8 billion
multiplications a second (estimate), so a still may cost at most about 10 billion, a preview 0.3.

| | says it needs | licence of the code |
|---|---|---|
| [PMRID](https://arxiv.org/abs/2010.06935) 2020 | 70 ms a megapixel on a Snapdragon 855; noise scaled so that one small network does every gain | [Apache 2.0](https://github.com/MegEngine/PMRID) |
| [MFDNet](https://arxiv.org/abs/2211.04687) 2022 | about 20 ms at 720p on an iPhone 11's NPU | "will be released" |
| [Burst denoising in steps](https://arxiv.org/abs/2205.04721) 2022 | 1 to 2 M numbers; aligns with plain tiles, says a network is not needed for that | not looked up |
| [NTIRE 2025 burst HDR](https://arxiv.org/html/2505.12089v1) | winner 29 M numbers, 7 s on an H100; smallest 1.7 M, 346 G operations | not told |
| [FastSHADE](https://arxiv.org/abs/2604.10275) 2026 | under 50 ms on an Adreno 840 | not told |
| [Mobile AI 2026 student](https://arxiv.org/abs/2605.03680) | 2 M numbers, 14 G at full HD, 34 to 46 ms on 2025's NPUs | not told |
| [Samsung, CVPR 2026](https://lumen-cvpr26.github.io/raw-to-raw-extreme-low-light-enhancement/) | 4K raw video in under 13 ms, on an NPU | none |
| [EdgeRAW-LiteUNet](https://github.com/qinyue1-RGB/EdgeRAW-LiteUNet) 2026 | 0.37 M numbers, 0.92 G for 4 x 256 x 256: 11 G for our picture | MIT |

None for the preview. For a still the last one's size would be a second or two after the average, and would have to be trained on our
noise. Average first; ask again when that stands.

## The motion sensors

**Turning counts, moving hardly.** The rear lens is 4.67 mm long, that is 1506 pixels of 3.1 um (after 2 x 2 binning; a cell is 2 x 2 of those).

    turning 1 deg/s                    26 pixels a second, 0.9 in one picture of 33 ms
    moving 5 mm/s, 1.5 m away           5 pixels a second, 0.2 in one picture
    gyro off by 0.05 deg/s             0.7 pixels after half a second: good
    gyro off by 3 deg/s, uncalibrated  2.6 pixels in every picture: useless (the chip may be that far off)
    gyro and camera 5 ms apart         0.7 pixels while turning 5 deg/s

**Accelerometer.** To get a way from it, gravity must be taken away and the rest summed twice. Wrong about "down" by 0.1 degrees
is 17 mm/s2: 8.5 mm after a second, 13 pixels for something 1 m away. The speed at the start and the distance of the scene are not known either.
Good for which side is up, and for waiting until the jolt of the tap is over.

**Rolling shutter.** Rear: 1520 lines in 5.5 ms, at 5 deg/s 0.7 pixels from top to bottom. Tiles take care of it. Front: about 16 ms, three times as
much, still nothing to correct for a face. Its focal length is in no source we found.

**What our driver gives** (`forth/sensors.fth`): a BMI160 behind a small processor (nanohub). GYRO asks for 50 a second and keeps
only the latest; the times in each message are read past; the zero is only found by AT-REST; asking can wait through ten tries.
**Missing:** 200 a second (the chip's driver goes to 400), a ring of the last 256 with their times, a zero that
learns whenever the phone lies still, and the camera's time on the same clock. For the last the hub has a sensor of its own:
[Android's list](https://android.googlesource.com/device/lge/bullhead/) calls it Sensors Sync, the camera's frame pulse goes into the hub, which
notes the time. Untested. Else TICKS when the VFE says a picture starts.

## Preview

    picture, raw 12 bits (front: 10)                                  core 0 waits for it, all take strips (CLAIM)
      | UNPACK    4 planes, linear, black gone, negative noise stays
      |--> small grey picture --> SHIFT?  48 tiles --> one shift and turn   (first guess: last one; later the gyro)
      v                                                   |
    BRING         bilinear, onto the grid of the history <+
      v
    TRUST         5 x 5 sum of squares against noise (gain, brightness) --> 0..1
      v
    history = history + (new - history) / count;  count = trust * count + 1, up to 16, a cell
      v
    LOOK          white, color matrix, curve: 8 bits
      v
    GPU           enlarges, and places it so that the picture follows the hand

The history stays where it is and the new picture moves, else it would be blurred again each time. When the
view has gone an eighth of a picture away, or fewer than half the tiles agree, start again from the new one.

Operations, from C with NEON intrinsics compiled and counted (vector ones, for 8 cells): UNPACK 28, BRING 78, TRUST and history 61. A core
does about 570 million a second (on the phone: LEARN-LINE, 84 for 16 pixels, 11.2 ms; at the 600 MHz it runs at). With LOOK that is 25
million a picture: 45 ms, with slow memory 55. The rear camera's CELLS today, counted the same way: 26 ms. Four cores: about 15 ms, if memory
keeps up, which only a try will show. Front: 640 x 480 cells, 0.4 of that.

## Still

    finger --> wait 0.1 s --> gyro: how steady? --> light, gain, white FIXED, 8 pictures
      |
    KEEP-RAW      copy each at once, 4.7 MB; the camera only has two places                  core 0 + 1
      v
    SHARPEST      of the first three is the reference
      v
    TILES         16 x 16 cells, 3 sizes, +-4; then a parabola for parts of a cell            4 cores, 0.1 s; a third with gyro
      v
    MERGE         BRING and TRUST as above, by strips of 16 lines; the sums stay in the cache  4 cores, 0.1 s
      v
    FINISH        demosaic (Malvar), white, matrix, local curve, a little sharpening          4 cores, 0.1 s
      v
    screen        "keep / away". Until then only in memory; away and FORGET-ALL overwrite it

## Memory and numbers

    16000000..17000000   rear camera as now: two raw pictures, averages at A00000
    14000000..14800000   front camera as now
    17000000..195A0000   8 raw pictures of 3080 x 1520           37.5 MB
    195A0000..19C00000   the merged picture, 4 planes of 16 bits    6.2 MB
    19C00000..1A000000   tiles, grid, small pictures              4 MB
    1A000000             the modem's, not ours

From DESIGN.md's list 17000000..1A000000 is free. Compare it with the reserved places of the stock device tree before the first write. The preview's
history (4 planes and a count, 7 MB) uses the place of the raw pictures; a still ends the preview's history anyway.

- A cell: 16 bits with sign, 32768 is full light, black at 0. Never clip below 0 before the average: dark places would turn bright and purple.
- Noise: variance = a * light + b, a and b by gain; from the sensor's published numbers, then from two pictures of a wall.
- Shift: 1/16 cells, 16 bits. Turn: as a shift that grows along the lines.
- Trust: 15 bits. Mean of the still: sum of trust * (picture - reference), 32 bits, then one division by table.
- Colors: the front sends blue first, the rear red; the first 24 pixels of a rear line are dark. Only LOOK and UNPACK know that.

## Steps

Each is seen on the screen alone, and can be switched off with a variable.

1. **UNPACK, history linear, TRUST over 5 x 5.** No moving yet. Visible: dark places quiet, no trails behind a hand. 60 lines.
2. **SHIFT? and BRING.** Visible: the picture stays sharp and quiet while the hand shakes. 90 lines.
3. **Strips on four cores.** Visible: pictures a second. 20 lines; first the globals of PAINT and ODD must go.
4. **STILL**: KEEP-RAW, SHARPEST, SHIFT?, MERGE, keep or away. 80 lines.
5. **Local curve**, for both. 60 lines.
6. **Gyro**: ring, times, zero; longer light for a steady hand (two, later three picture times), first guess for tiles. 80 lines.
7. TILES, 50 lines; demosaic and sharpening for the still, 40 lines.

About 480 lines with the hex, a file of its own (`forth/photo.fth`) that both cameras use. Tests: the same C numbers in a test with made pictures:
shift 3.5 cells, find it; a moved patch, trust 0; mean of noise stays at 0.

**Judging without seeing the picture.** PHOTO? prints numbers only: noise (variance between two pictures of a still scene, before and after),
sharpness (mean square of neighbor differences, less the noise), part trusted, depth of the history, shift found against shift from the gyro,
milliseconds of each step, heat. The rest is for the eye of whoever holds the phone: switch a step off and on.

## Risks

- **Memory speed.** All times are counted from code that fits the cache well. Try UNPACK + BRING on four cores first; if it is too slow, the preview uses three planes, or
  half the cells.
- Heat: cores pause at 55 C. The preview must be able to fall back to two cores.
- The simulation knows no lens shading, no hot pixels, no lines that flicker with the lamp. Lamps at 50 Hz: light in steps of 10 ms.
- The rear lens motor is off: what is out of focus stays so.
- Longer light than 33 ms makes pictures come slower; so only for stills.
