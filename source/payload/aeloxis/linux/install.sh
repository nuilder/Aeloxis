#!/bin/sh
# Linux install of the Aeloxis core (no root needed).  Usage:  sh install.sh [prefix]     default prefix: ~/.local/share/aeloxis
# Only the Linux core is installed here; the Windows core (aeloxisc.exe / fasmg.exe) and the Windows IDE are not needed on Linux.
set -e
SRC=$(cd "$(dirname "$0")/.." && pwd)
P="${1:-$HOME/.local/share/aeloxis}"
mkdir -p "$P/linux" "$P/include" "$P/inc"
cp "$SRC/linux/aeloxisc" "$SRC/linux/fasmg" "$SRC/linux/build.sh" "$P/linux/"
chmod +x "$P/linux/aeloxisc" "$P/linux/fasmg" "$P/linux/build.sh"
[ -f "$SRC/linux/aeloxis-ide" ] && cp "$SRC/linux/aeloxis-ide" "$P/linux/" && chmod +x "$P/linux/aeloxis-ide"
cp -r "$SRC/include/." "$P/include/"
cp "$SRC"/inc/*.bin "$P/inc/" 2>/dev/null || true
[ -d "$SRC/../examples" ] && mkdir -p "$P/examples" && cp "$SRC"/../examples/* "$P/examples/" 2>/dev/null || true
mkdir -p "$HOME/.local/bin"
ln -sf "$P/linux/build.sh" "$HOME/.local/bin/aeloxis-build"
[ -f "$P/linux/aeloxis-ide" ] && ln -sf "$P/linux/aeloxis-ide" "$HOME/.local/bin/aeloxis-ide"
echo "Installed to $P"
echo "Build a program:  aeloxis-build hello.axis        (add ~/.local/bin to PATH if needed)"
[ -f "$P/linux/aeloxis-ide" ] && echo "Terminal IDE:     aeloxis-ide hello.axis        (F1 = keys, F5 = build and run)"
