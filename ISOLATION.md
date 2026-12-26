# Programs with a wall around them

Status: built (forth/inside.fth, test/isolate.js) and tested in the emulator, its main cases also on the phone. Nobody uses it yet. See "State" at the end.

A page's script becomes Forth words and machine code that use only checked words (JS.md): the first wall. This is the second.
If the compiler, or a decoder, has a bug and the script can run any instruction it likes, the processor still keeps it from
passwords, keys, network, storage, screen and all other memory.

    outside, EL1: prompt, drivers, network, TLS, keys, screen, list of pages
       |  START-INSIDE  TELL-INSIDE  KILL-INSIDE           ^ requests: a number and two cells, SVC
       v                                                   |
    inside, EL0: a Forth computer of its own: engine, tree, canvas of one page

## The idea

**An inside is a small computer.** It has the same Forth at the same addresses, but its own page table (TTBR0, with an ASID), so
its own variables, words, data and stacks. It is not given anything of ours: it boots, from the same source text as we do
(boot, arm64, lang, console, room, stitch), with other drivers: its serial line is a port. This happens once, takes a moment,
and then the first one is the mould: every other is a copy of it, or of one that has loaded more, such as the JS engine.

**It is a word we call.** `box RUN` goes to EL0 and comes back when the inside asks, faults, or the time is over. So there is no
second scheduler and no lock: a task runs RUN in a loop, answers requests in between, and says PAUSE. An inside never
runs while its request is answered.

**Memory** is pages of a pool, each taken when it is first needed; a box itself is only its header and its tables. Addresses, as offsets from the base, as everywhere:

| what | where | inside may |
|---|---|---|
| VM, core.fth | -1000 to 1000, one copy for all insides | read, run |
| boot text | behind it, only in the mould | read |
| stacks, system variables, tables of the stitcher | E1000 to 200000, as ours | read, write |
| dictionary | 400000 to C00000 (2000000 for browser pages) | read, and either write or run |
| data, for heap, tree, bitmaps | dictionary end to the limit | read, write |
| the page for the way in and out, 10B000 | needed by the CPU at the change | nothing |
| all else: our words and data, devices | not in the table | a fault |

`BROWSER-INSIDE` reserves a 28 MiB dictionary for a fresh browser box. Other boxes keep 8 MiB. Copies inherit the boundary from their parent. The host uses this boundary for both execution permissions and data transfers.

A page comes when it is first touched, filled with zeros. **A page of the dictionary can be written or can run, never
both**: a jump into a written page is a fault, and we clean the caches and turn the page; a write to a page that runs turns it back.
So neither the stitcher nor the JS compiler has to ask. Machine code has pages of its own, as on the PC, so this is rare.
Core and VM cannot be changed by any of them.

**Copies share their pages.** The pool has a count for each page. A copy takes the table of the one it copies, and every page
in both becomes read only (code stays code); the first write to such a page gives the writer a page of its own, a copy if
another one still has it. So a copy of a box that has the engine and the browser in it costs its tables, not its 50 MB,
and the copy for the next page never sees what the last one wrote. A box that finds no free page dies ("no memory was left for it").

**Requests** are few: end, wait for a message, give up the turn, print. The others are ports, words of ours that the starter of the
inside puts in its table: `( x y box -- r )`. Only what a port allows can happen. What the browser needs:

| port | checked outside |
|---|---|
| fetch this address | against the origin that WE noted for the page; cookies and passwords never go in |
| paint these records, or this bitmap | each number against the page's rectangle; the records are copied first |
| random number | nothing |
| draw with the GPU | shaders are compiled outside, from text; sizes and buffers belong to this page |
| title, link, open, log | as text of limited length, without control characters |

`BOX>` copies from an inside, `>BOX` into it, page by page, `BOX-AT` gives our address of a piece of its data within one page. All three
check the range and refuse the dictionary for writing. What lies there is hostile and may be different after the next RUN: copy, check, use.
Time comes from the CPU's counter without a request.

**Rule: every new port is reviewed by itself**, by somebody who did not write it, before a page can reach it. The review asks: what does it believe that
comes from inside (numbers, ranges, handles, text, and twice reading the same memory)? What can be called in the middle of it, if it says PAUSE? How long can it take,
and how often can it be asked? All the time a port takes is counted for the inside, against its turn and its limit, so ports need no clock of their own,
but a single call must be short or say PAUSE, as nobody else has a turn before it returns.

**Time**: before RUN the timer is set to the end of the slice, 4 ms if nothing else is said, and back afterwards, so the prompt,
USB and TICK go on as before whatever the inside does. A limit ends one that does not wait for messages for too long; faults, printing
and ports count, too. BUDGET-INSIDE limits our work and its printing apart from that. Between two turns of insides all
others have a millisecond, however many insides there are, so that the browser and the prompt over USB, which poll, go on. This leaves the insides at most four fifths of the core.

**What it prints** comes out as text without control characters, 100h of them a request. If it has a task, each line begins with its name and `|`, so it cannot
pass for a prompt or a message of ours.

**What is inside:** JS engine, DOM tree, canvas in 2D. Next HTML, CSS and pictures, which read hostile bytes too: a decoder is a good first
user, as it needs one message in and a bitmap out. **Outside:** network, TLS, keys, Wi-Fi, storage, screen, other pages, GPU.

## What core words need that EL0 does not give

| today | inside |
|---|---|
| SYNC: `ic iallu` is not allowed | does nothing: turning the page does it. Code of CODE words goes to pages of their own |
| VBAR!, MMU, NEW-MAP, EI, DI, COUNTDOWN | a fault, nobody calls them |
| TICKS, HZ: the counter | allowed by CNTKCTL_EL1; the timer's registers are not |
| floating point | allowed; its 32 registers are loaded before and ours after, so nothing of our crypto is seen, and ours are as before |
| `dc`, `ic`, `wfe`, DAIF, CTR_EL0, CPU cycle counters, debug channel | trapped: SCTLR_EL1, PMUSERENR_EL0, MDSCR_EL1 |
| REPLACE, FAST in the core | only while the mould boots; later a fault |
| TICK, Ctrl-C | no interrupts inside; stop it from outside |

Our own pages become "not global" in the TLB, else the CPU would mix them up with those of an inside. That is a bit in MAP and BLOCKS.
CONTEXTIDR is not used.

## Other ways that were weighed

- Only the checks of the first wall: one bug and all is lost.
- Our table with the inside's pages added, all else for EL1 only: no change of tables, faster. But then the CPU has addresses of our
  data at hand while hostile code runs, and one wrong bit opens it. An own table costs a microsecond.
- A processor core of its own for an inside: later, the same RUN works there. Now only core 0.
- EL2: the phone's firmware keeps it.
- Copy our words instead of booting: then all that was typed, patched or noted since the start goes along.

## x86 and JavaScript

The PC could do the same with ring 3 and its page directory. Not planned: it is the emulator, scripts there have the first wall only.
web-os runs in a browser's tab, which is its wall: nothing of the phone is in reach. For more it could put the script into a Worker or a frame of another
origin. `START-INSIDE` is not there on both; whoever runs scripts of the real web must look for it and say no, or run them only on the user's word.

## What it does not stop

- **The ports are the new wall.** A port that trusts a number from inside lets it out. They need as much care as the network code.
- Within one page nothing is protected: a script that breaks the engine owns that page, its form fields, too.
- It learns the time, exactly, and can burn its share of it, and of memory up to its limit.
- Side channels: insides share caches with us and with each other. The small cores (Cortex-A53) do not speculate far enough for Spectre.
  The big ones (A57) do: variants 1, 2, 3a and 4 are open there, and 2 also against us. An inside has none of our addresses in its table, which
  leaves variant 2 and timing. So insides run on core 0 only, as smp.fth leaves the big ones off.
- Devices with DMA (GPU, Wi-Fi, USB) do not see this wall: what they are told comes from us, and must not be passed through from inside.
- Rowhammer, faults of the chip, the secure firmware, bugs in RUN itself: some 100 instructions, to be read by a second pair of eyes.
- EL1 itself is as before: a bug in our own code outside can still do everything.

## An inside on another core (not built)

Now an inside and the browser share core 0 in slices of 4 ms. For both at once there are two ways:

**First a small core, 1 to 3.** They are Cortex-A53 like core 0, smp.fth starts them already, and they open nothing new. It takes:

- RUN there as a job of cores.fth, from its own page of vectors, with its own stack. That page is in both tables, as 10B000 is. CAME, OUT and
  the check of VBAR use the core's own instead of VECTORS.
- The timer interrupt of that core, or no slices at all: core 0 ends an inside with the signal that cores.fth has.
- Two halves of RUN-INSIDE. The other core runs the inside, turns pages and gives new ones: that touches only the box, which belongs to one core
  at a time. On a request it stops and notes that; the keeper on core 0 sees it, answers, and starts it again. So ports, console and
  allocation stay on core 0, as they may not be used in a job, and an inside never runs while it is answered. BOX> and the others stay as they are.
- A request then costs two signals between cores, and the wait until the keeper has its turn: PAINT should be one request a picture, not one a box.
- SYNC tells only its own core, with `ic iallu`. TO-RUN needs the form for all cores, `ic ialluis`, if an inside changes cores.

**Then a big one, 4 or 5**, Cortex-A57: perhaps 2 to 4 times faster for one thread, a guess until it runs. In addition:

- Its rail, clock and second level cache. smp.fth has the steps from Google's kernel, but they have never run. They start it at 600 MHz; more needs the
  kernel's steps for voltage and clock together, within stock values, and a brake by heat that slows down instead of stopping.
- Coherence between the two groups of cores: SMPEN and the interconnect, which our entry code does not set or check.
- The kernel's list of errata for the A57 in that chip.

**What Spectre opens on an A57** (from ARM's papers as remembered; to be read again before anything is built):

| variant | what it could reach | what helps |
|---|---|---|
| 1, wrong guess of a condition | in the inside: all of its own memory, so what the engine hides from the script. Ours: only through code of ours on that core that takes its numbers | our answers stay on core 0; one inside for each origin, never two sites in one |
| 2, trained jumps | the code around RUN and for faults on that core, and the next inside there | keep that code short and without indirect jumps (threaded Forth is made of them: so machine code); empty the predictor when insides change. ARM does it in the firmware; whether this phone's can is not known |
| 3a, system registers | addresses such as TTBR0 and VBAR | no secret is ever in one |
| 4, a load before an older store | old data at an address just written, so also in a page just zeroed | `dsb` before each return to EL0, as RUN has; a bit in CPUACTLR turns it off, if the firmware lets us write it |

Meltdown (3) is not in the A57. Even then passwords and keys are in no table that the core uses in EL0, but **in EL1 the big core has our whole table**, and there
2 could reach them. A table with only what RUN, faults and the box need, for EL1 on that core, closes this: it should be part of the work, not an extra.
The groups have separate second level caches and there is no third, so watching core 0 through the cache is harder than now. The exact clock makes all of it easier:
it can be closed for EL0 (CNTKCTL_EL1), and the engine can give a coarse time.

So: build the small core first, measure JavaScript there, and take a big one only if that is too slow, with a table of its own and one origin at a time on it.

## A whole page inside (step I5, a plan, not built)

Now only the engine is inside. A page script needs the tree, styles and layout, and all of these read hostile bytes too: so everything that belongs
to a page goes into one inside, and one inside never has two pages. The cut runs between `tiles.fth` and `paint.fth`, where the browser already has a narrow place:

| inside, one box a page | outside |
|---|---|
| text, `html` `css` `rules` `layout` `grid` `places` `change`, `dom`, the engine, `canvas2d`, picture decoders, `letters` and `PAINT-TO` | fingers, scrolling and zoom, the painted tiles, the bar with the address, keys, history, the network with TLS, cookies, the GPU and the shader compiler, the disk |

**What is different from the first idea** (a paint list out, the shader compiler outside), and why:

- **Pixels come out, not a paint list.** A list has letters, faces, clips, gradients and handles of pictures: each would be a number to check in front of
  `paint.fth` and `letters.fth`, 36 KB of code that was never written for lies. A tile of 360 x 256 has a size that we know before, and any bytes in it are right.
- **Scrolling, the bar and the address stay outside.** A page whose script hangs can still be moved, left and closed, and cannot paint an address of its own into the bar.
- **The origin is ours.** The box never says who it is. CORS is judged outside, before a byte goes in. Addresses of the own network (10., 172.16., 192.168., 169.254., 127., fc00:, names
  that lead there) are refused to pages from elsewhere: a phone is a door into a home.
- **Pictures and scripts of other origins lie in the page's box**, where a broken engine can read them. These subresource requests must remain cookieless. Before authenticated subresources are enabled, decoders for foreign pictures get a box of their own, and what is neither picture, script, style nor allowed by CORS does not go in. Frames of another origin: a box each, or none, as now.
- **Opt-in phone navigation cookies** stay outside the box. Only the selected HTTPS origin receives them on a top-level load.
  A URL-encoded form submission consumes a recent gesture. The browser checks the recorded source and destination against the selected origin.
  A gesture does not prove that the user intended a particular submission. This experimental feature needs further review before use with personal accounts.
- **Web Storage** uses the origin recorded outside the box and the host tab identifier. The host copies a bounded serialized value through a fixed transfer area.
  Scripts of that origin can read it. It is separate from the navigation cookie jar.
- **The GPU is a second way out.** Its SMMU shows it the framebuffer, its tables at 3B00000 and the 64 MB at 10000000 (gpu.fth). A shader of one page
  that reads out of bounds sees the textures of every other page there, and if the GPU can write its own tables, all memory. So WebGL waits until
  the compiler bounds every index and every page has its own GPU memory, and somebody (GLSL) has shown that the tables are out of the GPU's reach.
  Moving the compiler inside does not help: what it makes runs on the GPU, not in the box.
- **Shared pages are read while the box stands still.** Now it runs only inside RUN-INSIDE, on the core that reads them. On a second core it
  could change a list after it was checked: then copy first, check the copy, use the copy.
- **Memory is the hardest part**, not time: text, tree and pictures 24 MB, the engine 24, canvases 8 or more, code 4: a box of 64 MB. The old page stays while the new one comes: two, and
  the moulds, do not fit in 128 MB. So first: copies share the pages of code that nobody has written to, and a mould takes only what it uses.

**Ports.** Text goes in as messages, at most one is on its way. Each is reviewed by itself, see the rule above.

| port | goes over | checked outside |
|---|---|---|
| GET | method, address, lines, body out; status, lines, bytes in | the way of `ASK-NET` and `MAY-SEE?`; own network; one at a time, so many bytes a page |
| TILE | we ask: column, row, zoom; a bitmap in shared pages | nothing but the time it takes; not there in time: the old one stays |
| SIZE, STUCK | width and height of the page; strips that stay on the glass | ranges, at most 64 |
| INPUT | finger, key, scrolled, resized, a field has the focus | goes in only; what the page wants of it comes back in time or not at all |
| GO, TITLE, LINK | an address, a title, where a link leads | only http and https; as text without control characters; the bar shows what we really load |
| LOG, RANDOM, clock | | length; nothing; no request |
| WEBGL, last | a list of commands with their data | each number by its kind, handles by a table of this page, sizes by what was allocated; shaders as text, compiled outside with a time limit |

What it costs a frame (16.7 ms), measured on the phone, core 0, with the browser open (scratch cost.fth, checks in threaded Forth):

| over the wall, each frame | copy | check | instead |
|---|---|---|---|
| a paint list of 1000 records of 32 bytes (a long page has 10000: 2.6 ms of checks for each full repaint) | 17 us | 259 us | tiles: nothing to check |
| 300 WebGL calls of 40 bytes, without their buffers | 6 us | 163 us | one message a frame, not 300 requests (1.3 us each) |
| a canvas of 1080 x 1200, 5.2 MB | 3.9 ms | none | not copied: the GPU takes it from the box's pages, as now from ours |
| a tile of 360 x 256 | 195 us | none | 30 tiles fill a screen; only new ones cross |

A message costs 9.4 us, a request 1.3 us. So the wall costs about 0.5 ms a frame, if nothing big is copied; that is what the cut is chosen by.

Weighed and not taken: the engine inside, the tree outside, each DOM call a request. That is less to move, but every one of some hundred
calls of dom.fth would become a port to review, and 10000 calls a frame would cost 13 ms. A page inside has ten ports.

**The smallest step after which scripts of a real site may run**: I5a, in this order.

1. Copies that share code, and the mould of a page: engine, `html` to `paint`, `dom`, loaded once.
2. A page without a network: text in by message, TILE, SIZE, INPUT, LOG, RANDOM. `tiles.fth` asks the box where it called PAINT-TO. Pages of our own disk, ours against theirs, pixel by pixel.
3. GET, GO, LINK with the origin outside, and the own network refused. No cookies, no WebGL, no storage, no frames.
4. The review of these ports by somebody else, and a page with an engine full of holes (test/jsinside.js has it) that tries each port.

**Built so far** (web/pageinside.fth, test/pageinside.js): the mould of a page, `html` to `paint64` and the engine in one box, its places moved
up (WEB-AT 2800000, letters 4000000, the page's text at 2600000 below the tree, as change.fth wants), 1.5 s on the emulator's board; a copy for each page, 0.14 ms. Fonts go into the mould, the page's text into the copy.
Words of the box answer in 40 bytes at 4200000, which we copy out before we look at them: FONT-IN, PAGE-IN (width and height, clamped by us) and
TILE-IN, which paints a rectangle whose size we chose to 4201000, at most 1 MB; we copy it row by row to where we want it. All 15 pages of test/layout:
same size and not one pixel different from PAINT-TO outside. SCRIPT> runs a script in the page; what it prints is LOG, the way of SAYS
(control characters out, its name before each line, PAGE-SAYS bytes at most). Each copy gets a seed of its own for Math.random (RANDOM), from
the hardware if crypto.fth has it. A copy normally has 15 s per message. The browser's explicit Run app choice raises
that limit to 100 s for the selected HTTPS document. A box that lies about its size, paints nothing, or hangs
is in the test.
The DOM is cut in two: web/dom.fth (page and engine) goes into the box with `url` `text` `get` `change` `jsmore` `domjs`; web/domout.fth (glass,
fingers, keys, fields, address, network) stays outside. WAKE-PAGE begins the scripts; INPUT> gives a finger, tap, key, scrolling, resize or time, and
a turn; PAGE-WANTS reads what the page wants, clamped. PAGE-ADDRESS! is the page's address as WE know it; the box is told it, but GO>, LINK> and GET>
judge what it says against ours: http and https only, the own network (by number in any spelling, and names without a dot, localhost, .local, .lan,
.home.arpa, .internal) only for a page that comes from there; a fetch reads only its own origin's answers, a script may load from anywhere; a GET
goes out through 'BOX-GET, which must ask OWN-IP? of what the name server answers. Pictures' sizes (REQ-HOW 3), methods but GET, lines and bodies:
refused for now. Not yet: `tiles.fth` and the viewer asking the box, the name-server check, the phone.

After 4 the switch `SCRIPTS` may be 2 for pages in a box, and only for these. WebGL (I5b) comes after that, then cookies (I5c). Pages without scripts may stay as they are
at first, but the reason to move them is the same: their HTML, CSS and pictures are read by code with all rights today.

## State

    MOULD COPY-INSIDE                       a new one. All words are at the start of forth/inside.fth

    S" ..." box TELL-INSIDE DROP            a fresh one evaluates it as Forth: here the engine's source, or
    2000000 MOULD LARGER-INSIDE             one with memory up to that address. Keep one that has loaded the engine, and copy it for each page
    ' PAINTS 4 box PORT                     then  a n 4 ASK  inside calls PAINTS ( a n box -- r ) here
    box S" page" START-INSIDE               the task. ' GONE 0 box PORT: GONE ( state code box -- r ) hears of its end

The Nexus 5X shares 512 MiB among all boxes, from physical 40000000 to 60000000. A host translation table at 1E000000 maps the lower half of the second GiB. Its page reference counts start at 1E001000. The watchdog, store and GPU buffers remain in the first GiB. The emulated phone keeps the pool at 22000000 to 2A000000 because its framebuffer begins at offset 20000000. The virtual board uses the last 128 MiB of its RAM, limited to memory above the browser at
4000000: with -m 512 all of it, with the 128 MB it has without -m the mould and 3 copies. At most 8 with the mould; a page of the pool is taken only when a box writes to it, so a copy costs 8 KB and its tables at first.

Tested on the board of the emulator (Cortex-A53) and with the phone's system there, on an emulated A53 and on a Mac's CPU:
reads, writes and jumps to our words, stacks, vectors, page tables, devices, the VM, the core and above 4 GB; 27 instructions that only
we may use; full stacks; its page table entry by entry; code that runs data or writes to itself; endless loops, also of one instruction, and
endless printing; sizes and addresses for BOX> >BOX BOX-AT that lie, also against a model with wide numbers; each entry of its table, all 64 bits, by a second list; all registers
over the way in and out, its and ours; 262144 system instructions (but on the Mac's CPU); 512 programs of random numbers; Ctrl-C and errors half way; 512 copies made and given back; old data of the one before; three tasks at once, with
the prompt answering. Each time only the inside dies, and a note says of what.

| costs | the phone | A53, emulated | Mac's CPU |
|---|---|---|---|
| to make the mould, once | 0.38 s | 2.4 s (0.3 to 0.4 s on the board, whose system is smaller) | 40 ms |
| a copy of it, 42 pages; since its pages are shared: its tables | 1.0 ms; since: not measured | 1.6 ms; since: 0.3 to 0.4 ms | 0.2 ms; with the engine in it: 0.1 ms |
| a request and its answer | 1.3 us | 20 to 40 us | 0.3 us |
| a page of code written, then run | 19.5 us, with two faults | 3 to 8 us | 0.2 us |
| a message to it | 9.4 us | 50 to 80 us | 1.2 us |

On the phone two insides that never wait let nobody else wait longer than 5.1 ms (1.0 ms without them), with the browser open.
There were tried: 11 forbidden places and jumps, 19 privileged instructions, registers of floating point, limits, control characters, buffer words.

The standalone JavaScript engine runs inside unchanged (step I4, web/jsinside.fth): its stacks and code lie below C00000, where pages may run, the
rest above. `n ENGINE-INSIDE` loads it into a box with a heap up to n, from the disk or from what `'ENGINE-TEXT` gives; `SCRIPT-BOX` copies that box for a page,
`a u box RUN-SCRIPT` runs a script there. test/jsinside.js: the 350 scripts of js262-own.js, each in a copy of its own, say what node says; an engine with
holes (no bounds on arrays) and host functions peek, poke, jump, exec, code tries 97 attacks: far reads, our tables, gate, devices, 29 pieces of machine code,
code that changes itself, endless requests; each ends in its box, and a sum over our core, gate and tables stays the same. Both on the board and on the phone.

| JavaScript inside | the phone | Mac's CPU |
|---|---|---|
| the engine loaded and opened in a box (its 256 KB of source compiled) | 1.7 to 2.1 s | 0.6 to 1.8 s |
| a copy of it for a page | 3.7 ms | 2.6 ms |
| fib(25), a loop of 1000000, nbody, 1000000 method calls: inside | 41, 116, 291, 315 ms | 3.7, 14, 25, 28 ms |
| the same outside | 41, 119, 291, 330 ms (CANVAS) | 3.7, 13, 25, 28 ms |

Inside is as fast as outside; its code takes 40 KB more, the room of its own pages for code.

Browser pages now run inside via `web/pageinside.fth`. Their JavaScript compiler can use 7C0000 to 2000000. The isolated 2D canvas pool occupies 32000000 to 34000000. An isolated browser page has an 832 MiB address space. The 160 MiB region from 8000000 to 12000000 holds the JavaScript object heap and its page table, separate from compiler scratch space and network buffers. 12000000 to 32000000 is reserved for one fixed WebAssembly linear memory of up to 512 MiB. These regions draw from the same physical pool on demand. Committing the whole virtual memory would exceed that pool.

The GPU viewer grants port 7 to the selected Run app page. Each call
checks the box, generation and document and requires the host script
engine to be idle. Both sides use web/glcalls.fth for operation numbers
and argument counts. The host selects the driver word and copies data
through checked box offsets. The first 12 MiB of the idle script arena
remain available for downloads, followed by 4 MiB for driver state and
8 MiB for one transfer. Closing the page revokes the port's owner.

Before a large fetch the browser collects dead objects and returns free runs of at least 16 pages through port 6. The host checks the offset and page count against the JavaScript heap. `DISCARD-INSIDE` drops only whole data pages, up to 16 MiB per call, and invalidates cached translations. Other copies keep their references. A later access gets a fresh page of zeros.

A second core remains to be done. The original phone pool at physical 22000000 to 2A000000 was tested separately. The bootloader's map
has one piece of memory, 0 to 80000000, without reservations; all 128 MB held two patterns. Not tested there: all 262144 system instructions, random
programs, Ctrl-C half way, camera, modem and sound at the same time, how smooth scrolling is beside an inside.
On a Mac's CPU QEMU itself answers a read of the cycle counter, which the A53 refuses; the time is no secret anyway.
