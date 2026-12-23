\ Media for web-os: the host's decoder plays bounded audio/video data, and copies video pixels for the painter.
\ No media URL is fetched by the host. The page may supply a data URL, or bytes it has fetched through the DOM.
HEX  NATIVE-ON
CREATE MEDIA-STATES 100 ALLOT  MEDIA-STATES 100 ERASE
CREATE MEDIA-COPY 40 ALLOT
CREATE MEDIA-NODES 10 ALLOT  MEDIA-NODES 10 ERASE
CODE MEDIA-HOST  state -- { J.media = { state, ids: [0,0,0,0], serial: 0, room: 0, frames: [0,0,0,0], stable: [0,0,0,0], sizes: [null,null,null,null] };
  tell(`
  var forthMedia = new Map(), forthMediaRoom = 0;
  var forthMediaEvents = ['loadstart','loadedmetadata','loadeddata','canplay','canplaythrough','play','playing','pause','ended','timeupdate','seeking','seeked','durationchange','error','waiting'];
  var forthMediaClose = (slot, token) => {
    const m = forthMedia.get(slot); if (!m || token !== undefined && m.token !== token) return;
    forthMedia.delete(slot); clearInterval(m.timer); m.el.pause(); m.el.removeAttribute('src'); m.el.load();
  };
  var forthMediaReset = () => { for (const slot of forthMedia.keys()) forthMediaClose(slot); };
  var forthMediaOpen = (slot, token, src, flags) => {
    forthMediaClose(slot);
    const at = (${state} >> 2) + slot * 16;
    for (let i = 0; i < 16; i++) Atomics.store(I, at + i, i === 0 ? 1 : i === 3 ? -1 : 0);
    if (typeof document !== 'object' || !/^data:(audio|video)\\/[a-z0-9.+-]+;base64,/i.test(src) || src.length > 2097152) {
      Atomics.store(I, at + 7, 4); Atomics.or(I, at + 9, 1 << 13); return;
    }
    const el = document.createElement(flags & 1 ? 'video' : 'audio'), m = { token, el, at };
    forthMedia.set(slot, m); el.preload = 'auto'; el.muted = !!(flags & 2); el.loop = !!(flags & 4); el.playsInline = true;
    const live = () => forthMedia.get(slot) === m;
    const ms = v => Number.isFinite(v) ? Math.min(2147483647, Math.round(v * 1000)) : -1;
    const sync = () => { if (!live()) return;
      const values = [+el.paused | (+el.ended << 1), el.readyState, el.networkState, ms(el.duration), ms(el.currentTime), el.videoWidth || 0, el.videoHeight || 0, el.error?.code || 0];
      values.forEach((v, i) => Atomics.store(I, at + i, v));
      const buffered = el.buffered; Atomics.store(I, at + 13, buffered.length ? ms(buffered.start(0)) : 0);
      Atomics.store(I, at + 14, buffered.length ? ms(buffered.end(buffered.length - 1)) : 0); Atomics.store(I, at + 15, buffered.length ? 1 : 0); };
    m.sync = sync;
    forthMediaEvents.forEach((name, i) => el.addEventListener(name, () => { if (live()) { sync(); Atomics.or(I, at + 9, 1 << i); } }));
    if (flags & 1 && forthMediaRoom && el.requestVideoFrameCallback) {
      const c = new OffscreenCanvas(1,1), b = c.getContext('2d', {willReadFrequently:true}), to = forthMediaRoom + slot * 0xC0000;
      const frame = () => { if (!live()) return; el.requestVideoFrameCallback(frame);
        if (!el.videoWidth || !el.videoHeight) return;
        const scale = Math.min(1, 320 / el.videoWidth, 180 / el.videoHeight), w = Math.max(1, Math.round(el.videoWidth * scale)), h = Math.max(1, Math.round(el.videoHeight * scale));
        if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
        b.drawImage(el, 0, 0, w, h);
        const data = b.getImageData(0, 0, w, h).data;
        Atomics.add(I, at + 10, 1); U.set(data, to); Atomics.store(I, at + 11, w); Atomics.store(I, at + 12, h); Atomics.add(I, at + 10, 1);
      };
      el.requestVideoFrameCallback(frame);
    }
    m.timer = setInterval(sync, 50); el.src = src; el.load(); sync();
  };
  var forthMediaCommand = (slot, token, op, value) => {
    const m = forthMedia.get(slot); if (!m || m.token !== token) return;
    const { el, at } = m, live = () => forthMedia.get(slot) === m;
    if (op === 7) { forthMediaClose(slot, token); return; }
    try {
      if (op === 0) { Atomics.store(I, at + 8, 1); el.play().then(() => { if (live()) { Atomics.store(I, at + 8, 2); m.sync(); } }, e => { if (live()) Atomics.store(I, at + 8, e.name === 'NotAllowedError' ? -1 : -2); }); }
      else if (op === 1) el.pause();
      else if (op === 2) el.currentTime = Math.max(0, value / 1000);
      else if (op === 3) el.muted = !!value;
      else if (op === 4) el.volume = Math.max(0, Math.min(1, value / 1000));
      else if (op === 5) el.playbackRate = Math.max(.25, Math.min(4, value / 1000));
      else if (op === 6) el.loop = !!value;
      m.sync();
    } catch (e) { if (op === 0 && live()) Atomics.store(I, at + 8, -2); }
  }; `) } ;
MEDIA-STATES MEDIA-HOST
CODE MEDIA-ROOM! room -- { J.media.room = room; tell(`forthMediaRoom = ${room}`) } ;
CODE MEDIA-OPEN a u flags -- id {
  const m = J.media, src = new TextDecoder().decode(B.slice(a, a + u)), i = m.ids.indexOf(0); let id = 0;
  if (i >= 0 && src.length <= 2097152 && /^data:(audio|video)\/[a-z0-9.+-]+;base64,/i.test(src)) {
    id = i + 1; const token = ++m.serial; m.ids[i] = token; m.frames[i] = 0; m.sizes[i] = null;
    const at = (m.state >> 2) + i * 16; M.fill(0, at, at + 16); M[at] = 1; M[at + 3] = -1;
    tell(`forthMediaOpen(${i},${token},${JSON.stringify(src)},${flags})`);
  } } ;
CODE MEDIA-OPERATE id op value -- {
  const m = J.media, i = id - 1, token = m.ids[i];
  if (token && op >= 0 && op <= 7) { if (op === 0) Atomics.store(M, (m.state >> 2) + i * 16 + 8, 1);
    tell(`forthMediaCommand(${i},${token},${op},${value})`);
    if (op === 7) { m.ids[i] = 0; m.sizes[i] = null; } } } ;
CODE MEDIA-READ id to -- ok { const m = J.media, i = id - 1, ok = m.ids[i] ? -1 : 0;
  if (ok) { const at = (m.state >> 2) + i * 16; for (let j = 0; j < 16; j++) M[(to >> 2) + j] = j === 9 ? Atomics.exchange(M, at + j, 0) : Atomics.load(M, at + j); } } ;
CODE MEDIA-RESET { const m = J.media; m.ids.fill(0); m.sizes.fill(null); tell('forthMediaReset()'); } ;
CODE MEDIA-NEW-FRAME id -- f {
  const m = J.media, i = id - 1, at = (m.state >> 2) + i * 16; let f = 0;
  if (m.ids[i] && m.room) for (let tries = 0; tries < 3; tries++) {
    const seq = Atomics.load(M, at + 10); if (!seq || seq === m.frames[i] || (seq & 1)) break;
    const w = Atomics.load(M, at + 11), h = Atomics.load(M, at + 12), n = w * h * 4;
    if (w < 1 || w > 320 || h < 1 || h > 180) break;
    const source = m.room + i * 0xC0000, slot = 1 - m.stable[i], to = source + (slot + 1) * 0x40000;
    B.copyWithin(to, source, source + n);
    if (Atomics.load(M, at + 10) === seq) { m.frames[i] = seq; m.stable[i] = slot; m.sizes[i] = [to,w,h]; f = -1; break; }
  } } ;
CODE MEDIA-PIXELS id -- a w h { const p = J.media.sizes[id - 1], a = p?.[0] || 0, w = p?.[1] || 0, h = p?.[2] || 0 } ;
NATIVE-OFF
: MEDIA-NODE ( id -- a ) 1- 4 * MEDIA-NODES + ;
: MEDIA-END ( -- ) MEDIA-RESET MEDIA-NODES 10 ERASE ;
' MEDIA-END 'MEDIA-END !
DOM-LIB LIB !
: X-MEDIA-LOAD 0 N-ARG >R 1 T-ARG DUP 200000 U> IF 2DROP R> DROP 0 INT>V EXIT THEN
  2 I-ARG MEDIA-OPEN DUP IF R> OVER MEDIA-NODE ! ELSE R> DROP THEN INT>V ;  3 M: mediaLoad
: X-MEDIA-OP 0 I-ARG DUP >R 1 I-ARG DUP 7 = IF R@ 1 5 WITHIN IF 0 R@ MEDIA-NODE ! THEN THEN 2 I-ARG MEDIA-OPERATE R> DROP UNDEF ;  3 M: mediaOp
: X-MEDIA-STATE 0 I-ARG MEDIA-COPY MEDIA-READ IF
  10 FOR 10 R@ - 4 * MEDIA-COPY + @ INT>V >JS NEXT 10 JARRAY JS> ELSE NULL THEN ;  1 M: mediaState
VARIABLE MEDIA-DRAWN-WAS  VARIABLE MEDIA-PIXELS-WAS
: MEDIA-DRAWN ( -- ) MEDIA-DRAWN-WAS @ EXECUTE AWAKE @ 0= IF EXIT THEN
  4 FOR R@ MEDIA-NODE @ ?DUP IF R@ MEDIA-NEW-FRAME IF CANVAS-NEW ELSE DROP THEN THEN NEXT ;
: MEDIA-PAINT ( n -- a w h | 0 )
  4 FOR R@ MEDIA-NODE @ ?DUP IF LAID-AT OVER = IF R@ MEDIA-PIXELS ?DUP IF >R >R NIP R> R> R> DROP EXIT ELSE 2DROP THEN THEN THEN NEXT
  MEDIA-PIXELS-WAS @ EXECUTE ;
'DRAWN @ MEDIA-DRAWN-WAS ! ' MEDIA-DRAWN 'DRAWN !
'PIXELS @ MEDIA-PIXELS-WAS ! ' MEDIA-PAINT 'PIXELS !
: MEDIA-ROOM ( -- ) CANVAS-ROOM @ 300000 U> IF 300000 NEGATE CANVAS-ROOM +! CANVAS-AT @ CANVAS-ROOM @ + MEDIA-ROOM! THEN ;
DECIMAL
