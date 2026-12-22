forth-os commander

  Up Down Left Right PgUp PgDn Home End   move
  Tab       other panel
  Enter     open a directory, run a .fth file, view anything else
  F3        view a file
  F5 F6     copy; move or rename (Enter = to the other panel)
  Ctrl-O    hide the panels: a Forth REPL, with all earlier output
            (F10 does the same; Ctrl-O brings the panels back)

Ctrl-C stops any running program and returns to the prompt. guide.fth shows
how the system works, in nine chapters, each with a demo.

Type any Forth at the prompt below the panels, or in the REPL:

  2 3 + .
  WORDS
  SEE SPACES               show a compiled word
  INCLUDE hello.fth        run a file and keep its words
  WRITE a.txt any text     create or replace a file; RM a.txt deletes it
  SAVE                     keep the whole system as it is now, words and all;
                           every boot then resumes from it
  RM sys/system.img        forget that, and boot from sys/init.fth again
  CP a.txt docs            copy into a directory or to a new name; MV moves
  INCLUDE tracker.fth      music tracker with a demo song; TRACK x.mod after that
  INCLUDE orbs.fth         ray traced scene; write your own with sys/ray.fth
  CLAUDE draw a tree       ask Claude, who can run Forth here; Esc stops

  rom       read-only sources built into the boot image
  sys       sources loaded from this disk at boot, from sys/init.fth

Broke something? Press Esc when it says so at boot for a bare ROM system.

In this viewer, arrows and PgUp/PgDn scroll and any other key leaves.
