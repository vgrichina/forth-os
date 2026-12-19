# forth-os

A toy Forth OS. The bootloader is a tiny VM with no drivers; everything
else is Forth.

    vm/x86.hex       boot + VM, as commented hex         per platform
    forth/core.fth   dictionary, compiler, interpreter   portable
    forth/boot.fth   machine code words, serial, REPL    compiled at boot
    tools/hex.sh     strips comments from the hex
    tools/cross.js   core.fth + boot.fth -> forth.img

    ./run.sh         REPL on this terminal (BYE or Ctrl-A X quits)
    test/run.js      scripted session in QEMU

Needs: sh, xxd, node, qemu-system-i386.

## Boot

    QEMU/GRUB -> VM copies forth.img to 2 MB -> core evaluates boot.fth
              -> serial driver -> REPL

Until boot.fth installs its error handler, an error hangs silently. SRC and
>IN (image offsets 16 and 32, physical 200010 and 200020) show where.

## Code format

Cells are 32-bit offsets from the image base. A cell below 64 is an opcode,
anything else is the offset of a word to call. Opcode n is the 16-byte slot
at ops + 16n. There are 24, only what core.fth needs.

NATIVE runs the machine code that follows it. Every other primitive is a
CODE word built on this in boot.fth.

## Memory, as offsets from the base

    0        header and system variables
    40       core, boot.fth text, then HERE growing up
    F0000    data stack, growing down
    100000   return stack, growing down

## Porting

Write vm/<cpu>.hex with the same 24 opcodes, plus that CPU's CODE words.
boot.fth has only x86 ones so far; a second port should split them into
their own file, selected by ARCH.
