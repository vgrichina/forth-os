#!/bin/sh
# Forth for Node and for a web page, see WEB.md: node vm/js.js build/js.img, or all of build/page on any
# web server. The disk: the programs of disk/, with web-os/sys in place of what is for the PC
set -e
cd "$(dirname "$0")/.."
W=build/page; mkdir -p $W/sys
sed '/^\\ --- a system saved/,$d' forth/fat.fth > $W/sys/fat.fth                      # no SAVE here
sed '/^\\ mov edx,ebx; pop eax/,/RELEASE ;/d' disk/sys/write.fth > $W/sys/write.fth   # SECTOR! is in disk.fth
node tools/cross.js build/js.img $(for f in core boot js lang; do echo forth/$f.fth; done) \
  web-os/host.fth forth/text.fth forth/font.fth web-os/screen.fth forth/console.fth web-os/ticks.fth \
  forth/source.fth web-os/disk.fth $W/sys/fat.fth web-os/start.fth
put() { d=$1; shift; for f; do files="$files $d/=$f"; done; }
files="web-os/readme.txt disk/hello.fth disk/mandel.fth disk/teapot.fth disk/paint.fth disk/orbs.fth"
put sys web-os/sys/*.fth $W/sys/write.fth phone/sys/tap.fth
for f in keep cp see nc ray; do put sys disk/sys/$f.fth; done
for f in snake rogue asteroids cogward coggfx embers; do put games disk/games/$f.fth; done
node tools/ramfat.js $W/disk.img /dev/null $files; rm $W/disk.img.kernel; rm -r $W/sys
cp vm/js.js web-os/index.html web-os/sw.js build/js.img $W
