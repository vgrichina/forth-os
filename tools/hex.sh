#!/bin/sh
# Commented hex to binary: hex.sh in.hex out.bin
# A group of 8 digits is a 32-bit word, stored low byte first
sed -E 's/#.*//; s/([0-9A-F]{2})([0-9A-F]{2})([0-9A-F]{2})([0-9A-F]{2})/\4\3\2\1/g' "$1" | xxd -r -p > "$2"
