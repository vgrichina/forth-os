# E-ink on the Paperwhite 5: what we can control

Sources:
- Read-only looks at the device on 2026-12-22: sysfs, /proc, dmesg, eips strings, and a disassembly of eips kept off the repo.
- The kernel source in forth-os-kindle-bare/build/kernel-src, which is 4.9.77, the same as the device.
- berrry-os hosts/kindle/kindle.c.
- KOReader and FBInk, both GPL. Only facts are summarized here; no code is copied.

No ioctl was made for this note.

## The device

| Item | Value |
|---|---|
| Kernel | 4.9.77-lab126 |
| fb0 | hwtcon_v2 at 14000000; 1236x1648 visible, 1248 stride, 8 bpp, rotate 3 |
| Waveform | /proc/eink/waveform/human_version gives `400_B037_HL0C01_ED068KC5C1_TC` (from /mnt/wfm, type 4) |
| Temperature | /proc/hwtcon/temp reads `temp:25 temp_zone:8` (reading it is harmless) |
| Power chip | "fiti" e-ink PMIC on i2c; the driver owns its voltages |
| Tools | FBInk 1.25.0 is on the device (/mnt/us/libkh/bin/fbink). KOReader is not. |

### eips

Usage, from strings:
- `-w gc16|gl16|reagl|reagld|gck16|glkw16|du`
- `-f` full, partial by default
- `-W` wait for the end of a partial update
- `-d l=,w=,h=` fills a rectangle
- `-i` prints fb info, including waveform type and temperature

eips sends `_IOW('F',0x2E,96)` = 0x4060462E. When the ioctl fails it retries up to 6 times, 0.5 s apart. Its wait is 0xC008462F, WAIT_FOR_UPDATE_COMPLETE with { marker, collision_test }.

### What our two calls really do

- **`eips ""` and `eips -f ""`.** Both send `wave_mode=257` (AUTO); the log line says so. With AUTO the driver picks the waveform from the grey levels before and after:
  - Pure black and white comes out as DU (fast, no flash).
  - Up to 16 greys come out as GC16. A partial update turns that into GC16_PARTIAL, so only changed pixels flash.
  - More than 16 levels come out as GL16.
- **`-f`.** It makes the update FULL, so GC16 flashes the whole screen, and eips has no region argument. This is the blink at the "600 ms quiet, then redraw in true greys" step.
  - paper.fth sends that settle pass as wave 2, and wave 2 becomes `eips -f ""`.
  - It is a full-screen GC16 flash, even when only one row changed.

### Markers pile up while X is paused

dmesg filled with "Marker Store overflow" from about 01:17, when Xorg was stopped for the KUI run. The driver stores every finished marker for the reader of WAIT_FOR_ANY_UPDATE_COMPLETE, and that reader is evidently in the paused X side. When the store is full it drops entries and warns; the warning is harmless. A direct backend that waits on its own markers does not add to the store any faster than eips already does.

## The update ioctl, 32-bit ARM

`MXCFB_SEND_UPDATE = _IOW('F', 0x2E, struct mxcfb_update_data)` = **0x4060462E**, 96 bytes. The same layout appears in three places, and they agree:
- the kernel header include/linux/hwtcon_ioctl_cmd.h
- berrry's struct, which follows FBInk's mxcfb_update_data_mtk
- the stores eips makes before its ioctl

| Off | Size | Field | eips sends | paper.fth UPDATE |
|---|---|---|---|---|
| 00 | 4 | top | y | first row*46+16 |
| 04 | 4 | left | x | 16 |
| 08 | 4 | width | w | 1200 |
| 0C | 4 | height | h | rows*46 |
| 10 | 4 | waveform_mode | 257 (AUTO) for "" | 1 or 2 |
| 14 | 4 | update_mode | 0 partial / 1 full | 0 / 1 |
| 18 | 4 | update_marker | counter | MARKER, from 1 up |
| 1C | 4 | temp | 0x1000 TEMP_USE_AMBIENT | 0x1000 |
| 20 | 4 | flags | 0, or bit 0 (inversion) with -v | 0 |
| 24 | 4 | dither_mode | 0 | 0 |
| 28 | 4 | quant_bit | 0 | 0 |
| 2C | 28 | alt_buffer_data {phys_addr, width, height, rect} | 0 | 0 |
| 48 | 8 | swipe_data {direction, steps} | 0 | 0 |
| 50 | 4 | hist_bw_waveform_mode | 1 (DU) | 1 |
| 54 | 4 | hist_gray_waveform_mode | 2 (GC16) | 2 |
| 58 | 4 | ts_pxp | 0 | 0 |
| 5C | 4 | ts_epdc | 0 | 0 |

So paper.fth's HWTCON word (4060462E with UPDATE) matches eips byte for byte, apart from the waveform. Region coordinates are in the rotated (logical) 1236x1648 space; the driver rotates them itself.

### Waveform numbers

| Mode | Number | Notes |
|---|---|---|
| INIT | 0 | |
| DU | 1 | |
| GC16 | 2 | |
| GL16 | 3 | |
| GLR16 / REAGL | 4 | |
| GLD16 / REAGLD | 5 | |
| A2 | 6 | |
| DU4 | 7 | |
| GCK16 | 8 | night |
| GLKW16 | 9 | night |
| GC16_PARTIAL | 10 | |
| GCK16_PARTIAL | 11 | |
| DUNM | 12 | |
| P2SW | 13 | |
| AUTO | 257 | |

Update modes are PARTIAL 0 and FULL 1.

### Flags

| Flag | Value |
|---|---|
| ENABLE_INVERSION | 0x1 |
| FORCE_MONOCHROME | 0x2 |
| USE_ALT_BUFFER | 0x100 |
| TEST_COLLISION | 0x200 |
| GROUP_UPDATE | 0x400 |
| DITHERING_Y1 | 0x2000 |
| DITHERING_Y4 | 0x4000 |
| USE_REGAL | 0x8000 |
| ENABLE_SWIPE | 0x10000 |

### Other ioctls ('F')

| ioctl | Number |
|---|---|
| WAIT_FOR_UPDATE_COMPLETE | 0x2F, IOWR, {marker, collision_test} |
| WAIT_FOR_UPDATE_SUBMISSION | 0x37 |
| GET_TEMPERATURE | 0x38 |
| SET_TEMPERATURE | 0x2C |
| GET_WAVEFORM_TYPE | 0x39 |
| SET_UPDATE_SCHEME | 0x32 |

Also in the driver: SET_PAUSE and SET_RESUME, nightmode, halftone, and WAIT_FOR_ANY.

### What the driver checks (hwtcon_fb.c, hwtcon_core.c)

- **Ignored requests.** A request is dropped, returning 0, while the fb is blanked or ignore_request is set.
- **update_mode** must be 0 or 1.
- **Region.** After rotation it must lie inside the panel. A zero or negative size logs and dumps a stack, and then fails the containment check.
- **Waveform.** It must be one of the values above. Night mode rewrites GC16 to GCK16 and DU to DUNM. A non-full GC16 becomes GC16_PARTIAL.
- **Swipe.** It is checked only with the flag set. KOReader notes that the MTK driver crashes on a region smaller than the step count, so never set ENABLE_SWIPE.
- **Not checked:** the marker value, alt_buffer_data when USE_ALT_BUFFER is set, and temp.
  - alt_buffer_data names a physical address, so never set USE_ALT_BUFFER.
  - FBInk warns that marker 0 "may hang the kernel".
- **Waiting.** WAIT_FOR_UPDATE_COMPLETE times out after 5000 ms and returns 0 even then. An unknown marker returns at once.

## Why the berrry-os attempt likely hung

What berrry sent:
- A correctly sized struct, with markers from 1, temp AMBIENT, and hist 1/2.
- One update per dirty region, several per frame, with no waits.
- A2 (6) for small partial regions and DU (1) for larger ones, with flags 0.
- Content it had drawn through a cached mmap.

The device then left the network and USB did not come back. There is no log, so the cause is not known. Candidates, most likely first:
1. **A2 on grey content without FORCE_MONOCHROME.** FBInk sets FORCE_MONOCHROME for A2, and KOReader sets it for DU. FBInk notes that A2 needs pure black and white. The driver also has extra scaling paths for DU and A2.
2. **A burst of updates with no waits.** They raced the X server's own updates on the same LUTs, with markers never collected.
3. **Its regions had no clamp,** so an empty or odd rectangle could reach the dump_stack path. That path should fail cleanly, but its rotation code is the least tested.

A size mismatch is ruled out: it would have failed cleanly with ENOTTY.

## A safe first direct call

Not done yet; it needs the user's OK and the user present to hold power for a hard reboot.

1. **Before.**
   - X is paused as in kindle.sh, so nothing else draws.
   - Save the dmesg tail and /proc/hwtcon/temp.
   - Keep a recovery shell open.
   - Run `eips ""` once to show the panel answers.
2. **Content.** Pure 0x00 and 0xFF only, written to fb0 with pwrite as now, in the target rectangle.
3. **The struct.** Built by paper.fth's UPDATE and recorded to a file first (RECORD, as the emulator test does), then checked byte for byte against this table:
   - top 16, left 16, width 64, height 64, the smallest real rectangle, inside the panel and away from the edges
   - waveform 1 (DU), update_mode 0
   - marker 1 or higher
   - temp 0x1000
   - flags 0x2 (FORCE_MONOCHROME, as KOReader does for DU)
   - hist 1/2, everything else 0
4. **One call.** One ioctl from a forked child. The parent waits at most 10 s for the child. Then one WAIT_FOR_UPDATE_COMPLETE on that marker, which ends by itself after 5 s.
5. **After.**
   - The dmesg diff, looking for HWTCON ERR.
   - `eips ""` still works.
   - The user sees a 64-pixel black square.
6. **If it hangs:**
   - From the recovery shell: dmesg, then `eips -f ""`, then the watcher restore.
   - If the shell or USB is gone, the user holds power for about 40 s (hard reboot). Storage is untouched, so it boots normally.
7. **Then widen one step at a time:**
   - a text-row-wide DU
   - a GC16 partial (wave 2, mode 0) on grey content
   - GL16 or REAGL (4) for grey settles
   - a full GC16 flash last
   - A2 only after DU has been fine for a while, and only with FORCE_MONOCHROME on pure black and white.

## Proposed update policy, once direct calls are proven

| Situation | Waveform | Mode | Area |
|---|---|---|---|
| Typing, cursor, key press, pen | DU (1), content forced to black and white | partial | changed rows or cells only |
| Settling greys after typing stops (~600 ms) | GL16 (3) or REAGL (4) | partial, or full for REAGL, as KOReader does | those rows only, no whole-screen flash |
| New page or panel switch with greys | GC16 (2) | partial, which becomes GC16_PARTIAL | the region |
| Anti-ghost clean | GC16 (2) | full (flash) | whole screen, every N page changes (N about 6) or on demand |
| Images, photos | GC16 full | full | the image rectangle |
| Fast animation (KUI Speed, pen drag) | A2 (6) + FORCE_MONOCHROME | partial | small rectangles, followed by a GC16 clean |

- Wait for completion of the previous marker before any flash, and after a flash, as KOReader does. Otherwise send without waiting, so the driver merges.
- Never set alt buffer, swipe or test collision. Never use marker 0. Never change temperature, voltages or night mode.

Until then the eips path stays as it is. The settle pass could avoid the whole-screen flash by sending it as wave 1 (`eips ""`): AUTO then picks GC16_PARTIAL for grey content, which flashes only changed pixels. That needs no new eips flags and is the cheapest fix for the blink.
