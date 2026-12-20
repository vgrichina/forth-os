# Working on forth-os

## Keep the REPL alive, and work in it

The running system is the place to work, on the PC and on the phone. Try a word at the prompt, look
at what it did, change it, go on. Do not write all the code first and then load an image to see.

- Load changed files into the running system: over USB on the phone, over serial or the disk on the
  PC. A restart throws away its state, and somebody may be using it. For the phone:
  `node tools/send.js forth/x.fth=/sys/x.fth` sends files, `node tools/look.js` shows its text screen.
  They wait for each other; when you hold `tools/phone.js lock ME`, give them `-n ME` or set PHONE=ME.
- Boot a new image only when the boot system itself changes (the VM, core.fth, the boot text, the
  memory map, drivers that cannot be loaded again), after a hang, or to test the image as such.
- Whatever runs, the REPL stays reachable. On the phone a line typed over USB goes to Forth also
  while a game runs, see forth/remote.fth. No program may take the serial line for its own keys.
- Change a running program in place: set its variables, and swap its words with `REPLACE`. Do not
  restart it for that.
- A name may have been used again by a later file (LOOK, BUF): then new code gets the later one, without
  a warning. Check this first when loaded code behaves oddly.
- When something goes wrong, look at it there before you build a copy to reproduce it.
- Fix at the prompt, then dump, then fetch into git: the system keeps the source of what was typed.
  `SOURCE-OF X` shows the text of a word, `CHANGES` what is new. `PUT-BACK X` writes a word into the file it
  came from, `SAVE-CHANGES /new.fth` all of them into one; `node tools/get.js /sys/x.fth=forth/x.fth` fetches
  it. The disk is in memory: fetch before a restart. Look at `git diff`, and add a test.

The emulator is for what could hang or damage something, and for the tests. New drivers: one step at
a time at the prompt, the harmless ones first.

## Rules for the phone

Only `fastboot boot`, into RAM. Never flash, erase, format or lock. The storage driver only reads.
Stock voltages and clocks. Nothing private goes into git: serial numbers, addresses, networks,
calibration, pictures, sound.

## Style

Source short and clever. No Python, no nasm: tools are shell or JavaScript, machine code is hex with
comments. DESIGN.md says how everything works.
