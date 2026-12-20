\ A web browser in a web page: pages as pixels, for mouse, fingers and keys. The pages are files on this disk, or from
\ the server that this page came from. Close, then BROWSE-TEXT shows the last one as text, BROWSE-GPU by
\ the GPU. gl.fth has to be the first: later files use some of its names again.
INCLUDE /sys/gpu.fth
INCLUDE /web/gl.fth
INCLUDE /web/html.fth
INCLUDE /web/text.fth
INCLUDE /web/letters.fth
INCLUDE /web/css.fth
INCLUDE /web/classes.fth
INCLUDE /web/layout.fth
INCLUDE /web/get.fth
INCLUDE /web/paint.fth
INCLUDE /web/view.fth
INCLUDE /sys/canvas.fth
INCLUDE /web/tiles.fth
: BROWSE-ON ( a u -- ) OPEN-TYPED DROP BROWSE-FB ;       \ S" /web/start.htm" BROWSE-ON
S" /web/start.htm" BROWSE-ON
