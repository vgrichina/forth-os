#!/bin/sh
set -e
cd "$(dirname "$0")/forth"
mkdir -p ../build
sh ../tools/hex.sh ../vm/x86.hex ../build/bootvm
node ../tools/cross.js ../build/forth.img \
  core.fth boot.fth x86.fth lang.fth pc.fth console.fth guard.fth ide.fth fat.fth

# AArch64: the VM, padded to 4 KB, and the image in one file
sh ../tools/hex.sh ../vm/arm64.hex ../build/bootvm64
arm() {
  out=$1; shift
  node ../tools/cross.js ../build/forth64.img core.fth boot.fth arm64.fth "$@"
  (dd if=../build/bootvm64 bs=4096 conv=sync 2>/dev/null; cat ../build/forth64.img) > "$out"
}
arm ../build/virt.img lang.fth virt.fth console.fth trap.fth
arm ../build/phone.bin phone.fth
node ../tools/bootimg.js ../build/phone.bin ../build/phone.img
