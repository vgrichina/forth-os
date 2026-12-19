#!/bin/sh
set -e
cd "$(dirname "$0")/forth"
mkdir -p ../build
sh ../tools/hex.sh ../vm/x86.hex ../build/bootvm
node ../tools/cross.js ../build/forth.img \
  core.fth boot.fth console.fth guard.fth fat.fth
