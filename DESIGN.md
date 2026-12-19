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
    forth/native.fth   ARM: compiles : words to machine code
    forth/load.fth     Nexus 5X: loads Doom from the boot image
    forth/show.fth     Nexus 5X: start, and a demo
    forth/font.fth     PC letters, for screens that have none
    doom/              Doom in Forth, see doom/PLAN.md
    disk/              the demo VFAT drive
    disk/sys/init.fth  runs at boot, loads the rest of sys
    disk/sys/nc.fth    the commander
    disk/sys/see.fth   decompiler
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
    tools/ramdisk.js   the WAD and doom/ in one file
    tools/bootimg.js   wraps the Nexus 5X test as an Android boot image

    ./run.sh           boot from disk.img, made from disk/ the first time
    ./run.sh folder    boot from a host folder; changes are lost on exit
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

Missing: disk, files, screen, commander, SAVE, the read-only core, and the
missing pages below the stacks, so a runaway stack overwrites other memory.

## Native code

After NATIVE-ON, `: name ... ;` ends by translating the new word's cells to ARM
machine code, about 20 times as fast. NATIVE-OFF goes back. Both kinds call each
other freely. FAST name translates a word that exists.

    cells .. EXIT | FEEDF00D | address of cells | xt: NATIVE | machine code

The cells stay, for inlining short words. Top of stack is W22, as in the VM; other
items live in W0 to W15 between calls. Return addresses are on the Forth return
stack as cells. The differences:

- A native word may not take its caller's return address off with R>.
- A CONSTANT's value is built in; patching the constant later changes nothing.
- Ctrl-C and TICK come at the head of loops, where W27 is looked at, not between
  any two words.

test/native.js runs the same words both ways and compares.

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

The kernel is the phone's plus native.fth and load.fth. The ramdisk has the WAD and
behind it the sources, which are compiled at each start. The first is native.fth once
more, so that the compiler runs as machine code too, and load.fth has a hash table for
FIND; without these loading takes seconds. This bootloader puts
it at 2A00000, whatever the image's header says, so SOURCES looks for the WAD's first
word. It has to end before the screen memory at 3400000.

main.fth runs TIC 35 times a second, DRAW after it, then shows the 320 x 200 bytes
of SCREEN# five times as large. One column of it makes five rows of the panel, as the phone is held
sideways. Only columns that changed are written. All of them take 4 ms.

SEND waits for the panel's refresh, so a picture takes 15 to 30 ms to get there. One that is
started before the last is done moves the whole picture. So SENDING? asks the display
processor, and nobody draws or sends until then. With all in motion that makes 30 pictures a
second, every other refresh; the game itself keeps its 35 tics.

The left half is a stick that starts where the finger goes down; for menus it is the
arrow keys. The right half fires and is Enter; its margin has Menu, Weapon, Use and Fire.
Over USB: arrows or w a s d, comma and full stop for sideways, f or / fire, space or e
use, 1 to 7 and Tab weapons, Esc, Enter. A terminal does not tell when a key goes up, so
each acts for 0.16 s. i prints the speed. Ctrl-C ends it, and PLAY goes on.

    200000   SCREEN#, 210000 scratch      400000   Doom's words
    800000   ALLOC, up to 1C00000         297F000  the ramdisk, as an offset

test/doom.js plays it in QEMU.

## Limits

Primary master ATA, first partition, no FAT12. No making or deleting of
directories. Replacing a file deletes the old one first, so power loss during
a write can lose it. A saved system must fit in 512 KB. Files up to 4 MB. Names longer than 94 characters are cut.
