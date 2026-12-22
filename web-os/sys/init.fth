\ init.fth: runs at the start of the page
\ what the phone has in its drivers:
INCLUDE sys/panel.fth
INCLUDE sys/pcm.fth
INCLUDE sys/gpu.fth
INCLUDE sys/phocode.fth
INCLUDE sys/mix64.fth
NATIVE-ON HEX
INCLUDE sys/ball.fth
NATIVE-OFF DECIMAL
: DRIVERS-END ;
\ and the commander
INCLUDE sys/write.fth
INCLUDE sys/keep.fth
INCLUDE sys/cp.fth
INCLUDE sys/see.fth
INCLUDE sys/nc.fth
INCLUDE sys/tap.fth
NC
