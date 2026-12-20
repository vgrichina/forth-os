\ tracker.fth: MOD tracker, opens demo.mod and plays it. A tap leaves.
\ A volume key shows the keyboard: space stops and starts.
INCLUDE /sys/sound.fth
INCLUDE /sys/mod.fth
S" /demo.mod" >FNAME LOADMOD
1 TAP-KEY !  57 LATER !       \ a tap is Esc; and here is the space bar, to start
' TRACKER CATCH  59 TAP-KEY !  SOUND-OFF  THROW
