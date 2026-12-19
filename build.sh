#!/bin/sh
set -e
cd "$(dirname "$0")"
mkdir -p build
sh tools/hex.sh vm/x86.hex build/bootvm
node tools/cross.js forth/core.fth forth/boot.fth build/forth.img
