#!/bin/sh
# สร้าง inc/NAME.bin ทุกแพ็กเกจจาก inc_src/NAME/inc.txt  (แปลงเป็น asm-text -> เข้ารหัส -> .bin ด้วย tools/pack.asm บน fasmg)
cd "$(dirname "$0")/.." || exit 1
export INCLUDE="$PWD/tc/include"
mkdir -p inc; rm -f inc/*.inc
# axlib = ตัวแปล Aeloxislibc (.axl) -> fasm -> เข้ารหัส -> .bin ; สร้างเองจากซอร์ส (fasmg) ถ้ายังไม่มี / เก่ากว่าซอร์ส
if [ ! -x tools/axlib ] || [ -n "$(find src/axlib src/core/pk_crypto.inc src/core/pk_keys.inc -newer tools/axlib -type f 2>/dev/null | head -1)" ]; then
  tc/fasmg.x64 src/axlib/axlib_main.asm tools/axlib >/dev/null || { echo "FAILED axlib"; exit 1; }; chmod +x tools/axlib
fi
for d in inc_src/*/; do
  n=$(basename "$d"); case "$n" in _*) continue;; esac
  if [ -f "$d/$n.axl" ]; then tools/axlib "$d/$n.axl" -o "inc/$n.bin" >/dev/null || { echo "FAILED $n"; exit 1; }; echo "inc/$n.bin  $(wc -c < inc/$n.bin) bytes  (from $n.axl)"; continue; fi
  src="$d/inc.txt"; tmp=""
  if grep -q 'kind: lib' "$src"; then tmp=$(mktemp); cat "$src" > "$tmp"; echo >> "$tmp"; cat inc_src/_shared/lib_cmds.txt >> "$tmp"; src="$tmp"; fi
  tc/fasmg.x64 -i "PKG equ '$src'" -i "KEYS equ '$PWD/src/core/pk_keys.inc'" tools/pack.asm "inc/$n.bin" >/dev/null || { echo "FAILED $n"; exit 1; }
  [ -n "$tmp" ] && rm -f "$tmp"
  echo "inc/$n.bin  $(wc -c < inc/$n.bin) bytes"
done
