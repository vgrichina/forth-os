// KB-ARM ( seed rounds step mask -- result )
// Trusted benchmark control without Wasm bounds or watchdog checks.
// CODE supplies ret. X23 is the data stack and W22 is its cached top.
.text
ldp w0,w1,[x23],#8
ldr w2,[x23],#4
cbz w1,Ldone
Lround:
add w2,w2,w0
eor w2,w2,w22
subs w1,w1,#1
b.ne Lround
Ldone:
mov w22,w2
