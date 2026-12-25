\ A web browser in a web page: pages as pixels, for mouse, fingers and keys. The pages are files on this disk, or from
\ the server that this page came from. Close, then BROWSE-TEXT shows the last one as text, BROWSE-GPU by
\ the GPU. gl.fth has to be the first: later files use some of its names again.
HEX
: MORE-ROOM ( -- ) HERE 2D00000 U< IF 2D00000 DP ! THEN ;   MORE-ROOM     \ where the phone has its large dictionary: 6 MB, no game uses them
DECIMAL
INCLUDE /sys/gpu.fth
HEX MORE-ROOM NATIVE-ON                                       \ gpu.fth may have gone back to the small dictionary
: 2SWAP ROT >R ROT R> ;   : BYTES> MOVE ;   : BLANK ERASE ;     \ wpa.fth has them, for gzip.fth
NATIVE-OFF DECIMAL
INCLUDE /web/gzip.fth
INCLUDE /web/gl.fth
INCLUDE /web/html.fth
INCLUDE /web/text.fth
INCLUDE /web/letters.fth
INCLUDE /web/css.fth
INCLUDE /web/rules.fth
INCLUDE /web/classes.fth
INCLUDE /web/layout.fth
INCLUDE /web/grid.fth
INCLUDE /web/places.fth
INCLUDE /web/get.fth
INCLUDE /web/change.fth
INCLUDE /web/png.fth
INCLUDE /web/jpeg.fth
INCLUDE /web/gif.fth
INCLUDE /web/vp8.fth
INCLUDE /web/webp.fth
INCLUDE /web/svg.fth
INCLUDE /web/kinds.fth
INCLUDE /web/paint.fth
INCLUDE /web/canvasjs.fth
INCLUDE /web/canvaspl.fth
INCLUDE /web/path2d.fth
INCLUDE /web/canvas2d.fth
INCLUDE /web/pictures.fth
INCLUDE /web/view.fth
INCLUDE /sys/canvas.fth
INCLUDE /web/tiles.fth
INCLUDE /sys/webgl.fth
NATIVE-ON
INCLUDE /web/jsjs.fth
INCLUDE /web/jsheap.fth
INCLUDE /web/jsnum.fth
INCLUDE /web/jsops.fth
INCLUDE /web/jsval.fth
INCLUDE /web/jslex.fth
INCLUDE /web/jsparse.fth
INCLUDE /web/jsrun.fth
INCLUDE /web/jscoro.fth
INCLUDE /web/jsgen.fth
INCLUDE /web/jslib.fth
INCLUDE /web/jspre.fth
INCLUDE /web/jshost.fth
INCLUDE /web/jsmath.fth
INCLUDE /web/jstext.fth
INCLUDE /web/jsbytes.fth
INCLUDE /web/jsjson.fth
INCLUDE /web/jsdate.fth
INCLUDE /web/jsasync.fth
INCLUDE /web/jsmaps.fth
INCLUDE /web/jsproxy.fth
INCLUDE /web/jsuni.fth
INCLUDE /web/jsregexp.fth
INCLUDE /web/jsuri.fth
INCLUDE /web/jsbig.fth
INCLUDE /web/jsintl.fth
INCLUDE /web/jsiter.fth
INCLUDE /web/js.fth
INCLUDE /web/jsmods.fth
INCLUDE /web/wasm.fth
INCLUDE /web/waops.fth
INCLUDE /web/domjs.fth
INCLUDE /web/dom.fth
INCLUDE /web/domout.fth
INCLUDE /web/domcanvas.fth
INCLUDE /web/domgl.fth
INCLUDE /web/gltiles.fth
INCLUDE /web/domapi.fth
INCLUDE /sys/media.fth
HEX 8000000 JS-AT !  2000000 JS-ROOM !        \ memory for scripts, 32 MB where Quake has its data
3400000 CANVAS-AT !  C00000 CANVAS-ROOM ! MEDIA-ROOM -1 WEBGL-ROOM !  DECIMAL         \ and for what they draw, below the disk
: BROWSE-ON ( a u -- ) OPEN-TYPED DROP BROWSE-FB ;       \ S" /web/start.htm" BROWSE-ON
S" /web/start.htm" BROWSE-ON
