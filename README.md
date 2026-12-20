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

This starts it from RAM. Nothing is flashed, and the storage driver can only read.
It is an experiment that talks to the hardware directly, so use it at your own
risk, and only on a Nexus 5X.

There are also drivers for its storage, motion sensors, GPU (a cube at 60 pictures a
second, and Doom) and Wi-Fi (it joins a WPA2 network and fetches a web page), written from
the source of Linux and Mesa. DESIGN.md says how to load them. The speaker and the vibration motor
work, too: `demos/vader.fth` plays a march on either or both.

## The commander on the phone

    ./build.sh
    phone/build.sh
    fastboot boot build/nc.img

The same commander as on the PC, with a disk in memory. Tap a file to select it and again to
open it: a beer, a music tracker, a march, a ball to roll, a cube, a compass, a monitor for the sensors, snake, rogue,
the games and demos of the PC, and Doom and Quake if
`build/doom1.wad` and `build/quake/pak0.pak` are there. The volume keys
show the keyboard. What you save is gone after a restart.

## Beer

    ./build.sh
    fastboot boot build/beer.img

`demos/beer.fth` fills the phone with a beer, drawn by the GPU at 57 pictures a second. Hold
it upright and tip it to drink: it sloshes, foams and runs out over the rim. When it is
empty, the phone burps and shakes (`forth/buzz.fth` drives the motor); hold it upright for another.

## Doom

`doom/` is the shareware episode of Doom, rewritten in Forth from id Software's
source. In our tests its pictures and its game rules match the original C code,
except that short wall textures repeat properly. There is no sound, automap or
saving yet.

    tools/getwad.sh && ./build.sh
    fastboot boot build/doom.img

On the phone, held sideways with its top to the left: drag on the left half to
move, tap on the right half to fire, buttons are on the right edge. It makes 35
pictures a second, or about 30 when everything on the screen moves. On the PC,
`./run.sh -doom` puts it on the disk; then run `doom/doom.fth`, also at 35.

What makes that possible is a small compiler, `forth/stitch.fth`, which turns
Forth words into machine code by stitching ready-made pieces together. It is the
same for both CPUs; only the pieces differ (`stitch64.fth`, `stitch86.fth`).

The game data is not in this repository; `tools/getwad.sh` downloads it.

## More

[DESIGN.md](DESIGN.md) explains how it all works, file by file.

Most of the code was written by Claude, some of it from inside the box.

## License

MIT, see [LICENSE](LICENSE), for everything except `doom/` and `quake/`. Those are derived
from id Software's Doom and Quake source and are under the GNU General Public License,
version 2, see [doom/LICENSE](doom/LICENSE) and [quake/LICENSE](quake/LICENSE). The letters in `forth/font.fth` are
from QEMU's VGA BIOS and are in the public domain.
