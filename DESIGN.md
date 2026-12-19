# forth-os

A toy Forth OS. The bootloader is a tiny VM with no drivers; everything
else is Forth.

    vm/x86.hex       boot + VM, as commented hex         per platform
    forth/core.fth   dictionary, compiler, interpreter   portable
    forth/boot.fth     rest of the language, x86 words    compiled at boot
    forth/console.fth  VGA, keyboard, serial, REPL        compiled at boot
    forth/fat.fth      ATA disk, FAT16/FAT32, long names  compiled at boot
    disk/              the demo VFAT drive
    disk/sys/init.fth  runs at boot, loads the rest of sys
    disk/sys/nc.fth    the commander
    disk/sys/see.fth   decompiler
    disk/sys/claude.fth  talk to Claude Code on the host
    tools/hex.sh       strips comments from the hex
    tools/cross.js     core.fth + boot text -> forth.img
    tools/claude.js    host end of claude.fth

    ./run.sh [folder]  boot, with a host folder as the VFAT drive
    ./test.sh          REPL over serial, and key events checked on screen

Needs: sh, xxd, node, qemu-system-i386.

## Boot

    QEMU/GRUB -> VM copies forth.img to 2 MB -> core evaluates boot.fth
              and the files after it
              -> sys/init.fth if there is a disk -> commander
              -> REPL

Until console.fth installs its error handler, an error hangs silently. SRC and
>IN (image offsets 16 and 32, physical 200010 and 200020) show where.

## What lives where

Only what is needed to read a disk is in the boot image. Its sources show up
as read-only files in C:\rom, which is made of real FAT directory entries
whose cluster number is an image offset with the top bit set. Everything else
is a regular file loaded by sys/init.fth, with no rebuild. If one fails to
load, the error names the line and you get the REPL.

## Claude

CLAUDE some question sends the line out of COM2. run.sh connects that to
tools/claude.js, which runs the claude command on the host with no tools and
streams the answer back. DOIT runs the code block of the last answer. It uses
the host's Claude login, and any program in the box can write to COM2.

## Code format

Cells are 32-bit offsets from the image base. A cell below 64 is an opcode,
anything else is the offset of a word to call. Opcode n is the 16-byte slot
at ops + 16n. There are 24, only what core.fth needs.

NATIVE runs the machine code that follows it. Every other primitive is a
CODE word built on this in boot.fth.

## Memory, as offsets from the base

    0        header and system variables
    40       core, boot text, then HERE growing up
    F0000    data stack, growing down
    100000   return stack, growing down
    110000   FAT sector, file name, user screen and Claude code buffers
    200000   left panel, 300000 right panel
    400000   files and directories being read

## Programs

Enter on a .fth file evaluates it on a clear screen, starting in DECIMAL.
Errors return to the commander, and the program's words are forgotten when
it ends; INCLUDE path keeps them. Useful words: AT ATTR PUT PAGE KEY INKEY MS PIT. There are no
interrupts, so a program stuck in a loop needs a reset.

Numbers are looked up as words first, so do not name a word CD or ADD while
using hex.

## Porting

Write vm/<cpu>.hex with the same 24 opcodes, that CPU's CODE words and
drivers for its console and disk. The x86 ones are marked in boot.fth, and
are all of the drivers in console.fth and fat.fth.

## Limits

The disk is read-only: primary master ATA, first partition, no FAT12. Files
up to 4 MB. Names longer than 94 characters are cut.
