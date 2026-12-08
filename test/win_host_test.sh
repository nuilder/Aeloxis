#!/bin/bash
# เทียบ "aeloxisc.exe" (เส้นทาง Windows: core + host_windows, ใช้ stub kernel32 บน Linux) กับ aeloxisc ของ Linux
# ผลต้องตรงกันทุกไบต์ (stdout) และ exit code เหมือนกัน
cd "$(dirname "$0")/.."; export INCLUDE=$PWD/tc/include; fail=0; n=0
T=$(mktemp -d)
printf 'pub a = 1\npub a = 2\n' > $T/e1.axis
printf 'q = 1\n' > $T/e2.axis
printf 'pub A = 0\nsend(A, 1,2,3,4,5,6,7,8,9)\n' > $T/e3.axis
printf "pub R = sendregisters('x:0-39', |0xB8 07 00 00 00|)\n" > $T/ok1.axis
python3 -c "print('pub a = 1\n' + 'a = a + 1\n'*60000)" > $T/big.axis
printf '' > $T/empty.axis
mkdir -p $T/lib
printf 'in:os\npub base = 100\nfunction add(a, b) {\n    return a + b + self.base\n}\n' > $T/lib/util.axis
printf 'in:os\nin:file\npub u = load("lib/util.axis")\nprint(u|add(1, 2))\n' > $T/load_ok.axis
printf 'in:os\nin:file\npub u = load("lib/missing.axis")\n' > $T/load_miss.axis
printf 'in:os\nin:file\npub u = load("../x.axis")\n' > $T/load_dd.axis
for f in payload/examples/*.axis $T/*.axis; do
  [ -f "$f" ] || continue
  sed -e "s|CMDLINE_PLACEHOLDER|cmdline db 'aeloxisc.exe -S $f',0|" -e 's|INCENV_PLACEHOLDER|envinc db 0|' test/winharness.asm > test/wh_run.asm
  tc/fasmg.x64 test/wh_run.asm $T/wh >/dev/null 2>&1 || { echo "BUILD FAIL harness"; exit 1; }
  chmod +x $T/wh
  $T/wh > $T/w.out 2> $T/w.err; wrc=$?
  ./aeloxisc -S "$f" > $T/l.out 2> $T/l.err; lrc=$?
  n=$((n+1))
  if cmp -s $T/w.out $T/l.out && cmp -s $T/w.err $T/l.err && [ $wrc = $lrc ]; then :; else echo "DIFF: $f (rc $wrc vs $lrc)"; fail=$((fail+1)); fi
done
# -B : ประกอบในตัว (fasmg ถูก stub เป็น tc/fasmg.x64) ต้องได้ไฟล์ตรงกับ -X + fasmg ตรง ๆ
for kind in bin elf; do
 for f in payload/examples/hello.axis payload/examples/fib.axis; do
  [ -f "$f" ] || continue
  cp "$f" $T/b.axis; rm -f $T/b.$kind $T/ref.$kind
  sed -e "s|CMDLINE_PLACEHOLDER|cmdline db 'aeloxisc.exe -B $T/b.axis $kind',0|" -e "s|INCENV_PLACEHOLDER|envinc db 'INCLUDE=$PWD/tc/include',0|" test/winharness.asm > test/wh_run.asm
  tc/fasmg.x64 test/wh_run.asm $T/wh >/dev/null 2>&1 || { echo "BUILD FAIL harness -B"; exit 1; }
  chmod +x $T/wh; $T/wh > $T/b.out 2>&1; brc=$?
  ./aeloxisc -X $T/b.axis > $T/ref.asm
  case $kind in bin) tn=0;; elf) tn=2;; esac
  tc/fasmg.x64 -i TARGET=$tn -i ARCH=0 $T/ref.asm $T/ref.$kind >/dev/null 2>&1
  n=$((n+1))
  if [ $brc = 0 ] && cmp -s $T/b.$kind $T/ref.$kind && grep -q '^Built: ' $T/b.out && ! ls /tmp/aeloxis_*.asm >/dev/null 2>&1; then :; else echo "DIFF -B $kind $f (rc $brc)"; cat $T/b.out | head -3; fail=$((fail+1)); fi
 done
done
rm -f test/wh_run.asm
echo "windows-host vs linux-host: $n files, differences: $fail"
