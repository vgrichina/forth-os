\ say.fth: the phone says what is typed. An empty line leaves. The volume keys show the keyboard
INCLUDE /sys/say.fth
HEX CREATE A-LINE 100 ALLOT
: TALK     ( -- )
  ." Type something and Enter, I say it. Any key stops me. An empty line leaves." CR
  S" Hello! Type something, and I say it." SAY
  BEGIN ." > " A-LINE 100 ACCEPT CR ?DUP WHILE A-LINE SWAP SAY REPEAT ;
TALK
DECIMAL
