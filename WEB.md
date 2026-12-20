# JavaScript as a platform: a design, and a first piece

Here the OS runs inside a web page, or in Node. BROWSER.md is the opposite: a web browser inside the OS.

The idea works. "Machine code" is the text of a JavaScript function, and the compiler that pastes pieces together
pastes text. core.fth, boot.fth, lang.fth and console.fth run unchanged. What there is now has a prompt, Ctrl-C,
errors, the stitcher, and in a browser the commander with its disk; section 8 says what is still a plan.

    sh web-os/build.sh && node tools/web.js    the page, http://localhost:8017/
    node vm/js.js build/js.img                 the prompt in Node, BYE ends it
    node test/js.js                            the prompt and the stitcher, no QEMU
    node test/native.js js                     random words, threaded and stitched
    node test/web.js                           the page, in headless Chrome
    node test/js.js bench                      the numbers below

    vm/js.js          100 lines   the VM and its two threads      like vm/x86.hex
    forth/js.fth      170         CODE words, the stitcher        like x86.fth + stitch86.fth + stitch.fth
    web-os/host.fth               keys, shared cells              like pc.fth
    web-os/screen.fth             text, pixels, pointer, time     like vga.fth
    web-os/disk.fth               the disk, kept in IndexedDB
    web-os/ticks.fth              timer, errors                   like trap.fth
    web-os/sw.js                  the two headers, see 4
    web-os/sys/                   the *code.fth files of the programs, in JavaScript

       page, or Node's main thread                       a Worker
      +-----------------------------+   text of JS     +--------------------------+
      | runs what it is sent.       | <--------------- | VM: t s r ip             |
      | Screen, keys, sound, GPU    |                  | may wait and loop for ever|
      +-------------+---------------+                  +-------------+------------+
                    |     256 MB of shared memory, the base is 0     |
                    +---- keys --> ring      cell 0 --> interrupt ---+

## 1 The VM

**One SharedArrayBuffer, the same image, the same addresses.** Two views of it: Int32Array for stacks and cells
that are always aligned, DataView for `@` and `!`, which take any address. An address outside is a RangeError, so a
CPU fault comes for free; inside the 256 MB nothing is protected.

The VM has the 24 opcodes and, for machine code, what a CPU has: registers `t s r ip`, `at put push pop`, `run(xt)`,
and `words`, the cache of compiled functions. There are no drivers. The page only runs text that it is sent, so even
the keyboard handler is source in host.fth.

An interrupt is an xt that somebody leaves in cell 0. The VM looks there between two words. It must be written through
an Int32Array: a DataView stores byte by byte, and half an xt is run, too. Cell 0 is free, as the header is copied away at boot.

Price: 100 lines instead of 100 lines of hex, but on top of a browser of 30 million.

## 2 Native words

**The source text itself is in memory**, where the others have bytes:

    xt: 5 | a b -- a^b 0          compiled when it first runs, then kept in words[xt]

Not a number of a function in a table: that would be lost in a saved system, and each core (Worker) has functions of its
own, but all see the same text. `words` is an instruction cache: SYNC empties it, just as on ARM.

`;` is no problem. CODE reads word by word up to a `;` that stands alone, as it always did; inside JavaScript a `;`
has to touch what is before it. Runs of spaces become one, and comments are `/* */`.

There are two ways to write one:

    CODE XOR     a b -- a^b ;                     a stack comment whose results are expressions
    CODE STORE   n a -- { put(a,n) } ;            and what else to do
    CODE RP@     push(r) ;                        anything, with the registers

The first kind says where its arguments come from, so the VM can take them from memory and the stitcher from local
variables. No table of pieces is needed for CODE words. The registers are variables around an `eval`, not arguments and
results. Mistakes show at once: `CODE BAD a -- a+ ;` says `SyntaxError: Unexpected token ')'`.

## 3 The stitcher

**Concatenate text, keep the stack in local variables, let V8 do the rest.** After NATIVE-ON a word is compiled to
cells as always, with a mark behind them: `FEEDF00D | cells | xt: 5 | 0`. Its JavaScript is made when it first runs.
So a saved system holds no generated code.

    : EMPTY  FOR NEXT ;                     F: { B: for (;;) { if (M[0]) tick
                                              if (!q) break F
      LIT 0BRANCH >R .. cells    ---->        { let a=q|0, b=1; e=a-b|0 }
                                              q=e; continue B } }

- **Jumps.** Forth's jumps nest. One back is `continue` of a labelled loop, one forward is `break` out of a labelled
  block. No switch. Where two ways meet, both put the stack in the same variables.
- **Return stack.** In local variables too. A word that uses RP@ or RP!, or takes from its caller's return stack, is
  not stitched; `J.why` says so. A threaded word that looks at the return stack of a stitched caller does not find it.
- **Calls.** The stack goes to memory, then `w.f()` for machine code or `run(xt)` for cells. Short words are pasted.
- **THROW** moves r, then throws in JavaScript too, so that calls of `run()` that are over end. CATCH is the old one.
- **Ctrl-C.** The head of every loop looks at cell 0. A CODE word that loops for ever can only be ended with the Worker.
- **REPLACE** writes the cells of the old word and empties its place in the cache. As ever, not where it was pasted.

It passes the test of the other two: 70 words of native.fth, and some 2000 random ones, threaded and stitched with the same
results.

Microseconds, best of 5, on a busy M1; the second run of two in a row:

| | loop of 2 million | BENCH of native.js | sieve | FIB 22 |
|---|---|---|---|---|
| JS, threaded | 147000 | 382000 | 28600 | 4700 |
| x86 in QEMU, threaded | 391000 | 985000 | 95400 | 12000 |
| ARM in QEMU, threaded | 437000 | 1187000 | 120900 | 13000 |
| ARM on the M1 itself, threaded | 40700 | 122000 | 9100 | 1600 |
| **JS, stitched** | **4300** | **7300** | **650** | **340** |
| x86 in QEMU, stitched | 17400 | 30700 | 21800 | 1100 |
| ARM in QEMU, stitched | 11700 | 24400 | 61200 | 830 |
| ARM on the M1 itself, stitched | 5100 | 10900 | 1000 | 60 |
| WebAssembly, by hand | 900 | 5200 | | |

So threaded code is about 3 times as fast as in QEMU. Stitched it is 14 to 50 times faster than threaded. Loops are as
fast as our machine code on the M1, calls are 5 times slower. The numbers move by a third, and more for the sieve.

**WebAssembly** instead: 1.4 and 5 times as fast in the two loops tried, and it does not depend on V8's mood. (`at(a)`
in place of `D.getInt32(a,true)` in the pasted text made BENCH 4 times slower.) It has structured jumps as well, so the same blocks
would do. But CODE words would need bytes or an import for each, nobody can read it, and every word is a module.
Recommendation: text now; WebAssembly as a second output of the same stitcher if a game needs it, about 150 lines.

## 4 Waiting

**A Worker, shared memory, Atomics.wait.** KEY, MS and endless loops are then as on a real machine; the page stays alive
and supplies timer and keys. DEVICE sleeps 1 ms if there is no key: a prompt takes 1 % of a core.

Giving way to the page instead would mean that every word can stop in the middle. Threaded code could; stitched code could not.

The price is two headers, without which a page has no SharedArrayBuffer:

    Cross-Origin-Opener-Policy: same-origin
    Cross-Origin-Embedder-Policy: require-corp

| | |
|---|---|
| Node | works, no headers |
| own server, Netlify, Cloudflare Pages | a line of configuration each |
| GitHub Pages, any plain server | cannot send them. web-os/sw.js, a service worker, adds them; the page loads twice the first time. Tested with `node tools/web.js 8018 bare`, not on a real host |
| a file opened by double click | does not work: no Worker and no shared memory there. Use Node |

Because the Worker never returns to its event loop, **no promise ever resolves in it** and no message arrives. All that
answers later has to be done by the page, which writes the result to shared memory and wakes the Worker. This shapes
all drivers below.

## 5 Security

`eval` is the machine here, so the page needs `script-src 'self' 'unsafe-eval'`. index.html has that and `default-src
'self'`. A Worker does not take that from the page, only from the headers of its own file: a server that can should
send the same policy for js.js.

Forth code in the page can do everything the page can: its DOM, its storage, requests to its own site, and with CORS to
others. It cannot reach files, other sites' cookies, or the network below HTTP. Therefore:

- A site of its own, with nothing else on it. github.io/name shares one origin among all projects of a user: cookies and
  storage are common. A separate host name is better.
- No keys, tokens or logins in the page, the image or the disk. CLAUDE stays on the local box.
- Never run Forth text from the address of the page (`#code=...`) without a click: a link would run foreign code.

## 6 Drivers

Forth and CODE in web-os/. The bridge stays TELL, shared memory and the interrupt in cell 0.

| device | how | remark |
|---|---|---|
| text screen | 80 x 25 cells in memory as on the PC; the page draws them 60 times a second | then nc.fth has its screen |
| framebuffer | the same: the page copies to a canvas | an OffscreenCanvas in the Worker would never show: it waits for the event loop |
| keyboard | KeyboardEvent.code to PC scancodes, so SCAN works | some keys belong to the browser: Ctrl-W, F5 |
| touch, mouse | pointer events into shared cells; a click gives TAP-CELL and F1, as on the phone | |
| the phone's panel | its 1080 x 1920 x 3 bytes in memory, shown turned: sys/panel.fth | |
| sound | PCM and MIX write a ring in shared memory, an AudioWorklet plays it: sys/pcm.fth | starts only after a key or click |
| microphone | getUserMedia, an AudioWorklet writes 16 kHz into a ring: sys/voice.fth | asked for at the red button; goes off with the program |
| camera | getUserMedia, 640 x 480 into memory: sys/camera.fth | the same; nothing is stored |
| disk | the FAT image in memory; from the first change on the page keeps it in IndexedDB | one page at a time saves. FRESH-DISK gives up the changes, DOWNLOAD path gives a file to the computer. The browser may delete it too. No SAVE of the whole system |
| GPU | the words of gpu.fth write a list into memory, the page draws it with WebGL 2: sys/gpu.fth | gpu.fth's Adreno code is of no use |
| tilt | the mouse: from the middle to a side turns the phone | DeviceMotionEvent would be the real one; iPhones ask first |
| motor | navigator.vibrate | phones with Chrome only |
| cores | a Worker each on the same memory; CLAIM and jobs with Atomics: sys/panel.fth | below |
| network | the page calls fetch | only sites that allow it (CORS); no TCP, so net.fth and TLS of our own need a relay |
| the real phone | Web Serial in the page: a prompt to usb.fth | Chrome and relatives on a computer only; the user picks the port. Not done |

**Cores.** The words of cores.fth: CORE-ON, ON-CORE, DONE?, EVERYWHERE, CLAIM. Each core has its own `words` and empties it
before each job. Cell 0 is one interrupt for all, so the other cores get none; after an error or Ctrl-C they are ended, and start
again when somebody wants them. Race: 3.5 times as fast with 4.

**Shape.** The page makes a picture as large as the window allows and never stretches it. Its pixels are square, unless the cell TALL
says how high they are in percent. That is decided by program, not by mode: our own programs for 320 x 200 (the teapot)
were drawn for square pixels, as QEMU's window has them. Only the pictures of Doom were made for a 4:3 screen: TALL is 120 there. The
mouse is measured as a part of the picture that is seen, so it is right in all of them.

## 7 Good for

- Trying the system by opening a link.
- Tests without QEMU: boot in 0.1 s, the REPL and stitcher tests in 2 s.
- A third opinion: the same words on x86, ARM and JS have to agree.
- Trying out ideas for the stitcher, as its output can be read.

Not for: drivers of real hardware, timing, machine code, anything with hidden faults in memory (no read-only core, no missing
pages: a stitched loop that pushes for ever writes over the system), or as a replacement for the other two. Threaded
code finds a full stack at the next call.

## 8 Steps

| step | lines | what one has then |
|---|---|---|
| 0 VM, CODE, stitcher, prompt | done | Node and a page |
| 1 into build.sh, test.sh and native.js (random words) | done | JS is tested with every change |
| 2 text screen, scancodes, service worker for the headers | done | a link to send |
| 3 disk in memory, fat.fth, init.fth, nc.fth | done | the commander in a page |
| 4 framebuffer, touch, saved disk | done | demos |
| 5 sound | done | tracker, beeps |
| 6 the phone's panel, cores, GPU, microphone, camera | done | the phone's demos |
| 7 CODE words of Doom and Quake as JS | done | the games in a page |
| 8 Web Serial to the phone | 60 | the phone's prompt in a page |
| 9 WebAssembly from the stitcher, if needed | 150 | |

The counts of steps 7 to 9 are estimates. Tried so far: Node 24 and Chrome on a Mac. Not tried: Safari, Firefox, phones, any
real host.

### Programs

| program | needs | in the page |
|---|---|---|
| hello, snake, rogue | text | unchanged |
| mandel, paint, teapot, orbs; asteroids, cogward, embers | pixels, keys, mouse, machine code | unchanged; their *code.fth files are in web-os/sys |
| tracker | sound | unchanged |
| race, cores, ray | several cores, machine code | unchanged, the machine code is in web-os/sys/phocode.fth; a race.fth that starts the cores |
| cube | GPU | unchanged, it is the end of forth/gpu.fth |
| beer, compass, ball | GPU; tilt | unchanged; the mouse tilts, a click or key ends them |
| vader | sound, motor | unchanged |
| voice | microphone, sound | unchanged but for two lines of text |
| camera | camera | a small program of its own; 1 2 3: picture, 216 colours, letters |
| doom, quake | their data files | unchanged, machine code in web-os/doom/js.fth and web-os/quake/js.fth; see below |

**Doom and Quake** are the sources of doom/ and quake/, as on the PC and the phone. Their levels are not ours and not on the page's disk:
the page fetches build/doom1.wad and build/quake/pak0.pak from its own server when a game starts, and tools/web.js has them only
if tools/getwad.sh and tools/getpak.sh have put them there. Without them the game says so and ends. The levels in the PAK begin at odd
addresses, which the phone reads as any other; our words read whole cells, so web-os/quake.fth first moves each file to a multiple of 4. To publish the page with them
would mean two things: our code for them is GPL 2, so its source and licence go along, as they do on the disk; and the data are the
shareware episodes, which may be passed on only as their own licences say. Whoever publishes the page leaves them out until that is settled.

Left out, as they are about the phone's hardware: torch, bt, nfc, wifi, rear, say, nap, hardware, sensors, modem.

## To decide

- **Where does it live?** Proposal: a host name of its own, with the two headers.
- **Is stitch.fth to be shared?** Proposal: no. It is about registers, jumps in bytes and instruction caches; here 100 lines
  of other code do the job.
