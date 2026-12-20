# Safe mode: a design

Steps 1 and 2 of the order below are built: `forth/parts.fth`. The aim: whatever is broken, the phone (and the PC) starts far enough to say what it was and to
repair it at the prompt. USB host waits for this.

    bootloader
       |
    VM, core, screen, touch, USB prompt, keyboard      the base: small, changes rarely
       |
       +-- volume down held, or the last start hung, or safe.img --> SAFE MODE
       |                                                                |  says what failed
    parts, one by one: storage, sound, GPU, sensors ..                  |  loads parts by hand
       |      a part that fails is named and left out                   |  takes repaired files over USB
       |                                                                |
    disk, commander  <--------------------------------------------------+  COMMANDER

## Before step 1

| what goes wrong | PC | phone |
|---|---|---|
| a bad saved system or sys file | Esc at boot: ROM only | has no saved system |
| an error in a program | back to the prompt | back to the prompt |
| a hang | restart by hand | the watchdog ends in the bootloader after 8 seconds |
| **an error in a driver at the start** | named, then the prompt | **text on the screen, but no prompt** |
| **a hang in a driver at the start** | Esc | **the same hang at each start, and nothing says where** |
| a stray write into the core | an error, the core is read-only | **nothing notices** |

The bold lines are what this is about. The phone's first one is the worst, and has a plain cause: `BOOT`
interprets all drivers, and only then does `MAIN` in `show.fth` start USB (`CLOCKS PLUG`) and the
keyboard (`KEYS-ON`). An error in between skips both.

## 1. The base first (built)

`parts.fth` follows `remote.fth`. It starts USB and the keyboard, then loads the rest in parts:

    base    core boot arm64 lang phone text font glass touch usb console trap keys stitch64 stitch
            fastfind watchdog remote parts
    parts   rails: rpm | storage: emmc ext4 files | sound: adsp sound64 mix64 | mic | gpu | sensors | motor: buzz
            | cores: heat cores smp (starts none) | disk: ramdisk fat | commander: nctap | start: show

The watchdog comes before `remote.fth`, so that it also covers the start of USB. USB needs no interrupt of
its own: `TICK` calls `POLL` from the timer, also while the parts load.

## 2. Parts (built)

`phone/build.sh` gives `cross.js` a line of text before each group of files; what follows the name is run first:

    \ PART gpu NATIVE-ON

`LOAD-PART` evaluates the text up to the next such line. If that fails, the words go (`LATEST`, `HERE`, the
stack, the hooks for touch), what was said stays in a list, and the next part loads. One that needs a missing part
fails too, at the first word it does not find. Nobody has to keep a list of who needs whom. `.PARTS` shows

    storage     FAILED ZZZZ ? EXT4 line 26
    sound       ok
    gpu         FAILED LOAD-FILE ? GPU line 117

The same comes before the commander, in red, if something failed; a touch, a key or 8 seconds go on.

Undoing the words does not undo the hardware: a part that fails half way may leave a clock or a processor running.
It is therefore not tried twice in one start, unless one asks for it.

A part that only loops does not need the watchdog: the timer still runs, so Ctrl-C ends it, and it counts as failed.

## 3. A note that outlives a hang

Before each part `LOAD-PART` writes its number to memory that a restart may leave alone:

    magic | part under way, 0 = start finished | hangs in a row | check sum          4 cells, nothing private

Place: physical 1FF00000. The phone's own kernel reserves 256 KB there for its crash notes (`ramoops` in
`msm8992-lge.dtsi`), so it should survive a restart by the watchdog. **We have not tried it.** Mapped
uncached, or the note is still in the cache when the phone hangs.

    next start: check sum wrong            -> no note, start normally
                0                          -> start normally
                a part is under way        -> it hung there: safe mode, and say so

If the memory does not survive, what remains is the part's name on the screen before it starts. It can be read for
8 seconds, and that alone would have saved us some evenings.

## 4. Safe mode

Four ways in, from the softest to the one that always works:

1. by itself, after a hang at the start (3.)
2. volume down held at the start: `BUTTONS` is there as soon as `glass.fth` is. No waiting in a normal start
3. `SAFE` at the prompt: leaves the commander, no restart
4. `fastboot boot build/safe.img` (built): all texts, but it loads no driver by itself. Keep the one of the last commit that
   passed the tests: it helps when the base itself is broken, which 1 to 3 cannot

It is the prompt, on screen and over USB, with the keyboard, and a few words:

    SAFE MODE. The last start hung in: gpu                  (the second sentence is still to come)
    .PARTS .. what is there       LOAD gpu .. try one, also again       REST .. all that has not been tried
    COMMANDER .. when disk and commander are there

`LOAD` takes the part's text from the image, which is in memory anyway; from a file if one was sent is still to come. So the way
to repair is the one of `CLAUDE.md`, at the live prompt:

    node tools/send.js forth/gpu.fth=/sys/gpu.fth        then:  LOAD gpu

`send.js` writes to the disk in memory, so `LOAD` loads the `disk` part first. If that is what is broken, the text is
typed over USB. **A repair lives until the next start**: it has to go into the sources on the computer and a new image.
Nothing is written to the phone's storage.

## 5. The core read-only

As `SEAL` does on the PC: a write into the core becomes an error that names the address. Two things are in the way:

- Since `watchdog.fth`, variables and buffers lie in the dictionary between the words. So at first only the base can be
  sealed, which is also what matters most. The parts follow once their variables have a place of their own.
- `REPLACE` changes words on purpose. It opens the page, writes, closes it. So does `PATCH` for the curious.

Not protected: variables, stacks, and whatever the GPU, sound, Wi-Fi or camera write by themselves. Those that
have a memory unit of their own are fenced by it, as the camera is.

## The PC

It has most of this. To gain: the same parts in `sys/init.fth`, so that one bad file costs only itself, and the note,
on disk or in the clock chip's memory, so that a hang leads to the ROM without anyone pressing Esc.

## Tests, on the emulator

`node test/parts.js` puts an error into the first line, the middle or the last word of one part after another: each time
the prompt answers over USB, `.PARTS` names part, file and line, and all others work. It also loads the parts by hand in `safe.img`. The emulator has no timer, so a
loop ended with Ctrl-C was tried on the phone. To come: the note with a wrong check sum; hang, restart, safe mode,
`LOAD` of a repaired file, commander; a stray write into the base; and all existing tests, as the normal start must not
change. The emulator can keep memory through a restart, so the note can be tested there, but whether the phone keeps
it only the phone can say.

## Order

1. done: USB and the keyboard first, parts, `.PARTS`      no more start without a prompt
2. done: `phone/build.sh safe`, `LOAD`, `REST`           a way in that does not depend on 1
3. try 1FF00000 on the phone, then the note               needs two restarts of the phone
4. volume down, `SAFE` at the prompt, `LOAD` from a file
5. the base read-only
6. the PC

Each step is useful alone and gets its own commit and test.

## To decide

- **Does a driver error at the start go on to the commander, or stop in safe mode?** Proposal: go on, with a red
  line. A broken sensor should not keep anyone from Doom. Only a hang stops.
- **Does safe.img stay in git?** Proposal: no, `build.sh safe` makes it, and the last good one stays on the computer.
- **After how many hangs in a row does a part stay off by itself?** Proposal: one. `LOAD` tries it again.
