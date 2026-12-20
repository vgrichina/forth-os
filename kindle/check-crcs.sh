#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
mkdir -p build/jump
cat >build/jump/example.s <<'ASM'
.section __versions,"a"
.long 123456
.asciz "module_layout"
.balign 64
.long 987
.asciz "cpu_down"
.balign 64
.section .data
.long cpu_down, idmap_pgd
ASM
clang -target armv7-none-eabi -c build/jump/example.s -o build/jump/example.ko
node kindle/crcs.js --need build/jump/example.ko build/jump/example.ko >build/jump/crcs 2>build/jump/missing
grep -x 'module_layout 0x0001e240' build/jump/crcs
grep -x 'cpu_down 0x000003db' build/jump/crcs
grep -x 'missing idmap_pgd' build/jump/missing
