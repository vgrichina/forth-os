#!/usr/bin/env node
// web/boxview.fth on the emulated phone: with 2 SCRIPTS ! a page of the network runs its scripts only in a box, which
// paints it; a tap, a key and scrolling go in; a box that hangs keeps neither Back nor the prompt. Pictures: build/canvas-test/phone-box*.ppm
const fs = require('fs'); process.chdir(__dirname + '/..');
const { phone, say, sleep, until, failed } = require('./canvas.js'), D = 'build/canvas-test';
const page = s => '<!DOCTYPE html><title>Box</title><body style="margin:0;background:#fffbe8"><p id=a>words</p><div style="height:3000px"></div><script>' + s + '</script>';
const picture = require('./pictures').png(16, 16, 24, 150, 91).toString('base64');
const PAGES = {
  picbox: '<!doctype html><body style="margin:0"><img style="display:block;width:360px;height:540px" src="data:image/png;base64,' + picture + '"><script>document.title="picture"</script>',
  field: '<body style="margin:0"><form method=post action=/session><input name=sample type=password id=field style="width:240px;height:80px"></form>',
  box1: page('document.body.style.background = "#ff0000"; addEventListener("click", () => document.body.style.background = "#0000ff");'
    + ' addEventListener("keydown", e => { if (e.key === "x") document.body.style.background = "#00ff00" }); addEventListener("scroll", () => document.title = "at " + scrollY)'),
  box3: page('addEventListener("click", () => { document.body.style.background = "#0000ff"; location = "http://192.168.1.1/admin" })'),
  box2: page('document.body.style.background = "#ff0000"; setTimeout(() => { for (;;); }, 1000)'),
  none: page('').replace('<script></script>', '') };
(async () => { for (const [n, s] of Object.entries(PAGES)) fs.writeFileSync(`${D}/${n}.htm`, s);
  await phone(Object.keys(PAGES).map(n => `web/=${D}/${n}.htm`), async ({ line, word, still, tap, down, shot, px, to, glass }) => {
    await line('HEX DISK 48 + @ LATEST ! -1 SEEN !');
    const glCalls = fs.readFileSync('web/glcalls.fth','utf8').split('\n').filter(l => / BG[CQW] WG-/.test(l)).length;
    say(await word('BG-COUNT @ U. 0 0 0 BG-PORT .') === glCalls.toString(16).toUpperCase() + ' 0',
      'WebGL driver table loads and rejects requests without an app');
    await line(': REPORT-ROWS SWAP . . ;');
    await line(': DMG-FIX VIEW-BOX @ BOX-DAMAGE@ DUP >R 30 R@ ! 35 R@ 4 + ! -2 R@ 8 + ! 180 R@ C + ! 186 R> 10 + ! ;');
    await line(": TEST-DAMAGE 'REDRAW @ >R ['] REPORT-ROWS 'REDRAW ! PAGE-H >R 200 PAGE-END ! DMG-FIX >R BOX-DIRTY-ROWS . 201 R@ 10 + ! BOX-DIRTY-ROWS . R> BOX-DAMAGE# ERASE R> PAGE-END ! R> 'REDRAW ! ;");
    say(await word('TEST-DAMAGE') === '30 5 180 6 -1 0', 'boxed canvas redraws disjoint bands and rejects an invalid second band before painting');
    await line("VARIABLE FAIL-DAMAGE : REPORT-RETRY 2DUP REPORT-ROWS FAIL-DAMAGE @ IF MISSED-ROWS ELSE 2DROP THEN ;");
    await line(": TRY-DAMAGE 'REDRAW @ >R ['] REPORT-RETRY 'REDRAW ! 0 BOX-LATE ! 20 4 MISSED-ROWS 180 6 MISSED-ROWS -1 FAIL-DAMAGE ! BOX-RETRY 0 FAIL-DAMAGE ! 22 6 MISSED-ROWS BOX-RETRY BOX-LATE @ . R> 'REDRAW ! ;");
    say(await word('TRY-DAMAGE') === '20 4 180 6 20 8 180 6 0', 'late disjoint strips retry without repainting the gap and merge a new edit');
    await line(': APP-STRIPS APP-DOC @ >R DOC# @ APP-DOC ! 438 STRIP-ROWS . STRIP-TIME PAGE-HURRY @ . QUICK PAGE-HURRY @ . 0 PAGE-HURRY ! R> APP-DOC ! ;');
    say(await word('APP-STRIPS') === '79 80 10', 'full-width app strips fit the paint budget and input keeps its own deadline');
    await line('VARIABLE SAVED-PIXEL VARIABLE POLLS : POLL-TEST 1 POLLS +! 0 ;');
    await line(": POLL-STRIPS 'TOUCH @ >R ['] POLL-TEST 'TOUCH ! APP-DOC @ >R DOC# @ APP-DOC ! 0 POLLS ! -1 BOX-LATE ! SAVED-PIXEL OLD-TILE-AT ! SAVED-PIXEL 0 438 F4 0 0 (BOX-PAINT) 0 OLD-TILE-AT ! 0 BOX-LATE ! POLLS @ . R> APP-DOC ! R> 'TOUCH ! ;");
    say(await word('POLL-STRIPS') === '2', 'app checks fingers between three paint strips');
    say(await word('-1 BOX-PAINTING ! 1 2 1 BOX-TOUCH 1 2 3 BOX-TOUCH 0 BOX-PAINTING ! TOUCH-TAIL @ TOUCH-HEAD @ - . CLEAR-PAGE-TOUCHES') === '2',
      'a down and up during paint wait together for the next turn');
    say(await word('-1 BOX-PAINTING ! 1 2 1 BOX-TOUCH BOX-RESAMPLE? . CLEAR-PAGE-TOUCHES 1 2 1 BOX-TOUCH CLEAR-PAGE-TOUCHES BOX-RESAMPLE? . BOX-RESAMPLE? . 0 BOX-PAINTING !') === '0 -1 0',
      'an unsent press runs immediately and a submitted press defers timers for just one poll');
    await line('1234 SAVED-PIXEL ! SAVED-PIXEL B-A ! 4 B-LINE ! 1 B-W ! 0 B-Y !');
    say(await word('-1 BOX-LATE ! SAVED-PIXEL OLD-TILE-AT ! 1 BOX-STRIP SAVED-PIXEL @ U. 0 OLD-TILE-AT ! 1 BOX-STRIP SAVED-PIXEL @ . 0 BOX-LATE !') === '1234 -1',
      'late paint retains a matching tile and clears a reused destination');
    await line(': COAST? SPEED ! PICTURE-PAUSED? 0= IF 1 ELSE 0 THEN U. ;');
    await line(': CHECK-COAST 1 COAST? -1 COAST? SEEN-H COAST? -1 AGAIN? ! 1 COAST? 0 AGAIN? ! 0 SPEED ! ;');
    say(await word('CHECK-COAST') === '1 1 0 0', 'pictures load during slow glides in either direction, defer during a fling or pending layout');
    const boxed = async (ms = 60000) => until(async () => { await sleep(200); return !['0', undefined].includes(await word('VIEW-BOX @ U.')); }, ms);
    const color = async () => px(await still(), 1000, 1000);
    await to('http://qnet.test/web/box1.htm'); say(await word('VIEW-BOX @ U. AWAKE @ U.') === '0 0' && await color() === '255,251,232', 'box: with 1 SCRIPTS ! a page of the network has no box and runs nothing');
    await line('MENU 3A0 0 MENU-DOES'); await still();
    say(await word('DRAWER @ . SITE-READY? .') === '4 0', 'box: site login drawer refuses HTTP');
    await line('180 4 SITE-TAP');
    say(await word('BOX-WANTED? .') === '0', 'Run app refuses HTTP');
    // Replace only this fixture's recorded address, without a TLS connection.
    await line(": TEST-ADDRESS DUP 6 PAGE'S ! 7 PAGE'S SWAP MOVE ;");
    await line('S" https://qnet.test/web/box1.htm" TEST-ADDRESS MENU 3A0 0 MENU-DOES'); await still();
    say(await word('SITE-DOC @ DOC# @ = . SITE-READY? .') === '-1 -1', 'box: site login confirmation names the current HTTPS page');
    // The emulator has no GPU. Load the real client and leave port 7 closed.
    // Capture the values before the viewer starts sending input to the box.
    await line('CREATE APP-CHECK 10 ALLOT : CHECK-APP DUP BG-CLIENT >R S" HEX SPENT @ 6B00040 ! BG-COUNT @ 6B00044 ! ERRS @ 6B00048 ! 0 0 WG-OPEN 6B0004C !" R@ GIVE 6B00040 APP-CHECK 10 R> BOX> DROP ;');
    await line("' CHECK-APP 'APP-DRAWERS !");
    say(await word('180 4 SITE-TAP LOGIN-LEN @ . SCRIPTS @ . BOX-WANTED? .') === '0 1 -1', 'Run app selects one HTTPS document without enabling login');
    say(await boxed(), 'Run app creates an isolated page');
    await line("' BG-APP 'APP-DRAWERS !");
    say(await word('APP-CHECK @ U.') === '15F90', 'app script budget is 90 seconds');
    say(await word('APP-CHECK 4 + @ U. APP-CHECK 8 + @ . APP-CHECK C + @ .') === glCalls.toString(16).toUpperCase() + ' 0 0',
      'isolated WebGL words load and require a driver reply');
    say(await word('BOX-PERIOD HZ 20 / = .') === '-1', 'idle pages retain the normal polling interval');
    await line(': READY-PERIOD VIEW-BOX @ BOX-WANTS 10 + DUP @ >R 0 OVER ! BOX-PERIOD . R> SWAP ! ;');
    say(await word('READY-PERIOD BOX-PERIOD HZ 20 / = .') === '0 -1', 'ready messages skip the polling delay until the queue drains');
    await line('S" requestAnimationFrame(function tick(){requestAnimationFrame(tick)})" VIEW-BOX @ SCRIPT> DROP');
    say(await until(async () => await word('BOX-PERIOD HZ 3C / = .') === '-1', 5000), 'a page requesting frames gets a 60 Hz polling interval');
    await to('http://qnet.test/web/box1.htm');
    say(await word('BOX-WANTED? .') === '0', 'Run app ends on navigation');
    await line('S" https://qnet.test/web/box1.htm" TEST-ADDRESS MENU 3A0 0 MENU-DOES'); await still();
    say(await word('0 4 SITE-TAP LOGIN-LEN @ U. SCRIPTS @ . BOX-WANTED? .') === '9 1 -1', 'box: Allow enables a box only for the selected site');
    await line('S" http://qnet.test/web/box1.htm" TEST-ADDRESS');
    say(await word('BOX-WANTED? . 0 4 SITE-TAP LOGIN-LEN @ .') === '0 0', 'box: no HTTP opt-in and Clear erases selection');
    await line('2 SCRIPTS !'); let t = Date.now(); await to('http://qnet.test/web/box1.htm');
    const has = await boxed(); say(has, 'box: with 2 SCRIPTS ! it has one, after', Date.now() - t, 'ms'); if (!has) console.log(await line('BOX-FOR @ . MAKER# @ . NO-MOULD @ . THE-PAGE-MOULD @ . BOX-DOC @ . DOC# @ . NEW-BOX @ . HAS-SCRIPTS? . SCRIPTS @ . JS-ROOM @ . .INSIDE')); if (!has) for (const s of (process.env.DIAG || "' PAGE-MOULD CATCH . . .INSIDE").split('|')) console.log(await line(s, 120000)); let c = await color(); shot('box-red', await still());
    say(c === '255,0,0' && await word('AWAKE @ U.') === '0', 'box: its script ran there, not here, and the box paints the page', c);
    say(await word('BOXED? .  VIEW-BOX @ ZOOM @ 1+ BOX-ON BOXED? .  VIEW-BOX @ ZOOM @ BOX-ON BOXED? .') === '-1 0 -1', 'box: one made at another zoom does not paint the page');
    await line(': PANEL-INK VIEW-Y @ + DUP 1 PANEL-WROTE RING-AT ! ;');
    const matchesFullPanel = async () => {
      const retained = Buffer.from(glass());
      await line('0 PANEL-VALID ! TO-PANEL');
      return retained.equals(glass());
    };
    await line(': PANEL-NOOP TO-PANEL PANEL-LAST-SENT >R 1 MS TO-PANEL PANEL-LAST-SENT R> = . ;');
    say(await word('PANEL-NOOP') === '-1', 'an unchanged stationary panel does not submit another frame');
    await line('TO-PANEL FF332211 12 PANEL-INK FF665544 91 PANEL-INK TO-PANEL');
    say(px(glass(), 0, 0x12) === '17,34,51' && px(glass(), 0, 0x91) === '68,85,102' && await matchesFullPanel(),
      'stationary panel presents two separated row updates byte-for-byte');
    await line('FFFF00FF FB @ ! SEND TO-PANEL');
    say(px(glass(), 0, 0) !== '255,0,255' && await matchesFullPanel(),
      'an external panel submission forces a full refresh');
    await tap(500, 1000); c = await color(); say(c === '0,0,255', 'box: a tap goes in', c);
    await line('78 DO-KEY'); c = await color(); say(c === '0,255,0', 'box: a key goes in', c);
    for (let y = 1300; y >= 500; y -= 100) { down(500, y); await sleep(30); } await sleep(100); down(); await still(); await sleep(300);
    const y = parseInt(await word('VIEW-Y @ U.'), 16), said = await line('S" console.log(document.title, scrollY)" VIEW-BOX @ SCRIPT> .'), at = said.match(/at (\d+(?:\.\d+)?) (\d+(?:\.\d+)?)/) || [];
    const went = y > 0 && Math.abs(at[2] - y / 3) < 1; say(went, 'box: scrolling goes in', y, at[0]); if (!went) console.log(said, await line('BOX-TOLD-Y @ . BOX-WANT# @ . ZOOM @ . VIEW-Y @ .')); c = await color(); say(c === '0,255,0', 'box: and the box paints it there', c);
    await line(': PANEL-WRAP R-H @ VIEW-Y @ OVER MOD - ;');
    await line('TO-PANEL FF332211 PANEL-WRAP 1- PANEL-INK FF665544 PANEL-WRAP PANEL-INK TO-PANEL');
    say(await matchesFullPanel(), 'retained panel rows match a full refresh across the scrolling ring boundary');
    await to('http://qnet.test/web/picbox.htm');
    say(await boxed(), 'picture: isolated renderer active');
    const painted = await until(async () => { await sleep(180); return px(await still(), 500, 500) === '24,150,91'; }, 12000);
    say(painted, 'picture: host-decoded image paints inside the page', await word('#PICTURES @ . ALL-BYTES . SENT-REVISION @ .'));
    await to('http://qnet.test/web/field.htm'); say(await boxed(), 'box: plain HTML form gets controls without a page script'); await still();
    await tap(160, 80); await until(async () => { await sleep(100); return await word('TYPING @ U.') === '2'; }, 3500); await still();
    say(await word('TYPING @ U. TYPED-N @ U.') === '2 0', 'box: keyboard opens without copying the field');
    await line('78 DO-KEY'); await still();
    const length = await line('S" console.log(1234,document.forms[0].elements[0].value.length)" VIEW-BOX @ SCRIPT> .');
    say(/1234 1/.test(length), 'box: key reaches the field');
    await line('1B DO-KEY'); await still();
    say(await word('TYPING @ U.') === '0', 'box: escape dismisses the keyboard');
    await line(': TRY-FORM S" document.forms[0].submit()" VIEW-BOX @ SCRIPT> DROP VIEW-BOX @ GO> ;');
    const post = await line('TICKS VIEW-BOX @ BOX-TAPPED BOX\'S ! TRY-FORM . 2DUP TYPE SPACE POST-BYTES POST-COUNT @ TYPE SPACE SUBMIT-BOX POST-COUNT @ .');
    say(/4 http:\/\/qnet.test\/session sample=x 0/.test(post), 'box: POST body is separate and cleared on HTTP refusal', post.slice(-120));
    say(await word('TRY-FORM . . .') === '-1 0 0', 'box: a form cannot reuse the gesture');
    await to('http://qnet.test/web/box3.htm'); say(await boxed(), 'box: a page that sends us into the home');
    let d3 = await word('DOC# @ U.'); await tap(500, 1000); await until(async () => { await sleep(100); return await color() === '0,0,255'; }, 5000); await sleep(2000);
    const d4 = await word('DOC# @ U.'); say(d4 === d3 && await word('VIEW-BOX @ U.') !== '0', 'box: and stays: into the home goes only what the user types', d3, d4);
    await to('http://qnet.test/web/none.htm'); say(await word('VIEW-BOX @ U. AWAKE @ U.') === '0 0', 'box: a page without scripts has none, and the last one is gone');
    await to('http://qnet.test/web/box2.htm'); say(await boxed(), 'box: a page that will hang'); await sleep(1500); shot('box-hangs', await still());
    t = Date.now(); const doc = await word('DOC# @ U.'); say(/5$/.test(await word('DECIMAL 2 3 + . HEX') || ''), 'box: it hangs, the prompt answers in', Date.now() - t, 'ms');
    t = Date.now(); await tap(108, 1860); const back = await until(async () => { await sleep(50); return await word('DOC# @ U.') !== doc; }, 5000);
    say(back, 'box: it hangs, Back works in', Date.now() - t, 'ms'); await still(); c = await color();
    say(await word('VIEW-BOX @ U.') === '0' && c === '255,251,232', 'box: and the page before is ours again', c);
    say(await word('0 BOX-LATE ! 200 100 MISSED-ROWS 100 20 MISSED-ROWS 280 10 MISSED-ROWS LATE-TOP @ U. LATE-END @ U. LATE-ROWS 8 + DAMAGE-FIRST SWAP U. U. 0 BOX-LATE !') === '200 300 100 120',
      'box: late strips keep disjoint missed rows');
    await to('http://qnet.test/web/picbox.htm');
    say(await boxed() && await until(async () => { await sleep(180); return px(await still(), 500, 500) === '24,150,91'; }, 12000), 'box: picture page paints again after leaving a stalled script');
    await line('3 SCRIPTS !'); await to('http://qnet.test/web/box1.htm');
    say(await until(async () => (c = await color()) === '255,0,0' && await word('VIEW-BOX @ U. AWAKE @ 0= .') === '0 0', 12000),
      'box: 3 SCRIPTS ! runs it here, as 2 did before', c); await line('1 SCRIPTS !');
  }).catch(e => say(false, 'phone', e.stack)); process.exit(failed()); })();
