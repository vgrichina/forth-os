\ init.fth: runs at boot. Load drivers and tools here.
INCLUDE sys/write.fth
INCLUDE sys/keep.fth
INCLUDE sys/cp.fth
INCLUDE sys/see.fth
INCLUDE sys/claude.fth
INCLUDE sys/nc.fth
INCLUDE sys/save.fth
SEAL      \ everything above is read-only from here on
NC
