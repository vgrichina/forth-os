#!/bin/sh
# Forth for Node and for a web page, see WEB.md: node vm/js.js build/js.img, or all of build/page on any
# web server. The disk: the programs of disk/, with web-os/sys in place of what is for the PC
set -e
cd "$(dirname "$0")/.."
W=build/page; mkdir -p $W/sys
sed '/^\\ --- a system saved/,$d' forth/fat.fth > $W/sys/fat.fth                      # no SAVE here
sed '/^\\ mov edx,ebx; pop eax/,/RELEASE ;/d' disk/sys/write.fth > $W/sys/write.fth   # SECTOR! is in disk.fth
node tools/cross.js build/js.img $(for f in core boot js lang; do echo forth/$f.fth; done) \
  web-os/host.fth forth/text.fth forth/font.fth web-os/screen.fth forth/console.fth web-os/ticks.fth web-os/tasks.fth \
  forth/room.fth forth/source.fth web-os/disk.fth $W/sys/fat.fth web-os/start.fth
# of the phone's forth/gpu.fth: numbers, memory and images; the cube
parts() { for p; do sed -n "$p" forth/gpu.fth; done; }
parts '/^: FLOAT /,/OR OR ;/p' '/^: TAKE /,/^: FRESH /p' '/^: .PIXELS /,/LINE-OF ;$/p' > $W/sys/gpuparts.fth
parts '/^: PIXELS!/,/2DROP ;/p' '/^: INKED /,/2DROP DROP ;/p' > $W/sys/gpupixels.fth
parts '/^\\ --- demo: a cube/,$p' > $W/sys/gpucube.fth
sed -n '/^\\ --- BALL rolls/,/DISC PAGE ;/p' forth/sensors.fth > $W/sys/ball.fth
# Where the phone says how to keep a note, the page says how it does that
sed -e 's/The notes are in memory only.*"/The notes stay in this browser, on this computer. Nothing is sent."/' -e 's/To keep one, with.*"/To have one as a file among your downloads, type at the prompt (F10):"/' \
  -e 's/node tools.get.js "/download "/' -e 's/ ." =note.wav"//' phone/voice.fth > $W/voice.fth
# the front end of Doom and Quake
mkdir -p $W/doom $W/quake
{ cat web-os/doom/pc.fth; sed -n '/^\\ --- keys: scancodes/,$p' doom/pc.fth; } > $W/doom/pc.fth
sed -e '/^: CHARS /{' -e 'r web-os/quake/keys.fth' -e 'd' -e '}' quake/main.fth > $W/quake/main.fth
put() { d=$1; shift; for f; do files="$files $d/=$f"; done; }
files="web-os/readme.txt disk/guide.fth web-os/browser.fth web-os/doom.fth web-os/quake.fth web-os/race.fth disk/hello.fth disk/mandel.fth disk/teapot.fth disk/paint.fth disk/orbs.fth disk/tracker.fth disk/demo.mod"
files="$files phone/ball.fth phone/beer.fth phone/compass.fth phone/cube.fth phone/vader.fth phone/new/cores.fth phone/new/ray.fth phone/new/camera.fth $W/voice.fth"
put sys web-os/sys/*.fth forth/mix64.fth $W/sys/write.fth $W/sys/gpu*.fth $W/sys/ball.fth phone/sys/tap.fth demos/*.fth
for f in keep cp see nc ray mod; do put sys disk/sys/$f.fth; done
for f in snake rogue asteroids cogward coggfx embers; do put games disk/games/$f.fth; done
for f in defs trig wad map draw render things info play1 sound play2 play3 play4 play5 hud game; do put doom doom/$f.fth; done
put doom web-os/doom/js.fth $W/doom/pc.fth doom/LICENSE
for f in math pak bsp world model vm space rules physics sound client hud fly menu; do put quake quake/$f.fth; done
put web web/gl.fth web/url.fth web/html.fth web/text.fth web/letters.fth web/css.fth web/rules.fth web/classes.fth web/layout.fth web/grid.fth web/places.fth web/get.fth web/change.fth web/gzip.fth web/png.fth web/jpeg.fth web/gif.fth web/vp8.fth web/webp.fth web/svg.fth web/kinds.fth web/paint.fth web/canvasjs.fth web/canvaspl.fth web/path2d.fth web/canvas2d.fth web/pictures.fth web/view.fth web/tiles.fth web/start.htm web/jsjs.fth web/jsheap.fth web/jsnum.fth web/jsops.fth web/jsval.fth web/jslex.fth web/jsparse.fth web/jsrun.fth web/jscoro.fth web/jsgen.fth web/jslib.fth web/jspre.fth web/jshost.fth web/jsmath.fth web/jstext.fth web/jsbytes.fth web/jsjson.fth web/jsdate.fth web/jsasync.fth web/jsmaps.fth web/jsproxy.fth web/jsuni.fth web/jsregexp.fth web/jsuri.fth web/jsbig.fth web/jsintl.fth web/jsiter.fth web/js.fth web/jsmods.fth web/wasm.fth web/waops.fth web/domjs.fth web/dom.fth web/domout.fth web/domcanvas.fth web/domgl.fth web/gltiles.fth web/domapi.fth web/cube.htm web/plasma.htm web/sparks.htm web/todo.htm web/pairs.htm web/balls.htm
put quake web-os/quake/js.fth $W/quake/main.fth quake/LICENSE
node tools/ramfat.js $W/disk.img /dev/null $files; rm $W/disk.img.kernel; rm -r $W/sys $W/doom $W/quake $W/voice.fth
cp vm/js.js web-os/index.html web-os/sw.js build/js.img $W
