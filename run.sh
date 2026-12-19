#!/bin/sh
# Boot into the commander, with the disk/ folder as a VFAT drive.
# Another folder: ./run.sh path    F10 leaves to the REPL, BYE powers off.
set -e
disk=$(cd "${1:-$(dirname "$0")/disk}" && pwd)
cd "$(dirname "$0")"
./build.sh
exec qemu-system-i386 -no-reboot -serial mon:stdio \
  -kernel build/bootvm -initrd build/forth.img \
  -drive "file=fat:$disk,format=raw,snapshot=on"
