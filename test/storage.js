#!/usr/bin/env node
// Persistent Web Storage on the emulated phone, through both direct and isolated page runtimes.
require('./ends');
const fs = require('fs');
process.chdir(__dirname + '/..');
const { phone, say, sleep, until, failed } = require('./canvas.js');
const file = 'build/canvas-test/store.htm';
fs.writeFileSync(file, '<!DOCTYPE html><title>Storage</title><p id=p>abc</p><script>document.title = "Storage ready";</script>');

(async () => {
  await phone(['web/=' + file], async ({ line, word, to }) => {
    await line('HEX DISK 48 + @ LATEST ! -1 SEEN !');
    const open = async (host, query, boxed = false) => {
      await to('http://' + host + '/web/store.htm?' + query);
      const ready = await until(async () => {
        await sleep(100);
        return boxed ? (await word('VIEW-BOX @ U.')) !== '0' && (await word('BOXED? U.')) !== '0' : (await word('AWAKE @ U.')) !== '0';
      }, boxed ? 45000 : 10000);
      if (!ready) throw Error('page runtime did not become ready: ' + host + '/' + query);
    };
    const ask = async s => (await line(`S" ${s}" JS-ASK`)).split(/JS-ASK\s*/).pop().replace(/\s*ok\s*$/, '').trim();
    const boxedAsk = async s => {
      const output = await line(`S" console.log('STORE:', (${s})); 0" VIEW-BOX @ SCRIPT> .`, 20000);
      return output.split('\n').find(l => l.startsWith('STORE: '))?.slice(7).trim() ?? output;
    };
    const values = "localStorage.getItem('k') + ' ' + sessionStorage.getItem('k')";
    await line('3 SCRIPTS !');
    await open('qstorage.test', 'one');
    say(await ask("localStorage.setItem('k','alpha'), sessionStorage.setItem('k','one'), " + values) === 'alpha one', 'storage: direct write');
    say(await ask("(() => {const r=document.createRange(); r.selectNodeContents(document.getElementById('p')); const s=getSelection(); s.addRange(r); return s===document.getSelection() && s.rangeCount===1 && s.getRangeAt(0)===r && String(s)==='abc'})()") === 'true', 'selection: Range in the phone DOM');
    await open('qstorage.test', 'two');
    say(await ask(values) === 'alpha one', 'storage: direct navigation retains both stores');
    await open('qother.test', 'foreign');
    say(await ask(values) === 'null null', 'storage: another origin sees neither');
    await ask("localStorage.k='foreign', sessionStorage.k='other', 0");
    await open('qstorage.test', 'return');
    say(await ask(values) === 'alpha one', 'storage: returning restores original origin');
    await line('TABS-READY NEW-TAB');
    await open('qstorage.test', 'tab');
    say(await ask(values) === 'alpha null', 'storage: new tab shares local storage only');
    await ask("sessionStorage.k='two', 0");
    await line('0 TAB-TO');
    await until(async () => (await word('AWAKE @ U.')) !== '0', 10000);
    await sleep(500);
    say(await ask(values) === 'alpha one', 'storage: returning to first tab restores its session');
    await line('1 TAB-TO');
    await sleep(500);
    say(await ask(values) === 'alpha two', 'storage: second tab retains its own session');
    const used = parseInt(await word('STORE-USED @ U.'), 16);
    await line('0 SHUT-TAB');
    await sleep(500);
    say(parseInt(await word('STORE-USED @ U.'), 16) < used, 'storage: closing a tab releases its session data');
    await line('TABS-READY NEW-TAB');
    await open('qstorage.test', 'new-tab');
    say(await ask(values) === 'alpha null', 'storage: a new tab does not inherit a closed session');
    await line('0 SHUT-TAB');
    await sleep(500);
    await line('2 SCRIPTS !');
    await open('qstorage.test', 'box', true);
    say(await boxedAsk(values) === 'alpha one', 'storage: isolated page sees its origin and tab');
    say(await boxedAsk("localStorage.k='boxed', " + values) === 'boxed one', 'storage: isolated write reaches the host store');
    say(await boxedAsk("(() => { try { localStorage.k='x'.repeat(140000); } catch(e) { return e.name+' '+localStorage.k; } })()") === 'QuotaExceededError boxed', 'storage: isolated quota preserves the previous value');
    await open('qother.test', 'box-foreign', true);
    say(await boxedAsk(values) === 'foreign other', 'storage: isolated page cannot read another origin');
    await line('3 SCRIPTS !');
    await open('qstorage.test', 'final');
    say(await ask(values) === 'boxed one', 'storage: direct page sees the isolated write');
    await ask('localStorage.clear(), sessionStorage.clear(), 0');
  });
})().catch(e => say(false, 'storage phone', e.stack)).finally(() => process.exit(failed()));
