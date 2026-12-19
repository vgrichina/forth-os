# forth-os

A toy operating system in Forth. The bootloader is a tiny virtual machine with
no drivers at all. Everything else is Forth source, compiled at every boot: the
disk, the file system, the screen, USB, a file commander, games, and Doom.

```
  +----------------------------------------------------+
  |  Doom   tracker   ray tracer   games   Claude      |  Forth, files on disk
  |  commander, SAVE, sound                            |  Forth, files on disk
  |  console, FAT, keyboard, screen, USB, touch        |  Forth, in the boot image
  |  compiler and interpreter (core.fth)               |  Forth, the same everywhere
  +----------------------------------------------------+
  |  VM: 24 opcodes, hand-written in commented hex     |  one file per CPU
  +----------------------------------------------------+
       PC (QEMU)      ARM64 (QEMU)      Nexus 5X
```

No assembler and no C: machine code is written as hex with the assembly in a
comment. The few tools are shell scripts and JavaScript.

## Try it

Needs `sh`, `xxd`, `node` and QEMU (`qemu-system-i386`, and `qemu-system-aarch64`
for ARM).

    ./run.sh          the PC version: a commander over a FAT disk
    ./test.sh         all tests

Enter runs a `.fth` file, Ctrl-O switches between the commander and the REPL,
Ctrl-C stops any program. `disk.img` keeps what you change. `CLAUDE draw a tree`
asks [Claude Code](https://claude.com/claude-code) on the host, if it is
installed; its only tool is the Forth REPL inside the box.

## On a phone

It also runs on a Nexus 5X with an unlocked bootloader, with the phone's own
screen, touch keyboard, buttons, and a REPL over USB:

    ./build.sh
    fastboot boot build/phone.img

This starts it from RAM. Nothing is flashed, and the code has no storage driver.
It is an experiment that talks to the hardware directly, so use it at your own
risk, and only on a Nexus 5X.

## Doom

`doom/` is the shareware episode of Doom, rewritten in Forth from id Software's
source. In our tests its pictures and its game rules match the original C code,
except that short wall textures repeat properly. There is no sound, automap or
saving yet.

    tools/getwad.sh && ./build.sh
    fastboot boot build/doom.img

On the phone, held sideways with its top to the left: drag on the left half to
move, tap on the right half to fire, buttons are on the right edge. A small
compiler, `forth/native.fth`, turns the Forth into ARM machine code, for 35
pictures a second, or about 30 when everything on the screen moves. The PC
version, `doom/doom.fth`, has no such compiler and is slower.

The game data is not in this repository; `tools/getwad.sh` downloads it.

## More

[DESIGN.md](DESIGN.md) explains how it all works, file by file.

Most of the code was written by Claude, some of it from inside the box.

## License

MIT, see [LICENSE](LICENSE), for everything except `doom/`. That folder is derived
from id Software's Doom source and is under the GNU General Public License,
version 2, see [doom/LICENSE](doom/LICENSE). The letters in `forth/font.fth` are
from QEMU's VGA BIOS and are in the public domain.
