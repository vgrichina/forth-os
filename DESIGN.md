# forth-os

A toy Forth OS. The bootloader is a tiny VM with no drivers; everything
else is Forth.

    vm/x86.hex       boot + VM, as commented hex         per platform
    vm/arm64.hex     the same for 64-bit ARM
    forth/core.fth   dictionary, compiler, interpreter   portable
    forth/boot.fth     CODE and what it needs             compiled at boot, as are:
    forth/lang.fth     rest of the language
    forth/console.fth  input, Ctrl-C, REPL
    forth/fat.fth      FAT16/FAT32, long names
    forth/x86.fth      PC: machine code words
    forth/text.fth     80 x 25 text screen
    forth/pc.fth       PC: keyboard, serial
    forth/guard.fth    PC: CPU faults, read-only core
    forth/ide.fth      PC: ATA disk
    forth/arm64.fth    ARM: machine code words
    forth/virt.fth     ARM: devices of QEMU's virt board
    forth/trap.fth     ARM: MMU, timer, CPU faults
    forth/phone.fth    Nexus 5X: reset, power chip, display
    forth/glass.fth    Nexus 5X: text on the display, buttons
    forth/usb.fth      Nexus 5X: serial line over USB
    forth/touch.fth    Nexus 5X: touch screen
    forth/keys.fth     Nexus 5X: keyboard on it
    forth/source.fth   keeps the source of every word      portable
    forth/stitch.fth   compiles : words to machine code    portable
    forth/stitch64.fth ARM: its pieces, loaded before it
    forth/stitch86.fth PC: the same
    forth/native.fth   ARM: an older, larger compiler; the system does not use it
    forth/load.fth     Nexus 5X: loads Doom from the boot image
    forth/parts.fth    Nexus 5X: loads the drivers; one that fails is left out, see SAFE-MODE.md
    forth/show.fth     Nexus 5X: start, and a demo
    forth/font.fth     PC letters, for screens that have none
    doom/              Doom in Forth, see doom/PLAN.md
    disk/              the demo VFAT drive
    disk/sys/init.fth  runs at boot, loads the rest of sys
    disk/sys/nc.fth    the commander
    disk/sys/see.fth   decompiler
    disk/sys/keep.fth  SAVE-CHANGES, and finds the files of words for source.fth
    disk/sys/write.fth   WRITE and RM files
    disk/sys/cp.fth      CP and MV, also F5 and F6 in the commander
    disk/sys/sound.fth   AC97 sound card and PC speaker
    disk/sys/mod.fth     MOD player and pattern editor, run by tracker.fth
    disk/sys/ray.fth     ray tracer and its scene words, used by orbs.fth
    disk/sys/save.fth    SAVE the running system
    disk/sys/claude.fth  talk to Claude Code on the host
    tools/hex.sh       strips comments from the hex
    tools/cross.js     core.fth + boot text -> forth.img
    tools/claude.js    host end of claude.fth
    tools/getwad.sh    fetches the shareware WAD
    tools/get.js       fetches files from the phone's disk over USB, as send.js puts them there
    tools/port.js      the phone's USB line, locked for one of these tools at a time
    tools/disk.js      copies files into disk.img while the box is off
    tools/ramdisk.js   the WAD and doom/ in one file
    tools/bootimg.js   wraps the Nexus 5X test as an Android boot image

    ./run.sh           boot from disk.img, made from disk/ the first time
    ./run.sh folder    boot from a host folder; changes are lost on exit
    ./run.sh -doom     put Doom on disk.img first
    ./test.sh          REPL over serial, and key events checked on screen

Needs: sh, xxd, node, qemu-system-i386, and qemu-system-aarch64 for ARM.

## Boot

    QEMU/GRUB -> VM copies forth.img to 2 MB -> core evaluates boot.fth
              and the files after it
              -> Esc pressed, or no disk: REPL, with nothing but the ROM
              -> sys/system.img if there is one: the saved system
              -> sys/init.fth -> commander -> REPL

Until console.fth installs its error handler, an error hangs silently. SRC and
>IN (offsets 108010 and 108020, physical 308010 and 308020) show where.

## What lives where

Only what is needed to read a disk is in the boot image. Its sources show up
as read-only files in C:\rom, which is made of real FAT directory entries
whose cluster number is an image offset with the top bit set. Everything else
is a regular file loaded by sys/init.fth, with no rebuild. If one fails to
load, the error names the line and you get the REPL.

## Saved systems

SAVE writes memory from 0 to HERE, then the page of variables, to
sys/system.img: the same format as forth.img, with RESUME as the start word. At boot the ROM reads it, copies it
over itself and jumps there. Words, variables and the sources in C:\rom are
as they were. Stacks, the screen, panels and other buffers start afresh.

The saved system holds its own copy of the ROM code and of everything from
sys, so changes to those files show only after RM sys/system.img.
Likewise, changes to disk/ on the host reach disk.img only when it is remade.

An image saved under an older kernel still boots, as that older system: it takes from the
new kernel only the VM (so vm/x86.hex must keep its addresses) and BECOME. Machine code
is in the dictionary, so it is saved like the rest.

To recover, press Esc at boot. Then INCLUDE sys/init.fth loads the normal
system, where RM or a new SAVE deals with the bad image.

## Claude

CLAUDE draw a tree sends the line out of COM2. run.sh connects that to
tools/claude.js, which runs the claude command on the host and prints its
answer in the box. Claude has one tool, which runs code in the live
REPL and returns its output; .SCREEN is a word it can use there to read the
display. It has no tools for the host. It uses the host's Claude login, and
any program in the box can write to COM2.

## Ctrl-C

The only interrupt is the timer. Its handler patches the first two bytes of
the VM's next, so that the VM calls the Forth word TICK once between two
words, wherever it is. If the program has not asked for input lately, TICK
reads the devices into a ring buffer and looks for Ctrl-C. BREAK then throws,
like any error: to the REPL, the commander, or Claude's tool.

SAFELY runs a word that must not be cut short, such as a file write: BREAK
waits for it. A machine code loop, or code that catches and ignores the
throw, still needs a reset.

CPU faults are caught the same way and become the error `CPU fault`.

## The read-only core

init.fth ends with SEAL, which makes everything up to HERE read-only: the
ROM words, their sources and sys. A write there is an error that names the
address, `CPU fault: write to 417`, and nothing is changed. The VM and the page
tables are read-only too. Words defined later go on fresh pages that can be
written, so programs work as before.

That is why variables are not next to their words. Before SEAL, VARIABLE and
BUFFER ( n -- name ) take room in the page at 108000; CREATE ... ALLOT is for
data that stays as it is. After SEAL, all of them use the dictionary.

Each stack ends in a missing page, so one that runs away is the error `Stack
overflow`. With no stack left to report on, the CPU switches to a spare one
through a task gate.

To patch the core on purpose: DI UNGUARD, the writes, then GUARD EI. With Esc
at boot, SEAL runs before sys is loaded, so only the ROM is protected.

Not protected: variables, buffers, stacks, the GDT, a program's own words, and
anything against machine code that turns protection off.

## Code format

Cells are 32-bit offsets from the image base. A cell below 64 is an opcode,
anything else is the offset of a word to call. Opcode n is the 16-byte slot
at ops + 16n. There are 24, only what core.fth needs.

NATIVE runs the machine code that follows it. Every other primitive is a
CODE word built on this in boot.fth.

## Memory, as offsets from the base

    0        header
    40       core, boot text, then HERE growing up; read-only up to SEALED
    E0000    missing page: the data stack is full
    F0000    data stack, growing down
    F1000    missing page: the return stack is full
    100000   return stack, growing down
    108000   system variables, then those made before SEAL
    10A000   GDT, task states
    110000   FAT sector, input events, file name, user screen and Claude code buffers
    120000   four places for tasks, 8000 each: two stacks, a missing page below each
    180000   tables of the native code compiler while it works
    1FE000   page tables
    200000   left panel, 300000 right panel
    400000   files and directories being read

## Programs

Enter on a .fth file evaluates it on a clear screen, starting in DECIMAL.
Errors return to the commander, and the program's words are forgotten when
it ends; INCLUDE path keeps them. Useful words: AT ATTR PUT PAGE KEY INKEY MS PIT. Ctrl-C
stops any program. EVENT gives raw scancodes; do not read ports 60 and 64.

Numbers are looked up as words first, so do not name a word CD or ADD while
using hex.

## Porting

Write vm/<cpu>.hex with the same 24 opcodes, that CPU's CODE words and
drivers for its console and disk. build.sh lists the files that make up
each system.

On Kindle, DIRECT is the default display backend, with automatic fallback to FBINK and then EIPS if FBINK is missing.

## ARM

A REPL over serial on QEMU's virt board, with Ctrl-C and CPU faults as errors:

    ./build.sh
    qemu-system-aarch64 -M virt -cpu cortex-a53 -nographic -kernel build/virt.img

The VM starts with a Linux arm64 Image header and has forth64.img behind it in
the same file, so there is nothing to copy. The cells are still 32 bits, so the
image format is the same. Offset 1C holds the address of the device tree,
which nothing uses yet. CODE ends by flushing the new word out of the data
cache, which x86 does not need.

The interrupt does not patch next, as it does on x86. Primitives jump to next
through X25, and the handler points that at DETOUR.

Missing on this board: disk, files, screen, commander, SAVE. The phone has a read-only core and missing pages below
the stacks, too (pages.fth); there only the VM, core.fth's words and the boot text are protected. Words that change the
core on purpose write with CORE!. A fault says in which word it was and who called that.

The phone's memory, where it differs from the PC's, as offsets from the base:

    1FD000   page tables
    200000   panels of the commander
    400000   files being read, Doom, Quake, up to 29FFFFF; 297F000 says that the disk has moved
    2A00000  Wi-Fi, 2B00000 Bluetooth, 2C00000 the hardware page, 1 MB each
    2D00000  the dictionary once the disk part is loaded, 6.5 MB
    337F000  the screen
    4000000  the browser, 8 MB, up to 47FFFFF; the disk's 64 MB are at physical 30000000
    4800000  scripts of a page, 32 MB, up to 67FFFFF; from 4F7F000 on the memory behind it is physical 2E000000
    1BF7F000 physical 1C000000, 32 MB: the 2D canvases of a page and the emoji (phone/web/scripts.fth)
    1DF7F000 physical 1E000000: translation table for the second GiB and page reference counts
    3FF7F000 physical 40000000 to 60000000: 512 MiB for isolated programs, see ISOLATION.md and inside.fth

If the dictionary is full, the word that does not fit is an error and gone again (room.fth, on all systems). A new place
for a dictionary needs a line in ROOMS there.

The browser is behind the screen because calls and addresses reach 128 MB, and because the stock kernel has ordinary
memory there: physical 4000000 to 5000000, between what the secure firmware takes for the GPU and what modem, sound and
the firmware itself have. ramdisk.fth maps 4000000 to 4A00000 of it. cores.fth, tasks.fth and
trap.fth know the place, too.

Behind the browser is the memory for JavaScript: machine code made from scripts, which calls our words, then their objects. The
other 6 MB up to 5000000 are not enough, and what follows is the firmware's. But the MMU can show other memory at those addresses, which we
never use: phone/web/scripts.fth puts the 26 MB from physical 2E000000 to 2FA00000 at 5000000. So PHYS is wrong there, and no device may be told such
an address. Pages without scripts do not touch it. Not more: at 6A00000 rpm.fth shows the RPM's shared memory, and once
the canvases were shown there too; their pixels went over the RPM's mail and the phone restarted at once, with no fault and no
note (found by a reset, 2026-12-22). So scripts.fth's SHOW-AT takes no address that shows something else, and no memory that
the device tree keeps (NOT-OURS).

## Native code

After NATIVE-ON, `: name ... ;` ends by making machine code of the new word's cells, 10 to
50 times as fast. NATIVE-OFF goes back; a program should do that at its end. Both kinds call
each other freely. FAST name translates a word that exists.

    cells .. EXIT | FEEDF00D | address of cells | xt: NATIVE | machine code

stitch.fth pastes the code of the cells one after another: the VM's opcodes and CODE words
without their last jump, short words in place of a call, and pieces from the table of the
CPU. After each piece the stacks are as the VM has them. Jumps and calls are relative, but
a piece does not know how far its target is, so they are filled in at the end. Three tricks:

- A constant goes into the instruction after it, if there is a #PIECE for that.
- A push and a pop soon after become a move between registers.
- A comparison before IF, WHILE or UNTIL makes no flag, only the jump.

`PIECE name hex ;` and `#PIECE name hex ;` add pieces, as doom/doom.fth does for its own
words. They go when the words of their program are forgotten. The differences:

- A native word may not take its caller's return address off with R>.
- A CONSTANT's value is built in, and so is the code of a CODE word.
- Ctrl-C and TICK come at the head of loops, not between any two words: ARM looks at W27,
  x86 at the first byte of next, both set by the timer.

QEMU's x86 translates a page of code again after each write to that page, so code next to
variables is many times slower. On the PC code therefore has pages of its own, in rooms of
8 KB or more inside the dictionary, below HERE: SAVE, SEAL and forgetting work as ever, and
nothing else in memory has to make way. While it compiles it uses 180000 to 1FE000.

test/native.js runs the same words both ways, on both CPUs, and compares.

## Nexus 5X

    fastboot boot build/phone.img

loads it to RAM and starts it; nothing is flashed. The text console is on the
phone held sideways, top to the left. The computer sees a serial port:

    screen /dev/cu.usbmodemFORTH1       (on a Mac; leave with Ctrl-A K)

BYE or the power button restarts the phone. So does a minute in which no
computer has set up the USB device; a volume button starts that minute again.
SHOW is a demo. test/phone.js runs the same kernel in QEMU, with plain RAM in
place of the phone's registers, and plays the USB controller and the computer.

usb.fth drives the DWC3 controller by polling, as a CDC ACM device. It relies
on the bootloader having set up the clocks and the analog part for fastboot,
and only resets the logic. Its buffers are in uncached memory behind the
picture. Output is kept, the last 4 KB of it, until a program opens the port.

phone.fth first leaves the note in the power chip that `adb reboot bootloader`
leaves, and has the power chip do a full reset, so any reset, even by a crash,
should end in the bootloader, ready for the next try. To get Android back, choose Start there.

Programs write to an 80 x 25 text screen in RAM, as on the PC. FRAME, called
by the timer and while waiting for a key, draws the cells that changed. The
panel has its own memory, so it then tells the display processor to send a
picture. phone.fth asks that processor which buffer it reads.

The MMU goes on at the end of phone.fth, as all memory is slow until then.
MAP lets the CPU see only the RAM below the screen buffer, the screen and the
devices. The secure firmware owns parts of the rest.

From Google's kernel source for the phone (kernel/msm, branch
android-msm-bullhead-3.10-oreo-m4): screen buffer 3400000, 1080 x 1920, command
mode panel, display registers FD900000, watchdog F9017000, PS_HOLD FC4AB000,
interrupt controller F9000000, power chip bus FC4CF000, its restart note 88F,
timer 19.2 MHz, board ids. From Google's prebuilt kernel (device/lge/bullhead-
kernel): gzip, then six device trees. From Qualcomm's LK bootloader for the
MSM8994: pipe setup, flush bits, power chip commands, device tree matching,
entry in EL1.

Eight CPU faults without a KEY in between restart the phone, as then the message is
probably what fails.

## Doom

    tools/getwad.sh && ./build.sh
    fastboot boot build/doom.img

The kernel is the phone's plus load.fth. The ramdisk has the WAD and behind it the
sources, which are compiled to machine code at each start; load.fth has a hash table for
FIND, without which loading takes seconds. This bootloader puts
it at 2A00000, whatever the image's header says, so SOURCES looks for the WAD's first
word. It has to end before the screen memory at 3400000.

main.fth runs TIC 35 times a second, DRAW after it, then shows SCREEN#.
The original's 320 x 200 pixels were shown 4 wide and 3 high, so each is 1.2 times as high as wide.
Without the GPU one column makes 4 or 5 rows of the panel, as the phone is held sideways: 1333 x
1000 pixels. Only columns that changed are written. On the PC 200 rows go onto 480 lines.

On the phone a row of SCREEN# has 448 bytes (SCREENW, in arm64.fth; 320 in x86.fth): the pictures
of the original are in the middle, MARGIN from the edge, and the view goes on at both sides, at
the same scale, so it shows more and stretches nothing. With the GPU the panel shows 427 of them.
Typed while it runs: WIDE is that, NARROW the original's 320 with black beside it, STRETCHED 320 over the
whole panel. SIDES! says how many columns nobody sees; they are not drawn.

SEND waits for the panel's refresh, so a picture takes 15 to 30 ms to get there. One that is
started before the last is done moves the whole picture. So SENDING? asks the display
processor, and nobody draws or sends until then. With all in motion that makes 30 pictures a
second, every other refresh; the game itself keeps its 35 tics.

The left half is a stick that starts where the finger goes down; for menus it is the
arrow keys. The right half fires and is Enter; its margin has Menu, Weapon, Use and Fire.
Over USB: arrows or w a s d, comma and full stop for sideways, f or / fire, space or e
use, 1 to 7 and Tab weapons, Esc, Enter. A terminal does not tell when a key goes up, so
each acts for 0.16 s. i prints the speed. Ctrl-C ends it, and PLAY goes on.

    200000   SCREEN#, 220000 scratch      400000   Doom's words
    800000   ALLOC, up to 1C00000         297F000  the ramdisk, as an offset

test/doom.js plays it in QEMU. test/doomgpu.js plays the GPU for gpudoom.fth: it draws what the
commands in the ring say, and checks the proportions.

On the PC:

    tools/getwad.sh && ./run.sh         a new disk.img gets /doom too
    tools/getwad.sh && ./run.sh -doom   an existing one; its other files stay as they are

Then run /doom/doom.fth. Loading takes about 3 seconds. A system saved before stitch.fth
existed runs it threaded, which is slow: RM sys/system.img first.
On the PC 400000 to 2380000 are in use, with the WAD at 1F7F000; sound.fth has its
buffers behind that, at 2400000, so it needs 40 MB. test/doompc.js tests all this.

## The phone's storage, sensors, GPU and Wi-Fi

These drivers are not in the images yet. With build/phone.img running, send them over USB:

    node tools/phone.js lock ME
    node tools/phone.js run ME HEX forth/rpm.fth forth/sensors.fth BALL
    node tools/phone.js unlock ME

For storage the files are emmc, ext4, files; for the GPU rpm, emmc, ext4, files, gpu, then
CUBE-DEMO. An image that has them built in must say `0 VP !` before the first one, so that
their buffers go in the dictionary: the system area is small and the CPU's vectors are behind it.

rpm.fth asks the RPM, a processor that owns the regulators and shared clocks, for power.

**Storage, read only.** emmc.fth drives the flash chip's SDHCI controller, about 90 MB a second.
All commands go through MMC, which knows none that writes or erases. ext4.fth and files.fth read
ext4 and FAT partitions by name, so that drivers can use the firmware of the installed Android:

    S" vendor/firmware/a420_pm4.fw" 1000000 100000 LOAD-FILE .     bytes read, or -1

A path can also start with `PARTUUID=` and the GPT partition GUID, or `UUID=` and
the ext4 filesystem UUID. Use the canonical 8-4-4-4-12 hex spelling, in either case.
These selectors survive a label change or a change of partition slot. Filesystem UUID
lookup probes partition superblocks and rejects duplicate matches.

    DISK-GUID TYPE CR
    S" vendor" EXT4-UUID TYPE CR
    S" PARTUUID=00112233-4455-6677-8899-aabbccddeeff/media/sample/data.bin" FILE-SIZE .

`GPT-COUNT` counts slots. `GPT-ENTRY` takes a zero-based slot and returns its entry
address or zero for an unused or missing slot. Pass a valid entry to `PART-TYPE`,
`PART-GUID` or `PART-SPAN`. Copy identifier text before asking for another ID.
Entries remain valid until the next table read.

With a known drive size, call `GPT-LOAD ( sectors -- ok? )` to validate the primary
table and try the backup on validation failure. Ordinary path lookup loads the
primary table on demand. Reload when replacing media behind the same drive word.
The reader accepts 512-byte sectors, up to 128 entries of 128 bytes and 32-bit
sector addresses. Run `node test/gpt.js` with Node 22+ and mke2fs on PATH.

tools/pull.js copies partitions to the computer, with a checksum for each piece. FAT32, 64-bit
ext4 and files in very many pieces are untested.

**Sensors.** They hang on an STM32 with Google's nanohub firmware, which we only talk to, over
four wires moved by hand. ACCEL gives thousandths of g, GYRO of a degree a second (after AT-REST),
PRESSURE Pa, WARMTH thousandths of a degree C, NEARBY mm, also COMPASS LIGHT FACING. Axes as in
Android: phone upright, x right, y up, z out of the screen. Not corrected: the offsets Android
keeps for each phone. LIGHT has only ever said 0, and the axes were not yet checked by tilting.

**GPU.** An Adreno 418, at 180 MHz. Its microcode comes from the phone's storage, and the secure
firmware sets up its memory unit on request. After that 3C00000 to 4000000 belongs to the
firmware until the next reset and must never be mapped. A picture is: CLEAR; MATRIX, COLORED or
TEXTURE, TRIANGLES, as often as needed; NEXT-SHOWN; all in a word that OWN runs, after GPU-OPEN.
The display reads one picture while the GPU draws the other. CUBE-DEMO makes 60 a second.
gpudoom.fth, loaded after doom/main.fth, has the GPU look up Doom's colors and enlarge it.

For big scenes gpu.fth also has corners of floats (MESH, BATCH with 32-bit indices), images
with smaller levels (IMAGE, LEVEL, PIXELS!, INKED), the shaders LIGHTMAPPED, SHADED and PLAIN,
and DEPTH, HOLES, BLEND, BACKS, DEPTHS, WINDOW, PLACE and TINT; quake/PLAN.md lists them. The GPU
draws straight to RAM, without tiles, the depth buffer too: 32000 triangles over the whole panel
take 6.5 ms. Physical memory: pictures 10000000, depth 11000000 (neither mapped for the CPU),
commands and things for one picture 11800000, images and meshes 12000000 to 14000000, textures and
buffers of WebGL 2A000000 to 2E000000. The table of what the GPU may see lies in the last 20 KB of its
megabyte at 3B00000, which the table itself leaves out: no command or shader can widen it. Load it
after NATIVE-ON, which makes the CPU part 5 times as fast.

**Wi-Fi.** A QCA6174 on PCIe. Load, in this order, native, then after NATIVE-ON rpm, emmc, ext4,
files, pcie, wifi, wpa, wlan, net, and type WIFI on the phone: it lists the networks, asks for a
number and a password, and gets an address. The password shows as stars and never goes over USB.
pcie.fth turns the port on; wifi.fth starts the chip with the firmware of the installed Android
and scans; wlan.fth joins; wpa.fth has the key arithmetic; net.fth has ARP, DHCP, ping, DNS and
one TCP connection, as a client. The chip encrypts, the four messages about keys are ours.
Limits: open networks, or WPA2 with a password and AES; rates up to 54 Mbit/s; the link to
the chip comes up once per boot, the chip itself can be started again. While joined, call WLAN-DO often, also
while waiting for a key: else the access point drops us within 30 seconds and the firmware crashes within a
minute. /wifi.fth leaves the network when it ends, and joins again at its next start. Its buffers are at 3A40000 to 3AC0000. Source: Linux's ath10k.

From the same kernel source, Mesa's freedreno (registers of the a4xx) and Google's contexthub.

### Speaker, microphones and motor

`sound64.fth` plays 16-bit samples: stream -> COPP -> port 4000 of the audio processor (ADSP) ->
SLIMbus channel 90 -> codec (WCD9330) -> its amplifier. `adsp.fth` starts the ADSP with the
firmware from the phone's own Android partition. Load rpm emmc ext4 files adsp sound64, then:

    SOUND-ON .  TUNE  SOUND-OFF
    5622 1 PCM-ON .   a u PCM   PCM-END      22050 Hz, mono

PCM copies into a ring of 8 pieces of 800 bytes and waits only when all are full. PCM-END waits until
all is heard. Things that cost us time:

- The ADSP resets the phone when it reads memory not opened to it: one call to the secure
  firmware (SMC 200020B for 15000000..15400000, once per boot) does that.
- The bus says yes to a channel connected to the wrong one of the codec's two addresses. The samples
  go to the codec's own, not to that of its ports.
- The interpolator's clock must run before the channel starts; else the port overflows and
  gives only zeros.
- The ADSP's message router sends five messages, asks for leave in the fifth and waits for the
  "go on" (RESUME_TX). Without it the third SOUND-ON got no bus.

Levels. Android plays at 0 dB digital and amplifier gain 04. We stay below: LOUD -10 (hex, -16 dB) and
GAIN 3C, seven steps under 04. TONE is half of full scale.
LOUD can not go above 0. SPEAKER-ON writes the stock limits of the amplifier and reads them back
before it switches on. The radio's last three ticks allow -14, -12 and -10 dB during playback
with amplifier settings 34, 24 and 1C respectively when the MP3 limiter is present. Stopping restores the system amplifier
setting and caps LOUD at -16 dB. Long-term speaker limits have not been measured.

Microphone 1 measured these half-scale sine tones at -10 dB digital, over 160 ms.
The columns show STRENGTH at the fundamental, second and third harmonics.

    amp       750 Hz              1000 Hz
    3C        2424   7   57       3238  18   7
    34        2883  12   88       3837  25  17
    2C        3341  19  131       4528  43  40
    24        3940  29  186       5321  62  62

2C adds 2.8 to 2.9 dB over 3C. At 24 the third harmonic of 750 Hz reached
4.7% of the fundamental, so builds without the limiter stop at 2C. These ratios include the mic and room.

For MP3, the mono speaker COPP (1070D) runs the Qualcomm MBDRC v2 limiter. One
band, no sub-band compression, threshold 400 hex in Q12 (quarter scale), then
200 hex in Q8 (double gain). This keeps the output ceiling at half scale.
The two ADM commands configure and enable it before the stream opens. Either failure
closes the mapping and COPP. PCM and microphone streams keep topology 10312.
The packet format follows the Nexus 5X kernel's `include/sound/apr_audio-v2.h`.

The phone test fed five successive 200 ms steps of a 1 kHz sine through the
limiting COPP with the speaker at -23 dB, gain 3C. Microphone 1 measured STRENGTH
in 90 ms windows starting 95 ms into each step.

    input fraction       1/8   1/4   1/2   3/4   1/4
    quarter ceiling      233   457   455   461   415
    half ceiling         250   492   991   989   476

A second comparison in the same setup measured the effect of the makeup gain.

    input fraction       1/8   1/4   1/2   3/4   1/4
    half, unity          214   434   868   871   421
    quarter, double      429   860   859   859   784

This checks the limiter response at reduced output. It does not establish a
thermal limit. `node test/voice.js` checks the packets, buffer mapping and refusal paths.

`voice.fth` gives programs the microphone at 16 kHz: 207 weights, 69 dB down from 8 kHz on, DC removed, the gain found by
itself. `' WORD VOICE-ON`, then VOICE-DO calls WORD ( a n -- ) with 1024 samples at a time; SPEAK is the way back.
`phone/voice.fth` keeps notes with it as /notes/NOTEnn.WAV, 2:11 at most. The microphone is on only while it records.
`test/voice.js` plays the ADSP.

`mic.fth` hears whether it works: `3 MIC-ON .  1F4 RECORD .  0 1F4 LEVEL . .  370 0 1F4 STRENGTH .
MIC-OFF`, with the sound on. 1 is the microphone for calls, 3 the one for hands-free. Since the phone
lies among people, it records 5 seconds at most, only during a test, and gives out only a level and the
strength at our own tones; MIC-OFF overwrites the samples and checks that the microphone's power
and clock are off.

What microphone 1 heard at LOUD -10, GAIN 3C, phone on a table, in steps of a sample (silence: 0 to 1):

    Hz         349  415  440  523  659  698  830  880  1047 1319 1397
    strength     8   23   33   47  101  109  151  165   161  242  197

So the speaker is weak below 600 Hz. From 349 to 440 Hz our triangle waves are heard as much or more
by their third harmonic (17 to 23, at every note). 6 dB less LOUD gave 6.0 dB less. Microphone 3 hears the speaker about 15 dB
weaker at 880 Hz.

`buzz.fth` drives the vibration motor through the second power chip: `80 BUZZ`. It follows any
frequency but is strong only near 226 Hz, and it takes a new one only when it starts. On the table
the accelerometer moved by 181 mg at 204 Hz, 825 at 220, 2019 at 225 and 1476 at 228 (still: 18).
The speaker shakes it hardly at all. The motor reaches half its strength at the same moment as
a tone is heard that was ordered together with it: in four runs 0 to 2 ms apart.

`mix64.fth` mixes up to 8 sounds for games: SFX-ON, `a u volume channel SFX`, and MORE-SOUND once
for every picture. Its MIX takes the same voices as the PC's, so `disk/sys/mod.fth` plays through it
unchanged.

### The commander on the phone

`phone/build.sh` makes `build/nc.img`: all drivers, `fat.fth`, and a FAT16 disk of 64 MB in memory.
The bootloader has no room for such a disk, so `tools/ramfat.js` cuts off what is unused and splits
the rest: up to 9 MB come as the ramdisk (at 2A00000), the rest behind the kernel (at 881000).
`ramdisk.fth` puts both together at 30000000, and answers for the PC's clock chip. The disk has
`phone/`, with its own sys/init.fth, sys/sound.fth and sys/tap.fth, and from `disk/` what has no
x86 code. Changes are gone after a restart.

`nctap.fth` turns a finger into a key, TAP-KEY, for programs that have turned ECHO off; the commander
gets F1 and runs POINT, which finds the file under TAP-CELL.

### The sensor monitor

`phone/sensors.fth` shows every sensor and the battery until a tap. A sensor that fails only loses its line.
The gauge (`light.fth`) lends its memory after 1.3 seconds, so the monitor asks and looks again later.
The magnetism here is not corrected for the phone's own metal; `demos/compass.fth` learns that while it is turned. The torch and the
coloured light in `light.fth` work, seen on the phone.

### The hardware page

`phone/hardware.fth` is a table, a line for each part: what we know, and two buttons with a driver and a
command each. A button loads its driver at 2C00000, seeing only words older than the disk, runs the
command, shows the start of what it printed, and forgets the driver. So an error only turns a line red.
`n WANTED !` at the prompt presses button n. BACKLIGHT! in `light.fth` sets the brightness, 20 to FFF;
LOUDER in `louder.fth` the volume, in dB, for all programs, never above the 16 dB below full we tested.

### More cores

Core 0 owns the prompt, the drivers and compiling. The others are Forth VMs with stacks of their own on the same
dictionary (`cores.fth`), asleep in WFE until ON-CORE or EVERYWHERE gives them a word; CLAIM hands out work. A
fault ends only the job, heat pauses jobs, TICK stops jobs whose words are gone. If a core is off, core 0 does
its job. The firmware takes only 32-bit secure calls. The big cores need a supply of their own: `smp.fth` refuses
them unless BIG-TOO is set. Test: `node test/cores.js`.

Cores 1 to 3 run on the phone: 1.1 us to wake one, 4.0 times as fast with 4 cores (`new/cores.fth`, `new/ray.fth`). At 55
degrees jobs pause until 48; meanwhile ON-CORE does the job on core 0. A job that uses floating point allows it first, see
FP-ON in `new/ray.fth`: on core 0 it may be off.

### The modem

`modem.fth` and `modemqmi.fth`, loaded by hand, only to listen: there are no words for texts, calls, data or
registration. Its memory is 9000000..F400000, its loader 1A000000, the files it shares 1A200000, copies of its partitions
1A400000..1AE00000. It reads and writes its files only in those copies: the storage is never written, and its changes are
lost at power-off. MODEM-RUN is the only way to start it: it is off afterwards whatever happens, once per restart, and
wants SIM-OUT first. S7 is its own rail; S1, S2 and L12 are shared and never switched off. On the phone its files,
rails, clocks and its small loader work; the modem itself starts, reads its files and offers its
services, GPS among them after a second. Those for mode, SIM and network come only over an older channel, DATA5_CNTL,
which we ask for through service 2F: MODEM-LOOK reads them, 2.2 s after the start. Without a card it says: 1 place,
no SIM; mode 5, which should mean shutting down; not registered, searching. Two guards end it in time, also in a long copy or a hang: every
5 ms TICK stops our program 500 ms before the limit, and the timer interrupt itself puts the modem into reset 50 ms before. Test: `node test/modem.js`.

### Not tried on the phone yet

`nap.fth` (light off, CPU asleep) has only run
on the emulator, against fake registers made from reading the kernel's source. Half way:

- `bt.fth`: the chip starts, takes its firmware and says 4.2; and lists what is near with names (it sends scan requests from a random address); no connections.
- `nfc.fth`: the chip answers and notices cards; it says the kind and reads nothing from them.
- `camera.fth`: the front camera, live on the screen at 28.4 pictures a second, 10 bits, averaged over time. The CPU makes the colours (12 ms a
  picture), the GPU enlarges them (6 ms). Two traps: the chip's pattern generator sends on four lanes, the sensor
  on two; and a read on the cameras' bus says it is done before its queue is empty, so the driver waits for that.
  At 838 Mbit/s a wire lines got lost, for seconds at a time, and red and blue changed places below them: it sends at 614.
  The CSID counts spoilt packets at 8898; such pictures are left out. The averages are at physical 14400000..14800000.
  Which way up it is and how the colours look is still to be judged in light.
- `photo.fth`: makes many pictures of either camera one, see PHOTO.md: each new one is moved onto the average of the earlier ones and counts
  only where they agree within noise. While a camera runs, physical 12800000 to 14000000 of the GPU's memory is cached for the CPU; afterwards
  it is uncached again. Tested on QEMU with made pictures, not yet on the phone.
- `new/rear.fth`: the rear camera answers and runs at 30 pictures a second without errors. In a dim room both are darker and paler than under Android.
  It uses physical 16000000..17000000, F00000 in it is a page table the VFE cannot reach. The lens motor stays off.

On the disk they are in `new` and `sys`. Nothing of them runs unless it is opened.

USB host waits until the core is stable and there is a safe mode to boot and recover: see SAFE-MODE.md.

A web browser is being built, see BROWSER.md: `web/`, on the emulators only. `net.fth` has 6 TCP connections (TCP-USE), each
with a 64 KB ring indexed by sequence number and 4 ranges out of order; `web/http.fth` speaks over a table of four words,
TCP's or TLS's.

A program's words are forgotten when it ends, but a radio chip goes on, and takes seconds to start. So `phone/sys/reside.fth`
keeps the words of Wi-Fi at 2A00000 and those of Bluetooth at 2B00000, 1 MB each, and the browser's at 4000000. The camera writes to
physical 14000000..14400000.

### Phone wordlists

`forth/wordlist.fth` gives each phone task a search order of up to eight wordlists.
The first one searched is on top of the stack just below the count in `SET-ORDER`.
The main task owns the compiler. Its compilation destination changes only through
`SET-CURRENT` or `DEFINITIONS`. For example, at the phone prompt with a fresh order,

    WORDLIST CONSTANT EXAMPLE
    FORTH-WORDLIST EXAMPLE 2 SET-ORDER
    DEFINITIONS
    : ANSWER 42 ;
    FORTH-WORDLIST SET-CURRENT
    ANSWER .
    PREVIOUS
    S" ANSWER" EXAMPLE SEARCH-WORDLIST DROP EXECUTE .

The last line assumes the word exists. A miss returns only zero.
A hit returns an execution token and a flag,
1 for an immediate word and -1 otherwise. Changing the order leaves compiled calls
bound to their original execution tokens. Keep a wordlist and its code allocated
as long as any task uses them.

The main dictionary retains its existing hash index. Each new wordlist starts with
256 slots, checks the name on a collision, and follows the dictionary links if
the index fills. The browser uses a separate read-only index of 16,384 slots
bounded by its resident memory region. A wordlist controls name resolution only.
Untrusted scripts still run in the isolated pages described in ISOLATION.md.

### Tasks

Several programs on one core (`tasks.fth`, on all systems) take turns. Nobody is interrupted: the turn goes on only in PAUSE,
so between two PAUSEs nobody needs a lock. KEY and all that waits for the network say PAUSE, and so do long
computations, every few milliseconds.

    ' JOB S" copy" RUN-TASK ( -- n | 0 )      .TASKS      n STOP-TASK

A task has its own stacks with missing pages below, CATCH, BASE, STATE, HOLD, HASTE, input text and `'PAUSE`.
On the phone it inherits a copy of the parent's search order. Everything else is
there once, above all HERE, LATEST, the screen and the keys: no compiling and no KEY in a task. A THROW or a fault ends only
the task and says so. Ctrl-C is for the main program; a task that says no PAUSE for half a second after it ends, too. To stop
one is to THROW `STOPPED` out of its PAUSE: its CATCHes clean up, and HASTE tells all that waits not to.

What two could use at the same time has one owner:

| what | whose |
|---|---|
| page, tree, LAYOUT and its lists, `WEB>`, history, screen, fingers, keys | main program |
| network from GET to the end: links, HTTP, TLS, crypto, `gzip`'s window, `URL-BUF`, `U-..`, `HREF`; decoders and the pictures' pool | whoever is loading: main while it opens a page, else the one picture task |
| Wi-Fi's driver and the TCP links between two packets | nobody for longer than TCP-DO runs, which has no PAUSE |

The browser keeps to it with three words. GIVE-WAY stops the picture task; all that changes the page or uses the network says it
first. While a page is being opened the viewer has its turns inside PAUSE of the main program itself; what a finger wants then is
a WISH, which stops the loading (HASTE) and is done right after it. And what comes lies ASIDE, at the end of the browser's
memory, until it is whole, so that the page we see stays usable.

In JavaScript a word runs on the stack of JavaScript, which nobody can leave and take up again. So in web-os a task runs on top of
the main program, to its end, and in each of its PAUSEs the main program has one turn, `'MEANWHILE`. For the browser that is the same;
at the prompt the task is done before the next ok, and there is one at most.

Later: the same words on every core, each core with its ring; a program with memory of its own; ports, that is small messages through
CLAIM, between cores. PAUSE on another core does nothing today. Tests: `test/tasks.js`, `test/loading.js`.

### Forth while programs run

`remote.fth` evaluates each line typed over USB whenever the running program asks for input, and answers
over USB only. So a game goes on while one looks at it and changes it:

    FRAMES @ .
    : T2 ... ;   ' T2 ' TOUCH REPLACE

REPLACE makes an old word do what a new one does, for all its callers, except where the stitcher has
copied a short word into them: then replace the caller. A word made while a program runs goes when that
ends, so do not replace a word of the system with it. `TYPE-IN text` types at the program instead;
`0 CONSOLE !` sends it all that is typed, until Ctrl-\. Ctrl-C ends the program, as ever.

The tools put character 1 before a line and a sum of it behind, as a comment. A line whose sum is wrong, or a
file that `USB-TAKE` did not get whole, is not evaluated: everything up to a pause of half a second is
ignored, then comes BAD. Plain typed lines need no sum.

### The source of every word

`source.fth` hooks HEADER and EVALUATE, and notes for each word where its text is, in 12 bytes: a place in
the boot text, a file and the place in it, or the log, the only copy: 32 KB of what was typed last. Entries
in the dictionary stay as they were. The newest note for an address counts, so FORGET does no harm.

    SOURCE-OF NAME              where it is from, and its text with comments
    CHANGES                     what was typed or replaced since the start, and what it stands for
    .CHANGES                    the same as text that loads: newest versions only, what they need first
    SAVE-CHANGES /sys/mine.fth  writes that to a file
    RENEW NAME                  callers of the older NAME get the newest one
    PUT-BACK NAME               writes it into the file its older version came from; no other byte changes

A file is read again for this. If it has changed since, SOURCE-OF says so and PUT-BACK refuses. PUT-BACK
takes `:`, CODE, CONSTANT, VARIABLE and BUFFER. CREATE is taken up to an empty line. If the log is full the
older half goes; CHANGES keeps the names, the dump says whose text is gone. Text that begins with ( tool )
is not kept. The pages of the tables stay writable in the read-only core, see STAY-OPEN, and SAVE saves
them. Cost on the phone: 76 KB for the tables and 43 KB for the words and their text; loading a file takes no measurable
time more, typed text about a tenth.

### Forth for the assistant

`forth/sandbox.fth` gives model-generated text a small Forth interpreter of its own.
`SANDBOXED ( a u -- out-a out-u error )` takes up to 16 KB of source and returns up to
8 KB of output. Excess output ends in `...cut`. The last cell is zero on success or the address
of a counted error string (use `COUNT`). Returned output and staged actions last until the next
run. Definitions and variables are usable within one run. `ASSIST-HELP ( -- a u )` builds the prompt's word list from the same
allowlist that the interpreter uses.

The 64 KB arena has code and name records growing up and zeroed guest data growing down.
Instruction pairs contain interpreter actions and arguments generated by the private compiler.
Guest addresses are byte offsets into allocated data and every memory or string operation checks
its entire range. The guest has 256 data cells, 64 compiler marks, 32 loop frames and 32 nested
calls. Definitions and state are reset per run. Numbers are decimal, with a `0x` prefix for hex.
Control words compile inside definitions. `ALLOT` allocates bytes downwards and `HERE` returns
the lowest allocated offset. Every 64 steps the interpreter calls `PAUSE` (feeding the phone's
watchdog via its progress hook) and checks the two-second deadline and million-step ceiling.
The whole run is caught and host stack depth is checked. A failed run discards pending effects.
The sandbox modules are compiled as VM words even when the remote console enables stitching.

The phone disk includes `/sys/sandbox.fth` and `/sys/sbphone.fth`. The app includes these in
that order after its drivers, calls `ASSIST-PHONE-BIND` again after loading speech if needed,
and refreshes the cached battery level with `ASSIST-PHONE-SAMPLE ( -- error )` before a run.
Sensor reads take existing samples and the date/time words use the phone clock. READ accepts
ordinary direct children of `/notes` and `/sys` with .txt, .md or .fth suffixes, up to 4 KB of
valid UTF-8 text with ordinary whitespace. The adapter uses a bounded FAT16 RAM-disk read with private scratch and restores the disk
lookup state. Storage writes, hardware addressing, and host dictionary access are absent from the
guest allowlist.

Speech (up to 256 bytes), brightness (hex 20 through FFF) and vibration (20 through 256 ms)
are staged in at most eight records. After a successful run the app calls
`ASSIST-PHONE-ACTIONS ( -- error )` to dispatch them through SAY, BACKLIGHT! and BUZZ.
These driver operations can take longer than the interpreter budget and execute in the trusted
app. TEXT and BOX draw into a 40 by 8 character buffer. The app supplies the upper-left cell
of its own region to `ASSIST-PHONE-PAINT ( x y -- )`, which checks it against the visible screen.
`test/sandbox.js arm` exercises the interpreter and adapter on QEMU's ARM64 board with a
RAM FAT disk and fake phone services. `test/sandbox.js phone` also exercises loading and progress
in the fake phone image.

## Limits

Primary master ATA, first partition, no FAT12. No making or deleting of
directories. Replacing a file deletes the old one first, so power loss during
a write can lose it. A saved system must fit in 512 KB. Files up to 4 MB. Names longer than 94 characters are cut.
