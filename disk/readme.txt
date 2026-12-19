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
  CLAUDE how do loops work?    ask Claude; Esc stops the answer
  DOIT                     run the code in the last answer

  rom       read-only sources built into the boot image
  sys       sources loaded from this disk at boot, from sys/init.fth

In this viewer, arrows and PgUp/PgDn scroll and any other key leaves.
