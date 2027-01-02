\ browse.fth: the house of the web browser, text and pixels, for browser.fth and pixels.fth. It stands on Wi-Fi's house
\ and has one of its own, the large one, where only browser.fth comes, too.
INCLUDE /sys/reside.fth
HEX
S" wifi pcie wifi wpa wlan net time gzip url http ownnet page fetch " 0 HOUSE-IN
: GONE?     ( -- f ) \ is the last word there still ours?
  2 NOTE-OF @ 8 + S" BROWSER-PIXELS" ROT COUNT 3F AND ROT OVER = IF SAME? 0= ELSE 2DROP DROP -1 THEN ;
: ?GONE     ( -- ) 2 NOTE-OF @ IF GONE? IF 0 2 NOTE-OF ! THEN THEN ;   ?GONE
\ The words here see all of Wi-Fi's, and below them those of files and fingers, which are newer than the disk
: LOWEST    ( entry -- entry ) BEGIN DUP @ 0 HOUSE DUP 100000 + WITHIN WHILE @ REPEAT ;
: ON-WIFI   ( a u -- ) \ a house sees what is older than the newest DISK-AT: that is the one made after this
  S" COMMANDER" FIND 0 NOTE-OF @ LOWEST !
  LATEST @ @ >R  0 NOTE-OF @ LATEST @ !  -1 SEEN !
  2 ['] HOUSE-IN CATCH  R> LATEST @ !  -1 SEEN !  THROW ;
\ Later files use some names again (EDGE, NOTE, LEVEL), so the order matters: gl first, tls before text. gl and tiles only
\ if there are words for the GPU
: BROWSER-FILES ( -- a u )
  S" GPU-OPEN" FIND IF
    S" web gl glsl64 glslpre glsl glsla4 glslgpu webgl glalone crypto crypto64 random x509 tls html text page login formpost letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint paint64 canvas64 path2d canvas2d pictures view canvas tiles js64 jsheap jsnum jsval jslex jsparse jsrun jscoro jsgen jslib jspre jshost jsmath jstext jsbytes jsjson jsdate jsasync jsmaps jsproxy jsuni jsregexp jsuri jsbig jsintl jsiter js jsarm jsmods wasm waops domjs dom domout domcanvas domgl gltiles domnet domapi jsinside pageinside boxview glserver glcalls scripts media session "
  ELSE S" web crypto crypto64 random x509 tls html text page login formpost letters css rules classes layout grid places get change png jpeg gif vp8 webp svg kinds paint paint64 canvas64 path2d canvas2d pictures view canvas js64 jsheap jsnum jsval jslex jsparse jsrun jscoro jsgen jslib jspre jshost jsmath jstext jsbytes jsjson jsdate jsasync jsmaps jsproxy jsuni jsregexp jsuri jsbig jsintl jsiter js jsarm jsmods wasm waops domjs dom domout domcanvas domnet domapi jsinside pageinside boxview scripts session " THEN ;
VARIABLE DISK-AT                  \ the newest word when ON-WIFI runs
BROWSER-FILES ON-WIFI
: ?SD-WEB  S" SD-WEB-REBIND" FIND ?DUP IF 4 + @ EXECUTE THEN ;
?SD-WEB
