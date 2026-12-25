\ Optional offline Notepad fixture. At the phone prompt INCLUDE /web.fth
\ then INCLUDE /web/notepad.fth and run NOTEPAD. See BROWSER.md.
HEX NATIVE-OFF
VARIABLE NP-BOX  0 NP-BOX !
: NP-CHECK ( ok -- ) 0= IF S" Notepad page did not answer" ERROR THEN ;
: NP-CLOSE ( -- ) NP-BOX @ ?DUP IF KILL-INSIDE 0 NP-BOX ! THEN ;
: NP-STEP ( x y kind -- ) NP-BOX @ S" INPUT>" WEB-RUN NP-CHECK ;
: NP-TURNS ( -- ) 8 FOR 0 0 0 NP-STEP NEXT ;
: NP-JS ( a u -- ) NP-BOX @ S" SCRIPT>" WEB-RUN NP-CHECK ;
\ Restrict the fixture provider to fixed files in this page. Restore
\ the normal browser provider immediately after each synchronous read.
: NP-SAME? ( a u a u -- f ) ROT OVER = IF SAME? ELSE 2DROP DROP 0 THEN ;
: NP-GET ( url u -- a u status end u )
  2DUP S" https://notepad.invalid/module.wasm" NP-SAME? IF
    2DROP S" /web/wine.bin" RESOLVE FETCH C8 S" https://notepad.invalid/module.wasm" EXIT THEN
  2DUP S" https://notepad.invalid/pack.bin" NP-SAME? IF
    2DROP S" /web/pack.bin" RESOLVE FETCH C8 S" https://notepad.invalid/pack.bin" EXIT THEN
  S" https://notepad.invalid/app.exe" NP-SAME? IF
    S" /web/app.exe" RESOLVE FETCH C8 S" https://notepad.invalid/app.exe" EXIT THEN
  0 0 0 0 0 ;
: NP-FETCH ( -- ) NP-BOX @ S" GET>" WEB-RUN NP-CHECK ;
: NP-ANSWER ( -- )
  NP-TURNS S" 'BOX-GET" WEB-RUN DUP @ >R DUP >R ['] NP-GET SWAP !
  ['] NP-FETCH CATCH R> R> SWAP ! THROW NP-TURNS ;
: NP-PREPARE ( -- )
  NP-CLOSE S" PAGE-MOULD" WEB-RUN NP-CHECK
  S" PAGE-BOX" WEB-RUN DUP NP-BOX ! NP-CHECK
  S" https://notepad.invalid/" NP-BOX @ S" PAGE-ADDRESS!" WEB-RUN NP-CHECK
  S" /web/notepad.htm" RESOLVE FETCH 3 168 NP-BOX @ S" SHOW-INSIDE" WEB-RUN NP-CHECK
  NP-BOX @ S" WAKE-PAGE" WEB-RUN NP-CHECK NP-TURNS
  S" /web/notepad.js" RESOLVE FETCH NP-JS
  S" fetch('module.wasm').then(r=>r.arrayBuffer()).then(b=>globalThis.binary=b);0" NP-JS NP-ANSWER
  S" globalThis.mod=new WebAssembly.Module(binary);WebAssembly.Module.exports(mod).length" NP-JS
  S" globalThis.host={memory:new WebAssembly.Memory({initial:8192,maximum:8192,shared:true})};for(const i of WebAssembly.Module.imports(mod))if(i.kind==='function')host[i.name]=()=>0;globalThis.view=displayHost(host);0" NP-JS ;
: NP-LINK
  S" globalThis.e=new WebAssembly.Instance(mod,{host}).exports;Object.keys(e).length" NP-JS
  S" fetch('app.exe').then(r=>r.arrayBuffer()).then(b=>globalThis.exe=new Uint8Array(b));0" NP-JS NP-ANSWER
  S" new Uint8Array(host.memory.buffer).set(exe,e.get_staging());e.load_pe(exe.length)" NP-JS ;
: NP-START NP-PREPARE NP-LINK ;
: NP-BOOT ( -- )
  S" e.init_dx_com_thunks();e.run(1);e.get_eip()" NP-JS
  S" e.run(24);e.get_eip()" NP-JS S" e.run(11);e.get_eip()" NP-JS
  S" e.run(32);e.get_eip()" NP-JS S" e.run(60);e.get_eip()" NP-JS
  2 FOR S" e.run(64);e.get_eip()" NP-JS NEXT
  3 FOR S" e.run(32);e.get_eip()" NP-JS NEXT
  \ Let the editor resize and repaint in its own browser turn.
  S" e.run(24);e.get_eip()" NP-JS S" e.run(1);e.get_eip()" NP-JS
  7 FOR S" e.run(32);e.get_eip()" NP-JS NEXT
  S" globalThis.editor=mountNotepad(e,host.memory,view);editor.ready" NP-JS NP-TURNS ;
\ The viewer assigns DOC# during its initial layout. Hand the prepared
\ page to the tab system on its first turn, when that number is final.
VARIABLE NP-OLD-TURN
: NP-ATTACH
  NP-OLD-TURN @ S" 'DOM-TURN" WEB-RUN !
  3 S" NEW-ZOOM" WEB-RUN !
  NP-BOX @ S" BOX-BACK" WEB-RUN 0 NP-BOX !
  NP-OLD-TURN @ EXECUTE ;
: NP-VIEW ( -- )
  NP-BOX @ NP-CHECK
  S" /web/notepad.htm" S" OPEN-TYPED" WEB-RUN NP-CHECK
  S" 'DOM-TURN" WEB-RUN DUP @ NP-OLD-TURN ! ['] NP-ATTACH SWAP !
  ['] BROWSE-FB CATCH NP-OLD-TURN @ S" 'DOM-TURN" WEB-RUN ! THROW ;
: NP-RUN NP-START NP-BOOT NP-VIEW ;
: NOTEPAD ['] NP-RUN CATCH NP-CLOSE THROW ;
