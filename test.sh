#!/bin/sh
# Build once, then run the test programs, some at the same time.
cd "$(dirname "$0")" && ./build.sh || exit 1
node test/run.js & a=$!
node test/nc.js & b=$!
node test/phone.js & c=$!
node test/doompc.js & d=$!
wait $a; x=$?; wait $b; y=$?; wait $c; z=$?; wait $d; t=$?
node test/native.js arm & a=$!
node test/native.js x86 & b=$!
node test/doom.js & c=$!
wait $a; v=$?; wait $b; w=$?; wait $c; s=$?
exit $((x + y + z + v + w + s + t))
