\ pcm.fth: samples to the speaker, with the words of forth/sound64.fth. They go through a ring in shared
\ memory to a thread of the browser that does nothing else. Browsers allow sound after the first key or click.
HEX
A800000 CONSTANT SOUND-RING        \ 10000 bytes
10B080 CONSTANT SOUND-IN           \ bytes written; 4 further bytes played. Both only rise
VARIABLE PCM-LIVE   VARIABLE PCM-AHEAD        \ is it on; how many bytes may wait, 1/8 s
CODE SOUND-HOST  tell(`
  var audio, hear = (context, node) => context.audioWorklet.addModule(source).then(() => new AudioWorkletNode(context, 'forth', node));
  var player = channels => '(' + (mem => {                     /* this runs in the other thread */
    const I = new Int32Array(mem), S = new Int16Array(mem, 0xA800000, 0x8000), ch = CHANNELS;
    return (_, [out]) => {
      let r = I[0x10B084 >> 2], n = Math.min(out[0].length, (Atomics.load(I, 0x10B080 >> 2) - r >> 1) / ch);
      for (let i = 0; i < n; i++, r += 2 * ch) out.forEach((to, c) => to[i] = S[(r >> 1) + c % ch & 0x7FFF] / 32768);
      Atomics.store(I, 0x10B084 >> 2, r);
      return true; }; }).toString().replace('CHANNELS', channels) + ')';
  var pcmOff = () => { audio?.close(); audio = undefined; };
  var pcmOn = (sampleRate, channels) => {
    pcmOff();
    const c = audio = new AudioContext({ sampleRate, latencyHint: 'interactive' });
    hear(c, { numberOfInputs: 0, outputChannelCount: [channels], processorOptions: [player(channels), mem] }).then(n => n.connect(c.destination)); };
  if (!node) { addEventListener('pointerdown', () => audio?.resume(), true); addEventListener('keydown', () => audio?.resume(), true); } `) ;
SOUND-HOST
: SOUND-ON ( -- ok? ) -1 ;
: PCM-OFF  ( -- ) 0 PCM-LIVE !  S" pcmOff()" TELL  SOUND-IN @ SOUND-IN 4 + ! ;
CODE PCM-START  rate channels -- { tell(`pcmOn(${rate},${channels})`) } ;
: PCM-ON   ( rate channels -- ok? ) \ 16 bits, signed
  PCM-OFF  0 SOUND-IN ! 0 SOUND-IN 4 + !  2DUP * 4 / PCM-AHEAD !  PCM-START  -1 DUP PCM-LIVE ! ;
: PCM-BYTES ( -- n ) SOUND-IN @ SOUND-IN 4 + @ - ;            \ not yet played
: PCM-LEFT ( -- n ) PCM-BYTES 3FF + A RSHIFT ;                \ the same in pieces of 400
: PCM-ROOM? ( -- f ) PCM-BYTES PCM-AHEAD @ < ;
CODE >RING /* a u -- */  const u = pop(), a = pop(), w = at(0x10B080);
  for (let i = 0; i < u; i++) B[0xA800000 + (w + i & 0xFFFF)] = B[a + i];
  Atomics.store(M, 0x10B080 >> 2, w + u) ;
: PCM      ( a u -- ) \ plays after what is there already; waits only for room
  PCM-LIVE @ 0= IF 2DROP EXIT THEN
  BEGIN DUP WHILE  BEGIN PCM-ROOM? 0= WHILE 4 NAP REPEAT
    2DUP 400 MIN DUP >R >RING  R@ - SWAP R> + SWAP REPEAT 2DROP ;
: PCM-END  ( -- ) \ lets all be heard
  PCM-LIVE @ IF BEGIN PCM-BYTES WHILE 4 NAP REPEAT 40 MS THEN PCM-OFF ;
: SOUND-OFF ( -- ) PCM-END ;
\ A triangle wave: 22050 samples a second, 10000 a period
VARIABLE WAVE   VARIABLE STEP#
CREATE NOTE-AT 1000 ALLOT
: SAMPLE   ( -- n ) STEP# @ WAVE +!  WAVE @ FFFF AND DUP 7FFF > IF FFFF SWAP - THEN 4000 - ;

\ ( buffer frames voice -- ) mix64.fth and sound.fth of the PC tell the cells of a voice. The first
\ makes mono, the volumes added; the second stereo. What is too loud is cut off
CODE MIXER
  J.mix = ch => { const voice = pop() >> 2, n = pop(); let o = pop() >> 1; const H = J.H ||= new Int16Array(mem), C = new Int8Array(mem);
    let p = M[voice], f = M[voice + 1] >>> 0; const step = M[voice + 2], g = M[voice + 3] >>> 0, end = M[voice + 4], loop = M[voice + 5];
    const l = M[voice + 6], r = M[voice + 7], cut = x => x > 32767 ? 32767 : x < -32768 ? -32768 : x;
    for (let i = 0; i < n; i++) {
      while (p >= end && loop) p -= loop;
      if (p >= end) break;
      const c = C[p];
      if (ch === 1) { H[o] = cut(H[o] + c * (l + r)); o++; }
      else { H[o] = cut(H[o] + c * l); H[o + 1] = cut(H[o + 1] + c * r); o += 2; }
      f += g; p += step; if (f >= 4294967296) { f -= 4294967296; p++; } }
    M[voice] = p; M[voice + 1] = f; } ;
MIXER
CODE MIX       J.mix(1) ;
CODE MIX-STEREO J.mix(2) ;
DECIMAL
