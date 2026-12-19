#!/bin/sh
# Boot into the commander. The disk is disk.img, which keeps what the box
# writes; it is made from the disk/ folder if missing. Delete it to start over.
# ./run.sh folder boots that folder instead, and forgets changes on exit.
# A system saved with SAVE boots in place of forth/ and disk/sys; press Esc at
# boot to skip it, RM sys/system.img to drop it.
# Ctrl-O or F10 leaves to the REPL, BYE powers off.
set -e
[ -z "$1" ] || folder=$(cd "$1" && pwd)
cd "$(dirname "$0")"
if [ -n "$folder" ]; then
  drive="file=fat:$folder,format=raw,snapshot=on"
else
  [ -f disk.img ] || qemu-img convert -O raw fat:disk disk.img
  drive="file=disk.img,format=raw"
fi
# Sound card and PC speaker: on a Mac through Core Audio, elsewhere set AUDIO=pa, alsa, ...
audio=none
[ "$(uname)" != Darwin ] || audio=coreaudio
audio=${AUDIO:-$audio}
./build.sh
rm -f build/claude.sock
node tools/claude.js build/claude.sock &     # exits with QEMU
exec qemu-system-i386 -no-reboot -serial mon:stdio \
  -serial unix:build/claude.sock,server=on,wait=off \
  -kernel build/bootvm -initrd build/forth.img \
  -drive "$drive" \
  -audiodev "$audio,id=snd" -machine pcspk-audiodev=snd \
  -device AC97,audiodev=snd
