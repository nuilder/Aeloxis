#!/bin/sh
# build every bench/*.axis (Aeloxis) and bench/c_all.c (gcc -O2), then print the table.   usage: cd source; sh bench/run.sh
cd "$(dirname "$0")/.." && export INCLUDE=$PWD/tc/include
cd bench
names="loop_sum fib sieve collatz harmonic mandel matmul"; i=0
for n in $names; do
  ../aeloxisc -S $n.axis > $n.asm && ../tc/fasmg.x64 -i TARGET=2 $n.asm $n.elf >/dev/null && chmod +x $n.elf
  gcc -O2 -DW=$i -o c_$n c_all.c; i=$((i+1))
done
python3 run.py
