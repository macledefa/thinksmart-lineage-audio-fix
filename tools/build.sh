#!/bin/sh
# Builds a static 32-bit ARM tasdump binary (runs on the ThinkSmart View's Android 8.1).
# Needs zig (pip install ziglang) - no Android NDK required.
set -e
cd "$(dirname "$0")/.."
python3 -m ziglang cc -target arm-linux-musleabi -mcpu=cortex_a7 -static -Os \
    -o bin/tasdump src/tasdump.c
echo "built bin/tasdump"
