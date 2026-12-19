#!/bin/sh
# Commented hex to binary: hex.sh in.hex out.bin
sed 's/#.*//' "$1" | xxd -r -p > "$2"
