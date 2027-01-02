#!/bin/sh
set -e
cd "$(dirname "$0")/forth"
mkdir -p ../build
sh ../tools/hex.sh ../vm/x86.hex ../build/bootvm
node ../tools/cross.js ../build/forth.img \
  core.fth boot.fth x86.fth lang.fth text.fth pc.fth console.fth guard.fth tasks.fth room.fth stitch86.fth stitch.fth source.fth ide.fth fat.fth

sh ../web-os/build.sh     # JavaScript, see WEB.md: build/js.img for Node, build/page for a browser

# AArch64: the VM, padded to 4 KB, and the image in one file
sh ../tools/hex.sh ../vm/arm64.hex ../build/bootvm64
arm() {
  out=$1; shift
  node ../tools/cross.js ../build/forth64.img core.fth boot.fth arm64.fth "$@"
  (dd if=../build/bootvm64 bs=4096 conv=sync 2>/dev/null; cat ../build/forth64.img) > "$out"
}
sed -n '/--- a faster FIND/,/^NATIVE-OFF/p' load.fth > ../build/fastfind.fth
arm ../build/virt.img lang.fth virt.fth console.fth trap.fth tasks.fth room.fth stitch64.fth stitch.fth ../build/fastfind.fth inside.fth procfd.fth process.fth start.fth
arm ../build/phone.bin lang.fth phone.fth text.fth font.fth glass.fth touch.fth usb.fth console.fth trap.fth keys.fth \
  stitch64.fth stitch.fth show.fth
node ../tools/bootimg.js ../build/phone.bin ../build/phone.img

# A beer for the phone, with the drivers it needs. It starts by itself
sed 's/S" DOOM" FIND/S" BEER" FIND/' show.fth > ../build/beershow.fth;  echo NATIVE-ON > ../build/native.fth
arm ../build/beer.bin lang.fth phone.fth text.fth font.fth glass.fth touch.fth usb.fth console.fth trap.fth keys.fth \
  stitch64.fth stitch.fth watchdog.fth rpm.fth emmc.fth ext4.fth files.fth ../build/native.fth gpu.fth sensors.fth buzz.fth \
  ../demos/beer.fth ../build/beershow.fth
node ../tools/bootimg.js ../build/beer.bin ../build/beer.img

# Doom for the phone, if tools/getwad.sh has been run: started from a ramdisk with
# the WAD and the sources of doom/. The drivers before load.fth are for its sounds
if [ -f ../build/doom1.wad ]; then
arm ../build/doom.bin lang.fth phone.fth text.fth font.fth glass.fth touch.fth usb.fth console.fth trap.fth keys.fth \
  stitch64.fth stitch.fth watchdog.fth rpm.fth emmc.fth ext4.fth files.fth adsp.fth sound64.fth mix64.fth load.fth show.fth
cd ../doom
set --; for f in arm64 defs trig wad map draw render things info play play1 sound play2 play3 play4 play5 play6 play7 hud game main; do
  if [ -f $f.fth ]; then set -- "$@" $f.fth; fi
done
node ../tools/ramdisk.js ../build/doom.rd ../build/doom1.wad "$@"
node ../tools/bootimg.js ../build/doom.bin ../build/doom.img ../build/doom.rd
fi

# A32 virt
cd ../forth
sh ../tools/hex.sh ../vm/arm32.hex ../build/bootvm32
node ../tools/cross.js ../build/forth32.img core.fth boot.fth arm32.fth lang.fth virt32.fth neon32.fth font.fth console.fth trap32.fth stitch32.fth stitch.fth start.fth
(dd if=../build/bootvm32 bs=4096 conv=sync 2>/dev/null; cat ../build/forth32.img) > ../build/virt32.img

# Malbec, CPU0, no Linux
node ../tools/cross.js ../build/malbec32.img core.fth boot.fth arm32.fth lang.fth malbec32.fth mtu32.fth i2c32.fth parade32.fth console.fth trap32.fth stitch32.fth stitch.fth start.fth
(dd if=../build/bootvm32 bs=4096 conv=sync 2>/dev/null; cat ../build/malbec32.img) > ../build/malbec.img
