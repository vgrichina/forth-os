#!/bin/sh
# The commander for the phone: build/nc.img, with a disk of 64 MB in memory. Run ../build.sh first.
# phone/build.sh fake   has a sound driver that only counts, for the emulator: build/nc-fake.*
# phone/build.sh safe   loads no driver by itself, see SAFE-MODE.md: build/safe.*; safe fake: safe-fake.*
# phone/build.sh secure builds Sealed Mode (detaches USB REPL at boot via UNPLUG): build/secure.*
# On the disk: this folder, demos/, the programs of disk/ that run here, and the data of Doom and
# Quake if it is there. Run the image with: fastboot boot build/nc.img
set -e
cd "$(dirname "$0")/../forth"
G=../build/nc; mkdir -p $G; out=../build/nc; sound="adsp.fth sound64.fth"; mic=mic.fth
start=START-UP; seal=
[ "$1" != safe ] || { out=../build/safe; start=SAFE; shift; }
[ "$1" != secure ] || { out=../build/secure; seal=1; shift; }
[ "$1" != fake ] || { out=$out-fake; sound=../test/fakesnd.fth; mic=; }
sed -e 's/S" DOOM" FIND/S" COMMANDER" FIND/' -e '/^0 VP/s/ MAIN$/ : START MAIN ;/' show.fth > $G/show.fth
[ -z "$seal" ] || sed -i '' -e 's/PLUGGED @ 0= IF CLOCKS PLUG THEN/UNPLUG 0 CONSOLE !/' $G/show.fth
sed "s/^START-UP/$start/" parts.fth > $G/parts.fth
sed -n '/--- a faster FIND/,/^NATIVE-OFF/p' load.fth > $G/fastfind.fth
sed "s/^[0-9A-F]* CONSTANT BUILT/$(printf %X $(date +%s)) CONSTANT BUILT/" clock.fth > $G/clock.fth
sed '/^\\ --- a system saved/,$d' fat.fth > $G/fat.fth                         # no SAVE here
sed '/^\\ mov edx,ebx; pop eax/,/RELEASE ;/d' ../disk/sys/write.fth > $G/write.fth  # SECTOR! is in ramdisk.fth
sed '/^: SHA384/,$d' ../web/crypto.fth > $G/sha.fth                           # for store.fth: SHA-256 and its machine code
sed -n -e '/^\\ CPU-HAS/,/^  4C00A800/p' -e '/^: FAST-SHA/p' ../web/crypto64.fth >> $G/sha.fth
# A line from \ PART on is a part that may fail, see parts.fth; a word after its name runs first
node ../tools/cross.js $G/forth.img core.fth boot.fth arm64.fth lang.fth phone.fth text.fth font.fth glass.fth \
  touch.fth usb.fth console.fth trap.fth keys.fth room.fth stitch64.fth stitch.fth $G/fastfind.fth watchdog.fth remote.fth source.fth pages.fth tasks.fth wordlist.fth $G/parts.fth \
  '\ PART rails' rpm.fth  '\ PART storage' emmc.fth ext4.fth files.fth \
  '\ PART sound' $sound mix64.fth  '\ PART mic' $mic \
  '\ PART gpu NATIVE-ON' gpu.fth  '\ PART sensors NATIVE-ON' sensors.fth  '\ PART motor NATIVE-ON' buzz.fth \
  '\ PART cores NATIVE-ON' heat.fth cores.fth smp.fth  '\ PART inside NATIVE-ON' inside.fth procfd.fth process.fth \
  '\ PART disk' $G/clock.fth ramdisk.fth $G/fat.fth  '\ PART store NATIVE-ON LATEST @' $G/sha.fth store.fth  '\ PART commander' nctap.fth  '\ PART start' $G/show.fth
(dd if=../build/bootvm64 bs=4096 conv=sync 2>/dev/null; cat $G/forth.img) > $G/forth.bin
cd ..

put() { d=$1; shift; for f; do [ ! -f "$f" ] || files="$files $d/=$f"; done; }
files="$(ls phone/*.fth) phone/readme.txt disk/guide.fth disk/hello.fth disk/demo.mod disk/teapot.fth disk/mandel.fth disk/paint.fth disk/orbs.fth"
put sys phone/sys/*.fth forth/sandbox.fth forth/sbphone.fth forth/light.fth forth/louder.fth forth/nfc.fth forth/photo.fth forth/camera.fth forth/voice.fth forth/say.fth forth/matmul.fth forth/nn.fth forth/nap.fth forth/heat.fth web/crypto.fth web/crypto64.fth forth/fdecryp.fth forth/qsee.fth forth/rpmbro.fth forth/armseal.fth forth/fde.fth forth/fdepin.fth forth/hwrng.fth forth/secvol.fth build/nc/write.fth disk/sys/keep.fth disk/sys/cp.fth disk/sys/see.fth disk/sys/nc.fth disk/sys/mod.fth disk/sys/ray.fth demos/*.fth
put say build/say/words.bin build/say/words.txt            # made by tools/words.js, if it was run
node tools/radio.js build/nc/radio.gz
put sys build/nc/radio.gz build/nc/stations.fth
put web build/emoji.bin                                    # pictures of emoji: tools/emoji.js, if it was run
put new phone/new/*.fth
put wifi phone/wifi/*.fth forth/pcie.fth forth/wifi.fth forth/wpa.fth forth/wlan.fth forth/net.fth forth/time.fth web/gzip.fth web/url.fth web/http.fth web/ownnet.fth
node tools/roots.js build/nc/roots.bin                     # whom the browser trusts
put web web/html.fth web/text.fth web/crypto.fth web/crypto64.fth web/random.fth web/x509.fth web/tls.fth web/page.fth web/png.fth web/jpeg.fth web/gif.fth web/vp8.fth web/webp.fth web/svg.fth web/kinds.fth web/pictures.fth web/start.htm build/nc/roots.bin \
  web/gl.fth web/letters.fth web/css.fth web/rules.fth web/classes.fth web/layout.fth web/grid.fth web/places.fth web/get.fth web/change.fth web/paint.fth web/paint64.fth web/boximage.fth web/canvas64.fth web/path2d.fth web/canvas2d.fth web/view.fth web/tiles.fth web/glsl64.fth web/glslpre.fth web/glsl.fth web/glsla4.fth web/glslgpu.fth web/webgl.fth phone/web/*.fth \
  web/js64.fth web/jsheap.fth web/jsnum.fth web/jsval.fth web/jslex.fth web/jsparse.fth web/jsrun.fth web/jscoro.fth web/jsgen.fth web/jslib.fth web/jspre.fth web/jshost.fth web/jsmath.fth web/jstext.fth web/jsbytes.fth web/jsjson.fth web/jsdate.fth web/jsasync.fth web/jsmaps.fth web/jsproxy.fth web/jsuni.fth web/jsregexp.fth web/jsuri.fth web/jsbig.fth web/jsintl.fth web/jsiter.fth web/js.fth web/jsarm.fth web/jsmods.fth web/wasm.fth web/waops.fth web/waread.fth web/wadecode.fth web/wabridge.fth web/warun.fth web/wine.fth web/winedit.fth web/domjs.fth web/dom.fth web/domout.fth web/domcanvas.fth web/domgl.fth web/gltiles.fth web/glclient.fth web/glcalls.fth web/glserver.fth web/domnet.fth web/domapi.fth web/jsinside.fth web/pageinside.fth web/boxview.fth web/todo.htm web/pairs.htm web/balls.htm web/cube.htm web/plasma.htm web/sparks.htm
put sys web/models.fth web/models.txt
put bt phone/bt/*.fth forth/bt.fth
put games phone/games/*.fth disk/games/snake.fth disk/games/rogue.fth disk/games/cogward.fth disk/games/coggfx.fth disk/games/embers.fth
put doom phone/doom/*.fth $(ls doom/*.fth | grep -v -e /doom.fth -e x86 -e pc.fth) forth/gpudoom.fth build/doom1.wad   # not the PC's part
put quake phone/quake/*.fth quake/*.fth build/quake/pak0.pak
wine_exe=${WINE_PHONE_EXE:-${NOTEPAD_EXE:-}}
if [ -n "$wine_exe" ]; then
  # Optional local test fixtures. Keep them out of normal phone images.
  cp "${WINE_WASM:?set WINE_WASM to the Wine module}" build/nc/wine.bin
  cp "$wine_exe" build/nc/app.exe
  if [ -n "${WINE_PAK:-}" ]; then
    node tools/winepak.js "$WINE_PAK" build/nc/pack.bin
    put web build/nc/pack.bin tools/winefiles.js
  fi
  put web build/nc/wine.bin build/nc/app.exe tools/notepad.htm tools/notepad.js tools/notepad.fth tools/winegl.js tools/winegl.fth
fi
node tools/ramfat.js build/nc/rd build/nc/forth.bin $files
o=build/${out##*/}; mv build/nc/rd $o.rd; mv build/nc/rd.kernel $o.bin
node tools/bootimg.js $o.bin $o.img $o.rd
