\ tracker.fth: MOD tracker, opens demo.mod and plays it. A tap stops and starts.
\ A volume key shows the keyboard; Esc quits.
INCLUDE /sys/sound.fth
INCLUDE /sys/mod.fth
S" /demo.mod" >FNAME LOADMOD
57 TAP-KEY !  57 LATER !      \ a tap is the space bar, and here is the first one
' TRACKER CATCH  59 TAP-KEY !  SOUND-OFF  THROW
