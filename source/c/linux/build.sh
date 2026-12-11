#!/bin/sh
# Aeloxis IDE for Linux:  C (this folder) + the assembly core (src/core_obj.asm -> aeloxis_core.o, built with fasmg)
#   sh c/linux/build.sh [outdir]      needs: gcc (or clang) and tc/fasmg.x64
set -e
cd "$(dirname "$0")/../.."                          # source/
OUT=${1:-c/linux/out}; mkdir -p "$OUT"
export INCLUDE=$PWD/tc/include
tc/fasmg.x64 -i FMT=0 src/core_obj.asm "$OUT/aeloxis_core.o" >/dev/null
${CC:-gcc} -O2 -Wall -Wextra -Wno-unused-function -Wno-unused-parameter -Wno-unused-variable -Wno-misleading-indentation -Wno-implicit-fallthrough -Wno-format-truncation \
  -o "$OUT/aeloxis-ide" c/linux/aeloxis-ide.c "$OUT/aeloxis_core.o" -no-pie -Wl,-z,noexecstack
ls -l "$OUT/aeloxis-ide"
