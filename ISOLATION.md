# Programs with a wall around them

Status: design. What is built and measured is under "State" at the end.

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

**Memory** is one piece of a pool, as large as the limit for it. Addresses, as offsets from the base, as everywhere:

| what | where | inside may |
|---|---|---|
| VM, core.fth | -1000 to 1000, one copy for all insides | read, run |
| boot text | behind it, only in the mould | read |
| stacks, system variables, tables of the stitcher | E1000 to 200000, as ours | read, write |
| dictionary | 400000 to C00000 | read, and either write or run |
| data, for heap, tree, bitmaps | C00000 to the limit | read, write |
| the page for the way in and out, 10B000 | needed by the CPU at the change | nothing |
| all else: our words and data, devices | not in the table | a fault |

A page comes when it is first touched, filled with zeros. **A page of the dictionary can be written or can run, never
both**: a jump into a written page is a fault, and we clean the caches and turn the page; a write to a page that runs turns it back.
So neither the stitcher nor the JS compiler has to ask. Machine code has pages of its own, as on the PC, so this is rare.
Core and VM cannot be changed by any of them.

**Requests** are few: end, wait for a message, give up the turn, print. The others are ports, words of ours that the starter of the
inside puts in its table: `( x y box -- r )`. Only what a port allows can happen. What the browser needs:

| port | checked outside |
|---|---|
| fetch this address | against the origin that WE noted for the page; cookies and passwords never go in |
| paint these records, or this bitmap | each number against the page's rectangle; the records are copied first |
| random number | nothing |
| draw with the GPU | shaders are compiled outside, from text; sizes and buffers belong to this page |
| title, link, open, log | as text of limited length, without control characters |

`BOX>` copies from an inside, `>BOX` into it, `BOX-AT` gives our address of a piece of its data, for bitmaps. All three
check the range and refuse the dictionary for writing. What lies there is hostile and may be different after the next RUN: copy, check, use.
Time comes from the CPU's counter without a request.

**Time**: before RUN the timer is set to the end of the slice, 4 ms if nothing else is said, and back afterwards, so the prompt,
USB and TICK go on as before whatever the inside does. A limit ends one that does not wait for messages for too long.

**What is inside:** JS engine, DOM tree, canvas in 2D. Next HTML, CSS and pictures, which read hostile bytes too: a decoder is a good first
user, as it needs one message in and a bitmap out. **Outside:** network, TLS, keys, Wi-Fi, storage, screen, other pages, GPU.

## What core words need that EL0 does not give

| today | inside |
|---|---|
| SYNC: `ic iallu` is not allowed | does nothing: turning the page does it |
| VBAR!, MMU, NEW-MAP, EI, DI, COUNTDOWN | a fault, nobody calls them |
| TICKS, HZ: the counter | allowed by CNTKCTL_EL1; the timer's registers are not |
| floating point | allowed; its registers are saved and loaded, so nothing of our crypto stays in them |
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

## State

Nothing built yet.
