#!/bin/sh
# Linux package:  sh tools/release_linux.sh 1.0.2   ->  ../downloads/aeloxis-linux-x64-v<ver>.tar.gz
# Needs a finished  sh tools/release.sh  first (inc/*.bin, aeloxisc, axlib are copied from payload/).
set -e
cd "$(dirname "$0")/.."
V=${1:?version, e.g. 1.0.2}
TAR=${2:-"$PWD/../downloads/aeloxis-linux-x64-v$V.tar.gz"}      # 2nd argument: another output file (tests)
export INCLUDE="$PWD/tc/include"
sh c/linux/build.sh >/dev/null
D=$(mktemp -d); R="$D/aeloxis-linux-v$V"; P=payload/aeloxis
mkdir -p "$R/linux" "$R/docs"
cp ../LICENSE "$R/"
cp $P/linux/aeloxisc $P/linux/axlib $P/linux/fasmg $P/linux/build.sh $P/linux/install.sh "$R/linux/"
cp c/linux/out/aeloxis-ide "$R/linux/"
cp c/linux/out/aeloxis-setup "$R/"
cp -r $P/include $P/inc "$R/"
cp -r payload/examples "$R/examples"
cp payload/docs/AXLIB.txt payload/docs/LANGUAGE.txt ../docs/demo.gif "$R/docs/"
chmod +x "$R"/linux/* "$R/aeloxis-setup"
(cd "$D" && tar czf "$TAR" "aeloxis-linux-v$V")
rm -rf "$D"
ls -l "$TAR"
