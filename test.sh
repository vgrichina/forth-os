#!/bin/sh
# Build once, then run the test programs at the same time.
cd "$(dirname "$0")" && ./build.sh || exit 1
node test/run.js & a=$!
node test/nc.js & b=$!
node test/phone.js & c=$!
wait $a; x=$?; wait $b; y=$?; wait $c; z=$?
exit $((x + y + z))
