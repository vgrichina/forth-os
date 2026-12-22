#!/usr/bin/env node
// The bar of the viewer on the emulated phone, by touch: Forward next to Back; the menu with find in page, bookmarks
// and tabs; a page with a box keeps it in its tab. Pictures: build/canvas-test/phone-comfort-*.ppm
const fs = require('fs'); process.chdir(__dirname + '/..');
const { phone, say, sleep, until, failed } = require('./canvas.js'), D = 'build/canvas-test';
const BOX = '<!DOCTYPE html><title>Box</title><body style="margin:0;background:#fffbe8"><p id=a>words</p><div style="height:3000px"></div><script>'
  + 'document.body.style.background = "#ff0000"; addEventListener("click", () => document.body.style.background = "#0000ff")</script>';
const NONE = '<!DOCTYPE html><title>None</title><body style="margin:0;background:#e8ffe8"><p>nothing here</p>';
const KEYS = '1234567890qwertyuiopasdfghjkl-zxcvbnm./:', BUTTON = i => [i * 216 + 108, 1860], ROW = i => [540, 1160 + 120 + 128 * i + 64], THIRD = j => [j * 360 + 180, 1160 + 120 + 128 * 4 + 64];
(async () => { fs.writeFileSync(D + '/cbox.htm', BOX); fs.writeFileSync(D + '/cnone.htm', NONE);
  await phone(['web/=web/todo.htm', 'web/=web/pairs.htm', `web/=${D}/cbox.htm`, `web/=${D}/cnone.htm`], async ({ line, word, still, tap, shot, px, to }) => {
    await line('HEX DISK 48 + @ LATEST ! -1 SEEN !');
    const where = async () => (await line('PAGE-ADDRESS TYPE')).replace(/PAGE-ADDRESS TYPE\s*/, '').replace(/\s*ok\s*$/, '').trim();
    const link = async name => { await line(`: SEEK2 0 BEGIN DUP PAGE-H < WHILE 0 BEGIN DUP 400 < WHILE 2DUP SWAP LINK-AT-XY ?DUP IF NODE-URL S" ${name}" HOLDS? IF . . 7777 . -1 EXIT THEN THEN 20 + REPEAT DROP 10 + REPEAT DROP 0 ;`);
      const m = (await line('SEEK2 DROP')).match(/([0-9A-F]+) ([0-9A-F]+) 7777/); if (!m) return false; const x = parseInt(m[1], 16), y = parseInt(m[2], 16); await line(`${Math.max(0, y - 600).toString(16)} VIEW-Y ! KEEP-IN`); await still(); await tap(x + 4, y + 4 - parseInt(await word('VIEW-Y @ U.'), 16)); return true; };
    const settle = async () => { await sleep(600); return still(); };
    const typeIn = async s => { for (const c of s) { const i = KEYS.indexOf(c); await tap((i % 10) * 108 + 50, 1160 + 120 + 128 * Math.floor(i / 10) + 64); } };
    const go = () => tap(4 * 216 + 100, 1160 + 120 + 128 * 4 + 64);
    // Forward
    const start = await where(); say(await link('todo.htm'), 'forward: a link to the list'); await settle(); const todo = await where();
    await tap(...BUTTON(0)); await settle(); say(await where() === start && await word('#AHEAD @ U.') === '1', 'forward: Back, and one page ahead', await where());
    shot('comfort-buttons', await still());
    await tap(...BUTTON(1)); await settle(); say(await where() === todo && /todo\.htm$/.test(todo) && await word('#AHEAD @ U.') === '0', 'forward: Forward opens it again', await where());
    await tap(...BUTTON(0)); await settle(); await link('pairs.htm'); await settle(); say(/pairs\.htm$/.test(await where()) && await word('#AHEAD @ U.') === '0', 'forward: another link forgets what was ahead');
    await tap(...BUTTON(1)); await settle(); say(/pairs\.htm$/.test(await where()), 'forward: and Forward does nothing then');
    await tap(...BUTTON(0)); await settle();
    // find in page, on the start page
    const before = await still(); await tap(...BUTTON(3)); say(await word('DRAWER @ U.') === '1', 'menu: Menu opens it'); shot('comfort-menu', await still());
    await tap(...ROW(0)); say(await word('TYPING @ U.') === '3', 'find: a keyboard for it'); await typeIn('example'); shot('comfort-find-keys', await still()); await go();
    let b = await settle(); shot('comfort-found', b); const n = parseInt(await word('#HITS @ U.'), 16);
    say(await word('NOTICE @ U. TYPING @ U.') === '3 0' && n >= 3, 'find: "example" found on the start page', n);
    let yellow = 0; for (let y = 0; y < 1700; y += 2) for (let x = 0; x < 1080; x += 2) { const p = px(b, x, y).split(',').map(Number); if (p[0] > 200 && p[1] > 180 && p[2] < 120) yellow++; }
    say(yellow > 200, 'find: and marked on the glass', yellow, 'pixels'); say(px(b, 30, 1740) === px(b, 30, 1740) && px(b, 600, 1730) !== px(before, 600, 1730), 'find: the band above the buttons');
    await tap(900, 1740); say(await word('THIS-HIT @ U.') === '1', 'find: > goes to the next'); await tap(780, 1740); await tap(780, 1740); say(await word('THIS-HIT @ U.') === (n - 1).toString(16).toUpperCase(), 'find: < to the one before, from the first the last');
    shot('comfort-last', await still()); await tap(1020, 1740); b = await settle(); say(await word('NOTICE @ U. #HITS @ U.') === '0 0', 'find: x ends it'); 
    await line('66 DO-KEY'); say(await word('TYPING @ U.') === '3', 'find: and the key f'); await typeIn('zzqq'); await go(); say(await word('#HITS @ U. NOTICE @ U.') === '0 3', 'find: not found, it says so'); shot('comfort-not-found', await still()); await line('1B DO-KEY');
    // bookmarks
    const stored = await word("S\" MODEL\" FIND NIP U."); await link('todo.htm'); await settle();
    await tap(...BUTTON(3)); await tap(...ROW(1)); say(await word('#BM U. DRAWER @ U.') === '1 0', 'bookmarks: the list as one'); shot('comfort-marked', await still());
    await tap(...BUTTON(3)); await tap(...ROW(1)); say(await word('#BM U.') === '1', 'bookmarks: not twice');
    if (stored !== '0') { const m = await word('S" bookmarks" MODEL NIP U.'); say(m !== '0', 'bookmarks: in the store', m); await line('0 BMS# !'); say(await word('LOAD-MARKS #BM U.') === '1', 'bookmarks: read again from it'); }
    else say(false, 'bookmarks: this phone has no store, so they are kept only while it runs');
    await tap(...BUTTON(0)); await settle(); await tap(...BUTTON(3)); await tap(...ROW(2)); say(await word('DRAWER @ U.') === '2', 'bookmarks: the list'); shot('comfort-bookmarks', await still());
    await tap(...ROW(0)); await settle(); say(await where() === todo && await word('DRAWER @ U.') === '0', 'bookmarks: a tap opens one', await where());
    // tabs: the first one has a page with a box, which keeps what was done in it
    await line('2 SCRIPTS !'); await to('http://qnet.test/web/cbox.htm');
    const boxed = async () => until(async () => { await sleep(200); return !['0', undefined].includes(await word('VIEW-BOX @ U.')); }, 60000);
    const color = async () => px(await still(), 1000, 1000);
    say(await boxed() && await color() === '255,0,0', 'tabs: a page with a box'); await tap(500, 1000); await sleep(500); say(await color() === '0,0,255', 'tabs: a tap in it');
    const box = await word('VIEW-BOX @ U.');
    await tap(...BUTTON(3)); await tap(...ROW(3)); say(await word('DRAWER @ U. #TABS @ U.') === '3 1', 'tabs: the list, with this page'); shot('comfort-tabs', await still());
    await tap(...ROW(1)); say(await word('#TABS @ U. THIS-TAB @ U. TYPING @ U.') === '2 1 1', 'tabs: + New tab, with the keyboard for its address');
    await line('1B DO-KEY'); await to('http://qnet.test/web/cnone.htm'); await settle();
    say(await word('VIEW-BOX @ U.') === '0' && await color() === '232,255,232', 'tabs: another page there');
    await tap(...BUTTON(3)); await tap(...ROW(3)); shot('comfort-two-tabs', await still()); await tap(...ROW(0)); await sleep(1000);
    say(/cbox\.htm$/.test(await where()) && await word('VIEW-BOX @ U.') === box && await color() === '0,0,255', 'tabs: back in the first, its box as it was', await where(), await word('VIEW-BOX @ U.'), box);
    await tap(...BUTTON(3)); await tap(...ROW(3)); await tap(...ROW(1)); await settle(); say(/cnone\.htm$/.test(await where()) && await word('VIEW-BOX @ U.') === '0', 'tabs: and the second again');
    await tap(...BUTTON(3)); await tap(...ROW(3)); await tap(...THIRD(0)); await sleep(1000);
    say(/cbox\.htm$/.test(await where()) && await word('#TABS @ U. THIS-TAB @ U.') === '1 0' && await word('VIEW-BOX @ U.') === box, 'tabs: Close tab, the first comes with its box');
    await line('1 SCRIPTS !'); say(/5$/.test(await word('DECIMAL 2 3 + . HEX') || ''), 'comfort: the prompt answers');
  }).catch(e => say(false, 'phone', e.stack)); process.exit(failed()); })();
