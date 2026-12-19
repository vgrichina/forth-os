forth-os commander

  Up Down Left Right PgUp PgDn Home End   move
  Tab       other panel
  Enter     open a directory, run a .fth file, view anything else
  F3        view a file
  Ctrl-O    hide the panels: a Forth REPL, with all earlier output
            (F10 does the same; Ctrl-O brings the panels back)

Type any Forth at the prompt below the panels, or in the REPL:

  2 3 + .
  WORDS
  SEE SPACES               show a compiled word
  INCLUDE hello.fth        run a file and keep its words
  WRITE a.txt any text     create or replace a file; RM a.txt deletes it
  SAVE                     keep the whole system as it is now, words and all;
                           every boot then resumes from it
  RM sys/system.img        forget that, and boot from sys/init.fth again
  CLAUDE draw a tree       ask Claude, who can run Forth here; Esc stops

  rom       read-only sources built into the boot image
  sys       sources loaded from this disk at boot, from sys/init.fth

Broke something? Press Esc when it says so at boot for a bare ROM system.

In this viewer, arrows and PgUp/PgDn scroll and any other key leaves.
