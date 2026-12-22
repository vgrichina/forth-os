\ camera.fth: the picture of the browser's camera, for phone/new/camera.fth. The browser asks the user; the page
\ puts each picture into shared memory, without sound, and nothing is stored or sent. A tap or a key ends it;
\ 1 is the picture, 2 has 216 colours, 3 is made of letters. The camera goes off however the program ends.
INCLUDE /sys/vga.fth
HEX
AC00000 CONSTANT SEEN              \ 640 x 480 cells, bytes r g b FF
10B098 CONSTANT CAM                \ 0 off, 1 the browser asks, 2 on, 3 refused; 4 further: pictures so far
CODE CAM-HOST  tell(`
  var watching, camStream; camOff = () => {
    watching = undefined; camStream?.getTracks().forEach(t => t.stop()); camStream = undefined; I[0x10B098 >> 2] = I[0x10B09C >> 2] = 0; };
  var camOn = async () => {
    camOff(); I[0x10B098 >> 2] = 1;
    const mine = watching = {};
    try {
      const s = await navigator.mediaDevices.getUserMedia({ video: { width: 640, height: 480 } });
      if (watching !== mine) return s.getTracks().forEach(t => t.stop());        /* the program has ended meanwhile */
      camStream = s; const v = document.createElement('video'), c = new OffscreenCanvas(640, 480).getContext('2d', { willReadFrequently: true });
      v.muted = true; v.srcObject = s; await v.play();
      const next = () => { if (watching !== mine) return; v.requestVideoFrameCallback(next);
        const k = Math.max(640 / v.videoWidth, 480 / v.videoHeight), w = v.videoWidth * k, h = v.videoHeight * k;
        c.drawImage(v, (640 - w) / 2, (480 - h) / 2, w, h); U.set(c.getImageData(0, 0, 640, 480).data, 0xAC00000); I[0x10B09C >> 2]++; };
      I[0x10B098 >> 2] = 2; v.requestVideoFrameCallback(next);
    } catch (e) { if (watching === mine) { camOff(); I[0x10B098 >> 2] = 3; } } }; `) ;
CAM-HOST
\ As a mirror shows it. Each of these takes the picture to the screen
CODE AS-SEEN   to -- { for (let y = 0, a = 0xAC00000; y < 480; y++) for (let x = 639; x >= 0; x--, a += 4)
  M[to + (y * 640 + x) * 4 >> 2] = B[a] << 16 | B[a + 1] << 8 | B[a + 2]; } ;
\ 6 steps each of red, green and blue; what is between them becomes a pattern of dots
CODE IN-216    to -- { const dots = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  for (let y = 0, a = 0xAC00000; y < 480; y++) for (let x = 639; x >= 0; x--, a += 4) {
    const d = dots[y % 4 * 4 + x % 4] * 3.2, step = n => Math.floor((n + d) / 51) * 51;
    M[to + (y * 640 + x) * 4 >> 2] = Math.min(255, step(B[a])) << 16 | Math.min(255, step(B[a + 1])) << 8 | Math.min(255, step(B[a + 2])); } } ;
\ Each cell of text has the mean of 8 x 19 pixels: the lighter, the more ink; and the colour of the 16 next to it
CODE IN-LETTERS  -- { const ramp = ' .:-=+*#%@'; for (let row = 0; row < 25; row++) for (let col = 0; col < 80; col++) {
    let r = 0, g = 0, b = 0;
    for (let y = row * 19; y < row * 19 + 19; y += 3) for (let x = col * 8; x < col * 8 + 8; x += 2) { const a = 0xAC00000 + (y * 640 + 639 - x) * 4; r += B[a]; g += B[a + 1]; b += B[a + 2]; }
    r /= 28; g /= 28; b /= 28; const light = Math.max(r, g, b) || 1, high = light > 110 ? 8 : 0, on = n => n > light * 0.75 ? 1 : 0, a = 0x118000 + (row * 80 + col) * 2;
    B[a] = ramp.charCodeAt(Math.min(9, (r * 0.3 + g * 0.6 + b * 0.1) / 25.6 | 0)); B[a + 1] = high | on(r) * 4 | on(g) * 2 | on(b); } } ;
VARIABLE EFFECT   VARIABLE SEEN#   VARIABLE HELD
: SCREEN-FOR ( effect -- ) DUP EFFECT !  3 = IF 0 PIXELS ! 7FFF CURSOR-AT ! ELSE 20 MODE640 THEN ;
: TAPPED?  ( -- f ) MOUSE-AT 8 + @ DUP HELD @ 0= AND SWAP HELD ! ;       \ pressed just now
: ONE      ( -- )
  EFFECT @ DUP 1 = IF LFB @ AS-SEEN THEN  DUP 2 = IF LFB @ IN-216 THEN  3 = IF IN-LETTERS THEN ;
: FILMING  ( -- )
  CLEAN-UP  -1 HELD !  1 CAM !  S" camOn()" TELL  BEGIN CAM @ 1 = WHILE 10 NAP INKEY IF EXIT THEN REPEAT
  CAM @ 2 = 0= IF EXIT THEN  1 SCREEN-FOR
  BEGIN
    CAM 4 + @ DUP SEEN# @ = IF DROP 4 NAP ELSE SEEN# ! ONE THEN
    INKEY DUP 31 34 WITHIN IF 30 - SCREEN-FOR 0 THEN  TAPPED? OR UNTIL ;
: CAMERA   ( -- )
  0 SEEN# !  ['] FILMING ['] SHOWING CATCH  CAM @ 3 =  S" camOff()" TELL 0 CAM !
  IF ." The browser gives no camera." CR THEN  THROW ;
DECIMAL
