// bootvm for JavaScript: Forth VM for Node and for web pages. No drivers.
// This file is the source, there is nothing to build. The same image as for the other
// CPUs, in 256 MB of shared memory at offset 0, plus 1 MB for the main return stack:
//   node vm/js.js build/js.img [disk]
//   <script src="js.js" data-image="js.img">
//
//   page or Node's main thread       a Worker, which may wait and loop for ever
//   runs the JavaScript it is sent   the VM: t s r ip, at() put() push() pop()
//              \______ shared memory ______/
//
// So the drivers for screen and keys are text in Forth's source too. Machine code is
// JavaScript: NATIVE is followed by its text and a 0. It is compiled when it first runs, here
// in the scope of vm(), so it can use everything below, and change it.
'use strict';

function vm(mem, tell, core) {      // tell(js): the main thread runs it. core: see below
  const M = new Int32Array(mem), B = new Uint8Array(mem);                     // cells and bytes
  const D = new DataView(mem);      // for @ and !: any address, and one outside is an error
  let t = 0, [job, s, r] = core || [0, 0xF0000, 0x10100000], ip;      // top of stack, rest, return stack, IP
  const rTop = r, sTop = s, sFloor = job ? s - 0x1000 : 0xE1000, rFloor = job ? r - 0x1000 : 0x10010000;
  const at = a => D.getInt32(a, true), put = (a, n) => D.setInt32(a, n, true);
  const push = n => { put(s -= 4, t); t = n | 0; };
  const pop = () => { const n = t; t = at(s); s += 4; return n; };

  // Machine code: xt -> { f }. Who calls it keeps the record, as f changes: first it compiles
  const js = text => eval(text), words = new Map(), J = {};      // J: for CODE words to share
  const source = xt => String.fromCharCode(...B.slice(xt + 4, B.indexOf(0, xt + 4)));
  let make = xt => js(`()=>{${source(xt)}}`);
  const lazy = (xt, w) => () => { w.f = make(xt); w.f(); };
  const word = xt => {
    let w = words.get(xt);
    if (!w) { words.set(xt, w = {}); w.f = lazy(xt, w); }
    return w;
  };
  const high = (a, b) => {          // upper half of a product
    const l = a & 0xFFFF, h = a >>> 16, m = b & 0xFFFF, n = b >>> 16;
    const k = h * m + (l * m >>> 16), j = l * n + (k & 0xFFFF);
    return h * n + (k >>> 16) + (j >>> 16) | 0;
  };

  // An error in JavaScript, also an address outside, runs the word `fault`; `error` tells why.
  // Who moves r up throws UNWIND, so that the calls of run() that are over end
  // If JavaScript's own stack is full, that happens only 50 calls of run() further out
  const UNWIND = {};
  let fault = 0, error, depth = 0, handlingFault = false, unwindingFault = false, faultSteps = 0;

  const BELL = job ? 0x10B0FC >> 2 : 0;       // where an interrupt is left; a core gets none

  // run the cell x and all it calls. Machine code calls this for words that are not.
  // M and D here instead of at() and put(), as V8 makes twice as fast code of that
  const run = x => {
    const back = ip, base = depth++ ? r : Infinity;
    let n;
    ip = 0;
    for (;;) try {
      for (;;) {
        // The fault handler has independent stacks below the main return stack.
        if (handlingFault) {
          if (unwindingFault && s <= sTop) {
            if (s < sFloor) throw Error("Invalid data stack during unwind");
            handlingFault = unwindingFault = false;
          } else if (++faultSteps > 100000) throw Error("Fault handler did not unwind");
        }
        const emergency = handlingFault && !job;
        if (r < (emergency ? 0x10008000 : rFloor) || r > rTop || s < (emergency ? 0x10000000 : sFloor)) throw RangeError('Stack overflow');
        switch (x) {
          case 0: ip = M[r >> 2]; r += 4; break;                              // EXIT
          case 1: M[(s -= 4) >> 2] = t; t = M[ip >> 2]; ip += 4; break;       // LIT
          case 2: ip = M[ip >> 2]; break;                                     // BRANCH
          case 3: ip = t ? ip + 4 : M[ip >> 2]; t = M[s >> 2]; s += 4; break; // 0BRANCH
          case 4: x = t; t = M[s >> 2]; s += 4; continue;                     // EXECUTE
          case 6: M[(s -= 4) >> 2] = t; break;                                // DUP. 5 is below
          case 7: t = M[s >> 2]; s += 4; break;                               // DROP
          case 8: n = M[s >> 2]; M[s >> 2] = t; t = n; break;                 // SWAP
          case 9: n = M[s >> 2]; M[(s -= 4) >> 2] = t; t = n; break;          // OVER
          case 10: M[(r -= 4) >> 2] = t; t = M[s >> 2]; s += 4; break;        // >R
          case 11: M[(s -= 4) >> 2] = t; t = M[r >> 2]; r += 4; break;        // R>
          case 12: M[(s -= 4) >> 2] = t; t = M[r >> 2]; break;                // R@
          case 13: t = M[s >> 2] + t | 0; s += 4; break;                      // +
          case 14: t = M[s >> 2] - t | 0; s += 4; break;                      // -
          case 15: n = M[s >> 2]; M[s >> 2] = Math.imul(n, t); t = high(n, t); break;   // UM*
          case 16: t &= M[s >> 2]; s += 4; break;                             // AND
          case 17: t |= M[s >> 2]; s += 4; break;                             // OR
          case 18: t = -(M[s >> 2] === t); s += 4; break;                     // =
          case 19: t = -(M[s >> 2] >>> 0 < t >>> 0); s += 4; break;           // U<
          case 20: t = D.getInt32(t, true); break;                            // @
          case 21: D.setInt32(t, M[s >> 2], true); t = M[s + 4 >> 2]; s += 8; break;    // !
          case 22: t = D.getUint8(t); break;                                  // C@
          case 23: D.setUint8(t, M[s >> 2]); t = M[s + 4 >> 2]; s += 8; break;          // C!
          default:
            if (M[x >> 2] === 5) word(x).f();                                 // NATIVE
            else { M[(r -= 4) >> 2] = ip; ip = x; }                           // a word
        }
        if (!ip) { ip = back; depth--; return; }
        if (x = M[BELL]) M[BELL] = 0;                // an interrupt: somebody left an xt in cell 0
        else { x = M[ip >> 2]; ip += 4; }
      }
    } catch (e) {
      if (e === UNWIND) {
        if (r < rFloor || r > rTop) { depth--; throw Error("Invalid return stack during unwind"); }
        if (r >= base) { depth--; throw e; }
        unwindingFault = handlingFault; x = M[ip >> 2]; ip += 4; continue;
      }
      // Preserve the CATCH frames on the stacks. A fault in the fault handler is fatal.
      if (!fault || handlingFault || depth > 50 && /call stack/.test(e)) { depth--; throw e; }
      error = e; handlingFault = true; unwindingFault = false; faultSteps = 0; x = fault;
      if (!job) { s = 0x10008000; r = 0x10010000; t = 0; }
    }
  };

  // Another core: a Worker more on the same memory runs the word at job with its own stacks, and never returns
  if (job) return run(job);

  // The header, as on the other CPUs
  if (at(0) !== 0x48545246) throw Error('no FRTH image');
  put(0, 0); put(24, 3); put(28, 255 * 1024);               // ARCH, RAM-KB
  run(at(4));
}

// The two threads
{
  const start = (image, worker) => {
    const mem = new SharedArrayBuffer(257 << 20);
    new Uint8Array(mem).set(image);
    return worker(mem);
  };
  if (typeof process === 'object') {
    const { Worker, isMainThread, workerData, parentPort } = require('worker_threads');
    if (!isMainThread) vm(workerData[0], js => parentPort.postMessage(js), workerData[1]);
    else start(require('fs').readFileSync(process.argv[2]), mem => {
      const go = core => new Worker(__filename, { workerData: [mem, core] })
        .on('message', js => { try { globalThis.eval(js); } catch (e) { console.error('not in Node: ' + e.message); } });
      Object.assign(globalThis, { mem, go, box: go() });
    });
  } else if (typeof document === 'object') {
    const { src, dataset } = document.currentScript;
    // Shared memory needs two headers. If the server does not send them sw.js adds them, from the second time on
    if (!crossOriginIsolated) {
      if (!sessionStorage.again) navigator.serviceWorker?.register('sw.js').then(() => navigator.serviceWorker.ready)
        .then(() => { sessionStorage.again = 1; location.reload(); });
      onpageshow = e => e.persisted && setTimeout(() => location.reload());      // at a reload Chrome may bring this page back
    } else delete sessionStorage.again, fetch(dataset.image).then(f => f.arrayBuffer()).then(image => start(new Uint8Array(image), mem => {
      const go = core => { const w = new Worker(src); w.onmessage = e => globalThis.eval(e.data); w.postMessage([mem, core]); return w; };
      Object.assign(globalThis, { mem, go, source: src, box: go() });
    }));
  } else if (typeof registerProcessor === 'function') {     // a third kind of thread: sound. Its work comes as text, too
    registerProcessor('forth', class extends AudioWorkletProcessor {
      constructor({ processorOptions: [text, mem] }) { super(); this.process = (0, eval)(text)(mem); } });
  } else onmessage = e => vm(e.data[0], postMessage, e.data[1]);
}
