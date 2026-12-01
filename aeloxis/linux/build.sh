#!/bin/sh
# Linux twin of build.bat :  build.sh file.axis [bin|exe|elf|efi|sys|rom|img|boot|dll|obj|so|x86exe|x86elf|x86bin|a64elf|a64bin]
D=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
if [ -z "$1" ]; then
  echo "usage: build.sh file.axis [bin|exe|elf|efi|sys|rom|img|boot|dll|obj|so|x86exe|x86elf|x86bin|a64elf|a64bin]"
  echo "  default = elf (a program you can run here).  bin = raw machine code, exe = Windows PE64, others as in build.bat"
  exit 1
fi
N=2; A=0; EXT=elf
case "${2:-elf}" in
  bin) N=0; EXT=bin;; exe) N=1; EXT=exe;; elf) N=2; EXT=elf;; efi) N=3; EXT=efi;; dll) N=4; EXT=dll;;
  so) N=5; EXT=o;; obj) N=6; EXT=obj;; sys) N=7; EXT=sys;; rom) N=8; EXT=rom;; img) N=9; EXT=img;; boot) N=10; EXT=boot;;
  x86exe) N=1; A=1; EXT=x86.exe;; x86elf) N=2; A=1; EXT=x86.elf;; x86bin) N=0; A=1; EXT=x86.bin;;
  a64elf) N=2; A=2; EXT=a64.elf;; a64bin) N=0; A=2; EXT=a64.bin;;
  *) echo "unknown kind: $2"; exit 1;;
esac
B="${1%.axis}"
export INCLUDE="$D/../include"
OPT=-S; [ "$A" = 0 ] && OPT=-X          # -X = the core expands the IR itself (x86-64): fasmg assembles about 2x faster, same bytes
"$D/aeloxisc" $OPT "$1" > "$B.asm" || exit 1
"$D/fasmg" -i "TARGET=$N" -i "ARCH=$A" "$B.asm" "$B.$EXT" || exit 1
[ "$N" = 2 ] && [ "$A" = 0 ] && chmod +x "$B.$EXT"
echo "Built: $B.$EXT"
