#!/bin/sh
# Windows package:  sh tools/release_windows.sh 1.0.2   ->  ../downloads/aeloxis-setup-windows-v<ver>.zip   (after sh tools/release.sh)
set -e
cd "$(dirname "$0")/.."
V=${1:?version}; D=$(mktemp -d); R="$D/aeloxis-setup-package-v$V"; mkdir "$R"
cp installer/aeloxis-setup.exe installer/payload.zip "$R/"
(cd "$D" && zip -qr "$OLDPWD/../downloads/aeloxis-setup-windows-v$V.zip" "aeloxis-setup-package-v$V")
rm -rf "$D"; ls -l ../downloads/aeloxis-setup-windows-v$V.zip
