#!/bin/sh
# Fetch the shareware WAD of Doom 1.9 to build/doom1.wad, unless it is there
cd "$(dirname "$0")/.." && mkdir -p build
ok() { [ "$( (md5 -q "$1" || md5sum "$1" | cut -d' ' -f1) 2>/dev/null)" = f0cefca49926d00903cf57551d901abe ]; }
ok build/doom1.wad && exit 0
curl -fsSL -o build/doom1.tmp https://raw.githubusercontent.com/nneonneo/universal-doom/main/DOOM1.WAD || exit 1
ok build/doom1.tmp || { echo "wrong WAD" >&2; exit 1; }
mv build/doom1.tmp build/doom1.wad
