#!/bin/sh
# The fake commander as of the last commit, with camera.fth and its fake hardware on the disk, for
# camera.js. SRC: a folder with other versions of them. Writes only into build/hw/camera/nc.
set -e
cd "${ROOT:-$(dirname "$0")/..}"
G=$PWD/build/hw/camera/nc; S=$PWD/${SRC:-.}; rm -rf $G; mkdir -p $G
git archive HEAD forth test/fakesnd.fth tools disk/sys phone/readme.txt disk/hello.fth | tar -x -C $G
(echo NATIVE-ON; sed -e '/^: CAM[@!] /d' -e 's/^14000000 CONSTANT/54000000 CONSTANT/' $S/forth/camera.fth; echo NATIVE-OFF) > $G/cam.fth
cp $S/test/fakecam.fth $S/forth/photo.fth $G; cd $G/forth
sed 's/S" DOOM" FIND/S" COMMANDER" FIND/' show.fth > ../show.fth
echo NATIVE-ON > ../native.fth;  echo NATIVE-OFF > ../forth.fth;  echo PET > ../pet.fth;  echo ": HOT? 0 ;" > ../heat.fth
sed -n '/--- a faster FIND/,/^NATIVE-OFF/p' load.fth > ../fastfind.fth
sed '/^\\ --- a system saved/,$d' fat.fth > ../fat.fth
sed '/^\\ mov edx,ebx; pop eax/,/RELEASE ;/d' ../../../../../disk/sys/write.fth > ../write.fth
node ../tools/cross.js ../forth.img core.fth boot.fth arm64.fth lang.fth phone.fth text.fth font.fth glass.fth \
  touch.fth usb.fth console.fth trap.fth keys.fth $(ls room.fth 2>/dev/null) stitch64.fth stitch.fth ../fastfind.fth remote.fth $(ls source.fth 2>/dev/null) \
  watchdog.fth rpm.fth emmc.fth ext4.fth files.fth ../pet.fth ../test/fakesnd.fth mix64.fth ../pet.fth \
  ../native.fth gpu.fth sensors.fth buzz.fth ../heat.fth cores.fth ../forth.fth $(ls clock.fth 2>/dev/null) ramdisk.fth ../fat.fth nctap.fth ../show.fth
cd ..; (dd if=../../../bootvm64 bs=4096 conv=sync 2>/dev/null; cat forth.img) > forth.bin
node tools/ramfat.js rd forth.bin phone/readme.txt disk/hello.fth fakecam.fth cam.fth sys/=photo.fth sys/=disk/sys/cp.fth sys/=disk/sys/see.fth sys/=disk/sys/nc.fth sys/=write.fth
