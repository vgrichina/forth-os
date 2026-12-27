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

The freestanding VM is written as hex with the assembly in a comment. The
optional Mac host uses a small C and assembly bridge for development.

## On an Apple Silicon Mac

Run the ARM64 VM and compiler directly with native Node.js and the Xcode
command line tools. The first run builds a host in `build/mac`. The interactive
console accepts `BYE` or Ctrl-D to exit.

    node mac/run.js
    node mac/run.js -e 'NATIVE-ON : SQUARE DUP * ; 23 SQUARE .'
    node mac/run.js my-words.fth
    node test/mac.js
    node test/mac-pages.js

The following ARM tests use that host automatically on Apple Silicon. They
can run from a fresh checkout without building a board image.

    node test/js262.js arm own lib host
    node test/jsspeed.js arm
    node test/wasm-lookup-native.js
    node test/wasm-kernels-browser.js   # also needs wat2wasm
    node test/dom.js arm touch
    node test/paint.js arm
    node test/layout.js arm beside
    node test/pageinside.js --mac

Use trusted local code and fixtures. The Mac host runs generated machine
code in its own process. Its timings describe the Mac CPU. Use the phone
for display, GPU, input latency and hardware measurements. See
[the Mac host notes](mac/README.md) for the memory layout and test coverage.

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

What works there, all of it driven from Forth, written from the source of Linux and Mesa:

| | |
|---|---|
| screen, touch, buttons, USB prompt | yes |
| storage | reads only, by design |
| GPU | a cube at 60 pictures a second, Doom, Quake |
| sound, microphone, vibration motor | yes, with a voice recorder |
| tilt, compass, light, pressure, proximity | yes |
| Wi-Fi | joins a WPA2 network, fetches plain web pages |
| Bluetooth | lists what is near, no connections |
| torch, coloured light, battery, heat | yes |
| CPU cores | the four small ones; the two big ones stay off |
| cameras | both live, without noise; still dark and pale in a dim room |
| NFC | notices cards; reads nothing from them |
| modem | starts for some seconds and tells its state and that there is no SIM; sends nothing, no GPS yet |

Drivers load one by one and may fail without taking the prompt along: see [SAFE-MODE.md](SAFE-MODE.md).

## The commander on the phone

    ./build.sh
    phone/build.sh
    fastboot boot build/nc.img

The same commander as on the PC, with a disk in memory. Tap a file to select it and again to
open it: a beer, a music tracker, a march, a ball to roll, a cube, a compass, a monitor for the sensors, a page that shows
and tries every part of the phone, both cameras, a voice recorder, a ray tracer that shares its work among four CPU cores, snake, rogue,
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
except that short wall textures repeat properly. There is no automap or saving yet.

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

## Working inside it

The prompt stays alive while programs run, so the system is changed from within: `REPLACE` swaps a word in a
running program, `SOURCE-OF X` shows a word's source with its comments, `CHANGES` lists what was typed since the
start, `PUT-BACK X` writes a word into the file it came from. On the phone `tools/send.js` and `tools/get.js`
move files over USB.

## Being built

A web browser, and HTTPS for it and for programs: `web/` has gzip, URLs, HTTP and the encryption, an HTML
parser, style sheets and layout. A page can be read as text, as numbers at the prompt, as pixels drawn by the CPU,
or as tiles on the GPU. Pictures: PNG, JPEG, GIF, WebP and simple SVG; no scripts or forms yet. Tested on the emulators and in web-os, little on a phone.

## More

- [DESIGN.md](DESIGN.md) explains how it all works, file by file.
- [SAFE-MODE.md](SAFE-MODE.md): starting and recovering when a driver fails.
- [BROWSER.md](BROWSER.md): the browser and HTTPS.
- [WEB.md](WEB.md): JavaScript as a third platform. `sh web-os/build.sh && node tools/web.js` gives a page with the commander and games.
- [PHOTO.md](PHOTO.md): better pictures in dim light from several at once, a design.
- [STORAGE.md](STORAGE.md): models and other large files: download, check, keep; a design.
- [Nexus 5X storage findings](USERDATA.md) covers Android encryption, the Forth filesystem tests and the remaining compatibility gap.
- [SPEECH.md](SPEECH.md): listening and speaking with two small networks, a design.

Most of the code was written by Claude, some of it from inside the box.

## License

MIT, see [LICENSE](LICENSE), for everything except `doom/` and `quake/`. Those are derived
from id Software's Doom and Quake source and are under the GNU General Public License,
version 2, see [doom/LICENSE](doom/LICENSE) and [quake/LICENSE](quake/LICENSE). The letters in `forth/font.fth` are
from QEMU's VGA BIOS and are in the public domain.
