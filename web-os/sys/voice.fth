\ voice.fth: the microphone and the speaker for phone/voice.fth, with the words that forth/voice.fth lists.
\ The browser asks the user. It brings the samples to 16000 a second and evens out how loud they are; a
\ thread of its own writes them into shared memory, and nothing else gets them. VOICE-OFF stops the tracks,
\ so the browser's sign that somebody listens goes out; so does KEY if a program ends without it.
HEX
A900000 CONSTANT HEARD             \ a ring of 100000 samples, 65 s: a page out of sight goes on slowly
10B090 CONSTANT MIC                \ 0 off, 1 the browser asks, 2 on, 3 refused; 4 further: samples heard
CODE MIC-HOST  tell(`
  var listening, micStream, micContext, recorder = '(' + (mem => {
    const I = new Int32Array(mem), S = new Int16Array(mem, 0xA900000, 0x100000);
    return ([[from]]) => {
      if (from) { let n = I[0x10B094 >> 2]; for (const x of from) S[n++ & 0xFFFFF] = Math.max(-1, Math.min(1, x)) * 32767; Atomics.store(I, 0x10B094 >> 2, n); }
      return true; }; }).toString() + ')';
  micOff = () => {
    listening = undefined; micStream?.getTracks().forEach(t => t.stop()); micContext?.close();
    micStream = micContext = undefined; I[0x10B090 >> 2] = I[0x10B094 >> 2] = 0; };
  var micOn = async () => {
    micOff(); I[0x10B090 >> 2] = 1;
    const mine = listening = {};
    try {
      const s = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1 } });
      if (listening !== mine) return s.getTracks().forEach(t => t.stop());       /* the program has ended meanwhile */
      micStream = s; const c = micContext = new AudioContext({ sampleRate: 16000 });
      const n = await hear(c, { processorOptions: [recorder, mem] });
      if (listening !== mine) return;
      c.createMediaStreamSource(s).connect(n).connect(c.destination);
      I[0x10B090 >> 2] = 2;
    } catch (e) { if (listening === mine) { micOff(); I[0x10B090 >> 2] = 3; } } }; `) ;
MIC-HOST
CODE MIC-ON  tell('micOn()') ;     \ voice.fth has a word TELL of its own
CODE MIC-OFF tell('micOff()') ;
CREATE V-OUT 800 ALLOT   VARIABLE V-WORD   VARIABLE V-USED   VARIABLE VOICE-GAPS
: VOICE-OFF ( -- ) MIC-OFF  0 MIC ! 0 V-USED ! ;
: VOICE-ON ( xt -- ok? )
  V-WORD !  0 VOICE-GAPS !  0 V-USED !  CLEAN-UP  1 MIC !  MIC-ON
  BEGIN MIC @ 1 = WHILE 10 NAP INKEY IF VOICE-OFF THEN REPEAT  MIC @ 2 = DUP 0= IF ." the browser gives no microphone" THEN ;
: VOICE-DO ( -- )
  MIC 4 + @ V-USED @ - 100000 > IF 1 VOICE-GAPS +!  MIC 4 + @ 80000 - V-USED ! THEN
  BEGIN MIC @ 2 =  MIC 4 + @ V-USED @ - 400 < 0= AND WHILE
    HEARD V-USED @ FFFFF AND 2* + V-OUT 800 CARRY  400 V-USED +!  V-OUT 400 V-WORD @ EXECUTE REPEAT ;

: SPEAK-ON ( -- ok? ) SOUND-ON IF 3E80 1 PCM-ON ELSE 0 THEN ;
: SPEAK    ( a n -- ) 2* PCM ;
: SPEAK-ROOM? ( -- f ) PCM-ROOM? ;
: SPEAK-LEFT ( -- n ) PCM-BYTES 2 / ;
: SPEAK-OFF ( -- ) PCM-OFF ;
: VOICE-END ( -- ) VOICE-OFF SPEAK-OFF ;

CODE S16@  a -- D.getInt16(a,true) ;
VARIABLE INK
\ As the phone is held x goes to the right, up to 780, and y down, up to 438; colors are rrggbb
CODE BOXED x y w h c -- { for (let i = x; i < x + w; i++) for (let j = y, a = 0xA000000 + i * 0xCC0 + (1077 - y) * 3; j < y + h; j++, a -= 3) {
  B[a] = c; B[a + 1] = c >> 8; B[a + 2] = c >> 16; } } ;
: BOX      ( x y w h -- ) INK @ BOXED ;
CODE LETTER  c glyph x y -- { for (let i = 0; i < 72; i++) for (let j = 0, a = 0xA000000 + (x + i) * 0xCC0 + (1077 - y) * 3; j < 129; j++, a -= 3) {
  const on = B[glyph + (j >> 3)] << (i / 9 | 0) & 128; B[a] = on ? c >> 16 : 0; B[a + 1] = on ? c >> 8 : 0; B[a + 2] = on ? c : 0; } } ;
: BIG      ( c color col line -- ) \ a letter of 3 x 3 cells in one of the 16 colors
  2B * >R 18 * >R  4 * PALETTE + @  SWAP 10 * FONT +  R> R> LETTER ;
: DRAWN    ( -- ) BEGIN SENDING? WHILE 1 NAP REPEAT ;
: PAINTED  ( xt -- ) DRAWN EXECUTE SEND ;
: TEXT-SHOWN ( -- ) DRAWN  FB @ SHOWN FONT LETTERS! IF SEND THEN ;
: TEXT-WIPES ( -- ) ALL-CHANGED ;
: READS    ( cluster a -- ) CHAIN DROP ;
