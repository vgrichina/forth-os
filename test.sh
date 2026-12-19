#!/bin/sh
# Build once, then run both test programs at the same time.
cd "$(dirname "$0")" && ./build.sh || exit 1
node test/run.js & a=$!
node test/nc.js & b=$!
wait $a; x=$?; wait $b; y=$?
exit $((x + y))
