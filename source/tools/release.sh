#!/bin/sh
# สร้างชุดติดตั้งทั้งหมด :  sh tools/release.sh
#   1) inc/*.bin (mkbin: inc.txt และ .axl -> เข้ารหัส)  2) aeloxisc (Linux + .exe) และ axlib (ELF + .exe)  3) IDE + setup (clang/lld-link)
#   4) จัดโฟลเดอร์ payload/ -> payload.zip (zip แบบ stored)  5) copy ไป installer/ และ pkg/
set -e
cd "$(dirname "$0")/.."
export INCLUDE="$PWD/tc/include"
tools/mkbin.sh
tc/fasmg.x64 src/main.asm aeloxisc > /dev/null
tc/fasmg.x64 -i OS=1 src/main.asm aeloxisc.exe > /dev/null
tc/fasmg.x64 src/axlib/axlib_main.asm axlib > /dev/null; chmod +x axlib
tc/fasmg.x64 -i OS=1 src/axlib/axlib_main.asm axlib.exe > /dev/null
(cd c && ./build.sh > /dev/null)
P=payload/aeloxis
rm -f $P/inc/*.inc $P/inc/*.bin; cp inc/*.bin $P/inc/
cp aeloxisc.exe $P/aeloxisc.exe; cp aeloxisc $P/linux/aeloxisc
cp axlib.exe $P/axlib.exe; cp axlib $P/linux/axlib
cp c/out/aeloxis_ide.exe payload/aeloxiside/aeloxis_ide.exe
cp c/out/axlib_ide.exe $P/axlib_ide.exe
rm -f payload.zip; (cd payload && zip -0 -qrX ../payload.zip .)
cp c/out/aeloxis-setup.exe installer/aeloxis-setup.exe; cp payload.zip installer/payload.zip
echo "payload.zip $(wc -c < payload.zip) bytes ; installer/aeloxis-setup.exe $(wc -c < installer/aeloxis-setup.exe) bytes"
