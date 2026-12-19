#!/bin/sh
# Boot to a REPL on this terminal. Type BYE or press Ctrl-A X to quit.
set -e
cd "$(dirname "$0")"
./build.sh
exec qemu-system-i386 -display none -no-reboot -serial mon:stdio \
  -kernel build/bootvm -initrd build/forth.img
