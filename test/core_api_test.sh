#!/bin/bash
# core เปล่า (ไม่มี OS) เรียกเป็นฟังก์ชันจาก C : ต้องให้ผลเหมือน aeloxisc ทุกไบต์, เรียกซ้ำได้, ไม่เขียนทะลุบัฟเฟอร์, ไม่มี symbol ภายนอก
export ASAN_OPTIONS=detect_leaks=0
cd "$(dirname "$0")/.."; export INCLUDE=$PWD/tc/include; fail=0; T=$(mktemp -d)
tc/fasmg.x64 src/core_obj.asm $T/aeloxis_core.o >/dev/null || { echo "BUILD core object FAIL"; exit 1; }
und=$(nm -u $T/aeloxis_core.o | wc -l); [ "$und" = 0 ] && echo "OK   core object has no undefined symbols (no OS, no libc)" || { echo "FAIL undefined symbols:"; nm -u $T/aeloxis_core.o; fail=1; }
gcc -g -fsanitize=address,undefined -o $T/apitest test/core_api_test.c $T/aeloxis_core.o 2>&1 | grep -v warning | head
mkdir -p $T/src; i=0
for f in payload/examples/*.axis; do grep -q "load(" $f && continue; cp $f $T/src/ex$i.axis; i=$((i+1)); done   # load("...") needs a host that reads files (aeloxisc does; this harness does not)
printf 'pub a = 1\npub a = 2\n' > $T/src/e1.axis; printf 'q = 1\n' > $T/src/e2.axis
printf 'pub A = 0\nsend(A, 1,2,3,4,5,6,7,8,9)\n' > $T/src/e3.axis; printf "pub R = sendregisters('x:0-39', |0xB8 07 00 00 00|)\n" > $T/src/ok1.axis
python3 -c "print('pub a = 1\n' + 'a = a + 1\n'*60000)" > $T/src/big.axis; printf '' > $T/src/empty.axis
python3 - <<'P' $T
import re,sys,os
d=sys.argv[1]; src=open('test/lang_tests.py',encoding='utf8').read().split('\nbad=0')[0]; ns={}
exec(src.replace("os.path.dirname(os.path.abspath(__file__))","'test'"),ns)
for i,t in enumerate(ns['T']): open(f'{d}/src/lt{i}.axis','w',encoding='utf8').write(t[1])
P
files=$(ls $T/src/*.axis)
for abi in sysv ms; do
  mkdir -p $T/o_$abi; $T/apitest $abi $T/o_$abi $files || { echo "FAIL apitest $abi"; fail=1; }
  k=0; for f in $files; do
    ./aeloxisc -S $f > $T/ref.out 2> $T/ref.err; rc=$?; [ $rc != 0 ] && rc=1
    if cmp -s $T/ref.out $T/o_$abi/$k.out && cmp -s $T/ref.err $T/o_$abi/$k.err && [ "$(cat $T/o_$abi/$k.rc)" = "$rc" ]; then :; else echo "DIFF($abi): $f"; fail=1; fi
    k=$((k+1))
  done
  echo "OK   $abi ABI: $k programs identical to aeloxisc (compiled twice, forward then reverse)"
done
$T/apitest selftest || fail=1
[ $fail = 0 ] && echo "core api: all passed" || echo "core api: FAILURES"; exit $fail
