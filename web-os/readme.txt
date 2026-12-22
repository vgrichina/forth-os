forth-os commander, in a web page

  Up Down Left Right PgUp PgDn Home End   move; or click
  Tab       other panel
  Enter     open a directory, run a .fth file, view anything else; or click again
  F3        view a file
  F5 F6     copy; move or rename (Enter = to the other panel)
  F10       hide the panels: a Forth prompt. Ctrl-O brings the panels back

Ctrl-C stops any running program and returns to the prompt. Esc leaves most programs.
guide.fth shows how the system works, in nine chapters, each with a demo.

Type any Forth at the prompt below the panels, or behind F10:

  2 3 + .
  WORDS
  SEE SPACES               show a compiled word
  INCLUDE hello.fth        run a file and keep its words
  WRITE a.txt any text     create or replace a file; RM a.txt deletes it
  SAVE-CHANGES /mine.fth   write all you have typed to a file
  CP a.txt docs            copy into a directory or to a new name; MV moves

This disk is in the page's memory. What you change stays in this browser, on
this computer, and is sent nowhere. FRESH-DISK gives up all your changes.
Machine code is JavaScript here: look at sys/mancode.fth.

  INCLUDE browser.fth      a web browser; after Close, BROWSE-TEXT or BROWSE-GPU
