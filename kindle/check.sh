#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
mkdir -p build/jump
cp kindle/Makefile kindle/malbec.c build/jump/
for name in jump land wait; do
  awk '{print "0x" $1 ","}' kindle/$name.hex >build/jump/$name.inc
  sed 's/^.*# //' kindle/$name.hex >build/jump/$name.s
  clang -target armv7-none-eabi -c build/jump/$name.s -o build/jump/$name.test.o
done
cd build/jump
{ echo '.text
.arm
.balign 4
.global leave_linux, leave_linux_end
.type leave_linux,%function
leave_linux:'
sed 's/^/.word /; s/,$//' jump.inc
echo 'leave_linux_end:'; } >jump.S
for n in jump land wait; do node ../../kindle/crcs.js --check $n; done
[ "${1-}" = test ] || exit 0
cat >fake.c <<'C'
typedef unsigned int u32;
#define __iomem
#define readl(p) (*(volatile u32 *)(p))
#define writel(v,p) (readl(p)=(v))
C
sed -n '/^static int arm_reset/,/^}/p' malbec.c >>fake.c
cat >>fake.c <<'C'
void entry(void) {
  void *base = (void *)0x40100000;
  writel(0x16a,base);
  if (arm_reset(base)) ((void (*)(void))0x40200000)();
}
C
clang -target armv7-none-eabi -marm -O2 -ffreestanding -c fake.c -o fake.test.o
node ../../kindle/crcs.js --check fake
# Synthetic Linux. First table has no landing address, second drops boot.
cat >boot.s <<'ASM'
movw r0,#0
movt r0,#0x4080
mov r1,#1
mcr p15,0,r0,c2,c0,0
mcr p15,0,r1,c3,c0,0
isb
mrc p15,0,r0,c1,c0,0
orr r0,r0,#5
orr r0,r0,#4096
mcr p15,0,r0,c1,c0,0
isb
mrc p15,0,r0,c1,c0,0
movw r1,#0
movt r1,#0x4090
str r0,[r1]
movw r0,#0
movt r0,#0x40a0
movw r1,#0
movt r1,#0x4050
movw r2,#0
movt r2,#0x4060
movw r3,#0
movt r3,#0xc040
bx r3
ASM
clang -target armv7-none-eabi -c boot.s -o boot.test.o
node ../../kindle/crcs.js --check boot
node <<'JS'
for(const second of [false,true]){
  const b=Buffer.alloc(16384)
  for(const i of second?[0xc04,0x405]:[0xc04,0x402,0x409])
    b.writeUInt32LE((i&0x7ff)*1048576+0x1140e,i*4)
  require('fs').writeFileSync(second?'after.bin':'before.bin',b)
}
JS
{ sleep 3; echo 'xp /3wx 0x40100000'; echo 'xp /1wx 0x40900000'; echo 'info registers'; echo quit; } |
  qemu-system-arm -M virt -cpu cortex-a15 -m 64M -smp 1 -display none -serial none -monitor stdio \
    -device loader,file=before.bin,addr=0x40800000,force-raw=on \
    -device loader,file=after.bin,addr=0x40a00000,force-raw=on \
    -device loader,file=boot.bin,addr=0x40200000,force-raw=on \
    -device loader,file=jump.bin,addr=0x40400000,force-raw=on \
    -device loader,file=land.bin,addr=0x40500000,force-raw=on \
    -device loader,file=wait.bin,addr=0x40600000,force-raw=on \
    -device loader,file=fake.bin,addr=0x40300000,cpu-num=0,force-raw=on >monitor.log
grep -E '40100000:|40900000:|R00=|R15=|PSR=' monitor.log
grep -qi '0x22000105.*0x00004008.*0x00001971' monitor.log
grep -qi R15=40600000 monitor.log
grep -qi PSR=.....1d3 monitor.log # A, I, F masked, supervisor
node <<'JS'
const log=require('fs').readFileSync('monitor.log','utf8')
const bits=re=>parseInt(log.match(re)[1],16)&0x1005
if(bits(/40900000: 0x(\w+)/)!==0x1005 || bits(/R00=(\w+)/)) throw Error('SCTLR')
JS
