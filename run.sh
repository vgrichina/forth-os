#!/bin/sh
# Boot into the commander, with the disk/ folder as a VFAT drive.
# Another folder: ./run.sh path (copy disk/sys into it for the commander).
# Ctrl-O or F10 leaves to the REPL, BYE powers off.
set -e
disk=$(cd "${1:-$(dirname "$0")/disk}" && pwd)
cd "$(dirname "$0")"
./build.sh
rm -f build/claude.sock
node tools/claude.js build/claude.sock &     # exits with QEMU
exec qemu-system-i386 -no-reboot -serial mon:stdio \
  -serial unix:build/claude.sock,server=on,wait=off \
  -kernel build/bootvm -initrd build/forth.img \
  -drive "file=fat:$disk,format=raw,snapshot=on"
