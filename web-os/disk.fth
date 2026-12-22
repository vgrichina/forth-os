\ disk.fth: a disk of 64 MB in memory for fat.fth. The page loads disk.img, see tools/ramfat.js,
\ and from the first change on keeps the whole disk in the browser's IndexedDB: then that one is
\ loaded, also when there is a new disk.img. FRESH-DISK gives up the changes. In Node the disk is
\ the second argument, and changes are lost. Loaded after source.fth.
HEX
4000000 CONSTANT DISK              \ above it: pictures, sound
\ Blocks of 4 KB. They are saved when nothing was written for 0.2 s: all in one transaction, so
\ what is kept is never half a change. Only one page at a time may do that
CODE DISK-HOST  tell(`
  var DISK = 0x4000000, dirty = new Set(), idle, store, saved = false, size = 0;
  var done = q => new Promise((ok, no) => { q.onsuccess = () => ok(q.result); q.onerror = () => no(q.error); });
  var kept = () => store.transaction('disk', 'readwrite', { durability: 'strict' }).objectStore('disk');
  var save = () => {
    clearTimeout(idle);
    if (!store || !dirty.size) return;
    if (!saved) for (let i = 0; i < size; i++) dirty.add(i);
    saved = true;
    const to = kept();
    for (const i of dirty) to.put(new Uint8Array(mem, DISK + i * 4096, 4096).slice(), i);
    dirty.clear(); };
  var written = lba => { dirty.add(lba >> 3); clearTimeout(idle); idle = setTimeout(save, 200); };
  var fresh = () => { dirty.clear(); if (store) kept().clear().onsuccess = () => location.reload(); };
  var load = async () => {
    const to = new Uint8Array(mem, DISK);
    if (node) { if (!process.argv[3]) return 2; to.set(process.getBuiltinModule('fs').readFileSync(process.argv[3])); return 1; }
    try {
      if (await new Promise(go => navigator.locks.request('disk', { ifAvailable: true },
        lock => { go(lock); return lock && new Promise(() => {}); }))) {
        const q = indexedDB.open('forth-os');
        q.onupgradeneeded = () => q.result.createObjectStore('disk');
        store = await done(q);
        onpagehide = save; }
    } catch (e) { console.warn(e); }
    if (store) {
      const from = store.transaction('disk').objectStore('disk'), [blocks, data] = await Promise.all([done(from.getAllKeys()), done(from.getAll())]);
      blocks.forEach((b, i) => to.set(data[i], b * 4096));
      if (saved = blocks.length > 0) return 1; }
    const f = await fetch('disk.img');
    if (!f.ok) return 2;
    const image = new Uint8Array(await f.arrayBuffer());
    to.set(image); size = Math.ceil(image.length / 4096);
    return store ? 1 : 3; };
  load().catch(e => (console.warn(e), 2)).then(n => {
    M.setInt32(0x10B030, n, true); Atomics.notify(new Int32Array(mem), 0x10B030 / 4); }); `) ;
DISK-HOST
CODE DISK?     -- f { Atomics.wait(new Int32Array(mem), 0x10B030 / 4, 0, 30000); const f = -(at(0x10B030) % 2) } ;
CODE WRITTEN   lba -- { tell(`written(${lba})`) } ;
: FRESH-DISK   S" fresh()" TELL ;
CODE CARRY     from to u -- { B.copyWithin(to,from,from+u) } ;
: SECTOR   ( lba a -- ) SWAP 9 LSHIFT DISK + SWAP 200 CARRY ;
: SECTOR!  ( lba a -- ) OVER WRITTEN  SWAP 9 LSHIFT DISK + 200 CARRY ;
\ DOWNLOAD notes/note01.wav: a file of this disk goes to the computer's own, as a download
CODE GIVE  a u name n -- { const text = String.fromCharCode(...B.slice(name, name + n));
  tell(`{ const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([U.slice(${a}, ${a + u})])); a.download = ${JSON.stringify(text)}; a.click(); }`) } ;

\ --- what programs expect of a PC: the clock, at ports 70 and 71 ---
VARIABLE CLOCK-REG
: PC!      ( c port -- ) 70 = IF CLOCK-REG ! ELSE DROP THEN ;
CODE CLOCK@  i -- bcd { const d = new Date(), n = { 0: d.getSeconds(), 2: d.getMinutes(), 4: d.getHours(), 6: d.getDay() + 1,
  7: d.getDate(), 8: d.getMonth() + 1, 9: d.getFullYear() % 100 }[i] || 0, bcd = (n / 10 | 0) * 16 + n % 10 } ;
: PC@      ( port -- c ) 71 = IF CLOCK-REG @ CLOCK@ ELSE 0 THEN ;

\ --- nothing is read-only here; from now on variables are in the dictionary ---
: SEAL     SEALED @ 0= IF HERE FFF + -1000 AND DUP DP ! SEALED !  0 VP ! THEN ;
